class_name BaseShip
extends CharacterBody3D

signal health_changed(hull: float, max_hull: float, shield: float, max_shield: float)
signal weapon_fired(hit_point: Vector3, hit_success: bool)
signal ship_destroyed(ship: BaseShip, attacker_peer_id: int)
signal damage_taken(is_shield_hit: bool, hull_hit: bool)
signal flares_changed(flares_available: bool, cooldown_remaining: float)
signal respawn_countdown_changed(seconds_remaining: float)

const FLARE_RECHARGE_SEC: float = 20.0
const FLARE_BURN_DURATION: float = 5.0
const MISSILE_LOCK_TIME: float = 2.0
const MISSILE_LOCK_RANGE: float = 1300.0
const MISSILE_LOCK_SCREEN_RADIUS: float = 120.0
const MISSILE_FIRE_COOLDOWN_SEC: float = 1.5
const MISSILE_SLOW_DURATION: float = 5.0
const MISSILE_SLOW_FACTOR: float = 0.50
const RESPAWN_DELAY_SEC: float = 3.0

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
@export var shield_regen_rate: float = 3.0
@export var shield_regen_delay: float = 4.0

@export_group("Weapon System")
@export var fire_cooldown: float = 0.16
@export var laser_range: float = 600.0
@export var laser_speed: float = 500.0
@export var laser_damage: float = 40.0

@export_group("Camera")
@export var use_chase_camera: bool = false

var throttle_input: float = 0.0
var strafe_input: Vector2 = Vector2.ZERO
var rotation_input: Vector3 = Vector3.ZERO
var is_boosting: bool = false
var fire_primary_input: bool = false
var is_missile_mode: bool = false
var missile_lock_target: Node3D
var missile_lock_progress: float = 0.0
var locked_target_peer_id: int = 0
var race_countdown_locked: bool = false
var max_missiles: int = 1
var current_missiles: int = 1
var slowdown_timer: float = 0.0
var slowdown_multiplier: float = 1.0
var flares_ready: bool = true
var flare_cooldown_remaining: float = 0.0
var flares_active: bool = false
var connected_joypads: Array[int] = []
var _respawn_spawn_transforms: Array[Transform3D] = []
var _race_respawn_target: Node3D

var current_hull: float = 100.0
var current_shield: float = 100.0
var is_dead: bool = false
var owner_peer_id: int = 1

var _angular_velocity: Vector3 = Vector3.ZERO
var _fire_timer: float = 0.0
var _missile_fire_timer: float = 0.0
var _flare_visual_timer: float = 0.0
var _shield_regen_timer: float = 0.0
var _collision_damage_cooldown: float = 0.0
var _spawn_transform: Transform3D = Transform3D.IDENTITY
var _hit_flash_tween: Tween = null
var _is_hit_flashing: bool = false
var _is_local_player: bool = false
var _original_material_overrides: Dictionary = {}
var _shield_material: ShaderMaterial = null
var _shield_flare_tween: Tween = null
var _prev_replicated_hull: float = 100.0
var _prev_replicated_shield: float = 100.0
var _last_hit_effect_time_ms: int = 0
var _base_max_forward_speed: float = 80.0
var _base_forward_acceleration: float = 35.0
var _base_pitch_speed: float = 1.8
var _base_yaw_speed: float = 1.5
var _base_roll_speed: float = 2.2
var selected_ship_index: int = -1
var _applied_variant_index: int = -1
var _has_logged_remote_ship_vis: bool = false
var _visual_state_dirty: bool = true
var _cached_variant_meshes: Dictionary[int, Array] = {}
var _dead_state_replicated: bool = false
var _combat_state_dirty: bool = true
var _last_rep_missile_mode: bool = false
var _last_rep_lock_target: Node3D = null
var _last_rep_lock_step: int = -1
var _last_rep_locked_peer_id: int = 0
var _last_rep_flares_ready: bool = true
var _last_rep_flares_active: bool = false

static var _shared_tracer_mesh: CylinderMesh = null
static var _shared_tracer_material: StandardMaterial3D = null
static var _shared_hit_spark_mesh: SphereMesh = null
static var _shared_hull_spark_streak_mesh: BoxMesh = null
static var _shared_hull_spark_grad_tex: GradientTexture1D = null
static var _shared_explosion_ring_mesh: TorusMesh = null
static var _shared_explosion_sphere_mesh: SphereMesh = null
static var _shared_explosion_core_mesh: SphereMesh = null
static var _shared_explosion_core_grad_tex: GradientTexture1D = null
static var _shared_explosion_smoke_mesh: SphereMesh = null
static var _shared_explosion_smoke_grad_tex: GradientTexture1D = null
static var _shared_explosion_debris_mesh: BoxMesh = null
static var _shared_explosion_debris_grad_tex: GradientTexture1D = null
static var _shared_flash_shield_mat: StandardMaterial3D = null
static var _shared_flash_hull_mat: StandardMaterial3D = null

var left_muzzle: Marker3D = null
var right_muzzle: Marker3D = null
@onready var cockpit_camera_3d: Camera3D = $Camera3D
@onready var chase_camera_3d: Camera3D = $ChaseCamera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual_model: Node3D = $VisualModel
@onready var engine_light: OmniLight3D = $VisualModel/EngineLight if has_node("VisualModel/EngineLight") else null
@onready var engine_trail: GPUParticles3D = $VisualModel/EngineTrail if has_node("VisualModel/EngineTrail") else null
@onready var engine_thruster: MeshInstance3D = $VisualModel/EngineThruster if has_node("VisualModel/EngineThruster") else null
@onready var shield_bubble: MeshInstance3D = $VisualModel/ShieldBubble if has_node("VisualModel/ShieldBubble") else null
@onready var damage_smoke: GPUParticles3D = $VisualModel/DamageSmoke if has_node("VisualModel/DamageSmoke") else null
@onready var damage_sparks: GPUParticles3D = $VisualModel/DamageSparks if has_node("VisualModel/DamageSparks") else null

var camera_3d: Camera3D:
	get:
		return chase_camera_3d if use_chase_camera else cockpit_camera_3d


func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_refresh_connected_joypads()
	if not _is_arena_player_ship():
		owner_peer_id = 0
		_is_local_player = false
	add_to_group("base_ship")
	add_to_group("missile_target")
	add_to_group("missile_lock_source")
	_set_combat_hitboxes_enabled(not is_dead)
	_base_max_forward_speed = max_forward_speed
	_base_forward_acceleration = forward_acceleration
	_base_pitch_speed = pitch_speed
	_base_yaw_speed = yaw_speed
	_base_roll_speed = roll_speed
	_spawn_transform = global_transform
	if selected_ship_index < 0:
		selected_ship_index = clampi(SettingsManager.selected_ship_index, 0, 2)
	if _applied_variant_index != selected_ship_index:
		_apply_ship_variant(selected_ship_index)
	reset_stats_for_archetype()
	_configure_remote_ship_presentation()

	if (
		multiplayer.has_multiplayer_peer()
		and get_parent() != null
		and get_parent().name == "Ships"
	):
		print(
			"[SteamNet] Spawned ship=%s authority=%d local_peer=%d"
			% [name, get_multiplayer_authority(), multiplayer.get_unique_id()]
		)

	if shield_bubble:
		var base_shield_mat: Material = shield_bubble.get_active_material(0)
		if base_shield_mat is ShaderMaterial:
			_shield_material = (base_shield_mat as ShaderMaterial).duplicate() as ShaderMaterial
			shield_bubble.material_override = _shield_material
			_shield_material.set_shader_parameter("hit_intensity", 0.0)
		shield_bubble.visible = false


func _is_arena_player_ship() -> bool:
	return get_parent() != null and get_parent().name == "Ships" and owner_peer_id > 0


func _is_remote_ship() -> bool:
	return multiplayer.has_multiplayer_peer() and owner_peer_id != multiplayer.get_unique_id()


func _get_visual_model() -> Node3D:
	if visual_model != null and is_instance_valid(visual_model):
		return visual_model
	visual_model = get_node_or_null("VisualModel") as Node3D
	return visual_model


func _get_ship_variant(variant_index: int) -> Node3D:
	var clamped_variant: int = clampi(variant_index, 0, 2)
	var variant_name: String = "ShipVariant%d" % clamped_variant
	var vm: Node3D = _get_visual_model()
	if vm != null:
		var direct_variant: Node3D = vm.get_node_or_null(variant_name) as Node3D
		if direct_variant != null:
			return direct_variant
		var nested_variant: Node3D = vm.find_child(variant_name, true, false) as Node3D
		if nested_variant != null:
			return nested_variant
	var root_variant: Node3D = get_node_or_null("VisualModel/%s" % variant_name) as Node3D
	if root_variant != null:
		return root_variant
	return find_child(variant_name, true, false) as Node3D


func _get_variant_meshes(variant_index: int) -> Array[MeshInstance3D]:
	var clamped_idx: int = clampi(variant_index, 0, 2)
	if _cached_variant_meshes.has(clamped_idx):
		var cached: Array = _cached_variant_meshes[clamped_idx]
		var typed_cached: Array[MeshInstance3D] = []
		for item: Variant in cached:
			var mesh_inst: MeshInstance3D = item as MeshInstance3D
			if is_instance_valid(mesh_inst):
				typed_cached.append(mesh_inst)
		if not typed_cached.is_empty():
			return typed_cached

	var result: Array[MeshInstance3D] = []
	var variant: Node3D = _get_ship_variant(clamped_idx)
	if variant != null:
		for node: Node in variant.find_children("*", "MeshInstance3D", true, false):
			var mesh_inst: MeshInstance3D = node as MeshInstance3D
			if mesh_inst != null and mesh_inst != shield_bubble:
				result.append(mesh_inst)
	_cached_variant_meshes[clamped_idx] = result
	return result


