class_name PCRig
extends Node

## PC input controller (Xbox gamepad + Keyboard/Mouse fallback).
## Reads InputMap actions and accumulated mouse motion, then transmits normalized
## control commands to target_ship (and over RPC in multiplayer).

signal mouse_flight_mode_changed(enabled: bool)

@export var target_ship: BaseShip = null
@export var mouse_sensitivity: float = 0.0015
@export var invert_mouse_y: bool = false
@export var start_mouse_captured: bool = true
@export var mouse_flight_enabled: bool = true:
	set(value):
		mouse_flight_enabled = value
		if is_inside_tree():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_flight_enabled else Input.MOUSE_MODE_VISIBLE
		mouse_flight_mode_changed.emit(mouse_flight_enabled)

var _mouse_delta: Vector2 = Vector2.ZERO
var _mouse_pitch: float = 0.0
var _mouse_yaw: float = 0.0


func _ready() -> void:
	if start_mouse_captured or mouse_flight_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if target_ship:
		var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
		target_ship.owner_peer_id = peer_id
		target_ship.set_multiplayer_authority(peer_id)

		if not multiplayer.has_multiplayer_peer() or peer_id == 1 or target_ship.is_multiplayer_authority():
			target_ship.set_as_local_player(true)
			var hud: FlightHUD = get_tree().current_scene.get_node_or_null("FlightHUD") as FlightHUD
			if not hud:
				hud = get_tree().current_scene.find_child("FlightHUD", true, false) as FlightHUD
			if hud:
				hud.set_target_ship(target_ship)
				if not mouse_flight_mode_changed.is_connected(hud.update_control_mode):
					mouse_flight_mode_changed.connect(hud.update_control_mode)
				hud.update_control_mode(mouse_flight_enabled)
		else:
			target_ship.set_as_local_player(false)


func set_mouse_flight_enabled(enabled: bool) -> void:
	mouse_flight_enabled = enabled


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ESCAPE:
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
				return
			elif key_event.keycode == KEY_M:
				set_mouse_flight_enabled(not mouse_flight_enabled)
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
		_mouse_delta += motion_event.relative


func _physics_process(delta: float) -> void:
	if target_ship == null:
		_mouse_delta = Vector2.ZERO
		_mouse_pitch = 0.0
		_mouse_yaw = 0.0
		return

	# Ensure mouse mode remains captured when local player has authority and mouse flight is active
	var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if target_ship.is_multiplayer_authority() and mouse_flight_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var safe_delta: float = maxf(delta, 0.001)
	var target_pitch: float = 0.0
	var target_yaw: float = 0.0

	if mouse_flight_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_y_sign: float = -1.0 if invert_mouse_y else 1.0
		target_pitch = clampf((_mouse_delta.y * mouse_y_sign * mouse_sensitivity) / safe_delta, -1.0, 1.0)
		target_yaw = clampf((-_mouse_delta.x * mouse_sensitivity) / safe_delta, -1.0, 1.0)

	_mouse_delta = Vector2.ZERO

	var lerp_weight: float = clampf(15.0 * delta, 0.0, 1.0)
	_mouse_pitch = lerpf(_mouse_pitch, target_pitch, lerp_weight)
	_mouse_yaw = lerpf(_mouse_yaw, target_yaw, lerp_weight)

	if absf(_mouse_pitch) < 0.001:
		_mouse_pitch = 0.0
	if absf(_mouse_yaw) < 0.001:
		_mouse_yaw = 0.0

	var action_pitch: float = Input.get_axis("pitch_down", "pitch_up")
	var action_yaw: float = Input.get_axis("yaw_right", "yaw_left")
	var action_roll: float = Input.get_axis("roll_left", "roll_right")

	var throttle: float = Input.get_axis("thrust_backward", "thrust_forward")
	var strafe: Vector2 = Vector2(
		Input.get_axis("strafe_left", "strafe_right"),
		Input.get_axis("strafe_down", "strafe_up")
	)
	
	# Combine keyboard/gamepad actions with smooth mouse input without overwriting
	var final_pitch: float = clampf(action_pitch + _mouse_pitch, -1.0, 1.0)
	var final_yaw: float = clampf(action_yaw + _mouse_yaw, -1.0, 1.0)
	var final_roll: float = clampf(action_roll, -1.0, 1.0)

	var rotation: Vector3 = Vector3(final_pitch, final_yaw, final_roll)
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

