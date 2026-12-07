@tool
class_name FPVGate
extends Area3D

enum GateType { PATH, SHIELD, HEALTH, CUSTOM }
enum GateSize { MEDIUM, LARGE, CHECKPOINT }

const GATE_SCALE_FACTORS: Array[float] = [1.25, 1.85, 2.65]
const BASE_MODEL_SCALE: float = 10.0
const BASE_TRIGGER_RADIUS: float = 6.8
const BASE_TRIGGER_HEIGHT: float = 4.0

@export var gate_size: GateSize = GateSize.MEDIUM:
	set(value):
		gate_size = value
		_apply_gate_size()

@export var gate_type: GateType = GateType.PATH:
	set(value):
		gate_type = value
		_update_gate_color()

@export var custom_color: Color = Color(0.8, 0.2, 1.0):
	set(value):
		custom_color = value
		_update_gate_color()

@export var effect_amount: float = 40.0
@export var retrigger_cooldown: float = 1.5
@export var gate_inner_radius: float = 6.8

var _last_effect_times_ms: Dictionary[int, int] = {}
var _plane_prev_z: Dictionary[int, float] = {}
var _gate_effect_tween: Tween = null


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_apply_gate_size()
	_update_gate_color()
	_apply_frame_material()


func _apply_gate_size() -> void:
	if not is_node_ready():
		return

	var size_index: int = clampi(int(gate_size), 0, GATE_SCALE_FACTORS.size() - 1)
	var scale_factor: float = GATE_SCALE_FACTORS[size_index]
	var gate_model: Node3D = get_node_or_null("GateModel") as Node3D
	var neon_ring: Node3D = get_node_or_null("InnerNeonRing") as Node3D
	var trigger: CollisionShape3D = get_node_or_null("CollisionShape3D") as CollisionShape3D
	var rim_colliders: Node3D = get_node_or_null("RimColliders") as Node3D
	if gate_model == null or neon_ring == null or trigger == null or rim_colliders == null:
		push_error("FPVGate requires GateModel, InnerNeonRing, CollisionShape3D, and RimColliders.")
		return
	if not (trigger.shape is CylinderShape3D):
		push_error("FPVGate trigger CollisionShape3D must use a CylinderShape3D.")
		return

	gate_model.scale = Vector3.ONE * (BASE_MODEL_SCALE * scale_factor)
	neon_ring.scale = Vector3.ONE * scale_factor
	rim_colliders.scale = Vector3.ONE * scale_factor
	gate_inner_radius = BASE_TRIGGER_RADIUS * scale_factor

	var trigger_shape: CylinderShape3D = trigger.shape.duplicate() as CylinderShape3D
	trigger_shape.radius = BASE_TRIGGER_RADIUS * scale_factor
	trigger_shape.height = BASE_TRIGGER_HEIGHT * scale_factor
	trigger.shape = trigger_shape


func _physics_process(_delta: float) -> void:
	var ships: Array[Node] = get_tree().get_nodes_in_group("base_ship")
	for ship_value: Node in ships:
		var ship: BaseShip = ship_value as BaseShip
		if ship == null or not is_instance_valid(ship):
			continue
		if ship.is_dead:
			_plane_prev_z.erase(ship.get_instance_id())
			continue

		var local_position: Vector3 = to_local(ship.global_position)
		var ship_id: int = ship.get_instance_id()
		var curr_z: float = local_position.z
		var prev_z: float = _plane_prev_z.get(ship_id, curr_z)
		_plane_prev_z[ship_id] = curr_z

		if prev_z * curr_z >= 0.0:
			continue
		if Vector2(local_position.x, local_position.y).length() > gate_inner_radius:
			continue
		_try_pass_through(ship)


func _update_gate_color() -> void:
	if not is_node_ready():
		return
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring == null:
		push_error("FPVGate requires an InnerNeonRing MeshInstance3D.")
		return

	var gate_color: Color = custom_color
	match gate_type:
		GateType.PATH:
			gate_color = Color(1.0, 1.0, 1.0)
		GateType.SHIELD:
			gate_color = Color(0.15, 0.55, 1.0)
		GateType.HEALTH:
			gate_color = Color(1.0, 0.15, 0.15)

	var neon_material: StandardMaterial3D = neon_ring.material_override as StandardMaterial3D
	if neon_material == null:
		neon_material = StandardMaterial3D.new()
		neon_ring.material_override = neon_material
	neon_material.albedo_color = gate_color
	neon_material.emission_enabled = true
	neon_material.emission = gate_color
	neon_material.emission_energy_multiplier = 4.0