func _configure_remote_ship_presentation() -> void:
	if not is_node_ready():
		return
	if _is_local_player:
		return

	cockpit_camera_3d.current = false
	chase_camera_3d.current = false
	_visual_state_dirty = true
	_apply_visual_visibility(not is_dead)


func set_selected_ship_index(index: int) -> void:
	var prev_idx: int = selected_ship_index
	selected_ship_index = clampi(index, 0, 2)
	if prev_idx != selected_ship_index:
		_has_logged_remote_ship_vis = false
		_visual_state_dirty = true
	if is_node_ready():
		if _applied_variant_index != selected_ship_index:
			_apply_ship_variant(selected_ship_index)
		if prev_idx != selected_ship_index:
			reset_stats_for_archetype()


@rpc("any_peer", "call_local", "reliable")
func sync_ship_selection(index: int) -> void:
	set_selected_ship_index(index)


func _apply_ship_variant(index: int) -> void:
	selected_ship_index = clampi(index, 0, 2)
	_applied_variant_index = selected_ship_index
	_visual_state_dirty = true
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_ship_index)
	max_forward_speed = _base_max_forward_speed * archetype.speed_multiplier
	forward_acceleration = _base_forward_acceleration * archetype.speed_multiplier
	pitch_speed = _base_pitch_speed * archetype.turn_multiplier
	yaw_speed = _base_yaw_speed * archetype.turn_multiplier
	roll_speed = _base_roll_speed * archetype.turn_multiplier
	max_hull = archetype.max_hull
	max_shield = archetype.max_shield
	max_missiles = archetype.max_missiles

	var active_variant: Node3D = null
	for variant_index: int in range(3):
		var variant: Node3D = _get_ship_variant(variant_index)
		if variant == null:
			push_error("Missing ship variant container: ShipVariant%d" % variant_index)
			return
		variant.visible = variant_index == selected_ship_index
		if variant.visible:
			active_variant = variant

	_apply_visual_visibility(not is_dead)

	if active_variant == null:
		return

	left_muzzle = active_variant.get_node_or_null("LaserMuzzles/MuzzleLeft") as Marker3D
	right_muzzle = active_variant.get_node_or_null("LaserMuzzles/MuzzleRight") as Marker3D
	var camera_mount: Marker3D = active_variant.get_node_or_null(
		"CockpitCameraMount"
	) as Marker3D
	var chase_mount: Marker3D = active_variant.get_node_or_null(
		"ChaseCameraMount"
	) as Marker3D
	var thruster_mount: Marker3D = active_variant.get_node_or_null(
		"ThrusterMounts/ThrusterMain"
	) as Marker3D
	if (
		left_muzzle == null
		or right_muzzle == null
		or camera_mount == null
		or chase_mount == null
		or thruster_mount == null
	):
		push_error("ShipVariant%d is missing a required Marker3D mount." % selected_ship_index)
		return

	_configure_remote_ship_presentation()
	cockpit_camera_3d.global_transform = camera_mount.global_transform
	chase_camera_3d.global_transform = chase_mount.global_transform
	_update_camera_mode()
	_attach_effect_to_mount(engine_trail, thruster_mount)
	_attach_effect_to_mount(engine_light, thruster_mount)
	_attach_effect_to_mount(engine_thruster, thruster_mount)
	if engine_thruster:
		engine_thruster.rotation_degrees.x = 90.0


func reset_stats_for_archetype() -> void:
	current_hull = max_hull
	current_shield = max_shield
	current_missiles = max_missiles
	_prev_replicated_hull = current_hull
	_prev_replicated_shield = current_shield
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func _attach_effect_to_mount(effect: Node3D, mount: Marker3D) -> void:
	if effect == null or effect.get_parent() == mount:
		return
	effect.reparent(mount, false)
	effect.transform = Transform3D.IDENTITY


func set_chase_camera_enabled(enabled: bool) -> void:
	use_chase_camera = enabled
	_update_camera_mode()


func _update_camera_mode() -> void:
	if not is_node_ready():
		return
	cockpit_camera_3d.current = _is_local_player and not use_chase_camera
	chase_camera_3d.current = _is_local_player and use_chase_camera
	if _is_local_player:
		camera_3d.make_current()


func set_as_local_player(is_local: bool) -> void:
	var has_local_ownership: bool = (
		not multiplayer.has_multiplayer_peer()
		or owner_peer_id == multiplayer.get_unique_id()
	)
	var next_local: bool = is_local and has_local_ownership
	if _is_local_player != next_local:
		_visual_state_dirty = true
	_is_local_player = next_local
	_update_camera_mode()
	if not _is_local_player:
		_configure_remote_ship_presentation()
	elif is_node_ready():
		_apply_visual_visibility(not is_dead)


func set_race_respawn_destination(
	target: Node3D,
	spawn_points: Array[Transform3D]
) -> void:
	_race_respawn_target = target
	_respawn_spawn_transforms.clear()
	for spawn_transform: Transform3D in spawn_points:
		_respawn_spawn_transforms.append(spawn_transform)


func mark_combat_state_dirty() -> void:
	_combat_state_dirty = true


func _physics_process(delta: float) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_set_combat_hitboxes_enabled(not is_dead)
	if not is_dead and is_node_ready():
		var vm: Node3D = _get_visual_model()
		if _visual_state_dirty or not visible or (vm != null and not vm.visible):
			_enforce_active_variant_visibility()

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_update_engine_vfx(delta)
		_update_damage_vfx()
		return

	if is_dead:
		_replicate_authoritative_state()
		_update_engine_vfx(delta)
		_update_damage_vfx()
		return

	_dead_state_replicated = false

	if multiplayer.has_multiplayer_peer():
		if is_multiplayer_authority():
			_update_timers(delta)
			_update_missile_lock(delta)
			if not race_countdown_locked:
				_apply_rotation(delta)
				_apply_thrust_and_inertia(delta)
				_handle_weapons(delta)
			else:
				rotation_input = Vector3.ZERO
				throttle_input = 0.0
				strafe_input = Vector2.ZERO
				is_boosting = false
				fire_primary_input = false
			var pre_slide_velocity: Vector3 = velocity
			move_and_slide()
			if multiplayer.is_server():
				_check_collisions(delta, pre_slide_velocity)
				_replicate_authoritative_state()
	else:
		_update_timers(delta)
		_update_missile_lock(delta)
		if not race_countdown_locked:
			_apply_rotation(delta)
			_apply_thrust_and_inertia(delta)
			_handle_weapons(delta)
		else:
			rotation_input = Vector3.ZERO
			throttle_input = 0.0
			strafe_input = Vector2.ZERO
			is_boosting = false
			fire_primary_input = false
		var pre_slide_velocity: Vector3 = velocity
		move_and_slide()
		_check_collisions(delta, pre_slide_velocity)

	_update_engine_vfx(delta)
	_update_damage_vfx()


func _on_joy_connection_changed(_device_id: int, _connected: bool) -> void:
	_refresh_connected_joypads()


func _refresh_connected_joypads() -> void:
	connected_joypads = Input.get_connected_joypads()


func _replicate_authoritative_state() -> void:
	if not _is_arena_player_ship():
		return
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _is_remote_ship() and not is_dead and _visual_state_dirty:
		_configure_remote_ship_presentation()

	if is_dead:
		if not _dead_state_replicated:
			_dead_state_replicated = true
			NetworkManager.replicate_ship_state(
				self,
				global_transform,
				Vector3.ZERO,
				current_hull,
				current_shield,
				true
			)
			_replicate_combat_state_if_needed(true)
		return

	NetworkManager.replicate_ship_state(
		self,
		global_transform,
		velocity,
		current_hull,
		current_shield,
		false
	)
	_replicate_combat_state_if_needed(_combat_state_dirty)


func _replicate_combat_state_if_needed(force: bool) -> void:
	var valid_target: Node3D = missile_lock_target if is_instance_valid(missile_lock_target) else null
	var lock_step: int = roundi(missile_lock_progress * 10.0) if valid_target != null else -1
	var changed: bool = (
		force
		or is_missile_mode != _last_rep_missile_mode
		or valid_target != _last_rep_lock_target
		or lock_step != _last_rep_lock_step
		or locked_target_peer_id != _last_rep_locked_peer_id
		or flares_ready != _last_rep_flares_ready
		or flares_active != _last_rep_flares_active
	)
	if not changed:
		return

	_combat_state_dirty = false
	_last_rep_missile_mode = is_missile_mode
	_last_rep_lock_target = valid_target
	_last_rep_lock_step = lock_step
	_last_rep_locked_peer_id = locked_target_peer_id
	_last_rep_flares_ready = flares_ready
	_last_rep_flares_active = flares_active

	var target_path: NodePath = valid_target.get_path() if valid_target != null else NodePath("")
	for peer_id_value: Variant in NetworkManager.active_arena_peers.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1:
			continue
		_replicate_combat_state.rpc_id(
			peer_id,
			is_missile_mode,
			target_path,
			missile_lock_progress,
			locked_target_peer_id,
			flares_ready,
			flare_cooldown_remaining,
			flares_active
		)


