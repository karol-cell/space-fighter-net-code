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
@export var base_fov: float = 78.0
@export var max_fov: float = 98.0
@export var boost_fov_bonus: float = 5.0
@export var fov_lerp_speed: float = 5.5
@export var space_dust_particles: GPUParticles3D = null
@export var speed_streak_particles: GPUParticles3D = null
@export var speed_streak_min_speed: float = 90.0
@export var speed_streak_full_speed: float = 165.0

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
var _connected_joypads: Array[int] = []
var _cached_scene: Node = null
var _cached_lobby_overlay: MatchLobbyOverlay = null
var _cached_pause_overlay: PauseOverlay = null

const MOUSE_STICK_RADIUS: float = 180.0


func _ready() -> void:
	_shake_rng.randomize()
	_connected_joypads = Input.get_connected_joypads()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if not _connected_joypads.is_empty():
		print("[PCRig] Detected joypad(s): %s" % str(_connected_joypads))
	_apply_settings()
	SettingsManager.settings_changed.connect(_apply_settings)
	if start_mouse_captured or mouse_flight_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_setup_space_dust()
	_setup_speed_streaks()

	if target_ship:
		var selected_ship_index: int = target_ship.selected_ship_index
		if selected_ship_index < 0:
			selected_ship_index = SettingsManager.selected_ship_index
		selected_ship_index = SettingsManager.clamp_ship_index(selected_ship_index)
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
	if space_dust_particles != null:
		space_dust_particles.amount_ratio = SettingsManager.get_particle_budget_multiplier()
		if not SettingsManager.cockpit_space_dust_enabled:
			space_dust_particles.emitting = false
	if speed_streak_particles != null and not SettingsManager.cockpit_space_dust_enabled:
		speed_streak_particles.emitting = false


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

	space_dust_particles.visibility_aabb = AABB(Vector3(-120.0, -120.0, -120.0), Vector3(240.0, 240.0, 240.0))
	space_dust_particles.amount_ratio = SettingsManager.get_particle_budget_multiplier()
	space_dust_particles.draw_pass_1 = dot_mesh
	add_child(space_dust_particles)


func _setup_speed_streaks() -> void:
	if speed_streak_particles != null:
		return

	speed_streak_particles = GPUParticles3D.new()
	speed_streak_particles.name = "SpeedStreaks"
	speed_streak_particles.amount = 34
	speed_streak_particles.lifetime = 0.38
	speed_streak_particles.explosiveness = 0.0
	speed_streak_particles.randomness = 0.45
	speed_streak_particles.local_coords = false
	speed_streak_particles.emitting = false
	speed_streak_particles.visibility_aabb = AABB(Vector3(-260.0, -260.0, -260.0), Vector3(520.0, 520.0, 520.0))

	var streak_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	streak_proc.particle_flag_align_y = true
	streak_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	streak_proc.emission_ring_axis = Vector3(0.0, 0.0, 1.0)
	streak_proc.emission_ring_inner_radius = 4.2
	streak_proc.emission_ring_radius = 15.5
	streak_proc.emission_ring_height = 18.0
	streak_proc.direction = Vector3(0.0, 0.0, 1.0)
	streak_proc.spread = 2.2
	streak_proc.initial_velocity_min = 60.0
	streak_proc.initial_velocity_max = 95.0
	streak_proc.gravity = Vector3.ZERO
	streak_proc.scale_min = 0.75
	streak_proc.scale_max = 1.45

	var streak_grad: Gradient = Gradient.new()
	streak_grad.offsets = PackedFloat32Array([0.0, 0.18, 0.72, 1.0])
	streak_grad.colors = PackedColorArray([
		Color(0.70, 0.96, 1.0, 0.0),
		Color(0.80, 0.98, 1.0, 0.58),
		Color(0.55, 0.90, 1.0, 0.42),
		Color(0.35, 0.78, 1.0, 0.0)
	])
	var streak_grad_tex: GradientTexture1D = GradientTexture1D.new()
	streak_grad_tex.gradient = streak_grad
	streak_proc.color_ramp = streak_grad_tex
	speed_streak_particles.process_material = streak_proc

	var streak_mesh: BoxMesh = BoxMesh.new()
	streak_mesh.size = Vector3(0.028, 1.85, 0.028)

	var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	streak_mat.vertex_color_use_as_albedo = true
	streak_mat.emission_enabled = true
	streak_mat.emission = Color(0.52, 0.92, 1.0, 1.0)
	streak_mat.emission_energy_multiplier = 2.6
	streak_mesh.material = streak_mat

	speed_streak_particles.draw_pass_1 = streak_mesh
	add_child(speed_streak_particles)


func set_mouse_flight_enabled(enabled: bool) -> void:
	mouse_flight_enabled = enabled


func set_controls_paused(paused: bool) -> void:
	_controls_paused = paused
	if paused:
		_virtual_mouse_stick = Vector2.ZERO


