class_name BaseShip
extends CharacterBody3D

signal health_changed(hull: float, max_hull: float, shield: float, max_shield: float)
signal weapon_fired(hit_point: Vector3, hit_success: bool)
signal ship_destroyed(ship: BaseShip, attacker_peer_id: int)

@export_group("Linear Flight")
@export var max_forward_speed: float = 80.0
@export var boost_multiplier: float = 1.6
@export var forward_acceleration: float = 35.0
@export var strafe_speed: float = 22.0
@export var strafe_acceleration: float = 18.0
@export var linear_drag: float = 0.85

@export_group("Angular Flight")
@export var pitch_speed: float = 1.8
@export var yaw_speed: float = 1.5
@export var roll_speed: float = 2.2
@export var angular_drag: float = 6.0

@export_group("Health & Shields")
@export var max_hull: float = 100.0
@export var max_shield: float = 100.0
@export var shield_regen_rate: float = 15.0
@export var shield_regen_delay: float = 3.5

@export_group("Weapon System")
@export var fire_cooldown: float = 0.16
@export var laser_range: float = 450.0
@export var laser_damage: float = 18.0

var throttle_input: float = 0.0
var strafe_input: Vector2 = Vector2.ZERO
var rotation_input: Vector3 = Vector3.ZERO
var is_boosting: bool = false
var fire_primary_input: bool = false

var current_hull: float = 100.0
var current_shield: float = 100.0
var is_dead: bool = false
var owner_peer_id: int = 1

var _angular_velocity: Vector3 = Vector3.ZERO
var _fire_timer: float = 0.0
var _shield_regen_timer: float = 0.0
var _collision_damage_cooldown: float = 0.0
var _spawn_transform: Transform3D = Transform3D.IDENTITY
var _hit_flash_tween: Tween = null
var _is_hit_flashing: bool = false
var _original_material_overrides: Dictionary = {}

@onready var left_muzzle: Marker3D = $VisualModel/LeftMuzzle
@onready var right_muzzle: Marker3D = $VisualModel/RightMuzzle
@onready var camera_3d: Camera3D = $Camera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual_model: Node3D = $VisualModel
@onready var engine_light: OmniLight3D = $VisualModel/EngineLight if has_node("VisualModel/EngineLight") else null
@onready var engine_trail: GPUParticles3D = $VisualModel/EngineTrail if has_node("VisualModel/EngineTrail") else null
@onready var engine_thruster: MeshInstance3D = $VisualModel/EngineThruster if has_node("VisualModel/EngineThruster") else null


func _ready() -> void:
	current_hull = max_hull
	current_shield = max_shield
	_spawn_transform = global_transform
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func set_as_local_player(is_local: bool) -> void:
	var cam: Camera3D = get_node_or_null("Camera3D") as Camera3D
	if cam:
		cam.current = is_local
		if is_local:
			cam.make_current()


func _physics_process(delta: float) -> void:
	if is_dead:
		_update_engine_vfx(delta)
		return

	if multiplayer.has_multiplayer_peer():
		if is_multiplayer_authority():
			_update_timers(delta)
			_apply_rotation(delta)
			_apply_thrust_and_inertia(delta)
			_handle_weapons(delta)
			var pre_slide_velocity: Vector3 = velocity
			move_and_slide()
			if multiplayer.is_server():
				_check_collisions(delta, pre_slide_velocity)
			_replicate_state.rpc(global_transform, velocity, current_hull, current_shield)
	else:
		_update_timers(delta)
		_apply_rotation(delta)
		_apply_thrust_and_inertia(delta)
		_handle_weapons(delta)
		var pre_slide_velocity: Vector3 = velocity
		move_and_slide()
		_check_collisions(delta, pre_slide_velocity)

	_update_engine_vfx(delta)