func _update_damage_vfx() -> void:
	if is_dead or (visual_model and not visual_model.visible):
		if damage_smoke and damage_smoke.emitting:
			damage_smoke.emitting = false
		if damage_sparks and damage_sparks.emitting:
			damage_sparks.emitting = false
		return

	var hull_ratio: float = current_hull / maxf(max_hull, 1.0)
	if hull_ratio <= 0.25:
		if damage_smoke:
			if not damage_smoke.emitting:
				damage_smoke.emitting = true
			damage_smoke.amount_ratio = 1.0
		if damage_sparks:
			if not damage_sparks.emitting:
				damage_sparks.emitting = true
			damage_sparks.amount_ratio = 1.0
	elif hull_ratio <= 0.50:
		if damage_smoke:
			if not damage_smoke.emitting:
				damage_smoke.emitting = true
			damage_smoke.amount_ratio = 0.45
		if damage_sparks:
			if not damage_sparks.emitting:
				damage_sparks.emitting = true
			damage_sparks.amount_ratio = 0.3
	else:
		if damage_smoke and damage_smoke.emitting:
			damage_smoke.emitting = false
		if damage_sparks and damage_sparks.emitting:
			damage_sparks.emitting = false


func _update_engine_vfx(delta: float) -> void:
	if is_dead or (visual_model and not visual_model.visible):
		if engine_light and engine_light.visible:
			engine_light.visible = false
		if engine_trail and engine_trail.emitting:
			engine_trail.emitting = false
		if engine_thruster and engine_thruster.visible:
			engine_thruster.visible = false
		return

	var forward_speed: float = maxf(0.0, velocity.dot(-global_transform.basis.z))
	var speed_ratio: float = clampf(forward_speed / max_forward_speed, 0.0, 1.5)
	var throttle_val: float = maxf(0.0, throttle_input)
	if is_boosting:
		throttle_val = maxf(throttle_val, 1.0) * boost_multiplier

	var activity: float = clampf(maxf(throttle_val, speed_ratio * 0.4), 0.15, 1.8)

	if engine_light:
		if not engine_light.visible:
			engine_light.visible = true
		var target_energy: float = lerpf(0.6, 3.8, clampf(activity / 1.6, 0.0, 1.0))
		engine_light.light_energy = lerpf(engine_light.light_energy, target_energy, clampf(10.0 * delta, 0.0, 1.0))

	if engine_thruster:
		if not engine_thruster.visible:
			engine_thruster.visible = true
		engine_thruster.scale = Vector3.ONE * (0.65 + activity * 0.25)

	if engine_trail:
		if not engine_trail.emitting:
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
	for i: int in range(collision_count):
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
func _sync_input(
	p_throttle: float,
	p_strafe: Vector2,
	p_rotation: Vector3,
	p_boosting: bool,
	p_fire: bool,
	p_missile_mode: bool
) -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != owner_peer_id:
			return
	throttle_input = clampf(p_throttle, -1.0, 1.0)
	strafe_input = p_strafe.limit_length(1.0)
	rotation_input = p_rotation.clamp(Vector3.ONE * -1.0, Vector3.ONE)
	is_boosting = p_boosting
	fire_primary_input = p_fire
	is_missile_mode = p_missile_mode


@rpc("authority", "call_remote", "unreliable")
func _replicate_combat_state(
	p_missile_mode: bool,
	p_lock_target_path: NodePath,
	p_lock_progress: float,
	p_locked_target_peer_id: int,
	p_flares_ready: bool,
	p_flare_cooldown_remaining: float,
	p_flares_active: bool
) -> void:
	if is_multiplayer_authority():
		return
	is_missile_mode = p_missile_mode
	missile_lock_target = (
		get_node_or_null(p_lock_target_path) as Node3D
		if not p_lock_target_path.is_empty()
		else null
	)
	missile_lock_progress = clampf(p_lock_progress, 0.0, MISSILE_LOCK_TIME)
	locked_target_peer_id = p_locked_target_peer_id
	var flare_readiness_changed: bool = flares_ready != p_flares_ready
	flares_ready = p_flares_ready
	flare_cooldown_remaining = maxf(0.0, p_flare_cooldown_remaining)
	flares_active = p_flares_active
	if flare_readiness_changed:
		flares_changed.emit(flares_ready, flare_cooldown_remaining)


func _update_timers(delta: float) -> void:
	if slowdown_timer > 0.0:
		slowdown_timer = maxf(0.0, slowdown_timer - delta)
		if slowdown_timer <= 0.0:
			slowdown_multiplier = 1.0
	if _fire_timer > 0.0:
		_fire_timer = maxf(0.0, _fire_timer - delta)
	if _missile_fire_timer > 0.0:
		_missile_fire_timer = maxf(0.0, _missile_fire_timer - delta)
	if not flares_ready:
		flare_cooldown_remaining = maxf(0.0, flare_cooldown_remaining - delta)
		if flare_cooldown_remaining <= 0.0:
			flares_ready = true
			_combat_state_dirty = true
			flares_changed.emit(true, 0.0)
	if _flare_visual_timer > 0.0:
		_flare_visual_timer = maxf(0.0, _flare_visual_timer - delta)
		if _flare_visual_timer <= 0.0:
			flares_active = false
			_combat_state_dirty = true

	if _shield_regen_timer > 0.0:
		_shield_regen_timer = maxf(0.0, _shield_regen_timer - delta)
	elif current_shield < max_shield:
		current_shield = minf(max_shield, current_shield + shield_regen_rate * delta)
		health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func _update_missile_lock(delta: float) -> void:
	if not is_missile_mode or is_dead:
		missile_lock_target = null
		missile_lock_progress = 0.0
		locked_target_peer_id = 0
		return

	var next_target: Node3D = _find_center_lock_target()
	if not is_instance_valid(next_target):
		missile_lock_target = null
		missile_lock_progress = 0.0
		locked_target_peer_id = 0
		return
	if missile_lock_target != next_target:
		missile_lock_target = next_target
		missile_lock_progress = 0.0
	missile_lock_progress = minf(MISSILE_LOCK_TIME, missile_lock_progress + delta)
	if (
		missile_lock_progress > 0.0
		and next_target is BaseShip
		and not (next_target as BaseShip).is_dead
	):
		locked_target_peer_id = (next_target as BaseShip).owner_peer_id
	else:
		locked_target_peer_id = 0


func _find_center_lock_target() -> Node3D:
	var lock_camera: Camera3D = camera_3d
	if lock_camera == null:
		return null
	var camera_viewport: Viewport = lock_camera.get_viewport()
	if camera_viewport == null:
		return null
	var camera_transform: Transform3D = lock_camera.global_transform
	var camera_origin: Vector3 = camera_transform.origin
	var max_range_sq: float = MISSILE_LOCK_RANGE * MISSILE_LOCK_RANGE
	var screen_center: Vector2 = camera_viewport.get_visible_rect().size * 0.5
	var best_target: Node3D = null
	var best_center_error: float = INF
	var is_test_env: bool = SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT

	var candidates: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	for candidate_value: Node in candidates:
		var candidate: Node3D = candidate_value as Node3D
		if candidate == null or candidate == self or not is_instance_valid(candidate):
			continue
		if candidate is BaseShip:
			var ship_target: BaseShip = candidate as BaseShip
			if ship_target.is_dead or ship_target.flares_active:
				continue
		var target_pos: Vector3 = candidate.global_position
		var dist_sq: float = camera_origin.distance_squared_to(target_pos)
		if dist_sq <= 0.0 or dist_sq > max_range_sq:
			continue
		if is_test_env and SpawnHub.is_inside_spawn_hub(target_pos):
			continue
		if not _is_inside_missile_lock_box(candidate, lock_camera, screen_center):
			continue
		var target_screen_point: Vector2 = lock_camera.unproject_position(target_pos)
		var center_error: float = target_screen_point.distance_squared_to(screen_center)
		if center_error < best_center_error:
			best_center_error = center_error
			best_target = candidate
	return best_target


