class_name HomingMissile
extends Node3D

const MISSILE_SPEED: float = 95.0
const TURN_RATE: float = 2.8
const MISSILE_DAMAGE: float = 100.0
const BLAST_RADIUS: float = 12.0
const MAX_LIFETIME: float = 12.0
const FLARE_LOST_LIFETIME: float = 2.0

var target: Node3D
var source: Node3D
var owner_peer_id: int = 0
var shooter_peer_id: int = 0
var target_peer_id: int = 0
var _direction: Vector3 = Vector3.FORWARD
var _remaining_lifetime: float = MAX_LIFETIME
var _exploded: bool = false
var _flare_lost: bool = false
var _visual: MeshInstance3D
var _trail: CPUParticles3D


func _ready() -> void:
	add_to_group("homing_missile")
	_create_visuals()


func configure(
	target_node: Node3D,
	source_node: Node3D,
	start_position: Vector3,
	start_direction: Vector3,
	attacker_peer_id: int
) -> void:
	target = target_node
	source = source_node
	owner_peer_id = attacker_peer_id
	shooter_peer_id = attacker_peer_id
	if target_node is BaseShip:
		target_peer_id = (target_node as BaseShip).owner_peer_id
	global_position = start_position
	_direction = start_direction.normalized()
	if _direction.length_squared() < 0.001:
		_direction = Vector3.FORWARD
	look_at(global_position + _direction, Vector3.UP)


func _create_visuals() -> void:
	_visual = MeshInstance3D.new()
	_visual.name = "MissileBody"
	var missile_mesh: CapsuleMesh = CapsuleMesh.new()
	missile_mesh.radius = 0.28
	missile_mesh.height = 1.8
	_visual.mesh = missile_mesh
	_visual.rotation.x = PI * 0.5
	var missile_material: StandardMaterial3D = StandardMaterial3D.new()
	missile_material.albedo_color = Color(1.0, 0.35, 0.12)
	missile_material.emission_enabled = true
	missile_material.emission = Color(1.0, 0.16, 0.04)
	missile_material.emission_energy_multiplier = 5.0
	_visual.material_override = missile_material
	add_child(_visual)

	_trail = CPUParticles3D.new()
	_trail.name = "MissileTrail"
	_trail.amount = 18
	_trail.lifetime = 2.45
	_trail.local_coords = false
	_trail.direction = Vector3.BACK
	_trail.spread = 18.0
	_trail.initial_velocity_min = 2.0
	_trail.initial_velocity_max = 7.0
	_trail.gravity = Vector3.ZERO
	_trail.scale_amount_min = 0.65
	_trail.scale_amount_max = 1.0
	_trail.color = Color(1.0, 0.32, 0.08, 0.85)
	_trail.emitting = true
	var trail_material: StandardMaterial3D = StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo = true
	trail_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var particle_mesh: SphereMesh = SphereMesh.new()
	particle_mesh.radius = 0.12
	particle_mesh.height = 0.24
	particle_mesh.material = trail_material
	_trail.mesh = particle_mesh
	add_child(_trail)


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_remaining_lifetime -= delta
	if _remaining_lifetime <= 0.0:
		_explode()
		return

	if not is_instance_valid(target) and not _flare_lost:
		target = null
		_flare_lost = true
		_remaining_lifetime = minf(_remaining_lifetime, FLARE_LOST_LIFETIME)

	if is_instance_valid(target):
		if (
			target.has_method("is_flare_decoy_active")
			and bool(target.call("is_flare_decoy_active"))
		):
			break_tracking_for(target)
		elif not _flare_lost:
			var target_offset: Vector3 = target.global_position - global_position
			if target_offset.length_squared() <= 16.0:
				_explode()
				return
			var desired_direction: Vector3 = target_offset.normalized()
			_direction = (
				_direction
				. slerp(desired_direction, clampf(TURN_RATE * delta, 0.0, 1.0))
				. normalized()
			)

	var next_position: Vector3 = global_position + _direction * MISSILE_SPEED * delta
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position, next_position
	)
	query.collision_mask = 3
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if source is CollisionObject3D:
		query.exclude = [(source as CollisionObject3D).get_rid()]
	var result: Dictionary = space_state.intersect_ray(query)
	var barrier_entry: Vector3 = Vector3.INF
	if (
		SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
		and not SpawnHub.is_inside_spawn_hub(global_position)
	):
		barrier_entry = SpawnHub.spawn_hub_entry_point(
			global_position,
			next_position
		)
	var barrier_blocks_missile: bool = barrier_entry != Vector3.INF
	if barrier_blocks_missile and not result.is_empty():
		var physical_hit: Vector3 = result["position"] as Vector3
		barrier_blocks_missile = (
			global_position.distance_squared_to(barrier_entry)
			<= global_position.distance_squared_to(physical_hit)
		)
	if barrier_blocks_missile:
		global_position = barrier_entry
		_explode()
		return
	if not result.is_empty():
		global_position = result["position"] as Vector3
		_explode()
		return

	global_position = next_position
	look_at(global_position + _direction, _safe_up_for_direction(_direction))


func break_tracking_for(ship: Node3D) -> void:
	if target != ship or _flare_lost or _exploded:
		return
	target = null
	target_peer_id = 0
	_flare_lost = true
	_remaining_lifetime = minf(_remaining_lifetime, FLARE_LOST_LIFETIME)


func _safe_up_for_direction(direction: Vector3) -> Vector3:
	return Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.98 else Vector3.UP


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	if is_instance_valid(_trail):
		_trail.emitting = false
	if multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
		_apply_blast_damage()
	if not is_instance_valid(_visual):
		queue_free()
		return

	_visual.mesh = SphereMesh.new()
	_visual.rotation = Vector3.ZERO
	var blast_material: StandardMaterial3D = StandardMaterial3D.new()
	blast_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blast_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blast_material.albedo_color = Color(1.0, 0.28, 0.06, 0.9)
	blast_material.emission_enabled = true
	blast_material.emission = Color(1.0, 0.12, 0.02)
	blast_material.emission_energy_multiplier = 7.0
	_visual.material_override = blast_material
	var blast_tween: Tween = create_tween()
	blast_tween.tween_property(self, "scale", Vector3.ONE * BLAST_RADIUS, 0.22)
	blast_tween.parallel().tween_property(blast_material, "albedo_color:a", 0.0, 0.22)
	blast_tween.tween_callback(queue_free)


func _apply_blast_damage() -> void:
	var target_nodes: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	for candidate: Node in target_nodes:
		if candidate == source or not is_instance_valid(candidate):
			continue
		var target_node: Node3D = candidate as Node3D
		if target_node == null:
			continue
		var target_distance: float = global_position.distance_to(target_node.global_position)
		if target_distance > BLAST_RADIUS or not candidate.has_method("apply_damage"):
			continue
		var falloff: float = 1.0 - (target_distance / BLAST_RADIUS) * 0.55
		candidate.call("apply_damage", MISSILE_DAMAGE * falloff, owner_peer_id, global_position)
		if candidate is BaseShip:
			(candidate as BaseShip).apply_missile_slowdown(
				BaseShip.MISSILE_SLOW_DURATION,
				BaseShip.MISSILE_SLOW_FACTOR
			)