func _update_engine_vfx(delta: float) -> void:
	if is_dead or (visual_model and not visual_model.visible):
		if engine_light:
			engine_light.visible = false
		if engine_trail:
			engine_trail.emitting = false
		return

	var forward_speed: float = maxf(0.0, velocity.dot(-global_transform.basis.z))
	var speed_ratio: float = clampf(forward_speed / max_forward_speed, 0.0, 1.5)
	var throttle_val: float = maxf(0.0, throttle_input)
	if is_boosting:
		throttle_val = maxf(throttle_val, 1.0) * boost_multiplier

	var activity: float = clampf(maxf(throttle_val, speed_ratio * 0.4), 0.15, 1.8)

	if engine_light:
		engine_light.visible = true
		var target_energy: float = lerpf(0.6, 3.8, clampf(activity / 1.6, 0.0, 1.0))
		engine_light.light_energy = lerpf(engine_light.light_energy, target_energy, clampf(10.0 * delta, 0.0, 1.0))

	if engine_trail:
		engine_trail.emitting = true
		var trail_factor: float = clampf(activity / 1.6, 0.0, 1.0)
		engine_trail.amount_ratio = clampf(lerpf(0.2, 1.0, trail_factor), 0.15, 1.0)
		var proc_mat: ParticleProcessMaterial = engine_trail.process_material as ParticleProcessMaterial
		if proc_mat:
			proc_mat.initial_velocity_min = lerpf(10.0, 32.0, trail_factor)
			proc_mat.initial_velocity_max = proc_mat.initial_velocity_min * 1.5


func _check_collisions(delta: float, pre_slide_velocity: Vector3) -> void:
	if _collision_damage_cooldown > 0.0:
		_collision_damage_cooldown = maxf(0.0, _collision_damage_cooldown - delta)

	var collision_count: int = get_slide_collision_count()
	if collision_count == 0:
		return

	var current_vel: Vector3 = pre_slide_velocity
	for i in range(collision_count):
		var collision: KinematicCollision3D = get_slide_collision(i)
		var normal: Vector3 = collision.get_normal()
		var closing_speed: float = -current_vel.dot(normal)
		if closing_speed > 0.0:
			current_vel = current_vel.bounce(normal) * 0.4
			if closing_speed > 18.0 and _collision_damage_cooldown <= 0.0:
				_collision_damage_cooldown = 0.4
				var dmg: float = (closing_speed - 18.0) * 1.2
				apply_damage(dmg, 0, collision.get_position())
				if is_dead:
					return

	velocity = current_vel


@rpc("any_peer", "call_local", "unreliable_ordered")
func _sync_input(p_throttle: float, p_strafe: Vector2, p_rotation: Vector3, p_boosting: bool, p_fire: bool) -> void:
	throttle_input = p_throttle
	strafe_input = p_strafe
	rotation_input = p_rotation
	is_boosting = p_boosting
	fire_primary_input = p_fire

func _update_timers(delta: float) -> void:
	if _fire_timer > 0.0:
		_fire_timer -= delta

	if _shield_regen_timer > 0.0:
		_shield_regen_timer -= delta
	elif current_shield < max_shield:
		current_shield = minf(max_shield, current_shield + shield_regen_rate * delta)
		health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func _apply_rotation(delta: float) -> void:
	var pitch_cmd: float = clampf(rotation_input.x, -1.0, 1.0)
	var yaw_cmd: float = clampf(rotation_input.y, -1.0, 1.0)
	var roll_cmd: float = clampf(rotation_input.z, -1.0, 1.0)

	var target_angular: Vector3 = Vector3(
		pitch_cmd * pitch_speed,
		yaw_cmd * yaw_speed,
		roll_cmd * roll_speed
	)

	var angular_blend: float = 1.0 - exp(-angular_drag * delta)
	_angular_velocity = _angular_velocity.lerp(target_angular, angular_blend)

	if not is_zero_approx(_angular_velocity.x):
		rotate_object_local(Vector3.RIGHT, _angular_velocity.x * delta)
	if not is_zero_approx(_angular_velocity.y):
		rotate_object_local(Vector3.UP, _angular_velocity.y * delta)
	if not is_zero_approx(_angular_velocity.z):
		rotate_object_local(Vector3.FORWARD, _angular_velocity.z * delta)

	global_transform.basis = global_transform.basis.orthonormalized()


