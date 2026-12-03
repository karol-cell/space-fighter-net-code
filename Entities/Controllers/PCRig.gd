class_name PCRig
extends Node

## PC input controller (Xbox gamepad + Keyboard/Mouse fallback).
## Reads InputMap actions and accumulated mouse motion, then writes normalized
## control commands into target_ship without mutating ship physics directly.

@export var target_ship: BaseShip = null
@export var mouse_sensitivity: float = 0.0015
@export var invert_mouse_y: bool = false
@export var start_mouse_captured: bool = true

var _mouse_delta: Vector2 = Vector2.ZERO


func _ready() -> void:
	if start_mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if target_ship:
		target_ship.set_as_local_player(true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
		_mouse_delta += motion_event.relative


func _physics_process(delta: float) -> void:
	if target_ship == null:
		_mouse_delta = Vector2.ZERO
		return

	var safe_delta: float = maxf(delta, 0.001)
	var mouse_y_sign: float = 1.0 if invert_mouse_y else -1.0
	var mouse_pitch: float = clampf((_mouse_delta.y * mouse_y_sign * mouse_sensitivity) / safe_delta, -1.0, 1.0)
	var mouse_yaw: float = clampf((-_mouse_delta.x * mouse_sensitivity) / safe_delta, -1.0, 1.0)
	_mouse_delta = Vector2.ZERO

	var action_pitch: float = Input.get_axis("pitch_down", "pitch_up")
	var action_yaw: float = Input.get_axis("yaw_right", "yaw_left")
	var action_roll: float = Input.get_axis("roll_left", "roll_right")

	target_ship.throttle_input = Input.get_axis("thrust_backward", "thrust_forward")
	target_ship.strafe_input = Vector2(
		Input.get_axis("strafe_left", "strafe_right"),
		Input.get_axis("strafe_down", "strafe_up")
	)
	target_ship.rotation_input = Vector3(
		clampf(action_pitch + mouse_pitch, -1.0, 1.0),
		clampf(action_yaw + mouse_yaw, -1.0, 1.0),
		action_roll
	)
	target_ship.is_boosting = Input.is_action_pressed("boost")
	target_ship.fire_primary_input = Input.is_action_pressed("fire_primary")
