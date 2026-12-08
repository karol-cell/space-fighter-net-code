class_name PCRig
extends Node3D

## PC input controller (Xbox gamepad + Keyboard/Mouse fallback).
## Reads InputMap actions and accumulated mouse motion, then transmits normalized
## control commands to target_ship (and over RPC in multiplayer).
## Owns Cockpit Speed Feel (Dynamic FOV & Space-Dust Particle Streaks).

signal mouse_flight_mode_changed(enabled: bool)

@export var target_ship: BaseShip = null
@export var mouse_sensitivity: float = 1.0
@export var invert_mouse_y: bool = false
@export var start_mouse_captured: bool = true
@export var mouse_flight_enabled: bool = true:
	set(value):
		mouse_flight_enabled = value
		if is_inside_tree():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if mouse_flight_enabled else Input.MOUSE_MODE_VISIBLE
		mouse_flight_mode_changed.emit(mouse_flight_enabled)

@export_group("Cockpit Speed Feel")
@export var base_fov: float = 75.0
@export var max_fov: float = 95.0
@export var fov_lerp_speed: float = 5.0
@export var space_dust_particles: GPUParticles3D = null

@export_group("Cockpit Impact Shake")
@export var shake_shield_strength: float = 0.08
@export var shake_hull_strength: float = 0.22
@export var shake_decay: float = 10.0

var _virtual_mouse_stick: Vector2 = Vector2.ZERO
var _shake_intensity: float = 0.0
var _camera_shake_scale: float = 1.0
var _controls_paused: bool = false
var _missile_mode_selected: bool = false
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _is_local_player: bool = false

const MOUSE_STICK_RADIUS: float = 180.0


func _ready() -> void:
	_shake_rng.randomize()
	var connected_joypads: Array[int] = Input.get_connected_joypads()
	if not connected_joypads.is_empty():
		print("[PCRig] Detected joypad(s): %s" % connected_joypads)
	_apply_settings()
	SettingsManager.settings_changed.connect(_apply_settings)
	if start_mouse_captured or mouse_flight_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_setup_space_dust()

	if target_ship:
		var selected_ship_index: int = clampi(SettingsManager.selected_ship_index, 0, 2)
		var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
		_missile_mode_selected = target_ship.is_missile_mode
		_is_local_player = (
			not multiplayer.has_multiplayer_peer()
			or target_ship.owner_peer_id == peer_id
		)
		target_ship.set_as_local_player(_is_local_player)
		target_ship.set_selected_ship_index(selected_ship_index)
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			target_ship.sync_ship_selection.rpc(selected_ship_index)

		if _is_local_player:
			if not target_ship.damage_taken.is_connected(_on_target_ship_damage_taken):
				target_ship.damage_taken.connect(_on_target_ship_damage_taken)
			var hud: FlightHUD = get_tree().current_scene.get_node_or_null("FlightHUD") as FlightHUD
			if not hud:
				hud = get_tree().current_scene.find_child("FlightHUD", true, false) as FlightHUD
			if hud:
				hud.set_target_ship(target_ship)
				if not mouse_flight_mode_changed.is_connected(hud.update_control_mode):
					mouse_flight_mode_changed.connect(hud.update_control_mode)
				hud.update_control_mode(mouse_flight_enabled)


func _on_target_ship_damage_taken(_is_shield_hit: bool, hull_hit: bool) -> void:
	if not target_ship:
		return
	if not _is_local_player:
		return
	var strength: float = shake_hull_strength if hull_hit else shake_shield_strength
	_shake_intensity = maxf(_shake_intensity, strength * _camera_shake_scale)


func _apply_settings() -> void:
	mouse_sensitivity = SettingsManager.mouse_sensitivity
	base_fov = SettingsManager.base_fov
	_camera_shake_scale = SettingsManager.camera_shake_scale