func _apply_thrust_and_inertia(delta: float) -> void:
	var forward_dir: Vector3 = -global_transform.basis.z
	var right_dir: Vector3 = global_transform.basis.x
	var up_dir: Vector3 = global_transform.basis.y

	var throttle: float = clampf(throttle_input, -1.0, 1.0)
	var effective_throttle: float = 1.0 if (is_boosting and is_zero_approx(throttle)) else throttle
	var strafe: Vector2 = strafe_input.limit_length(1.0)

	var current_max_forward: float = max_forward_speed * (boost_multiplier if is_boosting else 1.0)
	var current_forward_accel: float = forward_acceleration * (boost_multiplier if is_boosting else 1.0)

	var forward_speed: float = velocity.dot(forward_dir)
	var right_speed: float = velocity.dot(right_dir)
	var up_speed: float = velocity.dot(up_dir)

	var drag_factor: float = exp(-linear_drag * delta)

	if not is_zero_approx(effective_throttle):
		forward_speed += effective_throttle * current_forward_accel * delta
		forward_speed = clampf(forward_speed, -max_forward_speed, current_max_forward)
	else:
		forward_speed *= drag_factor

	if not is_zero_approx(strafe.x):
		var next_right: float = right_speed + strafe.x * strafe_acceleration * delta
		if absf(right_speed) <= strafe_speed or signf(strafe.x) != signf(right_speed):
			right_speed = clampf(next_right, -strafe_speed, strafe_speed)
	else:
		right_speed *= drag_factor

	if not is_zero_approx(strafe.y):
		var next_up: float = up_speed + strafe.y * strafe_acceleration * delta
		if absf(up_speed) <= strafe_speed or signf(strafe.y) != signf(up_speed):
			up_speed = clampf(next_up, -strafe_speed, strafe_speed)
	else:
		up_speed *= drag_factor

	velocity = forward_dir * forward_speed + right_dir * right_speed + up_dir * up_speed


func _handle_weapons(_delta: float) -> void:
	if not fire_primary_input or _fire_timer > 0.0:
		return

	_fire_timer = fire_cooldown

	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var cam_transform: Transform3D = camera_3d.global_transform
	var ray_origin: Vector3 = cam_transform.origin
	var ray_dir: Vector3 = -cam_transform.basis.z
	var ray_end: Vector3 = ray_origin + ray_dir * laser_range

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.collision_mask = 3
	query.exclude = [get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result: Dictionary = space_state.intersect_ray(query)
	var hit_point: Vector3 = ray_end
	var hit_success: bool = false

	if not result.is_empty():
		hit_point = result.position as Vector3
		var collider: Object = result.collider
		if collider and collider.has_method("apply_damage"):
			hit_success = true
			collider.apply_damage(laser_damage, owner_peer_id, hit_point)
			if multiplayer.has_multiplayer_peer():
				_notify_hit_success.rpc_id(owner_peer_id)
			else:
				weapon_fired.emit(hit_point, true)

	var left_origin: Vector3 = left_muzzle.global_transform.origin if left_muzzle else global_transform.origin
	var right_origin: Vector3 = right_muzzle.global_transform.origin if right_muzzle else global_transform.origin
	if multiplayer.has_multiplayer_peer():
		_spawn_tracer.rpc(left_origin, hit_point)
		_spawn_tracer.rpc(right_origin, hit_point)
	else:
		_spawn_tracer(left_origin, hit_point)
		_spawn_tracer(right_origin, hit_point)

	if not hit_success or multiplayer.has_multiplayer_peer():
		weapon_fired.emit(hit_point, false)



@rpc("authority", "call_remote", "unreliable")
func _replicate_state(p_transform: Transform3D, p_velocity: Vector3, p_hull: float, p_shield: float) -> void:
	if not is_multiplayer_authority():
		global_transform = p_transform
		velocity = p_velocity
		if not is_equal_approx(current_hull, p_hull) or not is_equal_approx(current_shield, p_shield):
			current_hull = p_hull
			current_shield = p_shield
			health_changed.emit(current_hull, max_hull, current_shield, max_shield)


@rpc("authority", "call_local", "reliable")
func _notify_hit_success() -> void:
	weapon_fired.emit(global_transform.origin, true)


@rpc("authority", "call_local", "reliable")
func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	var cylinder: CylinderMesh = CylinderMesh.new()
	cylinder.top_radius = 0.035
	cylinder.bottom_radius = 0.035
	cylinder.height = start_pos.distance_to(end_pos)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.9, 1.0, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.8, 1.0, 1.0)
	mat.emission_energy_multiplier = 5.0
	mesh_inst.material_override = mat
	mesh_inst.mesh = cylinder

	get_tree().root.add_child(mesh_inst)

	var mid_pos: Vector3 = (start_pos + end_pos) * 0.5
	mesh_inst.global_transform.origin = mid_pos
	if not start_pos.is_equal_approx(end_pos):
		mesh_inst.look_at(end_pos, Vector3.UP)
		mesh_inst.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var tween: Tween = create_tween()
	tween.tween_property(mesh_inst, "scale", Vector3(0.01, 1.0, 0.01), 0.08)
	tween.parallel().tween_callback(func() -> void: mesh_inst.queue_free()).set_delay(0.08)


func apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void:
	if is_dead:
		return

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	_shield_regen_timer = shield_regen_delay
	var remaining_damage: float = amount
	var had_shield: bool = current_shield > 0.0

	if current_shield > 0.0:
		if current_shield >= remaining_damage:
			current_shield -= remaining_damage
			remaining_damage = 0.0
		else:
			remaining_damage -= current_shield
			current_shield = 0.0

	if remaining_damage > 0.0:
		current_hull = maxf(0.0, current_hull - remaining_damage)

	health_changed.emit(current_hull, max_hull, current_shield, max_shield)

	var actual_hit_pos: Vector3 = global_position if hit_pos == Vector3.INF else hit_pos
	var is_shield_hit: bool = had_shield and remaining_damage <= 0.0
	if multiplayer.has_multiplayer_peer():
		_spawn_hit_effect.rpc(actual_hit_pos, is_shield_hit)
	else:
		_spawn_hit_effect(actual_hit_pos, is_shield_hit)

	if current_hull <= 0.0 and not is_dead:
		is_dead = true
		velocity = Vector3.ZERO
		ship_destroyed.emit(self, attacker_peer_id)
		if multiplayer.has_multiplayer_peer():
			_spawn_explosion_effect.rpc(global_position)
			_set_ship_visibility.rpc(false)
		else:
			_spawn_explosion_effect(global_position)
			_set_ship_visibility(false)
		_respawn_authoritative.call_deferred(attacker_peer_id)


@rpc("authority", "call_local", "unreliable")
func _spawn_hit_effect(hit_pos: Vector3, is_shield_hit: bool) -> void:
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root

	# 1. Spawn glowing impact sphere at hit_pos
	var spark: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	spark.mesh = sphere

	var spark_mat: StandardMaterial3D = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.emission_enabled = true
	if is_shield_hit:
		spark_mat.albedo_color = Color(0.2, 0.9, 1.0, 0.95)
		spark_mat.emission = Color(0.15, 0.85, 1.0, 1.0)
		spark_mat.emission_energy_multiplier = 4.5
	else:
		spark_mat.albedo_color = Color(1.0, 0.72, 0.2, 0.95)
		spark_mat.emission = Color(1.0, 0.55, 0.1, 1.0)
		spark_mat.emission_energy_multiplier = 5.0
	spark.material_override = spark_mat

	scene_root.add_child(spark)
	spark.global_position = hit_pos
	spark.scale = Vector3.ONE * 0.4

	var spark_tween: Tween = spark.create_tween()
	spark_tween.set_parallel(true)
	spark_tween.tween_property(spark, "scale", Vector3.ONE * 1.4, 0.15)
	spark_tween.tween_property(spark_mat, "albedo_color:a", 0.0, 0.15)
	spark_tween.chain().tween_callback(spark.queue_free)

	# 2. Flash target ship's mesh material emission cleanly for 0.12s
	if not visual_model:
		return

	if not _is_hit_flashing:
		_original_material_overrides.clear()
		for child in visual_model.get_children():
			if child is MeshInstance3D:
				var mesh_node: MeshInstance3D = child as MeshInstance3D
				_original_material_overrides[mesh_node] = mesh_node.material_override
		_is_hit_flashing = true

	var flash_color: Color = Color(0.15, 0.85, 1.0, 1.0) if is_shield_hit else Color(1.0, 0.3, 0.08, 1.0)
	for child in visual_model.get_children():
		if child is MeshInstance3D:
			var mesh_node: MeshInstance3D = child as MeshInstance3D
			var base_mat: Material = _original_material_overrides.get(mesh_node, null) as Material
			if base_mat == null and mesh_node.mesh != null:
				base_mat = mesh_node.mesh.surface_get_material(0)
			var flash_mat: StandardMaterial3D
			if base_mat is StandardMaterial3D:
				flash_mat = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				flash_mat = StandardMaterial3D.new()
			flash_mat.emission_enabled = true
			flash_mat.emission = flash_color
			flash_mat.emission_energy_multiplier = 3.5
			mesh_node.material_override = flash_mat

	if _hit_flash_tween and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_interval(0.12)
	_hit_flash_tween.tween_callback(_restore_hit_flash_materials)