func _is_inside_missile_lock_box(
	target_node: Node3D,
	lock_camera: Camera3D,
	cached_screen_center: Vector2 = Vector2.INF
) -> bool:
	if lock_camera == null:
		return false
	var target_pos: Vector3 = target_node.global_position
	var camera_local_target: Vector3 = (
		lock_camera.global_transform.basis.inverse()
		* (target_pos - lock_camera.global_position)
	)
	if camera_local_target.z >= 0.0:
		return false
	var screen_center: Vector2 = cached_screen_center
	if screen_center == Vector2.INF:
		var lock_viewport: Viewport = lock_camera.get_viewport()
		if lock_viewport == null:
			return false
		screen_center = lock_viewport.get_visible_rect().size * 0.5
	var target_screen_point: Vector2 = lock_camera.unproject_position(target_pos)
	return (
		absf(target_screen_point.x - screen_center.x) <= MISSILE_LOCK_SCREEN_RADIUS
		and absf(target_screen_point.y - screen_center.y) <= MISSILE_LOCK_SCREEN_RADIUS
	)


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
	var propulsion_factor: float = (
		slowdown_multiplier if slowdown_timer > 0.0 else 1.0
	)

	var current_max_forward: float = max_forward_speed * (boost_multiplier if is_boosting else 1.0)
	var current_forward_accel: float = forward_acceleration * (boost_multiplier if is_boosting else 1.0)
	current_max_forward *= propulsion_factor
	current_forward_accel *= propulsion_factor
	var current_reverse_limit: float = max_forward_speed * propulsion_factor
	var current_strafe_speed: float = strafe_speed * propulsion_factor
	var current_strafe_acceleration: float = strafe_acceleration * propulsion_factor

	var forward_speed: float = velocity.dot(forward_dir)
	var right_speed: float = velocity.dot(right_dir)
	var up_speed: float = velocity.dot(up_dir)

	var drag_factor: float = exp(-linear_drag * delta)

	if not is_zero_approx(effective_throttle):
		forward_speed += effective_throttle * current_forward_accel * delta
		forward_speed = clampf(forward_speed, -current_reverse_limit, current_max_forward)
	else:
		forward_speed *= drag_factor

	if not is_zero_approx(strafe.x):
		var next_right: float = (
			right_speed + strafe.x * current_strafe_acceleration * delta
		)
		if (
			absf(right_speed) <= current_strafe_speed
			or signf(strafe.x) != signf(right_speed)
		):
			right_speed = clampf(next_right, -current_strafe_speed, current_strafe_speed)
	else:
		right_speed *= drag_factor

	if not is_zero_approx(strafe.y):
		var next_up: float = (
			up_speed + strafe.y * current_strafe_acceleration * delta
		)
		if (
			absf(up_speed) <= current_strafe_speed
			or signf(strafe.y) != signf(up_speed)
		):
			up_speed = clampf(next_up, -current_strafe_speed, current_strafe_speed)
	else:
		up_speed *= drag_factor

	velocity = forward_dir * forward_speed + right_dir * right_speed + up_dir * up_speed
	if slowdown_timer > 0.0:
		velocity = velocity.limit_length(current_max_forward)


func _handle_weapons(_delta: float) -> void:
	if not fire_primary_input:
		return
	if is_missile_mode:
		if (
			_missile_fire_timer > 0.0
			or current_missiles <= 0
			or missile_lock_progress < MISSILE_LOCK_TIME
			or not is_instance_valid(missile_lock_target)
		):
			return
		_missile_fire_timer = MISSILE_FIRE_COOLDOWN_SEC
		_launch_homing_missile(missile_lock_target)
		return
	if _fire_timer > 0.0:
		return

	_fire_timer = fire_cooldown

	var active_variant: Node3D = _get_ship_variant(selected_ship_index)
	var camera_mount_path: String = (
		"ChaseCameraMount" if use_chase_camera else "CockpitCameraMount"
	)
	var camera_mount: Marker3D = (
		active_variant.get_node_or_null(camera_mount_path) as Marker3D
		if active_variant != null
		else null
	)
	if camera_mount != null:
		camera_3d.global_transform = camera_mount.global_transform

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

	var barrier_entry: Vector3 = Vector3.INF
	if (
		_is_spawn_hub_protection_enabled()
		and not SpawnHub.is_inside_spawn_hub(global_position)
	):
		if SpawnHub.is_inside_spawn_hub(ray_origin):
			barrier_entry = ray_origin
		else:
			barrier_entry = SpawnHub.spawn_hub_entry_point(ray_origin, ray_end)
	var result: Dictionary = space_state.intersect_ray(query)
	var hit_point: Vector3 = ray_end
	var hit_success: bool = false

	var barrier_blocks_ray: bool = barrier_entry != Vector3.INF
	if barrier_blocks_ray and not result.is_empty():
		var physical_hit: Vector3 = result.position as Vector3
		barrier_blocks_ray = (
			ray_origin.distance_squared_to(barrier_entry)
			<= ray_origin.distance_squared_to(physical_hit)
		)
	if barrier_blocks_ray:
		hit_point = barrier_entry
	elif not result.is_empty():
		hit_point = result.position as Vector3
		var collider: Object = result.collider
		if collider is BaseShip:
			var hit_ship: BaseShip = collider as BaseShip
			if hit_ship != self:
				var previous_hull: float = hit_ship.current_hull
				var previous_shield: float = hit_ship.current_shield
				hit_ship.apply_damage(laser_damage, owner_peer_id, hit_point)
				hit_success = (
					hit_ship.current_hull < previous_hull
					or hit_ship.current_shield < previous_shield
				)
		elif collider != null and collider.has_method("apply_damage"):
			hit_success = true
			collider.apply_damage(laser_damage, owner_peer_id, hit_point)

	var left_origin: Vector3 = left_muzzle.global_transform.origin if left_muzzle else global_transform.origin
	var right_origin: Vector3 = right_muzzle.global_transform.origin if right_muzzle else global_transform.origin
	if multiplayer.has_multiplayer_peer():
		_spawn_tracer.rpc(left_origin, hit_point)
		_spawn_tracer.rpc(right_origin, hit_point)
		if hit_success:
			if owner_peer_id == 1:
				weapon_fired.emit(hit_point, true)
			else:
				_notify_hit_success.rpc_id(owner_peer_id, hit_point)
		else:
			weapon_fired.emit(hit_point, false)
	else:
		_spawn_tracer(left_origin, hit_point)
		_spawn_tracer(right_origin, hit_point)
		weapon_fired.emit(hit_point, hit_success)


func set_missile_mode(enabled: bool) -> void:
	if (
		multiplayer.has_multiplayer_peer()
		and not multiplayer.is_server()
		and _is_local_player
	):
		NetworkManager.submit_ship_weapon_mode.rpc_id(
			1,
			owner_peer_id,
			enabled
		)
	is_missile_mode = enabled
	_combat_state_dirty = true
	if not enabled:
		missile_lock_target = null
		missile_lock_progress = 0.0
		locked_target_peer_id = 0


func break_lock_on_target(target_node: Node3D) -> void:
	if missile_lock_target == target_node:
		missile_lock_target = null
		missile_lock_progress = 0.0
		locked_target_peer_id = 0
		_combat_state_dirty = true


func is_flare_decoy_active() -> bool:
	return flares_active


func _launch_homing_missile(target_node: Node3D) -> void:
	if current_missiles <= 0 or not _is_valid_missile_target(target_node):
		missile_lock_target = null
		missile_lock_progress = 0.0
		_combat_state_dirty = true
		return
	var camera_transform: Transform3D = camera_3d.global_transform
	var launch_position: Vector3 = global_position - global_transform.basis.z * 4.0
	var launch_direction: Vector3 = -camera_transform.basis.z
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			current_missiles -= 1
			_sync_missile_ammo.rpc(current_missiles)
			_spawn_homing_missile.rpc(
				target_node.get_path(),
				launch_position,
				launch_direction,
				owner_peer_id,
				(target_node as BaseShip).owner_peer_id if target_node is BaseShip else 0
			)
		else:
			_request_homing_missile_launch.rpc_id(1, target_node.get_path())
	else:
		current_missiles -= 1
		_spawn_homing_missile(
			target_node.get_path(),
			launch_position,
			launch_direction,
			owner_peer_id,
			(target_node as BaseShip).owner_peer_id if target_node is BaseShip else 0
		)
	missile_lock_target = null
	missile_lock_progress = 0.0
	locked_target_peer_id = 0
	_combat_state_dirty = true


func _is_valid_missile_target(target_node: Node3D) -> bool:
	if (
		not is_instance_valid(target_node)
		or not target_node.is_in_group("missile_target")
	):
		return false
	if (
		target_node == self
		or global_position.distance_squared_to(target_node.global_position) > MISSILE_LOCK_RANGE * MISSILE_LOCK_RANGE
		or (
			SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
			and SpawnHub.is_inside_spawn_hub(target_node.global_position)
		)
	):
		return false
	if target_node is BaseShip:
		var ship_target: BaseShip = target_node as BaseShip
		if ship_target.is_dead or ship_target.flares_active:
			return false
	return _is_inside_missile_lock_box(target_node, camera_3d)


@rpc("any_peer", "call_remote", "reliable")
func _request_homing_missile_launch(target_path: NodePath) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != owner_peer_id:
		return
	var target_node: Node3D = get_node_or_null(target_path) as Node3D
	if current_missiles <= 0 or not _is_valid_missile_target(target_node):
		return
	current_missiles -= 1
	_sync_missile_ammo.rpc(current_missiles)
	_spawn_homing_missile.rpc(
		target_path,
		global_position - global_transform.basis.z * 4.0,
		-camera_3d.global_transform.basis.z,
		owner_peer_id,
		(target_node as BaseShip).owner_peer_id if target_node is BaseShip else 0
	)


@rpc("any_peer", "call_local", "reliable")
func _spawn_homing_missile(
	target_path: NodePath,
	launch_position: Vector3,
	launch_direction: Vector3,
	shooter_peer_id: int,
	target_peer_id: int
) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	var target_node: Node3D = get_node_or_null(target_path) as Node3D
	if not is_instance_valid(target_node):
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		push_error("BaseShip cannot launch a missile without a current scene.")
		return
	var missile: HomingMissile = HomingMissile.new()
	missile.name = "HomingMissile"
	scene_root.add_child(missile)
	missile.configure(
		target_node,
		self,
		launch_position,
		launch_direction,
		owner_peer_id
	)
	missile.shooter_peer_id = shooter_peer_id
	missile.target_peer_id = target_peer_id


func deploy_flares() -> void:
	if multiplayer.has_multiplayer_peer():
		_deploy_flares.rpc()
	else:
		_deploy_flares()