func _setup_space_dust() -> void:
	if space_dust_particles != null:
		return

	space_dust_particles = GPUParticles3D.new()
	space_dust_particles.name = "SpaceDust"
	space_dust_particles.amount = 260
	space_dust_particles.lifetime = 1.2
	space_dust_particles.explosiveness = 0.0
	space_dust_particles.randomness = 0.2
	space_dust_particles.local_coords = false

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc_mat.emission_box_extents = Vector3(14.0, 10.0, 18.0)
	proc_mat.gravity = Vector3.ZERO
	proc_mat.color = Color(0.75, 0.92, 1.0, 0.65)
	space_dust_particles.process_material = proc_mat

	var dot_mesh: SphereMesh = SphereMesh.new()
	dot_mesh.radius = 0.025
	dot_mesh.height = 0.05
	dot_mesh.radial_segments = 4
	dot_mesh.rings = 2

	var dot_mat: StandardMaterial3D = StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.albedo_color = Color(0.85, 0.95, 1.0, 0.75)
	dot_mesh.material = dot_mat

	space_dust_particles.draw_pass_1 = dot_mesh
	add_child(space_dust_particles)


func set_mouse_flight_enabled(enabled: bool) -> void:
	mouse_flight_enabled = enabled


func set_controls_paused(paused: bool) -> void:
	_controls_paused = paused
	if paused:
		_virtual_mouse_stick = Vector2.ZERO


func _apply_test_damage() -> void:
	if target_ship == null:
		return
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			target_ship.apply_damage(25.0)
		else:
			target_ship._request_test_damage.rpc_id(1, 25.0)
	else:
		target_ship.apply_damage(25.0)


func _input(event: InputEvent) -> void:
	if _controls_paused or _is_menu_open():
		return
	if (
		multiplayer.has_multiplayer_peer()
		and (
			not _is_local_player
			or target_ship == null
			or target_ship.owner_peer_id != multiplayer.get_unique_id()
		)
	):
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_M:
				set_mouse_flight_enabled(not mouse_flight_enabled)
				get_viewport().set_input_as_handled()
				return
			if key_event.keycode == KEY_K:
				_apply_test_damage()
				get_viewport().set_input_as_handled()
				return

	if event.is_action_pressed("toggle_weapon_mode"):
		_missile_mode_selected = not _missile_mode_selected
		if target_ship != null:
			target_ship.set_missile_mode(_missile_mode_selected)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("deploy_flares"):
		if target_ship != null:
			target_ship.deploy_flares()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton and event.pressed:
		if mouse_flight_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
		if mouse_flight_enabled:
			_virtual_mouse_stick = (_virtual_mouse_stick + motion_event.relative).limit_length(MOUSE_STICK_RADIUS)