func _apply_frame_material() -> void:
	var frame_material: StandardMaterial3D = StandardMaterial3D.new()
	frame_material.albedo_texture = null
	frame_material.vertex_color_use_as_albedo = false
	frame_material.albedo_color = Color(0.38, 0.42, 0.50)
	frame_material.metallic = 0.75
	frame_material.roughness = 0.28

	var frame_root: Node3D = get_node_or_null("GateModel") as Node3D
	if frame_root == null:
		return
	for mesh_value: Node in frame_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = mesh_value as MeshInstance3D
		if mesh_instance:
			mesh_instance.material_override = frame_material


func _on_body_entered(body: Node3D) -> void:
	var ship: BaseShip = _resolve_gate_ship(body)
	if ship == null:
		return
	_try_pass_through(ship)


func _on_area_entered(area: Area3D) -> void:
	var ship: BaseShip = _resolve_gate_ship(area)
	if ship == null:
		ship = _resolve_gate_ship(area.get_parent())
	if ship == null:
		return
	_try_pass_through(ship)


func _resolve_gate_ship(node: Node) -> BaseShip:
	if node == null:
		return null
	if node is BaseShip:
		return node as BaseShip
	var parent_ship: BaseShip = node.get_parent() as BaseShip
	if parent_ship:
		return parent_ship
	var parent_node: Node = node.get_parent()
	if parent_node:
		var grandparent_ship: BaseShip = parent_node.get_parent() as BaseShip
		if grandparent_ship:
			return grandparent_ship
	return null


func _try_pass_through(ship: BaseShip) -> void:
	var ship_id: int = ship.get_instance_id()
	var now_ms: int = Time.get_ticks_msec()
	var cooldown_ms: int = roundi(maxf(0.0, retrigger_cooldown) * 1000.0)
	var last_effect_time_ms: int = _last_effect_times_ms.get(ship_id, -cooldown_ms)
	if now_ms - last_effect_time_ms < cooldown_ms:
		return
	_last_effect_times_ms[ship_id] = now_ms

	_flash_inner_ring()
	print("[FPVGate] pass-through: ", GateType.keys()[gate_type], " gate, ship=", ship.name)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_apply_gate_effect(ship)
		elif ship.is_multiplayer_authority():
			_request_gate_effect.rpc_id(1, ship.get_path())
	else:
		_apply_gate_effect(ship)
	_show_gate_feedback(ship)


func _flash_inner_ring() -> void:
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring == null:
		return
	var neon_material: StandardMaterial3D = neon_ring.material_override as StandardMaterial3D
	if neon_material == null:
		return
	if gate_type == GateType.PATH:
		neon_material.albedo_color = Color(0.25, 1.0, 0.95)
		neon_material.emission = Color(0.25, 1.0, 0.95)
	neon_material.emission_energy_multiplier = 16.0
	if _gate_effect_tween and _gate_effect_tween.is_valid():
		_gate_effect_tween.kill()
	_gate_effect_tween = create_tween()
	_gate_effect_tween.tween_property(neon_material, "emission_energy_multiplier", 4.0, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_gate_effect_tween.finished.connect(_update_gate_color)


func _show_gate_feedback(ship: BaseShip) -> void:
	var hud: FlightHUD = get_tree().current_scene.get_node_or_null("FlightHUD") as FlightHUD
	if hud == null:
		hud = get_tree().current_scene.find_child("FlightHUD", true, false) as FlightHUD
	if hud == null or hud.target_ship != ship:
		return

	match gate_type:
		GateType.HEALTH:
			hud.show_gate_feedback("HULL REPAIRED +40", Color(1.0, 0.25, 0.25))
		GateType.SHIELD:
			hud.show_gate_feedback("SHIELD RECHARGED +50", Color(0.25, 0.55, 1.0))
		GateType.PATH:
			hud.show_gate_feedback("GATE CLEARED", Color(0.25, 1.0, 0.95))
		GateType.CUSTOM:
			hud.show_gate_feedback("GATE CLEARED", custom_color)


@rpc("any_peer", "call_remote", "reliable")
func _request_gate_effect(ship_path: NodePath) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	var ship: BaseShip = get_node_or_null(ship_path) as BaseShip
	if ship == null or ship.owner_peer_id != sender_id or not overlaps_body(ship):
		return
	_try_pass_through(ship)


func _apply_gate_effect(ship: BaseShip) -> void:
	match gate_type:
		GateType.SHIELD:
			ship.recharge_shield(effect_amount)
		GateType.HEALTH:
			ship.heal_hull(effect_amount)
