class_name TargetDummy
extends AnimatableBody3D

const MAX_HULL: float = 100.0
const BEACON_LOCK_TIME: float = 3.0

@export var moves_slowly: bool = false
@export var simulates_lock: bool = false
@export var engagement_zone_radius: float = 0.0

var current_hull: float = MAX_HULL
var is_targeting_lock_on: bool = false
var missile_lock_target: Node3D
var missile_lock_progress: float = 0.0

var _base_position: Vector3 = Vector3.ZERO
var _elapsed: float = 0.0
var _next_beacon_lock: float = 8.0
var _visual: MeshInstance3D


func _ready() -> void:
	add_to_group("missile_target")
	add_to_group("missile_lock_source")
	collision_layer = 2
	collision_mask = 0
	_base_position = global_position
	_create_visuals()
	if engagement_zone_radius > 0.0:
		_create_engagement_zone_visuals()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if moves_slowly:
		global_position = (
			_base_position
			+ Vector3(
				sin(_elapsed * 0.32) * 12.0, sin(_elapsed * 0.51) * 4.0, cos(_elapsed * 0.32) * 10.0
			)
		)
	if simulates_lock:
		_update_beacon_lock(delta)


func _create_visuals() -> void:
	_visual = MeshInstance3D.new()
	_visual.name = "DummyVisual"
	var target_mesh: SphereMesh = SphereMesh.new()
	target_mesh.radius = 3.2
	target_mesh.height = 6.4
	target_mesh.radial_segments = 16
	target_mesh.rings = 8
	_visual.mesh = target_mesh
	var target_material: StandardMaterial3D = StandardMaterial3D.new()
	target_material.albedo_color = Color(0.9, 0.28, 0.12)
	target_material.emission_enabled = true
	target_material.emission = Color(1.0, 0.08, 0.025)
	target_material.emission_energy_multiplier = 1.5
	_visual.material_override = target_material
	add_child(_visual)

	var collision: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 3.2
	collision.shape = sphere
	add_child(collision)


func _create_engagement_zone_visuals() -> void:
	var zone_visual: MeshInstance3D = MeshInstance3D.new()
	zone_visual.name = "EngagementZoneSphere"
	var zone_mesh: SphereMesh = SphereMesh.new()
	zone_mesh.radius = engagement_zone_radius
	zone_mesh.height = engagement_zone_radius * 2.0
	zone_mesh.radial_segments = 32
	zone_mesh.rings = 16
	var zone_material: StandardMaterial3D = StandardMaterial3D.new()
	zone_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	zone_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zone_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	zone_material.albedo_color = Color(1.0, 0.06, 0.035, 0.075)
	zone_material.emission_enabled = true
	zone_material.emission = Color(1.0, 0.025, 0.01)
	zone_material.emission_energy_multiplier = 0.35
	zone_mesh.material = zone_material
	zone_visual.mesh = zone_mesh
	add_child(zone_visual)

	var boundary_visual: MeshInstance3D = MeshInstance3D.new()
	boundary_visual.name = "EngagementZoneBoundary"
	var boundary_mesh: TorusMesh = TorusMesh.new()
	boundary_mesh.inner_radius = engagement_zone_radius - 1.5
	boundary_mesh.outer_radius = engagement_zone_radius
	boundary_mesh.rings = 8
	boundary_mesh.ring_segments = 64
	var boundary_material: StandardMaterial3D = StandardMaterial3D.new()
	boundary_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	boundary_material.albedo_color = Color(1.0, 0.12, 0.08)
	boundary_material.emission_enabled = true
	boundary_material.emission = Color(1.0, 0.035, 0.015)
	boundary_material.emission_energy_multiplier = 2.0
	boundary_mesh.material = boundary_material
	boundary_visual.mesh = boundary_mesh
	add_child(boundary_visual)

	var zone_label: Label3D = Label3D.new()
	zone_label.name = "EngagementZoneLabel"
	zone_label.text = "MISSILE LOCK TEST ZONE"
	zone_label.position = Vector3.UP * (engagement_zone_radius + 8.0)
	zone_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	zone_label.font_size = 48
	zone_label.pixel_size = 0.025
	zone_label.outline_size = 8
	zone_label.modulate = Color(1.0, 0.16, 0.1)
	add_child(zone_label)


