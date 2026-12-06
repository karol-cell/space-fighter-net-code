class_name PCRig
extends Node

## PC input controller (Xbox gamepad + Keyboard/Mouse fallback).
## Reads InputMap actions and accumulated mouse motion, then transmits normalized
## control commands to target_ship (and over RPC in multiplayer).

@export var target_ship: BaseShip = null
@export var mouse_sensitivity: float = 0.0015
@export var invert_mouse_y: bool = false
@export var start_mouse_captured: bool = true

var _mouse_delta: Vector2 = Vector2.ZERO


func _ready() -> void:
	if start_mouse_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if target_ship:
		var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
		target_ship.owner_peer_id = peer_id
		target_ship.set_multiplayer_authority(peer_id)

		if not multiplayer.has_multiplayer_peer() or peer_id == 1 or target_ship.is_multiplayer_authority():
			target_ship.set_as_local_player(true)
			var hud: FlightHUD = get_tree().current_scene.get_node_or_null("FlightHUDInstance") as FlightHUD
			if hud:
				hud.set_target_ship(target_ship)
		else:
			target_ship.set_as_local_player(false)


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

	var throttle: float = Input.get_axis("thrust_backward", "thrust_forward")
	var strafe: Vector2 = Vector2(
		Input.get_axis("strafe_left", "strafe_right"),
		Input.get_axis("strafe_down", "strafe_up")
	)
	var rotation: Vector3 = Vector3(
		clampf(action_pitch + mouse_pitch, -1.0, 1.0),
		clampf(action_yaw + mouse_yaw, -1.0, 1.0),
		action_roll
	)
	var boosting: bool = Input.is_action_pressed("boost")
	var fire: bool = Input.is_action_pressed("fire_primary")

	if multiplayer.has_multiplayer_peer():
		target_ship._sync_input.rpc(throttle, strafe, rotation, boosting, fire)
	else:
		target_ship.throttle_input = throttle
		target_ship.strafe_input = strafe
		target_ship.rotation_input = rotation
		target_ship.is_boosting = boosting
		target_ship.fire_primary_input = fire