@rpc("any_peer", "call_local", "reliable")
func _deploy_flares() -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != owner_peer_id:
			return
	if not flares_ready or is_dead:
		return
	flares_ready = false
	flare_cooldown_remaining = FLARE_RECHARGE_SEC
	flares_active = true
	_flare_visual_timer = FLARE_BURN_DURATION
	_combat_state_dirty = true
	flares_changed.emit(false, flare_cooldown_remaining)
	_spawn_flare_decoys()
	for attacker_value: Node in get_tree().get_nodes_in_group("missile_lock_source"):
		if attacker_value == self:
			continue
		if attacker_value.has_method("break_lock_on_target"):
			attacker_value.call("break_lock_on_target", self)
	for missile_value: Node in get_tree().get_nodes_in_group("homing_missile"):
		var missile: HomingMissile = missile_value as HomingMissile
		if is_instance_valid(missile):
			missile.break_tracking_for(self)


func _spawn_flare_decoys() -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		push_error("BaseShip cannot deploy flares without a current scene.")
		return
	var backward_direction: Vector3 = global_transform.basis.z
	var right_direction: Vector3 = global_transform.basis.x
	var ship_up_axis: Vector3 = global_transform.basis.y
	for side: int in [-1, 1]:
		for flare_index: int in range(3):
			var fan_angle: float = 0.24 + 0.3 * float(flare_index)
			var vertical_angle: float = (float(flare_index) - 1.0) * 0.12
			var ejection_direction: Vector3 = (
				backward_direction
				+ right_direction * float(side) * fan_angle
				+ ship_up_axis * vertical_angle
			).normalized()
			var flare: FlareDecoy = FlareDecoy.new()
			flare.name = "FlareDecoy%d%d" % [side, flare_index]
			scene_root.add_child(flare)
			flare.configure(
				global_position + backward_direction * 4.0,
				ejection_direction * 18.0
			)


func apply_missile_slowdown(
	duration: float = MISSILE_SLOW_DURATION,
	multiplier: float = MISSILE_SLOW_FACTOR
) -> void:
	if duration <= 0.0 or multiplier <= 0.0 or is_dead:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	_set_missile_slowdown(duration, multiplier)
	if multiplayer.has_multiplayer_peer():
		_sync_missile_slowdown.rpc(slowdown_timer, slowdown_multiplier)


func _set_missile_slowdown(duration: float, multiplier: float) -> void:
	slowdown_timer = maxf(slowdown_timer, duration)
	slowdown_multiplier = minf(slowdown_multiplier, clampf(multiplier, 0.0, 1.0))
	var reduced_max_speed: float = (
		max_forward_speed
		* (boost_multiplier if is_boosting else 1.0)
		* slowdown_multiplier
	)
	velocity = velocity.limit_length(reduced_max_speed)


@rpc("any_peer", "call_local", "reliable")
func _sync_missile_slowdown(duration: float, multiplier: float) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	if duration <= 0.0 or multiplier <= 0.0:
		return
	_set_missile_slowdown(duration, multiplier)


func recharge_missiles(amount: int = 1) -> void:
	if amount <= 0 or is_dead:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	current_missiles = mini(max_missiles, current_missiles + amount)
	if multiplayer.has_multiplayer_peer():
		_sync_missile_ammo.rpc(current_missiles)


@rpc("any_peer", "call_local", "reliable")
func _sync_missile_ammo(ammo_count: int) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	current_missiles = clampi(ammo_count, 0, max_missiles)


func recharge_flares() -> void:
	if is_dead or (multiplayer.has_multiplayer_peer() and not multiplayer.is_server()):
		return
	flares_ready = true
	flare_cooldown_remaining = 0.0
	_combat_state_dirty = true
	flares_changed.emit(true, 0.0)
	if multiplayer.has_multiplayer_peer():
		_sync_flare_state.rpc(true, 0.0, flares_active)


@rpc("any_peer", "call_local", "reliable")
func _sync_flare_state(
	flares_available: bool,
	cooldown_remaining: float,
	flare_active: bool
) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	flares_ready = flares_available
	flare_cooldown_remaining = maxf(0.0, cooldown_remaining)
	flares_active = flare_active
	flares_changed.emit(flares_ready, flare_cooldown_remaining)


func apply_replicated_state(
	p_transform: Transform3D,
	p_velocity: Vector3,
	p_hull: float,
	p_shield: float,
	p_is_dead: bool
) -> void:
	if _applied_variant_index != selected_ship_index:
		_apply_ship_variant(selected_ship_index)
	if not is_multiplayer_authority():
		var safe_transform: Transform3D = p_transform.orthonormalized()
		if absf(p_transform.basis.determinant()) < 0.000001:
			safe_transform.basis = global_transform.basis.orthonormalized()
		global_transform = safe_transform
		velocity = p_velocity
		var was_dead: bool = is_dead
		is_dead = p_is_dead
		if was_dead != p_is_dead:
			_set_ship_visibility(not p_is_dead)
		elif _visual_state_dirty:
			_apply_visual_visibility(not p_is_dead)
		if not _is_local_player and is_node_ready():
			if cockpit_camera_3d.current:
				cockpit_camera_3d.current = false
			if chase_camera_3d.current:
				chase_camera_3d.current = false
		var took_hull_dmg: bool = p_hull < _prev_replicated_hull - 0.01
		var took_shield_dmg: bool = p_shield < _prev_replicated_shield - 0.01
		_prev_replicated_hull = p_hull
		_prev_replicated_shield = p_shield
		var clamped_hull: float = clampf(p_hull, 0.0, max_hull)
		var clamped_shield: float = clampf(p_shield, 0.0, max_shield)
		if not is_equal_approx(current_hull, clamped_hull) or not is_equal_approx(current_shield, clamped_shield):
			current_hull = clamped_hull
			current_shield = clamped_shield
			health_changed.emit(current_hull, max_hull, current_shield, max_shield)
		if (took_hull_dmg or took_shield_dmg) and (Time.get_ticks_msec() - _last_hit_effect_time_ms) > 60:
			damage_taken.emit(took_shield_dmg, took_hull_dmg)
			if took_shield_dmg:
				_trigger_shield_flare(global_position + -global_transform.basis.z * 2.0)


@rpc("authority", "call_local", "reliable")
func _notify_hit_success(hit_point: Vector3) -> void:
	weapon_fired.emit(hit_point, true)


@rpc("authority", "call_local", "reliable")
func _spawn_tracer(start_pos: Vector3, end_pos: Vector3) -> void:
	var dist: float = start_pos.distance_to(end_pos)
	if dist <= 0.001:
		return

	if _shared_tracer_mesh == null:
		_shared_tracer_mesh = CylinderMesh.new()
		_shared_tracer_mesh.top_radius = 0.035
		_shared_tracer_mesh.bottom_radius = 0.035
		_shared_tracer_mesh.height = 1.0
		_shared_tracer_mesh.radial_segments = 8
		_shared_tracer_mesh.rings = 1

	if _shared_tracer_material == null:
		_shared_tracer_material = StandardMaterial3D.new()
		_shared_tracer_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_tracer_material.albedo_color = Color(0.2, 0.9, 1.0, 1.0)
		_shared_tracer_material.emission_enabled = true
		_shared_tracer_material.emission = Color(0.1, 0.8, 1.0, 1.0)
		_shared_tracer_material.emission_energy_multiplier = 5.0

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.mesh = _shared_tracer_mesh
	mesh_inst.material_override = _shared_tracer_material
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	get_tree().root.add_child(mesh_inst)

	var mid_pos: Vector3 = (start_pos + end_pos) * 0.5
	mesh_inst.global_transform.origin = mid_pos
	mesh_inst.look_at(end_pos, Vector3.UP)
	mesh_inst.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	mesh_inst.scale = Vector3(1.0, dist, 1.0)

	var tween: Tween = create_tween()
	tween.tween_property(mesh_inst, "scale", Vector3(0.01, dist, 0.01), 0.08)
	tween.tween_callback(mesh_inst.queue_free)


func apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void:
	if (
		is_dead
		or (
			_is_spawn_hub_protection_enabled()
			and SpawnHub.is_inside_spawn_hub(global_position)
		)
	):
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
	var shield_hit: bool = had_shield
	var hull_hit: bool = remaining_damage > 0.0
	if multiplayer.has_multiplayer_peer():
		_spawn_hit_effect.rpc(actual_hit_pos, shield_hit, hull_hit)
	else:
		_spawn_hit_effect(actual_hit_pos, shield_hit, hull_hit)

	if current_hull <= 0.0 and not is_dead:
		is_dead = true
		_dead_state_replicated = false
		_combat_state_dirty = true
		velocity = Vector3.ZERO
		_angular_velocity = Vector3.ZERO
		throttle_input = 0.0
		strafe_input = Vector2.ZERO
		rotation_input = Vector3.ZERO
		is_boosting = false
		fire_primary_input = false
		ship_destroyed.emit(self, attacker_peer_id)
		_publish_respawn_countdown(RESPAWN_DELAY_SEC)
		if multiplayer.has_multiplayer_peer():
			_spawn_explosion_effect.rpc(global_position)
			_set_ship_visibility.rpc(false)
			if (
				owner_peer_id > 0
				and (
					SettingsManager.selected_game_mode == SettingsManager.GameMode.DEATHMATCH
					or SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
				)
			):
				NetworkManager.notify_peer_ship_destroyed.rpc(owner_peer_id)
		else:
			_spawn_explosion_effect(global_position)
			_set_ship_visibility(false)

		if SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE:
			_respawn_authoritative.call_deferred(attacker_peer_id)


