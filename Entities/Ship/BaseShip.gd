class_name BaseShip
extends CharacterBody3D

## Doll entity representing a 3D space fighter with 6DOF inertia, thrust,
## light lateral/vertical strafe, and smooth local-axis rotation.
## Never polls Input directly; receives normalized commands from a controller.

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

## Normalized control inputs written each frame by an external controller.
var throttle_input: float = 0.0
var strafe_input: Vector2 = Vector2.ZERO
var rotation_input: Vector3 = Vector3.ZERO
var is_boosting: bool = false

var _angular_velocity: Vector3 = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_apply_rotation(delta)
	_apply_thrust_and_inertia(delta)
	move_and_slide()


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

	# Decompose current world velocity onto ship axes to preserve inertia while allowing full thrust.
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