func apply_damage(
	amount: float, _attacker_peer_id: int = 0, _hit_pos: Vector3 = Vector3.INF
) -> void:
	current_hull = maxf(0.0, current_hull - maxf(0.0, amount))
	if current_hull <= 0.0:
		queue_free()
		return
	if is_instance_valid(_visual):
		var target_material: StandardMaterial3D = _visual.material_override as StandardMaterial3D
		if target_material != null:
			target_material.albedo_color = Color(1.0, current_hull / MAX_HULL, 0.08)


func break_lock_on_target(target_node: Node3D) -> void:
	if missile_lock_target == target_node:
		missile_lock_target = null
		missile_lock_progress = 0.0
		is_targeting_lock_on = false


func _update_beacon_lock(delta: float) -> void:
	if (
		is_instance_valid(missile_lock_target)
		and (
			SpawnHub.is_inside_spawn_hub(missile_lock_target.global_position)
			or not _is_inside_engagement_zone(missile_lock_target)
			or (
				missile_lock_target is BaseShip
				and (missile_lock_target as BaseShip).flares_active
			)
		)
	):
		missile_lock_target = null
		missile_lock_progress = 0.0
		is_targeting_lock_on = false
		_next_beacon_lock = 2.0
		return

	_next_beacon_lock -= delta
	if _next_beacon_lock > 0.0:
		return

	if not is_instance_valid(missile_lock_target):
		var candidate: Node3D = _find_local_ship()
		if is_instance_valid(candidate) and _is_inside_engagement_zone(candidate):
			missile_lock_target = candidate
		missile_lock_progress = 0.0
		if not is_instance_valid(missile_lock_target):
			_next_beacon_lock = 2.0
			return

	if missile_lock_target is BaseShip and (missile_lock_target as BaseShip).flares_active:
		missile_lock_target = null
		missile_lock_progress = 0.0
		is_targeting_lock_on = false
		_next_beacon_lock = 2.0
		return

	is_targeting_lock_on = true
	missile_lock_progress += delta
	if missile_lock_progress < BEACON_LOCK_TIME:
		return

	var victim: Node3D = missile_lock_target
	is_targeting_lock_on = false
	missile_lock_target = null
	missile_lock_progress = 0.0
	_next_beacon_lock = 9.0
	if _is_inside_engagement_zone(victim):
		_launch_test_missile(victim)


func _is_inside_engagement_zone(target_node: Node3D) -> bool:
	return (
		engagement_zone_radius <= 0.0
		or global_position.distance_squared_to(target_node.global_position)
		<= engagement_zone_radius * engagement_zone_radius
	)


func _find_local_ship() -> Node3D:
	var ships: Array[Node] = get_tree().get_nodes_in_group("base_ship")
	for ship_value: Node in ships:
		var ship: BaseShip = ship_value as BaseShip
		if (
			ship == null
			or ship.is_dead
			or ship == self
			or SpawnHub.is_inside_spawn_hub(ship.global_position)
			or not _is_inside_engagement_zone(ship)
			or ship.flares_active
		):
			continue
		if multiplayer.has_multiplayer_peer() and not ship.is_multiplayer_authority():
			continue
		return ship
	return null


func _launch_test_missile(victim: Node3D) -> void:
	if (
		not is_instance_valid(victim)
		or not _is_inside_engagement_zone(victim)
		or (victim is BaseShip and (victim as BaseShip).flares_active)
	):
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var missile: HomingMissile = HomingMissile.new()
	missile.name = "BeaconMissile%06d" % Time.get_ticks_msec()
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	scene_root.add_child(missile)
	var launch_direction: Vector3 = (victim.global_position - global_position).normalized()
	missile.configure(victim, self, global_position + launch_direction * 5.0, launch_direction, 0)
