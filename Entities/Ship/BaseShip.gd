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
var _spawn_transform: Transform3D = Transform3D.IDENTITY

@onready var left_muzzle: Marker3D = $VisualModel/LeftMuzzle
@onready var right_muzzle: Marker3D = $VisualModel/RightMuzzle
@onready var camera_3d: Camera3D = $Camera3D


func _ready() -> void:
	current_hull = max_hull
	current_shield = max_shield
	_spawn_transform = global_transform
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func set_as_local_player(is_local: bool) -> void:
	var cam: Camera3D = get_node_or_null("Camera3D") as Camera3D
	if cam:
		cam.current = is_local

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	if multiplayer.has_multiplayer_peer():
		if is_multiplayer_authority():
			_update_timers(delta)
			_apply_rotation(delta)
			_apply_thrust_and_inertia(delta)
			_handle_weapons(delta)
			move_and_slide()
			_replicate_state.rpc(global_transform, velocity, current_hull, current_shield)
	else:
		_update_timers(delta)
		_apply_rotation(delta)
		_apply_thrust_and_inertia(delta)
		_handle_weapons(delta)
		move_and_slide()


@rpc("any_peer", "call_local", "unreliable_ordered")
func _sync_input(p_throttle: float, p_strafe: Vector2, p_rotation: Vector3, p_boosting: bool, p_fire: bool) -> void:
	throttle_input = p_throttle
	strafe_input = p_strafe
	rotation_input = p_rotation
	is_boosting = p_boosting
	fire_primary_input = p_fire


@rpc("authority", "call_remote", "unreliable")
func _replicate_state(p_transform: Transform3D, p_velocity: Vector3, p_hull: float, p_shield: float) -> void:
	if not is_multiplayer_authority():
		global_transform = p_transform
		velocity = p_velocity
		if not is_equal_approx(current_hull, p_hull) or not is_equal_approx(current_shield, p_shield):
			current_hull = p_hull
			current_shield = p_shield
			health_changed.emit(current_hull, max_hull, current_shield, max_shield)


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

		if is_local:
			cam.make_current()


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
	query.exclude = [self]
	query.collide_with_areas = false
	query.collide_with_bodies = true

	var result: Dictionary = space_state.intersect_ray(query)
	var hit_point: Vector3 = ray_end
	var hit_success: bool = false

	if not result.is_empty():
		hit_point = result.position as Vector3
		hit_success = true
		var collider: Object = result.collider
		if collider and collider.has_method("apply_damage"):
			collider.apply_damage(laser_damage, owner_peer_id)

	_spawn_tracer.rpc(left_muzzle.global_transform.origin if left_muzzle else global_transform.origin, hit_point)
	_spawn_tracer.rpc(right_muzzle.global_transform.origin if right_muzzle else global_transform.origin, hit_point)

	weapon_fired.emit(hit_point, hit_success)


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


func apply_damage(amount: float, attacker_peer_id: int = 0) -> void:
	if is_dead:
		return

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	_shield_regen_timer = shield_regen_delay
	var remaining_damage: float = amount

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

	if current_hull <= 0.0 and not is_dead:
		is_dead = true
		velocity = Vector3.ZERO
		ship_destroyed.emit(self, attacker_peer_id)
		_respawn_authoritative.call_deferred()


func _respawn_authoritative() -> void:
	await get_tree().create_timer(3.0).timeout
	current_hull = max_hull
	current_shield = max_shield
	is_dead = false
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)