func _physics_process(delta: float) -> void:
	if target_ship == null:
		_virtual_mouse_stick = Vector2.ZERO
		if space_dust_particles:
			space_dust_particles.emitting = false
		return
	if (
		multiplayer.has_multiplayer_peer()
		and (
			not _is_local_player
			or target_ship.owner_peer_id != multiplayer.get_unique_id()
		)
	):
		return

	# Match cockpit camera transform so space dust emitter stays centered around pilot
	var cam: Camera3D = target_ship.camera_3d if target_ship.camera_3d else (target_ship.get_node_or_null("Camera3D") as Camera3D)
	if cam:
		global_transform = cam.global_transform

	var is_local_auth: bool = not multiplayer.has_multiplayer_peer() or _is_local_player

	# Cockpit Speed Feel: Dynamic FOV, Camera Impact Shake & local Space-Dust Streaks
	if is_local_auth and cam and cam.current:
		var max_speed: float = maxf(target_ship.max_forward_speed * target_ship.boost_multiplier, 1.0)
		var speed_ratio: float = clampf(target_ship.velocity.length() / max_speed, 0.0, 1.0)
		var target_fov: float = lerpf(base_fov, max_fov, speed_ratio)
		cam.fov = lerpf(cam.fov, target_fov, clampf(fov_lerp_speed * delta, 0.0, 1.0))

		if _shake_intensity > 0.001 and not target_ship.is_dead:
			cam.h_offset = _shake_rng.randf_range(-_shake_intensity, _shake_intensity)
			cam.v_offset = _shake_rng.randf_range(-_shake_intensity, _shake_intensity)
			_shake_intensity = lerpf(_shake_intensity, 0.0, clampf(shake_decay * delta, 0.0, 1.0))
		else:
			_shake_intensity = 0.0
			cam.h_offset = 0.0
			cam.v_offset = 0.0

		if space_dust_particles:
			space_dust_particles.emitting = not target_ship.is_dead
	else:
		_shake_intensity = 0.0
		if cam:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		if space_dust_particles:
			space_dust_particles.emitting = false

	# Mouse capture is released by the pause overlay and restored on resume.
	if _controls_paused or _is_menu_open():
		_dispatch_control_input(
			0.0,
			Vector2.ZERO,
			Vector3.ZERO,
			false,
			false,
			_missile_mode_selected
		)
		return

	var mouse_steering: Vector2 = _get_virtual_mouse_steering(delta)
	var mouse_pitch_inverted: bool = invert_mouse_y != SettingsManager.invert_mouse_pitch
	var mouse_pitch: float = mouse_steering.y * (-1.0 if mouse_pitch_inverted else 1.0)
	var mouse_yaw: float = 0.0 if SettingsManager.mouse_x_as_roll else -mouse_steering.x
	var mouse_roll: float = mouse_steering.x if SettingsManager.mouse_x_as_roll else 0.0

	var action_pitch: float = Input.get_axis("pitch_down", "pitch_up")
	var action_yaw: float = Input.get_axis("yaw_right", "yaw_left")
	var action_roll: float = Input.get_axis("roll_left", "roll_right")
	var gamepad_rotation: Vector3 = _get_gamepad_rotation_input()
	var gamepad_pitch: float = _shape_gamepad_axis(gamepad_rotation.x)
	var gamepad_yaw: float = _shape_gamepad_axis(gamepad_rotation.y)
	var gamepad_roll: float = _shape_gamepad_axis(gamepad_rotation.z)
	if absf(gamepad_rotation.x) > 0.001:
		action_pitch = gamepad_pitch
		if SettingsManager.invert_gamepad_pitch:
			action_pitch *= -1.0
	if absf(gamepad_rotation.y) > 0.001:
		action_yaw = gamepad_yaw
	if absf(gamepad_rotation.z) > 0.001:
		action_roll = gamepad_roll

	var throttle: float = Input.get_axis("thrust_backward", "thrust_forward")
	var gamepad_throttle: float = -_get_strongest_gamepad_axis(JOY_AXIS_LEFT_Y)
	if absf(gamepad_throttle) > 0.001:
		throttle = _shape_gamepad_axis(gamepad_throttle)
	var strafe: Vector2 = Vector2(
		Input.get_axis("strafe_left", "strafe_right"),
		Input.get_axis("strafe_down", "strafe_up")
	)

	var final_pitch: float = clampf(
		action_pitch + (0.0 if absf(gamepad_pitch) > 0.0 else mouse_pitch),
		-1.0,
		1.0
	)
	var final_yaw: float = clampf(
		action_yaw + (0.0 if absf(gamepad_yaw) > 0.0 else mouse_yaw),
		-1.0,
		1.0
	)
	var final_roll: float = clampf(
		action_roll + (0.0 if absf(gamepad_roll) > 0.0 else mouse_roll),
		-1.0,
		1.0
	)
	if SettingsManager.invert_yaw:
		final_yaw *= -1.0
	if SettingsManager.invert_roll:
		final_roll *= -1.0

	var rotation_input: Vector3 = Vector3(final_pitch, final_yaw, final_roll)
	var boosting: bool = Input.is_action_pressed("boost") or _is_gamepad_boost_pressed()
	var fire: bool = Input.is_action_pressed("fire_primary")

	_dispatch_control_input(
		throttle,
		strafe,
		rotation_input,
		boosting,
		fire,
		_missile_mode_selected
	)


