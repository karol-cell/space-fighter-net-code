@tool
class_name FPVGate
extends Area3D

signal gate_passed(ship: BaseShip, gate: FPVGate)

enum GateType { PATH, SHIELD, HEALTH, CUSTOM, FLARES, MISSILE }
enum GateSize { MEDIUM, LARGE, CHECKPOINT }
enum CheckpointPreviewState { NONE, INACTIVE, CURRENT_YELLOW, NEXT_WHITE }

const TT_CURRENT_YELLOW_COLOR: Color = Color(1.0, 0.82, 0.15, 1.0)
const TT_NEXT_WHITE_COLOR: Color = Color(1.0, 1.0, 1.0, 1.0)

const GATE_SCALE_FACTORS: Array[float] = [1.25, 1.85, 2.65]
const BASE_MODEL_SCALE: float = 10.0
const BASE_TRIGGER_RADIUS: float = 6.8
const BASE_TRIGGER_HEIGHT: float = 4.0
const POWERUP_COOLDOWN_SEC: float = 10.0
const INNER_PORTAL_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 gate_color : source_color = vec4(0.15, 0.78, 1.0, 1.0);
uniform float glow_strength = 4.0;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	if (r > 1.0) {
		discard;
	}
	float grad = smoothstep(0.55, 1.0, r);
	ALBEDO = gate_color.rgb * grad;
	EMISSION = gate_color.rgb * glow_strength * grad;
	ALPHA = grad * 0.85;
}
"""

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

var is_gate_active: bool = true
var cooldown_remaining: float = 0.0
var _last_effect_times_ms: Dictionary[int, int] = {}
var _last_gate_crossing_times_ms: Dictionary[int, int] = {}
var _plane_prev_z: Dictionary[int, float] = {}
var _gate_effect_tween: Tween = null
var _side_marker_materials: Array[StandardMaterial3D] = []
var _side_marker_scale_factor: float = 1.0
var _checkpoint_preview_state: CheckpointPreviewState = CheckpointPreviewState.NONE


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("fpv_gate")
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_apply_gate_size()
	_create_side_rim_markers()
	_update_gate_color()
	set_gate_active(is_gate_active)
	_apply_frame_material()


func _apply_gate_size() -> void:
	if not is_node_ready():
		return

	var size_index: int = clampi(int(gate_size), 0, GATE_SCALE_FACTORS.size() - 1)
	var scale_factor: float = GATE_SCALE_FACTORS[size_index]
	_side_marker_scale_factor = scale_factor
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
	var radial_disc: QuadMesh = QuadMesh.new()
	radial_disc.size = Vector2.ONE * (BASE_TRIGGER_RADIUS * 2.0 * 1.22)
	neon_ring.mesh = radial_disc
	neon_ring.rotation_degrees = Vector3.ZERO
	neon_ring.scale = Vector3.ONE * scale_factor
	rim_colliders.scale = Vector3.ONE * scale_factor
	gate_inner_radius = BASE_TRIGGER_RADIUS * scale_factor

	var trigger_shape: CylinderShape3D = trigger.shape.duplicate() as CylinderShape3D
	trigger_shape.radius = BASE_TRIGGER_RADIUS * scale_factor
	trigger_shape.height = BASE_TRIGGER_HEIGHT * scale_factor
	trigger.shape = trigger_shape
	_update_side_marker_positions()


func _create_side_rim_markers() -> void:
	if not _side_marker_materials.is_empty():
		return
	for marker_name: String in ["LeftStateBeacon", "RightStateBeacon"]:
		var beacon_mesh: SphereMesh = SphereMesh.new()
		beacon_mesh.radius = 0.72
		beacon_mesh.height = 1.44
		beacon_mesh.radial_segments = 12
		beacon_mesh.rings = 8

		var beacon: MeshInstance3D = MeshInstance3D.new()
		beacon.name = marker_name
		beacon.mesh = beacon_mesh
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var beacon_material: StandardMaterial3D = StandardMaterial3D.new()
		beacon_material.metallic = 0.1
		beacon_material.roughness = 0.22
		beacon_material.emission_enabled = true
		beacon.material_override = beacon_material
		add_child(beacon)
		_side_marker_materials.append(beacon_material)
	_update_side_rim_color()
	_update_side_marker_positions()


func _update_side_marker_positions() -> void:
	if not is_node_ready():
		return
	var side_distance: float = 8.6 * _side_marker_scale_factor
	var beacon_size: float = _side_marker_scale_factor
	var left_beacon: MeshInstance3D = get_node_or_null("LeftStateBeacon") as MeshInstance3D
	var right_beacon: MeshInstance3D = get_node_or_null("RightStateBeacon") as MeshInstance3D
	if left_beacon == null or right_beacon == null:
		return
	left_beacon.position = Vector3(-side_distance, 0.0, 0.0)
	right_beacon.position = Vector3(side_distance, 0.0, 0.0)
	left_beacon.scale = Vector3.ONE * beacon_size
	right_beacon.scale = Vector3.ONE * beacon_size


func _update_side_rim_color() -> void:
	var beacon_color: Color = _get_gate_function_color()
	for beacon_material: StandardMaterial3D in _side_marker_materials:
		beacon_material.emission = beacon_color
	set_gate_active(is_gate_active)


func _get_gate_function_color() -> Color:
	match gate_type:
		GateType.SHIELD:
			return Color(0.15, 0.78, 1.0)
		GateType.HEALTH:
			return Color(1.0, 0.2, 0.25)
		GateType.FLARES:
			return Color(0.2, 1.0, 0.35)
		GateType.MISSILE:
			return Color(1.0, 0.45, 0.05)
		GateType.PATH:
			return Color(1.0, 0.82, 0.15)
	return custom_color


func _is_powerup_gate() -> bool:
	return (
		gate_type == GateType.SHIELD
		or gate_type == GateType.HEALTH
		or gate_type == GateType.FLARES
		or gate_type == GateType.MISSILE
	)


func set_gate_active(active: bool) -> void:
	is_gate_active = active
	if _checkpoint_preview_state != CheckpointPreviewState.NONE:
		_apply_checkpoint_preview_visuals()
		return
	var beacon_color: Color = _get_gate_function_color()
	for beacon_material: StandardMaterial3D in _side_marker_materials:
		beacon_material.albedo_color = beacon_color if active else beacon_color.darkened(0.78)
		beacon_material.emission_enabled = true
		beacon_material.emission_energy_multiplier = 4.5 if active else 0.12
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring != null:
		neon_ring.visible = active
		var portal_material: ShaderMaterial = neon_ring.material_override as ShaderMaterial
		if portal_material != null:
			portal_material.set_shader_parameter("glow_strength", 4.0 if active else 0.0)


func initialize_powerup_cooldown() -> void:
	if not _is_powerup_gate():
		return
	cooldown_remaining = POWERUP_COOLDOWN_SEC
	set_gate_active(false)


func start_powerup_cooldown() -> void:
	if not _is_powerup_gate():
		return
	if multiplayer.has_multiplayer_peer():
		_start_powerup_cooldown.rpc()
	else:
		_start_powerup_cooldown()


func _is_powerup_cooldown_authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _is_valid_powerup_state_sender() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	var sender_id: int = multiplayer.get_remote_sender_id()
	return sender_id == 0 or sender_id == 1


@rpc("any_peer", "call_local", "reliable")
func _start_powerup_cooldown() -> void:
	if not _is_valid_powerup_state_sender():
		return
	cooldown_remaining = POWERUP_COOLDOWN_SEC
	set_gate_active(false)


@rpc("any_peer", "call_local", "reliable")
func _sync_powerup_gate_state(active: bool) -> void:
	if not _is_valid_powerup_state_sender():
		return
	cooldown_remaining = 0.0 if active else POWERUP_COOLDOWN_SEC
	set_gate_active(active)


@rpc("authority", "call_remote", "reliable")
func _receive_powerup_gate_state(active: bool, remaining_seconds: float) -> void:
	cooldown_remaining = maxf(0.0, remaining_seconds)
	set_gate_active(active)


func _physics_process(delta: float) -> void:
	if cooldown_remaining > 0.0 and _is_powerup_cooldown_authority():
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
		if cooldown_remaining <= 0.0:
			if multiplayer.has_multiplayer_peer():
				_sync_powerup_gate_state.rpc(true)
			else:
				_sync_powerup_gate_state(true)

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
		_try_pass_through(ship, true)


func _update_gate_color() -> void:
	if not is_node_ready():
		return
	if _checkpoint_preview_state != CheckpointPreviewState.NONE:
		_apply_checkpoint_preview_visuals()
		return
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring == null:
		push_error("FPVGate requires an InnerNeonRing MeshInstance3D.")
		return

	var portal_material: ShaderMaterial = neon_ring.material_override as ShaderMaterial
	if portal_material == null:
		var portal_shader: Shader = Shader.new()
		portal_shader.code = INNER_PORTAL_SHADER
		portal_material = ShaderMaterial.new()
		portal_material.shader = portal_shader
		neon_ring.material_override = portal_material
	var gate_color: Color = _get_gate_function_color()
	if gate_type == GateType.PATH and gate_size != GateSize.CHECKPOINT:
		gate_color = Color(1.0, 1.0, 1.0)
	portal_material.set_shader_parameter("gate_color", gate_color)
	portal_material.set_shader_parameter("glow_strength", 4.0)
	_update_side_rim_color()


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


func _try_pass_through(ship: BaseShip, is_plane_crossing: bool = false) -> void:
	if _is_powerup_gate() and not is_gate_active:
		return
	var ship_id: int = ship.get_instance_id()
	var now_ms: int = Time.get_ticks_msec()
	var cooldown_ms: int = roundi(maxf(0.0, retrigger_cooldown) * 1000.0)
	if is_plane_crossing:
		var last_crossing_time_ms: int = _last_gate_crossing_times_ms.get(
			ship_id,
			-cooldown_ms
		)
		if now_ms - last_crossing_time_ms >= cooldown_ms:
			_last_gate_crossing_times_ms[ship_id] = now_ms
			gate_passed.emit(ship, self)
	if (
		gate_type == GateType.PATH
		and not is_gate_active
		and (SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL)
	):
		return

	var last_effect_time_ms: int = _last_effect_times_ms.get(ship_id, -cooldown_ms)
	if now_ms - last_effect_time_ms < cooldown_ms:
		return
	_last_effect_times_ms[ship_id] = now_ms

	_flash_inner_ring()
	print("[FPVGate] pass-through: ", GateType.keys()[gate_type], " gate, ship=", ship.name)

	var shield_was_full: bool = ship.current_shield >= ship.max_shield - 0.05
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_apply_gate_effect(ship)
		elif ship.is_multiplayer_authority():
			_request_gate_effect.rpc_id(1, ship.get_path())
	else:
		_apply_gate_effect(ship)
	if (
		gate_type != GateType.PATH
		or (SettingsManager.selected_game_mode != SettingsManager.GameMode.RACE and SettingsManager.selected_game_mode != SettingsManager.GameMode.SOLO_TIME_TRIAL)
	):
		_show_gate_feedback(ship, shield_was_full)


func _flash_inner_ring() -> void:
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring == null:
		return
	var portal_material: ShaderMaterial = neon_ring.material_override as ShaderMaterial
	if portal_material == null:
		return
	if gate_type == GateType.PATH:
		portal_material.set_shader_parameter("gate_color", Color(0.25, 1.0, 0.95))
	portal_material.set_shader_parameter("glow_strength", 16.0)
	if _gate_effect_tween and _gate_effect_tween.is_valid():
		_gate_effect_tween.kill()
	_gate_effect_tween = create_tween()
	_gate_effect_tween.tween_property(
		portal_material,
		"shader_parameter/glow_strength",
		4.0,
		1.0
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_gate_effect_tween.finished.connect(_update_gate_color)


func _show_gate_feedback(ship: BaseShip, shield_was_full: bool = false) -> void:
	var hud: FlightHUD = get_tree().current_scene.get_node_or_null("FlightHUD") as FlightHUD
	if hud == null:
		hud = get_tree().current_scene.find_child("FlightHUD", true, false) as FlightHUD
	if hud == null or hud.target_ship != ship:
		return

	match gate_type:
		GateType.HEALTH:
			hud.show_gate_feedback("HULL REPAIRED +40", Color(1.0, 0.25, 0.25))
		GateType.SHIELD:
			if shield_was_full:
				hud.show_gate_feedback("SHIELD OVERLOAD +25%", Color(0.42, 0.98, 1.0))
			else:
				hud.show_gate_feedback("SHIELD RAPID REGEN", Color(0.25, 0.68, 1.0))
		GateType.FLARES:
			hud.show_gate_feedback("FLARES RECHARGED", Color(0.2, 1.0, 0.35))
		GateType.MISSILE:
			hud.show_gate_feedback("MISSILE REARMED +1", Color(1.0, 0.45, 0.05))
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
			start_powerup_cooldown()
		GateType.HEALTH:
			ship.heal_hull(effect_amount)
			start_powerup_cooldown()
		GateType.FLARES:
			ship.recharge_flares()
			start_powerup_cooldown()
		GateType.MISSILE:
			ship.recharge_missiles()
			start_powerup_cooldown()




func set_checkpoint_preview_state(state: CheckpointPreviewState) -> void:
	_checkpoint_preview_state = state
	if _gate_effect_tween != null and _gate_effect_tween.is_valid():
		_gate_effect_tween.kill()
	if state == CheckpointPreviewState.NONE:
		_update_gate_color()
		return
	is_gate_active = (state == CheckpointPreviewState.CURRENT_YELLOW)
	_apply_checkpoint_preview_visuals()


func _apply_checkpoint_preview_visuals() -> void:
	if not is_node_ready() or _checkpoint_preview_state == CheckpointPreviewState.NONE:
		return
	var neon_ring: MeshInstance3D = get_node_or_null("InnerNeonRing") as MeshInstance3D
	if neon_ring == null:
		return
	var portal_material: ShaderMaterial = neon_ring.material_override as ShaderMaterial
	if portal_material == null:
		var portal_shader: Shader = Shader.new()
		portal_shader.code = INNER_PORTAL_SHADER
		portal_material = ShaderMaterial.new()
		portal_material.shader = portal_shader
		neon_ring.material_override = portal_material

	match _checkpoint_preview_state:
		CheckpointPreviewState.CURRENT_YELLOW:
			for beacon_mat: StandardMaterial3D in _side_marker_materials:
				beacon_mat.albedo_color = TT_CURRENT_YELLOW_COLOR
				beacon_mat.emission_enabled = true
				beacon_mat.emission = TT_CURRENT_YELLOW_COLOR
				beacon_mat.emission_energy_multiplier = 4.5
			neon_ring.visible = true
			portal_material.set_shader_parameter("gate_color", TT_CURRENT_YELLOW_COLOR)
			portal_material.set_shader_parameter("glow_strength", 4.0)
		CheckpointPreviewState.NEXT_WHITE:
			for beacon_mat: StandardMaterial3D in _side_marker_materials:
				beacon_mat.albedo_color = TT_NEXT_WHITE_COLOR
				beacon_mat.emission_enabled = true
				beacon_mat.emission = TT_NEXT_WHITE_COLOR
				beacon_mat.emission_energy_multiplier = 4.5
			neon_ring.visible = true
			portal_material.set_shader_parameter("gate_color", TT_NEXT_WHITE_COLOR)
			portal_material.set_shader_parameter("glow_strength", 4.0)
		_:
			var inactive_col: Color = TT_CURRENT_YELLOW_COLOR.darkened(0.78)
			for beacon_mat: StandardMaterial3D in _side_marker_materials:
				beacon_mat.albedo_color = inactive_col
				beacon_mat.emission_enabled = true
				beacon_mat.emission = TT_CURRENT_YELLOW_COLOR
				beacon_mat.emission_energy_multiplier = 0.12
			neon_ring.visible = false
			portal_material.set_shader_parameter("glow_strength", 0.0)
