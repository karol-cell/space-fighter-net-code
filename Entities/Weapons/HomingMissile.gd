class_name HomingMissile
extends Node3D

const MISSILE_SPEED: float = 142.5
const TURN_RATE: float = 4.35
const PROXIMITY_FUSE_RADIUS: float = 4.2
const MISSILE_DAMAGE: float = 100.0
const BLAST_RADIUS: float = 12.0
const MAX_LIFETIME: float = 12.0
const FLARE_LOST_LIFETIME: float = 2.0
const SMOKE_TRAIL_LIFETIME: float = 8.5

static var _cached_smoke_quad_std: QuadMesh = null
static var _cached_smoke_quad_high: QuadMesh = null
static var _cached_smoke_proc_std: ParticleProcessMaterial = null
static var _cached_smoke_proc_high: ParticleProcessMaterial = null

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
var _smoke_trail: GPUParticles3D
var _missile_light: OmniLight3D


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
	look_at(global_position + _direction, _safe_up_for_direction(_direction))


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
	missile_material.emission = Color(1.0, 0.18, 0.05)
	missile_material.emission_energy_multiplier = 5.5
	_visual.material_override = missile_material
	add_child(_visual)

	if SettingsManager.are_dynamic_combat_lights_enabled():
		_missile_light = OmniLight3D.new()
		_missile_light.name = "MissileLight"
		_missile_light.light_color = Color(1.0, 0.45, 0.14)
		_missile_light.light_energy = 2.4
		_missile_light.omni_range = 18.0
		_missile_light.omni_attenuation = 1.35
		_missile_light.shadow_enabled = false
		add_child(_missile_light)

	_smoke_trail = GPUParticles3D.new()
	_smoke_trail.name = "MissileSmokeTrail"
	_smoke_trail.position = Vector3(0.0, 0.0, 0.85)
	_smoke_trail.amount = 920
	_smoke_trail.amount_ratio = SettingsManager.get_particle_budget_multiplier()
	_smoke_trail.lifetime = SMOKE_TRAIL_LIFETIME
	_smoke_trail.local_coords = false
	_smoke_trail.visibility_aabb = AABB(
		Vector3(-1600.0, -1600.0, -1600.0),
		Vector3(3200.0, 3200.0, 3200.0)
	)
	var high_q: bool = SettingsManager.is_high_realism_particles_enabled()
	_smoke_trail.process_material = _get_or_create_smoke_process_material(high_q)
	_smoke_trail.draw_pass_1 = _get_or_create_smoke_quad(high_q)
	_smoke_trail.emitting = true
	add_child(_smoke_trail)


static func _get_or_create_smoke_quad(high_realism: bool) -> QuadMesh:
	if high_realism and _cached_smoke_quad_high != null:
		return _cached_smoke_quad_high
	if not high_realism and _cached_smoke_quad_std != null:
		return _cached_smoke_quad_std

	var smoke_mat: StandardMaterial3D = StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.particles_anim_h_frames = 1
	smoke_mat.particles_anim_v_frames = 1
	smoke_mat.particles_anim_loop = false
	smoke_mat.proximity_fade_enabled = true
	smoke_mat.proximity_fade_distance = 1.1
	smoke_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	smoke_mat.distance_fade_min_distance = 1.6
	smoke_mat.distance_fade_max_distance = 4.5

	if high_realism:
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		smoke_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		smoke_mat.roughness = 0.95
		smoke_mat.backlight_enabled = true
		smoke_mat.backlight = Color(0.58, 0.64, 0.72, 1.0)
		smoke_mat.emission_enabled = true
		smoke_mat.emission = Color(0.24, 0.24, 0.28, 1.0)
		smoke_mat.emission_energy_multiplier = 0.55
		smoke_mat.albedo_color = Color(1.16, 1.18, 1.22, 1.0)
		smoke_mat.albedo_texture = BaseShip.get_shared_smoke_puff_texture(true)
	else:
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.albedo_color = Color(1.10, 1.12, 1.16, 1.0)
		smoke_mat.albedo_texture = BaseShip.get_shared_smoke_puff_texture(false)

	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.2, 2.2) if high_realism else Vector2(1.95, 1.95)
	quad.material = smoke_mat
	if high_realism:
		_cached_smoke_quad_high = quad
	else:
		_cached_smoke_quad_std = quad
	return quad