func recharge_shield(amount: float) -> void:
	if amount <= 0.0 or is_dead:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	current_shield = clampf(current_shield + amount, 0.0, max_shield)
	_emit_health_changed_and_sync()


func heal_hull(amount: float) -> void:
	if amount <= 0.0 or is_dead:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	current_hull = clampf(current_hull + amount, 0.0, max_hull)
	_emit_health_changed_and_sync()


func repair_hull(amount: float) -> void:
	heal_hull(amount)


@rpc("any_peer", "call_remote", "reliable")
func _request_test_damage(amount: float) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if multiplayer.has_multiplayer_peer() and owner_peer_id != sender_id:
		return
	apply_damage(amount, 0, global_position)


func _emit_health_changed_and_sync() -> void:
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_sync_gate_health.rpc(current_hull, current_shield)


@rpc("any_peer", "call_remote", "reliable")
func _sync_gate_health(hull: float, shield: float) -> void:
	if (
		not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or multiplayer.get_remote_sender_id() != 1
	):
		return
	current_hull = clampf(hull, 0.0, max_hull)
	current_shield = clampf(shield, 0.0, max_shield)
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)


@rpc("authority", "call_local", "unreliable")
func _spawn_hit_effect(hit_pos: Vector3, is_shield_hit: bool, hull_hit: bool = false) -> void:
	_last_hit_effect_time_ms = Time.get_ticks_msec()
	damage_taken.emit(is_shield_hit, hull_hit)

	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root

	# 1. Trigger spherical energy shield flare if shields absorbed damage
	if is_shield_hit:
		_trigger_shield_flare(hit_pos)

	# 2. Spawn sharp metallic spark burst on hull impacts when shields are depleted/pierced
	if hull_hit:
		_spawn_hull_sparks(hit_pos, scene_root)

	# 3. Spawn glowing impact flash sphere at hit_pos using shared mesh
	if _shared_hit_spark_mesh == null:
		_shared_hit_spark_mesh = SphereMesh.new()
		_shared_hit_spark_mesh.radius = 0.45
		_shared_hit_spark_mesh.height = 0.9
		_shared_hit_spark_mesh.radial_segments = 12
		_shared_hit_spark_mesh.rings = 6

	var spark: MeshInstance3D = MeshInstance3D.new()
	spark.mesh = _shared_hit_spark_mesh
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var spark_mat: StandardMaterial3D = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.emission_enabled = true
	if is_shield_hit and not hull_hit:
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

	# 4. Flash active variant's hull mesh material emission cleanly for 0.12s using shared flash materials
	if not visual_model:
		return

	if _shared_flash_shield_mat == null:
		_shared_flash_shield_mat = StandardMaterial3D.new()
		_shared_flash_shield_mat.albedo_color = Color(0.25, 0.88, 1.0, 1.0)
		_shared_flash_shield_mat.emission_enabled = true
		_shared_flash_shield_mat.emission = Color(0.15, 0.85, 1.0, 1.0)
		_shared_flash_shield_mat.emission_energy_multiplier = 3.5

	if _shared_flash_hull_mat == null:
		_shared_flash_hull_mat = StandardMaterial3D.new()
		_shared_flash_hull_mat.albedo_color = Color(1.0, 0.45, 0.2, 1.0)
		_shared_flash_hull_mat.emission_enabled = true
		_shared_flash_hull_mat.emission = Color(1.0, 0.3, 0.08, 1.0)
		_shared_flash_hull_mat.emission_energy_multiplier = 3.5

	var active_meshes: Array[MeshInstance3D] = _get_variant_meshes(selected_ship_index)
	if not _is_hit_flashing:
		_original_material_overrides.clear()
		for mesh_node: MeshInstance3D in active_meshes:
			_original_material_overrides[mesh_node] = mesh_node.material_override
		_is_hit_flashing = true

	var flash_mat: StandardMaterial3D = (
		_shared_flash_shield_mat
		if (is_shield_hit and not hull_hit)
		else _shared_flash_hull_mat
	)
	for mesh_node: MeshInstance3D in active_meshes:
		mesh_node.material_override = flash_mat

	if _hit_flash_tween and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_interval(0.12)
	_hit_flash_tween.tween_callback(_restore_hit_flash_materials)


func _restore_hit_flash_materials() -> void:
	for mesh_key: Variant in _original_material_overrides:
		if is_instance_valid(mesh_key):
			var mesh_node: MeshInstance3D = mesh_key as MeshInstance3D
			mesh_node.material_override = _original_material_overrides[mesh_key] as Material
	_original_material_overrides.clear()
	_is_hit_flashing = false


func _trigger_shield_flare(hit_pos: Vector3) -> void:
	if not shield_bubble or not _shield_material:
		return
	if is_dead or (visual_model and not visual_model.visible):
		return

	var local_hit: Vector3 = shield_bubble.to_local(hit_pos)
	var local_dir: Vector3 = local_hit.normalized() if local_hit.length_squared() > 0.001 else Vector3.FORWARD
	_shield_material.set_shader_parameter("hit_local_dir", local_dir)
	_shield_material.set_shader_parameter("hit_intensity", 1.0)
	shield_bubble.visible = true

	if _shield_flare_tween and _shield_flare_tween.is_valid():
		_shield_flare_tween.kill()
	_shield_flare_tween = create_tween()
	_shield_flare_tween.tween_method(
		func(val: float) -> void:
			if is_instance_valid(_shield_material):
				_shield_material.set_shader_parameter("hit_intensity", val),
		1.0,
		0.0,
		0.35
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_shield_flare_tween.tween_callback(func() -> void:
		if is_instance_valid(shield_bubble):
			shield_bubble.visible = false
	)


func _spawn_hull_sparks(hit_pos: Vector3, scene_root: Node) -> void:
	if _shared_hull_spark_grad_tex == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		grad.colors = PackedColorArray([Color(1.0, 0.96, 0.75, 1.0), Color(1.0, 0.58, 0.15, 0.95), Color(0.5, 0.12, 0.02, 0.0)])
		_shared_hull_spark_grad_tex = GradientTexture1D.new()
		_shared_hull_spark_grad_tex.gradient = grad

	if _shared_hull_spark_streak_mesh == null:
		_shared_hull_spark_streak_mesh = BoxMesh.new()
		_shared_hull_spark_streak_mesh.size = Vector3(0.045, 0.42, 0.045)
		var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
		streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		streak_mat.vertex_color_use_as_albedo = true
		streak_mat.emission_enabled = true
		streak_mat.emission = Color(1.0, 0.65, 0.2, 1.0)
		streak_mat.emission_energy_multiplier = 6.0
		_shared_hull_spark_streak_mesh.material = streak_mat

	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 26
	sparks.lifetime = 0.35

	var outward_dir: Vector3 = hit_pos - global_position
	outward_dir = outward_dir.normalized() if outward_dir.length_squared() > 0.001 else Vector3.UP

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.particle_flag_align_y = true
	proc_mat.direction = outward_dir
	proc_mat.spread = 70.0
	proc_mat.initial_velocity_min = 14.0
	proc_mat.initial_velocity_max = 32.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 3.0
	proc_mat.damping_max = 6.0
	proc_mat.scale_min = 0.5
	proc_mat.scale_max = 1.2
	proc_mat.color_ramp = _shared_hull_spark_grad_tex
	sparks.process_material = proc_mat
	sparks.draw_pass_1 = _shared_hull_spark_streak_mesh

	scene_root.add_child(sparks)
	sparks.global_position = hit_pos
	sparks.emitting = true

	var cleanup_tween: Tween = sparks.create_tween()
	cleanup_tween.tween_interval(0.55)
	cleanup_tween.tween_callback(sparks.queue_free)


@rpc("authority", "call_local", "reliable")
func _spawn_explosion_effect(pos: Vector3) -> void:
	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	_spawn_explosion_flash_and_shockwave(pos, scene_root)
	_spawn_explosion_fireball_core(pos, scene_root)
	_spawn_explosion_smoke_cloud(pos, scene_root)
	_spawn_explosion_debris_streaks(pos, scene_root)


func _spawn_explosion_flash_and_shockwave(pos: Vector3, scene_root: Node) -> void:
	# 1. Bright initial OmniLight3D flash decaying over 0.25s
	var flash_light: OmniLight3D = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.78, 0.45, 1.0)
	flash_light.light_energy = 16.0
	flash_light.omni_range = 65.0
	flash_light.omni_attenuation = 1.4
	flash_light.shadow_enabled = false
	scene_root.add_child(flash_light)
	flash_light.global_position = pos

	var light_tween: Tween = flash_light.create_tween()
	light_tween.tween_property(flash_light, "light_energy", 0.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	light_tween.tween_callback(flash_light.queue_free)

	# 2. Expanding emissive shockwave torus ring
	if _shared_explosion_ring_mesh == null:
		_shared_explosion_ring_mesh = TorusMesh.new()
		_shared_explosion_ring_mesh.inner_radius = 0.75
		_shared_explosion_ring_mesh.outer_radius = 1.0
		_shared_explosion_ring_mesh.rings = 24
		_shared_explosion_ring_mesh.ring_segments = 16

	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = _shared_explosion_ring_mesh
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.albedo_color = Color(1.0, 0.72, 0.3, 0.95)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.6, 0.15, 1.0)
	ring_mat.emission_energy_multiplier = 6.0
	ring.material_override = ring_mat

	scene_root.add_child(ring)
	ring.global_position = pos
	ring.rotation = Vector3(randf_range(-0.6, 0.6), randf_range(0.0, TAU), randf_range(-0.6, 0.6))
	ring.scale = Vector3.ONE * 0.6

	var ring_tween: Tween = ring.create_tween()
	ring_tween.set_parallel(true)
	ring_tween.tween_property(ring, "scale", Vector3.ONE * 14.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	ring_tween.tween_property(ring_mat, "albedo_color:a", 0.0, 0.45).set_ease(Tween.EASE_IN)
	ring_tween.chain().tween_callback(ring.queue_free)

	# 3. Expanding inner plasma shockwave sphere
	if _shared_explosion_sphere_mesh == null:
		_shared_explosion_sphere_mesh = SphereMesh.new()
		_shared_explosion_sphere_mesh.radius = 1.0
		_shared_explosion_sphere_mesh.height = 2.0
		_shared_explosion_sphere_mesh.radial_segments = 16
		_shared_explosion_sphere_mesh.rings = 8

	var fireball: MeshInstance3D = MeshInstance3D.new()
	fireball.mesh = _shared_explosion_sphere_mesh
	fireball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var fireball_mat: StandardMaterial3D = StandardMaterial3D.new()
	fireball_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fireball_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fireball_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fireball_mat.albedo_color = Color(1.0, 0.85, 0.5, 0.95)
	fireball_mat.emission_enabled = true
	fireball_mat.emission = Color(1.0, 0.55, 0.12, 1.0)
	fireball_mat.emission_energy_multiplier = 5.5
	fireball.material_override = fireball_mat

	scene_root.add_child(fireball)
	fireball.global_position = pos
	fireball.scale = Vector3.ONE * 0.5

	var fireball_tween: Tween = fireball.create_tween()
	fireball_tween.set_parallel(true)
	fireball_tween.tween_property(fireball, "scale", Vector3.ONE * 9.0, 0.38).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fireball_tween.tween_property(fireball_mat, "albedo_color:a", 0.0, 0.38).set_ease(Tween.EASE_IN)
	fireball_tween.chain().tween_callback(fireball.queue_free)


func _spawn_explosion_fireball_core(pos: Vector3, scene_root: Node) -> void:
	if _shared_explosion_core_grad_tex == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.96, 0.82, 1.0),
			Color(1.0, 0.55, 0.12, 0.95),
			Color(0.65, 0.14, 0.03, 0.7),
			Color(0.25, 0.04, 0.01, 0.0)
		])
		_shared_explosion_core_grad_tex = GradientTexture1D.new()
		_shared_explosion_core_grad_tex.gradient = grad

	if _shared_explosion_core_mesh == null:
		_shared_explosion_core_mesh = SphereMesh.new()
		_shared_explosion_core_mesh.radius = 0.75
		_shared_explosion_core_mesh.height = 1.5
		_shared_explosion_core_mesh.radial_segments = 8
		_shared_explosion_core_mesh.rings = 4
		var core_mat: StandardMaterial3D = StandardMaterial3D.new()
		core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_mat.vertex_color_use_as_albedo = true
		core_mat.emission_enabled = true
		core_mat.emission = Color(1.0, 0.55, 0.1, 1.0)
		core_mat.emission_energy_multiplier = 3.5
		_shared_explosion_core_mesh.material = core_mat

	var core: GPUParticles3D = GPUParticles3D.new()
	core.one_shot = true
	core.explosiveness = 0.92
	core.amount = 42
	core.lifetime = 0.65

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc_mat.emission_sphere_radius = 1.2
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 3.0
	proc_mat.initial_velocity_max = 12.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 4.0
	proc_mat.damping_max = 7.0
	proc_mat.scale_min = 1.2
	proc_mat.scale_max = 2.8
	proc_mat.color_ramp = _shared_explosion_core_grad_tex
	core.process_material = proc_mat
	core.draw_pass_1 = _shared_explosion_core_mesh

	scene_root.add_child(core)
	core.global_position = pos
	core.emitting = true

	var cleanup_tween: Tween = core.create_tween()
	cleanup_tween.tween_interval(1.0)
	cleanup_tween.tween_callback(core.queue_free)


