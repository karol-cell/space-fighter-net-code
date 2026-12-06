class_name PCRig
extends Node3D

## PC input controller (Xbox gamepad + Keyboard/Mouse fallback).
## Reads InputMap actions and accumulated mouse motion, then transmits normalized
## control commands to target_ship (and over RPC in multiplayer).
## Owns Cockpit Speed Feel (Dynamic FOV & Space-Dust Particle Streaks).

signal mouse_flight_mode_changed(enabled: bool)

@export var target_ship: BaseShip = null
@export var mouse_sensitivity: float = 0.005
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

var _mouse_delta: Vector2 = Vector2.ZERO
var _mouse_pitch: float = 0.0
var _mouse_yaw: float = 0.0
var _shake_intensity: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_shake_rng.randomize()
	if start_mouse_captured or mouse_flight_enabled:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_setup_space_dust()

	if target_ship:
		var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
		target_ship.owner_peer_id = peer_id
		target_ship.set_multiplayer_authority(peer_id)

		if not multiplayer.has_multiplayer_peer() or peer_id == 1 or target_ship.is_multiplayer_authority():
			target_ship.set_as_local_player(true)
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
		else:
			target_ship.set_as_local_player(false)


func _on_target_ship_damage_taken(_is_shield_hit: bool, hull_hit: bool) -> void:
	if not target_ship:
		return
	var is_local_auth: bool = not multiplayer.has_multiplayer_peer() or target_ship.is_multiplayer_authority()
	if not is_local_auth:
		return
	var strength: float = shake_hull_strength if hull_hit else shake_shield_strength
	_shake_intensity = maxf(_shake_intensity, strength)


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


func _input(event: InputEvent) -> void:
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

	if event is InputEventMouseButton and event.pressed:
		if mouse_flight_enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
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
		if space_dust_particles:
			space_dust_particles.emitting = false
		return

	# Match cockpit camera transform so space dust emitter stays centered around pilot
	var cam: Camera3D = target_ship.camera_3d if target_ship.camera_3d else (target_ship.get_node_or_null("Camera3D") as Camera3D)
	if cam:
		global_transform = cam.global_transform

	var is_local_auth: bool = not multiplayer.has_multiplayer_peer() or target_ship.is_multiplayer_authority()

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

	# No auto-capture here; re-capture is handled by click in _input() or by 'M' toggle.
	# This allows the Escape key to function correctly without being immediately overridden.

	var safe_delta: float = maxf(delta, 0.001)

	if mouse_flight_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mouse_y_sign: float = -1.0 if invert_mouse_y else 1.0
		var target_pitch: float = clampf((_mouse_delta.y * mouse_y_sign * mouse_sensitivity) / safe_delta, -1.0, 1.0)
		var target_yaw: float = clampf((-_mouse_delta.x * mouse_sensitivity) / safe_delta, -1.0, 1.0)

		# Fast smooth response when mouse moves, gentle decay when mouse stops
		var blend_rate: float = 45.0 if _mouse_delta != Vector2.ZERO else 20.0
		var lerp_weight: float = clampf(blend_rate * delta, 0.0, 1.0)
		_mouse_pitch = lerpf(_mouse_pitch, target_pitch, lerp_weight)
		_mouse_yaw = lerpf(_mouse_yaw, target_yaw, lerp_weight)
	else:
		_mouse_pitch = lerpf(_mouse_pitch, 0.0, clampf(20.0 * delta, 0.0, 1.0))
		_mouse_yaw = lerpf(_mouse_yaw, 0.0, clampf(20.0 * delta, 0.0, 1.0))

	_mouse_delta = Vector2.ZERO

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