static func _get_or_create_smoke_process_material(high_realism: bool) -> ParticleProcessMaterial:
	if high_realism and _cached_smoke_proc_high != null:
		return _cached_smoke_proc_high
	if not high_realism and _cached_smoke_proc_std != null:
		return _cached_smoke_proc_std

	var ramp_grad: Gradient = Gradient.new()
	ramp_grad.offsets = PackedFloat32Array([0.0, 0.04, 0.11, 0.38, 0.72, 1.0])
	ramp_grad.colors = PackedColorArray([
		Color(1.0, 0.78, 0.36, 0.94),
		Color(0.96, 0.56, 0.26, 0.86),
		Color(0.86, 0.88, 0.92, 0.78),
		Color(0.68, 0.73, 0.80, 0.56),
		Color(0.48, 0.53, 0.60, 0.26),
		Color(0.34, 0.38, 0.45, 0.0)
	])
	var ramp_tex: GradientTexture1D = GradientTexture1D.new()
	ramp_tex.gradient = ramp_grad

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.16))
	scale_curve.add_point(Vector2(0.16, 0.48))
	scale_curve.add_point(Vector2(0.58, 0.82))
	scale_curve.add_point(Vector2(1.0, 1.0))
	var scale_curve_tex: CurveTexture = CurveTexture.new()
	scale_curve_tex.curve = scale_curve

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.angle_min = -180.0
	proc_mat.angle_max = 180.0
	proc_mat.direction = Vector3(0.0, 0.0, 1.0)
	proc_mat.spread = 7.5 if high_realism else 6.5
	proc_mat.initial_velocity_min = 4.0
	proc_mat.initial_velocity_max = 9.5
	proc_mat.angular_velocity_min = -28.0
	proc_mat.angular_velocity_max = 28.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 4.5
	proc_mat.damping_max = 7.5
	proc_mat.scale_min = 1.05
	proc_mat.scale_max = 2.15 if high_realism else 1.95
	proc_mat.scale_curve = scale_curve_tex
	proc_mat.color_ramp = ramp_tex
	proc_mat.attractor_interaction_enabled = true

	if high_realism:
		proc_mat.turbulence_enabled = true
		proc_mat.turbulence_noise_strength = 2.6
		proc_mat.turbulence_noise_scale = 5.2
		proc_mat.turbulence_noise_speed_random = 0.35
		proc_mat.turbulence_influence_min = 0.04
		proc_mat.turbulence_influence_max = 0.22
		proc_mat.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
		proc_mat.collision_friction = 0.05
		proc_mat.collision_bounce = 0.35

	if high_realism:
		_cached_smoke_proc_high = proc_mat
	else:
		_cached_smoke_proc_std = proc_mat
	return proc_mat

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
			(target.has_method("is_flare_decoy_active") and bool(target.call("is_flare_decoy_active")))
			or (target.has_method("is_spawn_protected") and bool(target.call("is_spawn_protected")))
		):
			break_tracking_for(target)
		elif not _flare_lost:
			var aim_position: Vector3 = target.global_position
			if target is CharacterBody3D:
				var target_vel: Vector3 = (target as CharacterBody3D).velocity
				var time_to_intercept: float = clampf(
					global_position.distance_to(aim_position) / MISSILE_SPEED,
					0.0,
					0.65
				)
				aim_position += target_vel * (time_to_intercept * 0.45)
			var target_offset: Vector3 = aim_position - global_position
			if (target.global_position - global_position).length_squared() <= PROXIMITY_FUSE_RADIUS * PROXIMITY_FUSE_RADIUS:
				_explode()
				return
			if target_offset.length_squared() > 0.001:
				var desired_direction: Vector3 = target_offset.normalized()
				_direction = (
					_direction
					.slerp(desired_direction, clampf(TURN_RATE * delta, 0.0, 1.0))
					.normalized()
				)

	var next_position: Vector3 = global_position + _direction * MISSILE_SPEED * delta
	if is_instance_valid(target) and not _flare_lost:
		var closest_point: Vector3 = Geometry3D.get_closest_point_to_segment(
			target.global_position,
			global_position,
			next_position
		)
		if closest_point.distance_squared_to(target.global_position) <= PROXIMITY_FUSE_RADIUS * PROXIMITY_FUSE_RADIUS:
			global_position = closest_point
			_explode()
			return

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


func _detach_smoke_trail_for_dissipation() -> void:
	if not is_instance_valid(_smoke_trail):
		return
	_smoke_trail.emitting = false
	var trail_parent: Node = get_parent()
	if trail_parent != null and _smoke_trail.is_inside_tree():
		var saved_transform: Transform3D = _smoke_trail.global_transform
		_smoke_trail.reparent(trail_parent, false)
		_smoke_trail.global_transform = saved_transform
		var cleanup_tween: Tween = _smoke_trail.create_tween()
		cleanup_tween.tween_interval(SMOKE_TRAIL_LIFETIME + 0.5)
		cleanup_tween.tween_callback(_smoke_trail.queue_free)


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	_detach_smoke_trail_for_dissipation()
	if multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
		_apply_blast_damage()
	if not is_instance_valid(_visual):
		queue_free()
		return

	if is_instance_valid(_missile_light):
		_missile_light.light_energy = 10.5
		_missile_light.omni_range = 36.0

	_visual.mesh = SphereMesh.new()
	_visual.rotation = Vector3.ZERO
	_visual.scale = Vector3.ONE
	var blast_material: StandardMaterial3D = StandardMaterial3D.new()
	blast_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blast_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blast_material.albedo_color = Color(1.0, 0.28, 0.06, 0.9)
	blast_material.emission_enabled = true
	blast_material.emission = Color(1.0, 0.12, 0.02)
	blast_material.emission_energy_multiplier = 7.0
	_visual.material_override = blast_material
	var blast_tween: Tween = create_tween()
	blast_tween.tween_property(_visual, "scale", Vector3.ONE * BLAST_RADIUS, 0.22)
	blast_tween.parallel().tween_property(blast_material, "albedo_color:a", 0.0, 0.22)
	if is_instance_valid(_missile_light):
		blast_tween.parallel().tween_property(_missile_light, "light_energy", 0.0, 0.22)
	blast_tween.tween_callback(queue_free)


func _apply_blast_damage() -> void:
	var target_nodes: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	for candidate: Node in target_nodes:
		if candidate == source or not is_instance_valid(candidate):
			continue
		var target_node: Node3D = candidate as Node3D
		if target_node == null:
			continue
		if candidate.has_method("is_spawn_protected") and bool(candidate.call("is_spawn_protected")):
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