func _dispatch_control_input(
	throttle: float,
	strafe: Vector2,
	rotation_input: Vector3,
	boosting: bool,
	fire: bool,
	missile_mode: bool
) -> void:
	if (
		multiplayer.has_multiplayer_peer()
		and (
			not _is_local_player
			or target_ship.owner_peer_id != multiplayer.get_unique_id()
		)
	):
		return
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			target_ship.throttle_input = throttle
			target_ship.strafe_input = strafe
			target_ship.rotation_input = rotation_input
			target_ship.is_boosting = boosting
			target_ship.fire_primary_input = fire
			target_ship.is_missile_mode = missile_mode
		else:
			NetworkManager.submit_ship_input.rpc_id(
				1,
				target_ship.owner_peer_id,
				throttle,
				strafe,
				rotation_input,
				boosting,
				fire
			)
	else:
		target_ship.throttle_input = throttle
		target_ship.strafe_input = strafe
		target_ship.rotation_input = rotation_input
		target_ship.is_boosting = boosting
		target_ship.fire_primary_input = fire
		target_ship.is_missile_mode = missile_mode


func _is_menu_open() -> bool:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return false
	var pause_overlay: PauseOverlay = current_scene.find_child("PauseOverlay", true, false) as PauseOverlay
	return pause_overlay != null and pause_overlay.is_menu_open()


func _get_virtual_mouse_steering(delta: float) -> Vector2:
	if not mouse_flight_enabled or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_virtual_mouse_stick = _virtual_mouse_stick.lerp(
			Vector2.ZERO,
			clampf(SettingsManager.mouse_spring_return * delta, 0.0, 1.0)
		)
		return Vector2.ZERO

	var deadzone: float = minf(SettingsManager.mouse_deadzone, MOUSE_STICK_RADIUS - 1.0)
	var distance: float = _virtual_mouse_stick.length()
	var steering: Vector2 = Vector2.ZERO
	if distance > deadzone:
		var normalized_distance: float = clampf(
			(distance - deadzone) / (MOUSE_STICK_RADIUS - deadzone),
			0.0,
			1.0
		)
		var strength: float = pow(normalized_distance, SettingsManager.mouse_expo) * mouse_sensitivity
		steering = _virtual_mouse_stick.normalized() * clampf(strength, 0.0, 1.0)

	var spring_weight: float = clampf(SettingsManager.mouse_spring_return * delta, 0.0, 1.0)
	_virtual_mouse_stick = _virtual_mouse_stick.lerp(Vector2.ZERO, spring_weight)
	return steering


func _shape_gamepad_axis(value: float) -> float:
	var magnitude: float = absf(value)
	var deadzone: float = SettingsManager.gamepad_deadzone
	if magnitude <= deadzone:
		return 0.0
	var normalized_value: float = clampf((magnitude - deadzone) / (1.0 - deadzone), 0.0, 1.0)
	var shaped_value: float = pow(normalized_value, SettingsManager.gamepad_expo) * SettingsManager.gamepad_sensitivity
	return signf(value) * clampf(shaped_value, 0.0, 1.0)


func _get_gamepad_rotation_input() -> Vector3:
	var strongest_input: Vector3 = Vector3.ZERO
	var connected_joypads: Array[int] = Input.get_connected_joypads()
	for device_id: int in connected_joypads:
		var rotation_axes: Vector3 = Vector3(
			Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_Y),
			-Input.get_joy_axis(device_id, JOY_AXIS_LEFT_X),
			Input.get_joy_axis(device_id, JOY_AXIS_RIGHT_X)
		)
		if absf(rotation_axes.x) > absf(strongest_input.x):
			strongest_input.x = rotation_axes.x
		if absf(rotation_axes.y) > absf(strongest_input.y):
			strongest_input.y = rotation_axes.y
		if absf(rotation_axes.z) > absf(strongest_input.z):
			strongest_input.z = rotation_axes.z
	return strongest_input


func _get_strongest_gamepad_axis(axis: int) -> float:
	var strongest_value: float = 0.0
	for device_id: int in Input.get_connected_joypads():
		var axis_value: float = Input.get_joy_axis(device_id, axis)
		if absf(axis_value) > absf(strongest_value):
			strongest_value = axis_value
	return strongest_value


func _is_gamepad_boost_pressed() -> bool:
	for device_id: int in Input.get_connected_joypads():
		if _shape_gamepad_axis(Input.get_joy_axis(device_id, JOY_AXIS_TRIGGER_LEFT)) > 0.0:
			return true
	return false