func _spawn_explosion_smoke_cloud(pos: Vector3, scene_root: Node) -> void:
	if _shared_explosion_smoke_grad_tex == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		grad.colors = PackedColorArray([
			Color(0.22, 0.2, 0.2, 0.0),
			Color(0.14, 0.14, 0.16, 0.75),
			Color(0.05, 0.05, 0.07, 0.0)
		])
		_shared_explosion_smoke_grad_tex = GradientTexture1D.new()
		_shared_explosion_smoke_grad_tex.gradient = grad

	if _shared_explosion_smoke_mesh == null:
		_shared_explosion_smoke_mesh = SphereMesh.new()
		_shared_explosion_smoke_mesh.radius = 0.85
		_shared_explosion_smoke_mesh.height = 1.7
		_shared_explosion_smoke_mesh.radial_segments = 8
		_shared_explosion_smoke_mesh.rings = 4
		var smoke_mat: StandardMaterial3D = StandardMaterial3D.new()
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smoke_mat.vertex_color_use_as_albedo = true
		_shared_explosion_smoke_mesh.material = smoke_mat

	var smoke: GPUParticles3D = GPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.amount = 28
	smoke.lifetime = 1.8

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc_mat.emission_sphere_radius = 1.6
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 2.0
	proc_mat.initial_velocity_max = 8.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 2.5
	proc_mat.damping_max = 4.5
	proc_mat.scale_min = 1.8
	proc_mat.scale_max = 4.0
	proc_mat.color_ramp = _shared_explosion_smoke_grad_tex
	smoke.process_material = proc_mat
	smoke.draw_pass_1 = _shared_explosion_smoke_mesh

	scene_root.add_child(smoke)
	smoke.global_position = pos
	smoke.emitting = true

	var cleanup_tween: Tween = smoke.create_tween()
	cleanup_tween.tween_interval(2.1)
	cleanup_tween.tween_callback(smoke.queue_free)


func _spawn_explosion_debris_streaks(pos: Vector3, scene_root: Node) -> void:
	if _shared_explosion_debris_grad_tex == null:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		grad.colors = PackedColorArray([
			Color(1.0, 0.95, 0.72, 1.0),
			Color(1.0, 0.55, 0.15, 0.95),
			Color(0.35, 0.08, 0.02, 0.0)
		])
		_shared_explosion_debris_grad_tex = GradientTexture1D.new()
		_shared_explosion_debris_grad_tex.gradient = grad

	if _shared_explosion_debris_mesh == null:
		_shared_explosion_debris_mesh = BoxMesh.new()
		_shared_explosion_debris_mesh.size = Vector3(0.08, 0.85, 0.08)
		var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
		streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		streak_mat.vertex_color_use_as_albedo = true
		streak_mat.emission_enabled = true
		streak_mat.emission = Color(1.0, 0.65, 0.18, 1.0)
		streak_mat.emission_energy_multiplier = 6.5
		_shared_explosion_debris_mesh.material = streak_mat

	var debris: GPUParticles3D = GPUParticles3D.new()
	debris.one_shot = true
	debris.explosiveness = 1.0
	debris.amount = 55
	debris.lifetime = 0.85

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.particle_flag_align_y = true
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 24.0
	proc_mat.initial_velocity_max = 58.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 1.5
	proc_mat.damping_max = 3.0
	proc_mat.scale_min = 0.6
	proc_mat.scale_max = 1.4
	proc_mat.color_ramp = _shared_explosion_debris_grad_tex
	debris.process_material = proc_mat
	debris.draw_pass_1 = _shared_explosion_debris_mesh

	scene_root.add_child(debris)
	debris.global_position = pos
	debris.emitting = true

	var cleanup_tween: Tween = debris.create_tween()
	cleanup_tween.tween_interval(1.1)
	cleanup_tween.tween_callback(debris.queue_free)


@rpc("any_peer", "call_local", "reliable")
func _set_ship_visibility(visible_state: bool) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	is_dead = not visible_state
	_visual_state_dirty = true
	if not visible_state and _is_hit_flashing:
		if _hit_flash_tween and _hit_flash_tween.is_valid():
			_hit_flash_tween.kill()
		_restore_hit_flash_materials()
	if _shield_flare_tween and _shield_flare_tween.is_valid():
		_shield_flare_tween.kill()
	if _shield_material:
		_shield_material.set_shader_parameter("hit_intensity", 0.0)
	if shield_bubble:
		shield_bubble.visible = false
	if damage_smoke:
		damage_smoke.emitting = false
		if visible_state:
			damage_smoke.restart()
	if damage_sparks:
		damage_sparks.emitting = false
		if visible_state:
			damage_sparks.restart()
	if engine_trail and visible_state:
		engine_trail.restart()
	_apply_visual_visibility(visible_state)
	_set_combat_hitboxes_enabled(visible_state)


func _set_combat_hitboxes_enabled(enabled: bool) -> void:
	collision_layer = 2
	collision_mask = 3
	if collision_shape.disabled == (not enabled):
		return
	collision_shape.disabled = not enabled
	for child: Node in get_children():
		if child is CollisionShape3D:
			var shape_node: CollisionShape3D = child as CollisionShape3D
			if shape_node != collision_shape:
				shape_node.disabled = not enabled