func _restore_hit_flash_materials() -> void:
	for mesh_key in _original_material_overrides:
		if is_instance_valid(mesh_key):
			var mesh_node: MeshInstance3D = mesh_key as MeshInstance3D
			mesh_node.material_override = _original_material_overrides[mesh_key] as Material
	_original_material_overrides.clear()
	_is_hit_flashing = false


@rpc("authority", "call_local", "reliable")
func _spawn_explosion_effect(pos: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root

	# 1. Expanding glowing fireball MeshInstance3D
	var fireball: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	fireball.mesh = sphere

	var fireball_mat: StandardMaterial3D = StandardMaterial3D.new()
	fireball_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fireball_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fireball_mat.albedo_color = Color(1.0, 0.65, 0.15, 0.95)
	fireball_mat.emission_enabled = true
	fireball_mat.emission = Color(1.0, 0.5, 0.05, 1.0)
	fireball_mat.emission_energy_multiplier = 4.5
	fireball.material_override = fireball_mat

	scene_root.add_child(fireball)
	fireball.global_position = pos
	fireball.scale = Vector3.ONE * 0.5

	var fireball_tween: Tween = fireball.create_tween()
	fireball_tween.set_parallel(true)
	fireball_tween.tween_property(fireball, "scale", Vector3.ONE * 7.5, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fireball_tween.tween_property(fireball_mat, "albedo_color:a", 0.0, 0.55).set_ease(Tween.EASE_IN)
	fireball_tween.chain().tween_callback(fireball.queue_free)

	# 2. Burst of GPUParticles3D debris/sparks
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = 36
	particles.lifetime = 0.7

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.direction = Vector3(0.0, 1.0, 0.0)
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 12.0
	proc_mat.initial_velocity_max = 32.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 2.0
	proc_mat.damping_max = 5.0
	proc_mat.scale_min = 0.4
	proc_mat.scale_max = 1.2
	proc_mat.color = Color(1.0, 0.68, 0.2, 1.0)
	particles.process_material = proc_mat

	var spark_mesh: SphereMesh = SphereMesh.new()
	spark_mesh.radius = 0.18
	spark_mesh.height = 0.36
	var spark_mat: StandardMaterial3D = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.albedo_color = Color(1.0, 0.7, 0.2, 1.0)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(1.0, 0.55, 0.1, 1.0)
	spark_mat.emission_energy_multiplier = 4.0
	spark_mesh.material = spark_mat
	particles.draw_pass_1 = spark_mesh

	scene_root.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


@rpc("authority", "call_local", "reliable")
func _set_ship_visibility(visible_state: bool) -> void:
	if not visible_state and _is_hit_flashing:
		if _hit_flash_tween and _hit_flash_tween.is_valid():
			_hit_flash_tween.kill()
		_restore_hit_flash_materials()
	if visual_model:
		visual_model.visible = visible_state
	for child in get_children():
		if child is CollisionShape3D:
			var shape_node: CollisionShape3D = child as CollisionShape3D
			shape_node.disabled = not visible_state


func _respawn_authoritative(attacker_peer_id: int) -> void:
	if attacker_peer_id > 0 and NetworkManager.has_method("record_kill"):
		NetworkManager.record_kill(attacker_peer_id, owner_peer_id)
	elif attacker_peer_id == 0 and NetworkManager.has_method("record_death"):
		NetworkManager.record_death(owner_peer_id)

	await get_tree().create_timer(3.0).timeout

	current_hull = max_hull
	current_shield = max_shield
	is_dead = false

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var offset: Vector3 = Vector3(rng.randf_range(-60.0, 60.0), rng.randf_range(-20.0, 20.0), rng.randf_range(-80.0, 80.0))
	global_transform = _spawn_transform
	global_transform.origin += offset
	velocity = Vector3.ZERO

	if multiplayer.has_multiplayer_peer():
		_set_ship_visibility.rpc(true)
	else:
		_set_ship_visibility(true)
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)