func align_to_ship_spawn(spawn_transform: Transform3D) -> void:
	if target_ship == null:
		return
	target_ship.global_transform = spawn_transform
	target_ship._angular_velocity = Vector3.ZERO
	target_ship.throttle_input = 0.0
	target_ship.strafe_input = Vector2.ZERO
	target_ship.rotation_input = Vector3.ZERO
	target_ship.velocity = Vector3.ZERO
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
	if not _is_local_player:
		return
	if (
		multiplayer.has_multiplayer_peer()
		and (
			target_ship == null
			or target_ship.owner_peer_id != multiplayer.get_unique_id()
		)
	):
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if (
				event.is_action_pressed("ship_toggle_mouse_flight")
				or (
					not SettingsManager.has_keyboard_binding("ship_toggle_mouse_flight")
					and _is_key_pressed(key_event, KEY_M)
				)
			):
				set_mouse_flight_enabled(not mouse_flight_enabled)
				get_viewport().set_input_as_handled()
				return
			if _is_key_pressed(key_event, KEY_K):
				_apply_test_damage()
				get_viewport().set_input_as_handled()
				return

	var toggle_weapon_pressed: bool = event.is_action_pressed("ship_toggle_weapon")
	if (
		not toggle_weapon_pressed
		and not SettingsManager.has_keyboard_binding("ship_toggle_weapon")
		and event is InputEventKey
	):
		toggle_weapon_pressed = _is_key_pressed(event as InputEventKey, KEY_TAB)
	if toggle_weapon_pressed:
		if target_ship == null:
			return
		_missile_mode_selected = not target_ship.is_missile_mode
		target_ship.set_missile_mode(_missile_mode_selected)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ship_deploy_flares"):
		if target_ship != null:
			target_ship.deploy_flares()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ship_toggle_camera"):
		if target_ship != null:
			target_ship.set_chase_camera_enabled(not target_ship.use_chase_camera)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ship_toggle_mouse_flight"):
		set_mouse_flight_enabled(not mouse_flight_enabled)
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
		if speed_streak_particles:
			speed_streak_particles.emitting = false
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

	# Cockpit Speed Feel: Dynamic FOV, Camera Impact Shake, SpaceDust & >=90 m/s SpeedStreaks
	if is_local_auth and cam and cam.current:
		var current_speed: float = target_ship.velocity.length()
		var max_speed: float = maxf(target_ship.max_forward_speed * target_ship.boost_multiplier, 1.0)
		var speed_ratio: float = clampf(current_speed / max_speed, 0.0, 1.0)
		var boost_bonus: float = boost_fov_bonus if target_ship.is_boosting else 0.0
		var target_fov: float = lerpf(base_fov, max_fov, speed_ratio) + boost_bonus * speed_ratio
		cam.fov = lerpf(cam.fov, target_fov, clampf(fov_lerp_speed * delta, 0.0, 1.0))

		if _shake_intensity > 0.001 and not target_ship.is_dead:
			cam.h_offset = _shake_rng.randf_range(-_shake_intensity, _shake_intensity)
			cam.v_offset = _shake_rng.randf_range(-_shake_intensity, _shake_intensity)
			_shake_intensity = lerpf(_shake_intensity, 0.0, clampf(shake_decay * delta, 0.0, 1.0))
		else:
			_shake_intensity = 0.0
			cam.h_offset = 0.0
			cam.v_offset = 0.0

		_update_speed_particles(cam, current_speed)
	else:
		_shake_intensity = 0.0
		if cam:
			cam.h_offset = 0.0
			cam.v_offset = 0.0
		if space_dust_particles:
			space_dust_particles.emitting = false
		if speed_streak_particles:
			speed_streak_particles.emitting = false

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

	var action_pitch: float = Input.get_axis("ship_pitch_down", "ship_pitch_up")
	var action_yaw: float = Input.get_axis("ship_yaw_right", "ship_yaw_left")
	var action_roll: float = Input.get_axis("ship_roll_left", "ship_roll_right")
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

	var throttle: float = Input.get_axis(
		"ship_thrust_backward",
		"ship_thrust_forward"
	)
	var gamepad_throttle: float = _get_bound_gamepad_axis(
		"ship_thrust_backward",
		"ship_thrust_forward"
	)
	if absf(gamepad_throttle) > 0.001:
		throttle = _shape_gamepad_axis(gamepad_throttle)
	var strafe: Vector2 = Vector2(
		Input.get_axis("ship_strafe_left", "ship_strafe_right"),
		Input.get_axis("ship_strafe_down", "ship_strafe_up")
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
	var boosting: bool = Input.is_action_pressed("ship_boost")
	var fire: bool = Input.is_action_pressed("ship_fire")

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
			target_ship.throttle_input = throttle
			target_ship.is_boosting = boosting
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


func _update_speed_particles(cam: Camera3D, current_speed: float) -> void:
	if not SettingsManager.cockpit_space_dust_enabled:
		if space_dust_particles:
			space_dust_particles.emitting = false
		if speed_streak_particles:
			speed_streak_particles.emitting = false
		return
	var alive: bool = not target_ship.is_dead
	var flight_dir: Vector3 = -cam.global_transform.basis.z
	if current_speed > 1.0:
		flight_dir = target_ship.velocity / current_speed

	if space_dust_particles:
		space_dust_particles.emitting = alive
		if alive:
			space_dust_particles.global_position = cam.global_position + flight_dir * clampf(current_speed * 0.16, 0.0, 14.0)

	if speed_streak_particles:
		var above_threshold: bool = alive and current_speed >= speed_streak_min_speed
		speed_streak_particles.emitting = above_threshold
		if above_threshold:
			var speed_span: float = maxf(1.0, speed_streak_full_speed - speed_streak_min_speed)
			var streak_factor: float = clampf((current_speed - speed_streak_min_speed) / speed_span, 0.0, 1.0)
			speed_streak_particles.amount_ratio = lerpf(0.08, 1.0, streak_factor) * SettingsManager.get_particle_budget_multiplier()
			var up_ref: Vector3 = cam.global_transform.basis.y
			if absf(flight_dir.dot(up_ref)) > 0.96:
				up_ref = cam.global_transform.basis.x
			speed_streak_particles.global_transform = Transform3D(
				Basis.looking_at(flight_dir, up_ref),
				cam.global_position + flight_dir * 22.0
			)
			var streak_proc: ParticleProcessMaterial = speed_streak_particles.process_material as ParticleProcessMaterial
			if streak_proc:
				streak_proc.initial_velocity_min = current_speed * 0.65
				streak_proc.initial_velocity_max = current_speed * 1.05


func _on_joy_connection_changed(_device_id: int, _connected: bool) -> void:
	_connected_joypads = Input.get_connected_joypads()


func _is_menu_open() -> bool:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		return false
	if _cached_scene != current_scene:
		_cached_scene = current_scene
		_cached_lobby_overlay = null
		_cached_pause_overlay = null
	if not is_instance_valid(_cached_lobby_overlay):
		_cached_lobby_overlay = current_scene.get_node_or_null("MatchLobbyOverlay") as MatchLobbyOverlay
		if _cached_lobby_overlay == null:
			_cached_lobby_overlay = current_scene.find_child("MatchLobbyOverlay", true, false) as MatchLobbyOverlay
	if _cached_lobby_overlay != null and _cached_lobby_overlay.visible:
		return true
	if not is_instance_valid(_cached_pause_overlay):
		_cached_pause_overlay = current_scene.get_node_or_null("PauseOverlay") as PauseOverlay
		if _cached_pause_overlay == null:
			_cached_pause_overlay = current_scene.find_child("PauseOverlay", true, false) as PauseOverlay
	return _cached_pause_overlay != null and _cached_pause_overlay.is_menu_open()


func _is_key_pressed(key_event: InputEventKey, key_code: Key) -> bool:
	return (
		key_event.pressed
		and not key_event.echo
		and (
			key_event.keycode == key_code
			or key_event.physical_keycode == key_code
		)
	)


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
		var curved_magnitude: float = pow(normalized_distance, SettingsManager.mouse_expo)
		var dir: Vector2 = _virtual_mouse_stick / distance
		steering = Vector2(
			clampf(dir.x * curved_magnitude * SettingsManager.mouse_sensitivity_horizontal, -1.0, 1.0),
			clampf(dir.y * curved_magnitude * SettingsManager.mouse_sensitivity_vertical, -1.0, 1.0)
		)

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
	return Vector3(
		_get_bound_gamepad_axis("ship_pitch_down", "ship_pitch_up"),
		_get_bound_gamepad_axis("ship_yaw_right", "ship_yaw_left"),
		_get_bound_gamepad_axis("ship_roll_left", "ship_roll_right")
	)


func _get_bound_gamepad_axis(negative_action: String, positive_action: String) -> float:
	var negative_event: InputEvent = SettingsManager.get_action_controller_binding_event(
		negative_action
	)
	var positive_event: InputEvent = SettingsManager.get_action_controller_binding_event(
		positive_action
	)
	if (
		not negative_event is InputEventJoypadMotion
		or not positive_event is InputEventJoypadMotion
	):
		return 0.0
	var negative_motion: InputEventJoypadMotion = negative_event as InputEventJoypadMotion
	var positive_motion: InputEventJoypadMotion = positive_event as InputEventJoypadMotion
	if negative_motion.axis != positive_motion.axis:
		return 0.0

	var strongest_input: float = 0.0
	for device_id: int in _connected_joypads:
		var axis_value: float = Input.get_joy_axis(
			device_id,
			positive_motion.axis
		)
		var positive_strength: float = maxf(
			0.0,
			axis_value * signf(positive_motion.axis_value)
		)
		var negative_strength: float = maxf(
			0.0,
			axis_value * signf(negative_motion.axis_value)
		)
		var candidate_input: float = positive_strength - negative_strength
		if absf(candidate_input) > absf(strongest_input):
			strongest_input = candidate_input
	return strongest_input