func _is_spawn_hub_protection_enabled() -> bool:
	return SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT


func _publish_respawn_countdown(seconds_remaining: float) -> void:
	if multiplayer.has_multiplayer_peer():
		_sync_respawn_countdown.rpc(seconds_remaining)
	else:
		respawn_countdown_changed.emit(seconds_remaining)


@rpc("any_peer", "call_local", "reliable")
func _sync_respawn_countdown(seconds_remaining: float) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	respawn_countdown_changed.emit(maxf(0.0, seconds_remaining))


@rpc("any_peer", "call_local", "reliable")
func _sync_respawn_state(
	respawn_transform: Transform3D,
	hull: float,
	shield: float
) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	if _applied_variant_index != selected_ship_index:
		_apply_ship_variant(selected_ship_index)
	global_transform = respawn_transform
	velocity = Vector3.ZERO
	current_hull = clampf(hull, 0.0, max_hull)
	current_shield = clampf(shield, 0.0, max_shield)
	is_dead = false
	_dead_state_replicated = false
	_combat_state_dirty = true
	_visual_state_dirty = true
	_set_combat_hitboxes_enabled(true)
	flares_ready = true
	flare_cooldown_remaining = 0.0
	flares_active = false
	current_missiles = max_missiles
	slowdown_timer = 0.0
	slowdown_multiplier = 1.0
	_flare_visual_timer = 0.0
	_fire_timer = 0.0
	_missile_fire_timer = 0.0
	_shield_regen_timer = 0.0
	_collision_damage_cooldown = 0.0
	_angular_velocity = Vector3.ZERO
	throttle_input = 0.0
	strafe_input = Vector2.ZERO
	rotation_input = Vector3.ZERO
	is_boosting = false
	fire_primary_input = false
	missile_lock_target = null
	missile_lock_progress = 0.0
	locked_target_peer_id = 0
	_prev_replicated_hull = current_hull
	_prev_replicated_shield = current_shield
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)
	flares_changed.emit(true, 0.0)


func _choose_open_respawn_transform() -> Transform3D:
	if _respawn_spawn_transforms.is_empty():
		return _spawn_transform

	var first_index: int = randi_range(0, _respawn_spawn_transforms.size() - 1)
	var selected_index: int = first_index
	var fewest_occupants: int = 2147483647
	var ships: Array[Node] = get_tree().get_nodes_in_group("base_ship")
	for offset: int in range(_respawn_spawn_transforms.size()):
		var candidate_index: int = posmod(first_index + offset, _respawn_spawn_transforms.size())
		var candidate_position: Vector3 = _respawn_spawn_transforms[candidate_index].origin
		var occupants: int = 0
		for ship_value: Node in ships:
			var other_ship: BaseShip = ship_value as BaseShip
			if (
				other_ship == null
				or other_ship == self
				or not is_instance_valid(other_ship)
				or other_ship.is_dead
			):
				continue
			if other_ship.global_position.distance_squared_to(candidate_position) < 196.0:
				occupants += 1
		if occupants == 0:
			return _respawn_spawn_transforms[candidate_index]
		if occupants < fewest_occupants:
			fewest_occupants = occupants
			selected_index = candidate_index
	return _respawn_spawn_transforms[selected_index]


func _apply_visual_visibility(visible_state: bool) -> void:
	var vm: Node3D = _get_visual_model()
	if vm == null:
		return

	if not visible_state:
		vm.visible = false
		for variant_index: int in range(3):
			var variant: Node3D = _get_ship_variant(variant_index)
			if variant != null:
				variant.visible = false
		_visual_state_dirty = false
		return

	_enforce_active_variant_visibility()


func _enforce_active_variant_visibility() -> void:
	var vm: Node3D = _get_visual_model()
	if vm == null:
		return

	visible = true
	vm.visible = true
	_visual_state_dirty = false

	var idx: int = clampi(selected_ship_index, 0, 2)
	var active_variant: Node3D = null

	for i: int in range(3):
		var variant: Node3D = _get_ship_variant(i)
		if variant == null:
			continue
		var is_active: bool = (i == idx)
		variant.visible = is_active
		if is_active:
			if variant.scale.is_zero_approx() or not variant.scale.is_finite():
				variant.scale = Vector3.ONE
			active_variant = variant
			_restore_variant_render_visibility(variant)

	var is_remote: bool = (
		(multiplayer.has_multiplayer_peer() and owner_peer_id != multiplayer.get_unique_id())
		or not _is_local_player
	)
	if is_remote and active_variant != null and not _has_logged_remote_ship_vis and is_inside_tree():
		_has_logged_remote_ship_vis = true
		var mesh_count: int = _count_visible_meshes(active_variant)
		print(
			"[ShipVis] ship=%s selected=%d variant=%s visible=%s visible_meshes=%d"
			% [name, idx, active_variant.get_path(), str(active_variant.visible), mesh_count]
		)


func _count_visible_meshes(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D:
		var mesh_inst: MeshInstance3D = node as MeshInstance3D
		if mesh_inst.visible:
			count += 1
	for child: Node in node.get_children():
		count += _count_visible_meshes(child)
	return count


func _restore_variant_render_visibility(node: Node) -> void:
	if node is Node3D:
		var visual_node: Node3D = node as Node3D
		if not visual_node.visible:
			visual_node.visible = true
		if visual_node.scale.is_zero_approx() or not visual_node.scale.is_finite():
			visual_node.scale = Vector3.ONE
	if node is VisualInstance3D:
		var visual_instance: VisualInstance3D = node as VisualInstance3D
		visual_instance.layers = 1
	if node is GeometryInstance3D:
		var geometry_instance: GeometryInstance3D = node as GeometryInstance3D
		geometry_instance.ignore_occlusion_culling = true
		geometry_instance.extra_cull_margin = 4.0
	if node is MeshInstance3D:
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		mesh_instance.visible = true
		mesh_instance.layers = 1
		_ensure_mesh_readability(mesh_instance)
	for child: Node in node.get_children():
		_restore_variant_render_visibility(child)


func _ensure_mesh_readability(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	for surface_index: int in range(mesh_instance.mesh.get_surface_count()):
		var active_material: Material = mesh_instance.get_active_material(surface_index)
		if not (active_material is StandardMaterial3D):
			continue
		var source_material: StandardMaterial3D = active_material as StandardMaterial3D
		if source_material.emission_enabled:
			continue
		var visible_material: StandardMaterial3D = source_material.duplicate() as StandardMaterial3D
		if visible_material == null:
			continue
		visible_material.emission_enabled = true
		visible_material.emission = Color(0.10, 0.26, 0.42, 1.0)
		visible_material.emission_energy_multiplier = 0.55
		mesh_instance.set_surface_override_material(surface_index, visible_material)


func _respawn_authoritative(attacker_peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if _is_arena_player_ship():
		if attacker_peer_id > 0 and NetworkManager.has_method("record_kill"):
			NetworkManager.record_kill(attacker_peer_id, owner_peer_id)
		elif attacker_peer_id == 0 and NetworkManager.has_method("record_death"):
			NetworkManager.record_death(owner_peer_id)

	await get_tree().create_timer(RESPAWN_DELAY_SEC).timeout

	_complete_authoritative_respawn()


func respawn_with_ship_authoritative(ship_index: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if not is_dead:
		return
	set_selected_ship_index(ship_index)
	if _is_arena_player_ship():
		NetworkManager.record_death(owner_peer_id)
	_complete_authoritative_respawn()


func _complete_authoritative_respawn() -> void:
	if _applied_variant_index != selected_ship_index:
		_apply_ship_variant(selected_ship_index)
	reset_stats_for_archetype()
	is_dead = false
	_dead_state_replicated = false
	_combat_state_dirty = true
	_visual_state_dirty = true
	_set_combat_hitboxes_enabled(true)
	flares_ready = true
	flare_cooldown_remaining = 0.0
	flares_active = false
	current_missiles = max_missiles
	slowdown_timer = 0.0
	slowdown_multiplier = 1.0
	_flare_visual_timer = 0.0
	missile_lock_target = null
	missile_lock_progress = 0.0
	locked_target_peer_id = 0
	_shield_regen_timer = 0.0
	_fire_timer = 0.0
	_missile_fire_timer = 0.0
	_collision_damage_cooldown = 0.0
	_angular_velocity = Vector3.ZERO
	throttle_input = 0.0
	strafe_input = Vector2.ZERO
	rotation_input = Vector3.ZERO
	is_boosting = false
	fire_primary_input = false

	var respawn_transform: Transform3D = _choose_open_respawn_transform()
	global_transform = respawn_transform
	var target_position: Vector3 = Vector3.ZERO
	if is_instance_valid(_race_respawn_target):
		target_position = _race_respawn_target.global_position
	var look_direction: Vector3 = target_position - global_position
	if look_direction.length_squared() < 0.0001:
		look_direction = -global_transform.basis.z
	var ship_up_dir: Vector3 = (
		Vector3.FORWARD
		if absf(look_direction.normalized().dot(Vector3.UP)) > 0.98
		else Vector3.UP
	)
	look_at(global_position + look_direction, ship_up_dir)
	velocity = Vector3.ZERO

	_publish_respawn_countdown(0.0)
	if multiplayer.has_multiplayer_peer():
		_sync_respawn_state.rpc(global_transform, current_hull, current_shield)
		_set_ship_visibility.rpc(true)
	else:
		_set_ship_visibility(true)