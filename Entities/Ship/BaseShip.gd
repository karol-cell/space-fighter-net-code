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
const FLARE_SALVO_COUNT: int = 5
const FLARES_PER_SALVO: int = 2
const FLARE_TOTAL_COUNT: int = FLARE_SALVO_COUNT * FLARES_PER_SALVO
const FLARE_SALVO_INTERVAL_SEC: float = 0.5
const MUZZLE_FLASH_PEAK_ENERGY: float = 4.8
const MUZZLE_FLASH_DECAY_RATE: float = 68.0
const MISSILE_LOCK_TIME: float = 2.0
const MISSILE_TARGET_SWITCH_HOLD_SEC: float = 0.5
const MISSILE_LOCK_RANGE: float = 1300.0
const MISSILE_LOCK_SCREEN_RADIUS: float = 120.0
const HUD_INNER_ZONE_HEIGHT_RATIO: float = 0.21
const HUD_OUTER_ZONE_HEIGHT_RATIO: float = 0.43
const PLASMA_BOLT_PROXIMITY_RADIUS: float = 1.45
const MISSILE_FIRE_COOLDOWN_SEC: float = 1.5
const MISSILE_SLOW_DURATION: float = 5.0
const MISSILE_SLOW_FACTOR: float = 0.50
const RESPAWN_DELAY_SEC: float = 3.0
const SHIELD_OVERLOAD_BONUS_RATIO: float = 0.25
const SHIELD_OVERLOAD_DECAY_PER_SEC: float = 1.0
const SHIELD_FAST_REGEN_RATE: float = 85.0
const DUMMY_RESPAWN_DELAY_SEC: float = 4.0
const LASER_HEAT_MAX: float = 100.0
const LASER_HEAT_PER_SHOT: float = 3.2
const LASER_COOL_RATE: float = 28.0
const LASER_OVERHEAT_COOL_RATE: float = 34.0
const LASER_COOL_DELAY_SEC: float = 0.22
const LASER_OVERHEAT_PAUSE_SEC: float = 1.5
const BASTION_LASER_HEAT_MULTIPLIER: float = 0.5

static var _cached_radial_puff_tex: Texture2D = null
static var _cached_billow_puff_tex: Texture2D = null
static var _cached_rcs_quad: QuadMesh = null
static var _cached_rcs_proc_mat: ParticleProcessMaterial = null

@export_group("Linear Flight")
@export var max_forward_speed: float = 80.0
@export var boost_multiplier: float = 1.6
@export var forward_acceleration: float = 35.0
@export var strafe_speed: float = 22.0
@export var strafe_acceleration: float = 18.0
@export var linear_drag: float = 0.22
@export var lateral_drift_drag: float = 0.48
@export var overspeed_drag: float = 1.65

@export_group("Angular Flight")
@export var pitch_speed: float = 1.8
@export var yaw_speed: float = 1.5
@export var roll_speed: float = 2.2
@export var angular_drag: float = 3.0

@export_group("Health & Shields")
@export var max_hull: float = 100.0
@export var max_shield: float = 100.0
@export var shield_regen_rate: float = 3.0
@export var shield_regen_delay: float = 4.0

@export_group("Weapon System")
@export var fire_cooldown: float = 0.08
@export var laser_range: float = 780.0
@export var laser_speed: float = 650.0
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
var _lock_switch_candidate: Node3D = null
var _lock_switch_hold_timer: float = 0.0
var locked_target_peer_id: int = 0
var race_countdown_locked: bool = false
var max_missiles: int = 1
var current_missiles: int = 1
var slowdown_timer: float = 0.0
var slowdown_multiplier: float = 1.0
var flares_ready: bool = true
var flare_cooldown_remaining: float = 0.0
var flares_active: bool = false
var flares_remaining_in_magazine: int = FLARE_TOTAL_COUNT
var connected_joypads: Array[int] = []
var _respawn_spawn_transforms: Array[Transform3D] = []
var _race_respawn_target: Node3D

var current_hull: float = 100.0
var current_shield: float = 100.0
var is_dead: bool = false
var owner_peer_id: int = 1
var ship_tier: int = 1
var ship_ability_id: StringName = &"none"
var spotted_timer: float = 0.0
var ability_cooldown: float = 0.0
var current_mass_penalty: float = 0.0
var spawn_protection_timer: float = 0.0
var is_practice_dummy: bool = false
var dummy_patrol_origin: Vector3 = Vector3.ZERO
var dummy_patrol_radius: float = 0.0
var dummy_patrol_speed: float = 0.42
var dummy_patrol_phase: float = 0.0

var _angular_velocity: Vector3 = Vector3.ZERO
var laser_heat: float = 0.0
var is_laser_overheated: bool = false
var _laser_cool_delay_timer: float = 0.0
var _laser_overheat_pause_timer: float = 0.0
var _fire_timer: float = 0.0
var _missile_fire_timer: float = 0.0
var _flare_visual_timer: float = 0.0
var _flare_salvos_remaining: int = 0
var _flare_salvo_timer: float = 0.0
var _flare_salvo_index: int = 0
var _muzzle_flash_energy: float = 0.0
var _left_muzzle_light: OmniLight3D = null
var _right_muzzle_light: OmniLight3D = null
var _prev_replicated_velocity: Vector3 = Vector3.ZERO
var _remote_inferred_thrust: float = 0.0
var _remote_forward_accel: float = 0.0
var _shield_regen_timer: float = 0.0
var _shield_fast_regen_active: bool = false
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
var _base_strafe_acceleration: float = 18.0
var _base_pitch_speed: float = 1.8
var _base_yaw_speed: float = 1.5
var _base_roll_speed: float = 2.2
var _lateral_grip_multiplier: float = 1.0
var _angular_response_multiplier: float = 1.0
var _deceleration_drag_scale: float = 1.0
var _reverse_braking_acceleration: float = 35.0
var _reversal_resistance_multiplier: float = 0.78
var selected_ship_index: int = -1
var _applied_variant_index: int = -1
var _has_logged_remote_ship_vis: bool = false
var _dummy_respawn_timer: float = 0.0
var _dummy_lock_hold_timer: float = 0.0
var _dummy_lock_cooldown_timer: float = 0.0
var _hull_wake_attractor: GPUParticlesAttractorSphere3D = null
var _hull_particle_collider: GPUParticlesCollisionSphere3D = null
var _thruster_wash_attractor: GPUParticlesAttractorSphere3D = null
var _rcs_jets: Dictionary = {}
var _angular_torque_demand: Vector3 = Vector3.ZERO
var _prev_remote_basis: Basis = Basis.IDENTITY
var _remote_angular_vel: Vector3 = Vector3.ZERO
var _ribbon_points: Array[Vector3] = []
var _ribbon_ages: Array[float] = []
var _ribbon_sample_timer: float = 0.0
var _ribbon_mesh_inst: MeshInstance3D = null
var _ribbon_immediate_mesh: ImmediateMesh = null
var _ribbon_material: StandardMaterial3D = null
var _mist_trail_particles: GPUParticles3D = null
var _active_plasma_bolts: Array[Dictionary] = []

var left_muzzle: Marker3D = null
var right_muzzle: Marker3D = null
@onready var cockpit_camera_3d: Camera3D = $Camera3D
@onready var chase_camera_3d: Camera3D = $ChaseCamera3D
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var visual_model: Node3D = $VisualModel
@onready var engine_light: OmniLight3D = $VisualModel/EngineLight if has_node("VisualModel/EngineLight") else null
@onready var engine_trail: GPUParticles3D = $VisualModel/EngineTrail if has_node("VisualModel/EngineTrail") else null
@onready var boost_engine_trail: GPUParticles3D = $VisualModel/BoostEngineTrail if has_node("VisualModel/BoostEngineTrail") else null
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
	if is_practice_dummy or not _is_arena_player_ship():
		owner_peer_id = 0
		_is_local_player = false
	if not SettingsManager.settings_changed.is_connected(_on_ship_graphics_settings_changed):
		SettingsManager.settings_changed.connect(_on_ship_graphics_settings_changed)
	add_to_group("base_ship")
	add_to_group("missile_target")
	add_to_group("missile_lock_source")
	_set_combat_hitboxes_enabled(not is_dead)
	_base_max_forward_speed = max_forward_speed
	_base_forward_acceleration = forward_acceleration
	_base_strafe_acceleration = strafe_acceleration
	_base_pitch_speed = pitch_speed
	_base_yaw_speed = yaw_speed
	_base_roll_speed = roll_speed
	_spawn_transform = global_transform
	if selected_ship_index < 0:
		selected_ship_index = SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index)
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

	if engine_light:
		engine_light.shadow_enabled = false
	for trail_node: GPUParticles3D in [engine_trail, boost_engine_trail]:
		if trail_node != null:
			trail_node.visibility_aabb = AABB(
				Vector3(-1400.0, -1400.0, -1400.0),
				Vector3(2800.0, 2800.0, 2800.0)
			)
			if trail_node.process_material is ParticleProcessMaterial:
				trail_node.process_material = (
					(trail_node.process_material as ParticleProcessMaterial).duplicate()
					as ParticleProcessMaterial
				)
	_setup_interactive_trail_fields()
	_setup_rcs_thrusters()
	_configure_engine_smoke_draw_passes()
	_prev_remote_basis = global_transform.basis

	if shield_bubble:
		var base_shield_mat: Material = shield_bubble.get_active_material(0)
		if base_shield_mat is ShaderMaterial:
			_shield_material = (base_shield_mat as ShaderMaterial).duplicate() as ShaderMaterial
			shield_bubble.material_override = _shield_material
			_shield_material.set_shader_parameter("hit_intensity", 0.0)
		shield_bubble.visible = false

func _is_arena_player_ship() -> bool:
	return (
		not is_practice_dummy
		and get_parent() != null
		and get_parent().name == "Ships"
		and owner_peer_id != 0
	)


func is_spawn_protected() -> bool:
	return spawn_protection_timer > 0.01


func activate_spawn_protection(duration_sec: float) -> void:
	spawn_protection_timer = maxf(spawn_protection_timer, maxf(0.0, duration_sec))


func _is_remote_ship() -> bool:
	return multiplayer.has_multiplayer_peer() and owner_peer_id != multiplayer.get_unique_id()


func _get_visual_model() -> Node3D:
	if visual_model != null and is_instance_valid(visual_model):
		return visual_model
	visual_model = get_node_or_null("VisualModel") as Node3D
	return visual_model


func _get_ship_variant(variant_index: int) -> Node3D:
	var clamped_variant: int = clampi(
		variant_index,
		0,
		SettingsManager.VISUAL_SHIP_VARIANT_COUNT - 1
	)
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


func _configure_remote_ship_presentation() -> void:
	if not is_node_ready():
		return
	if _is_local_player:
		return

	cockpit_camera_3d.current = false
	chase_camera_3d.current = false
	_apply_visual_visibility(not is_dead)


func set_selected_ship_index(index: int) -> void:
	var prev_idx: int = selected_ship_index
	selected_ship_index = SettingsManager.clamp_ship_index(index)
	if prev_idx != selected_ship_index:
		_has_logged_remote_ship_vis = false
	if is_node_ready():
		if _applied_variant_index != selected_ship_index:
			_apply_ship_variant(selected_ship_index)
		if prev_idx != selected_ship_index:
			reset_stats_for_archetype()


@rpc("any_peer", "call_local", "reliable")
func sync_ship_selection(index: int) -> void:
	set_selected_ship_index(index)


static func get_shared_smoke_puff_texture(high_realism: bool) -> Texture2D:
	if not high_realism:
		if _cached_radial_puff_tex == null:
			var puff_grad: Gradient = Gradient.new()
			puff_grad.offsets = PackedFloat32Array([0.0, 0.35, 0.70, 1.0])
			puff_grad.colors = PackedColorArray([
				Color(1.0, 1.0, 1.0, 0.95),
				Color(0.96, 0.98, 1.0, 0.72),
				Color(0.88, 0.92, 0.98, 0.26),
				Color(0.82, 0.88, 0.95, 0.0)
			])
			var puff_tex: GradientTexture2D = GradientTexture2D.new()
			puff_tex.width = 64
			puff_tex.height = 64
			puff_tex.gradient = puff_grad
			puff_tex.fill = GradientTexture2D.FILL_RADIAL
			puff_tex.fill_from = Vector2(0.5, 0.5)
			puff_tex.fill_to = Vector2(0.5, 0.0)
			_cached_radial_puff_tex = puff_tex
		return _cached_radial_puff_tex

	if _cached_billow_puff_tex == null:
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.seed = 4077
		noise.noise_type = FastNoiseLite.TYPE_PERLIN
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
		noise.frequency = 0.055

		var tex_size: int = 80
		var img: Image = Image.create(tex_size, tex_size, true, Image.FORMAT_RGBA8)
		var inv_half: float = 2.0 / float(tex_size - 1)
		for y: int in range(tex_size):
			var ny: float = float(y) * inv_half - 1.0
			for x: int in range(tex_size):
				var nx: float = float(x) * inv_half - 1.0
				var dist: float = sqrt(nx * nx + ny * ny)
				if dist >= 1.0:
					img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
					continue
				var radial: float = pow(clampf(1.0 - dist, 0.0, 1.0), 1.38)
				var n_primary: float = noise.get_noise_2d(float(x) * 1.15, float(y) * 1.15) * 0.5 + 0.5
				var n_detail: float = noise.get_noise_2d(float(x) * 2.45 + 31.0, float(y) * 2.45 - 19.0) * 0.5 + 0.5
				var wisp: float = clampf(0.46 + 0.42 * n_primary + 0.24 * n_detail, 0.22, 1.0)
				var edge_erosion: float = smoothstep(0.04, 0.34, radial * wisp)
				var alpha: float = clampf(radial * wisp * edge_erosion * 1.18, 0.0, 0.96)
				var shade: float = lerpf(0.86, 1.04, n_primary)
				img.set_pixel(x, y, Color(shade, shade * 0.99, 1.0, alpha))
		img.generate_mipmaps()
		_cached_billow_puff_tex = ImageTexture.create_from_image(img)
	return _cached_billow_puff_tex


func _is_ultra_unified_trail_enabled() -> bool:
	return SettingsManager.quality_preset >= SettingsManager.QUALITY_PRESET_ULTRA and not is_practice_dummy


func _on_ship_graphics_settings_changed() -> void:
	if not SettingsManager.rcs_thrusters_enabled:
		_stop_all_rcs_jets()
	_configure_engine_smoke_draw_passes()
	_refresh_interactive_field_states()


func _setup_interactive_trail_fields() -> void:
	if is_practice_dummy:
		return
	if _hull_wake_attractor == null:
		_hull_wake_attractor = GPUParticlesAttractorSphere3D.new()
		_hull_wake_attractor.name = "HullSmokeWakeRepulsor"
		_hull_wake_attractor.radius = 8.6
		_hull_wake_attractor.attenuation = 1.35
		_hull_wake_attractor.strength = -24.0
		_hull_wake_attractor.directionality = 0.0
		add_child(_hull_wake_attractor)

	if _hull_particle_collider == null:
		_hull_particle_collider = GPUParticlesCollisionSphere3D.new()
		_hull_particle_collider.name = "HullSmokeCollider"
		_hull_particle_collider.radius = 3.1
		add_child(_hull_particle_collider)

	if _thruster_wash_attractor == null:
		_thruster_wash_attractor = GPUParticlesAttractorSphere3D.new()
		_thruster_wash_attractor.name = "ThrusterExhaustWashField"
		_thruster_wash_attractor.radius = 12.5
		_thruster_wash_attractor.attenuation = 1.25
		_thruster_wash_attractor.strength = 0.0
		_thruster_wash_attractor.directionality = 0.0
		add_child(_thruster_wash_attractor)

	_refresh_interactive_field_states()


func _refresh_interactive_field_states() -> void:
	var interactive_on: bool = SettingsManager.are_interactive_trail_physics_enabled() and not is_dead and not is_practice_dummy
	var high_realism: bool = SettingsManager.is_high_realism_particles_enabled() and not is_dead and not is_practice_dummy
	if is_instance_valid(_hull_wake_attractor):
		_hull_wake_attractor.visible = interactive_on
	if is_instance_valid(_thruster_wash_attractor):
		_thruster_wash_attractor.visible = interactive_on
	if is_instance_valid(_hull_particle_collider):
		_hull_particle_collider.visible = high_realism


func _setup_rcs_thrusters() -> void:
	if is_practice_dummy or not _rcs_jets.is_empty():
		return
	if _cached_rcs_quad == null:
		var rcs_mat: StandardMaterial3D = StandardMaterial3D.new()
		rcs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rcs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rcs_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rcs_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		rcs_mat.vertex_color_use_as_albedo = true
		rcs_mat.albedo_color = Color(0.85, 0.96, 1.0, 0.85)
		rcs_mat.albedo_texture = get_shared_smoke_puff_texture(false)
		rcs_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		rcs_mat.billboard_keep_scale = true
		_cached_rcs_quad = QuadMesh.new()
		_cached_rcs_quad.size = Vector2(0.32, 0.32)
		_cached_rcs_quad.material = rcs_mat

	if _cached_rcs_proc_mat == null:
		var rcs_grad: Gradient = Gradient.new()
		rcs_grad.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
		rcs_grad.colors = PackedColorArray([
			Color(0.82, 0.98, 1.0, 0.92),
			Color(0.55, 0.90, 1.0, 0.58),
			Color(0.40, 0.75, 0.96, 0.22),
			Color(0.32, 0.62, 0.90, 0.0)
		])
		var rcs_ramp: GradientTexture1D = GradientTexture1D.new()
		rcs_ramp.gradient = rcs_grad

		var rcs_curve: Curve = Curve.new()
		rcs_curve.add_point(Vector2(0.0, 0.28))
		rcs_curve.add_point(Vector2(0.4, 0.72))
		rcs_curve.add_point(Vector2(1.0, 1.0))
		var rcs_curve_tex: CurveTexture = CurveTexture.new()
		rcs_curve_tex.curve = rcs_curve

		var pmat: ParticleProcessMaterial = ParticleProcessMaterial.new()
		pmat.direction = Vector3(0.0, 0.0, 1.0)
		pmat.spread = 11.0
		pmat.initial_velocity_min = 9.5
		pmat.initial_velocity_max = 16.5
		pmat.gravity = Vector3.ZERO
		pmat.damping_min = 12.0
		pmat.damping_max = 18.0
		pmat.scale_min = 0.55
		pmat.scale_max = 1.15
		pmat.scale_curve = rcs_curve_tex
		pmat.color_ramp = rcs_ramp
		pmat.attractor_interaction_enabled = false
		_cached_rcs_proc_mat = pmat

	var rcs_specs: Dictionary = {
		"nose_up": [Vector3(0.0, 0.36, -2.45), Vector3.UP],
		"nose_down": [Vector3(0.0, -0.32, -2.45), Vector3.DOWN],
		"tail_up": [Vector3(0.0, 0.34, 1.85), Vector3.UP],
		"tail_down": [Vector3(0.0, -0.30, 1.85), Vector3.DOWN],
		"nose_left": [Vector3(-0.48, 0.02, -2.35), Vector3.LEFT],
		"nose_right": [Vector3(0.48, 0.02, -2.35), Vector3.RIGHT],
		"tail_left": [Vector3(-0.55, 0.02, 1.75), Vector3.LEFT],
		"tail_right": [Vector3(0.55, 0.02, 1.75), Vector3.RIGHT],
		"wing_l_up": [Vector3(-2.35, 0.12, 0.30), Vector3.UP],
		"wing_l_down": [Vector3(-2.35, -0.10, 0.30), Vector3.DOWN],
		"wing_r_up": [Vector3(2.35, 0.12, 0.30), Vector3.UP],
		"wing_r_down": [Vector3(2.35, -0.10, 0.30), Vector3.DOWN],
		"retro_left": [Vector3(-0.72, 0.04, -2.15), Vector3.FORWARD],
		"retro_right": [Vector3(0.72, 0.04, -2.15), Vector3.FORWARD]
	}

	var rcs_root: Node3D = Node3D.new()
	rcs_root.name = "RCSThrusterArray"
	add_child(rcs_root)

	for jet_key: String in rcs_specs.keys():
		var spec: Array = rcs_specs[jet_key]
		var pos: Vector3 = spec[0] as Vector3
		var jet_dir: Vector3 = (spec[1] as Vector3).normalized()
		var jet: GPUParticles3D = GPUParticles3D.new()
		jet.name = "RCS_" + jet_key
		jet.amount = 26
		jet.lifetime = 0.17
		jet.local_coords = false
		jet.emitting = false
		jet.visibility_aabb = AABB(Vector3(-40.0, -40.0, -40.0), Vector3(80.0, 80.0, 80.0))
		jet.process_material = _cached_rcs_proc_mat
		jet.draw_pass_1 = _cached_rcs_quad
		rcs_root.add_child(jet)
		# ParticleProcessMaterial emits along local +Z, so align local +Z with jet_dir (meaning local -Z = -jet_dir)
		var up_vec: Vector3 = Vector3.FORWARD if absf(jet_dir.dot(Vector3.UP)) > 0.95 else Vector3.UP
		jet.transform = Transform3D(Basis.looking_at(-jet_dir, up_vec), pos)
		_rcs_jets[jet_key] = jet


func _set_rcs_jet_emitting(jet_key: String, active: bool) -> void:
	var jet: GPUParticles3D = _rcs_jets.get(jet_key) as GPUParticles3D
	if jet != null and jet.emitting != active:
		jet.emitting = active


func _stop_all_rcs_jets() -> void:
	for jet_val: Variant in _rcs_jets.values():
		var jet: GPUParticles3D = jet_val as GPUParticles3D
		if jet != null:
			jet.emitting = false


func _update_rcs_thrusters(delta: float, is_remote_replica: bool) -> void:
	if _rcs_jets.is_empty():
		return
	if not SettingsManager.rcs_thrusters_enabled:
		_stop_all_rcs_jets()
		return
	if is_dead or is_practice_dummy or (visual_model and not visual_model.visible):
		_stop_all_rcs_jets()
		return

	var pitch_torque: float = _angular_torque_demand.x
	var yaw_torque: float = _angular_torque_demand.y
	var roll_torque: float = _angular_torque_demand.z
	var strafe_cmd: Vector2 = strafe_input
	var reverse_cmd: float = maxf(0.0, -throttle_input)

	if is_remote_replica:
		var cur_basis: Basis = global_transform.basis.orthonormalized()
		var delta_basis: Basis = _prev_remote_basis.inverse() * cur_basis
		_prev_remote_basis = cur_basis
		var euler_step: Vector3 = delta_basis.get_euler() / maxf(delta, 0.004)
		var est_ang_accel: Vector3 = (euler_step - _remote_angular_vel) * 12.0
		_remote_angular_vel = _remote_angular_vel.lerp(euler_step, clampf(10.0 * delta, 0.0, 1.0))
		pitch_torque = euler_step.x * 0.55 + est_ang_accel.x * 0.08
		yaw_torque = euler_step.y * 0.55 + est_ang_accel.y * 0.08
		roll_torque = euler_step.z * 0.55 + est_ang_accel.z * 0.08
		var local_vel: Vector3 = cur_basis.inverse() * velocity
		strafe_cmd = Vector2(
			clampf(local_vel.x / 18.0, -1.0, 1.0),
			clampf(local_vel.y / 18.0, -1.0, 1.0)
		)
		reverse_cmd = 1.0 if (_remote_forward_accel < -12.0 and local_vel.z < 5.0) else 0.0

	var rot_thresh: float = 0.16
	var str_thresh: float = 0.22
	var rcs_budget: float = clampf(SettingsManager.get_particle_budget_multiplier() * 1.15, 0.45, 1.0)
	for jet_val: Variant in _rcs_jets.values():
		var j_node: GPUParticles3D = jet_val as GPUParticles3D
		if j_node != null:
			j_node.amount_ratio = rcs_budget

	# Pitch (+X local rotates nose UP -> NoseUp fires on negative pitch_torque, NoseDown + TailUp fire on positive pitch_torque)
	_set_rcs_jet_emitting("nose_down", pitch_torque > rot_thresh or strafe_cmd.y > str_thresh)
	_set_rcs_jet_emitting("tail_up", pitch_torque > rot_thresh or strafe_cmd.y < -str_thresh)
	_set_rcs_jet_emitting("nose_up", pitch_torque < -rot_thresh or strafe_cmd.y < -str_thresh)
	_set_rcs_jet_emitting("tail_down", pitch_torque < -rot_thresh or strafe_cmd.y > str_thresh)

	# Yaw (+Y local rotates nose LEFT -> NoseRight + TailLeft fire on positive yaw_torque)
	_set_rcs_jet_emitting("nose_right", yaw_torque > rot_thresh or strafe_cmd.x < -str_thresh)
	_set_rcs_jet_emitting("tail_left", yaw_torque > rot_thresh or strafe_cmd.x > str_thresh)
	_set_rcs_jet_emitting("nose_left", yaw_torque < -rot_thresh or strafe_cmd.x > str_thresh)
	_set_rcs_jet_emitting("tail_right", yaw_torque < -rot_thresh or strafe_cmd.x < -str_thresh)

	# Roll (coupled opposing wingtip jets)
	_set_rcs_jet_emitting("wing_l_down", roll_torque > rot_thresh)
	_set_rcs_jet_emitting("wing_r_up", roll_torque > rot_thresh)
	_set_rcs_jet_emitting("wing_l_up", roll_torque < -rot_thresh)
	_set_rcs_jet_emitting("wing_r_down", roll_torque < -rot_thresh)

	# Forward-facing retro jets when braking / reversing
	var retro_active: bool = reverse_cmd > 0.25
	_set_rcs_jet_emitting("retro_left", retro_active)
	_set_rcs_jet_emitting("retro_right", retro_active)


func _configure_engine_smoke_draw_passes() -> void:
	if engine_trail == null and boost_engine_trail == null:
		return
	var is_potato: bool = SettingsManager.is_potato_particles_enabled()
	var is_ultra: bool = _is_ultra_unified_trail_enabled()
	var high_realism: bool = SettingsManager.is_high_realism_particles_enabled()
	var interactive_on: bool = SettingsManager.are_interactive_trail_physics_enabled()

	_ensure_ribbon_trail_node()
	_ensure_mist_trail_node()

	var smoke_mat: StandardMaterial3D = StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.albedo_texture = get_shared_smoke_puff_texture(high_realism or is_ultra)
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.particles_anim_h_frames = 1
	smoke_mat.particles_anim_v_frames = 1
	smoke_mat.particles_anim_loop = false
	smoke_mat.proximity_fade_enabled = true
	smoke_mat.proximity_fade_distance = 1.4
	smoke_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	smoke_mat.distance_fade_min_distance = 1.8
	smoke_mat.distance_fade_max_distance = 5.0

	if is_ultra:
		# ULTRA: unified shaded smoke ribbon + cohesive shadow-receiving plume clouds
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		smoke_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		smoke_mat.roughness = 0.96
		smoke_mat.backlight_enabled = true
		smoke_mat.backlight = Color(0.45, 0.56, 0.68, 1.0)
		smoke_mat.emission_enabled = false
		smoke_mat.albedo_color = Color(0.96, 1.02, 1.08, 0.72)
	elif high_realism:
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		smoke_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		smoke_mat.roughness = 0.94
		smoke_mat.backlight_enabled = true
		smoke_mat.backlight = Color(0.56, 0.64, 0.74, 1.0)
		smoke_mat.emission_enabled = true
		smoke_mat.emission = Color(0.20, 0.25, 0.32, 1.0)
		smoke_mat.emission_energy_multiplier = 0.42
		smoke_mat.albedo_color = Color(1.12, 1.16, 1.22, 0.92)
	else:
		# POTATO / MEDIUM: keep existing puff look (fast, zero shadow-map overhead)
		smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke_mat.albedo_color = Color(1.10, 1.13, 1.18, 1.0)

	if engine_trail != null:
		var normal_quad: QuadMesh = QuadMesh.new()
		normal_quad.size = Vector2(2.15, 2.15) if is_ultra else Vector2(1.6, 1.6)
		normal_quad.material = smoke_mat
		engine_trail.draw_pass_1 = normal_quad
		engine_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_ultra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var n_proc: ParticleProcessMaterial = engine_trail.process_material as ParticleProcessMaterial
		if n_proc != null:
			n_proc.attractor_interaction_enabled = interactive_on
			n_proc.turbulence_enabled = high_realism or is_ultra
			if is_ultra:
				n_proc.turbulence_noise_strength = 1.6
				n_proc.turbulence_noise_scale = 3.8
				n_proc.turbulence_influence_min = 0.02
				n_proc.turbulence_influence_max = 0.14
				n_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
				n_proc.collision_friction = 0.08
				n_proc.collision_bounce = 0.22
			elif high_realism:
				n_proc.turbulence_noise_strength = 2.2
				n_proc.turbulence_noise_scale = 4.8
				n_proc.turbulence_influence_min = 0.03
				n_proc.turbulence_influence_max = 0.18
				n_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
				n_proc.collision_friction = 0.04
				n_proc.collision_bounce = 0.32
			else:
				n_proc.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED

	if boost_engine_trail != null:
		var boost_quad: QuadMesh = QuadMesh.new()
		boost_quad.size = Vector2(2.9, 2.9) if is_ultra else Vector2(2.2, 2.2)
		boost_quad.material = smoke_mat
		boost_engine_trail.draw_pass_1 = boost_quad
		boost_engine_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_ultra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b_proc: ParticleProcessMaterial = boost_engine_trail.process_material as ParticleProcessMaterial
		if b_proc != null:
			b_proc.attractor_interaction_enabled = interactive_on
			b_proc.turbulence_enabled = high_realism or is_ultra
			if is_ultra:
				b_proc.turbulence_noise_strength = 2.1
				b_proc.turbulence_noise_scale = 4.2
				b_proc.turbulence_influence_min = 0.03
				b_proc.turbulence_influence_max = 0.18
				b_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
				b_proc.collision_friction = 0.08
				b_proc.collision_bounce = 0.28
			elif high_realism:
				b_proc.turbulence_noise_strength = 3.1
				b_proc.turbulence_noise_scale = 5.6
				b_proc.turbulence_influence_min = 0.04
				b_proc.turbulence_influence_max = 0.24
				b_proc.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
				b_proc.collision_friction = 0.04
				b_proc.collision_bounce = 0.38
			else:
				b_proc.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED

	if is_instance_valid(_mist_trail_particles):
		var show_mist: bool = (not is_potato) and (not is_practice_dummy)
		_mist_trail_particles.visible = show_mist
		_mist_trail_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if is_ultra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(_ribbon_mesh_inst):
		_ribbon_mesh_inst.visible = is_ultra
		_ribbon_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if is_ultra else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ensure_mist_trail_node() -> void:
	if is_practice_dummy or _mist_trail_particles != null:
		return
	var mist_grad: Gradient = Gradient.new()
	mist_grad.offsets = PackedFloat32Array([0.0, 0.15, 0.55, 1.0])
	mist_grad.colors = PackedColorArray([
		Color(0.75, 0.90, 1.0, 0.24),
		Color(0.68, 0.78, 0.90, 0.18),
		Color(0.50, 0.58, 0.68, 0.08),
		Color(0.35, 0.42, 0.50, 0.0)
	])
	var mist_tex: GradientTexture1D = GradientTexture1D.new()
	mist_tex.gradient = mist_grad

	var mist_curve: Curve = Curve.new()
	mist_curve.add_point(Vector2(0.0, 0.22))
	mist_curve.add_point(Vector2(0.35, 0.68))
	mist_curve.add_point(Vector2(1.0, 1.0))
	var mist_curve_tex: CurveTexture = CurveTexture.new()
	mist_curve_tex.curve = mist_curve

	var m_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	m_proc.angle_min = -180.0
	m_proc.angle_max = 180.0
	m_proc.direction = Vector3(0.0, 0.0, 1.0)
	m_proc.spread = 14.0
	m_proc.initial_velocity_min = 3.5
	m_proc.initial_velocity_max = 9.0
	m_proc.angular_velocity_min = -14.0
	m_proc.angular_velocity_max = 14.0
	m_proc.gravity = Vector3.ZERO
	m_proc.damping_min = 3.5
	m_proc.damping_max = 6.0
	m_proc.scale_min = 1.6
	m_proc.scale_max = 3.4
	m_proc.scale_curve = mist_curve_tex
	m_proc.color_ramp = mist_tex
	m_proc.attractor_interaction_enabled = true

	var m_mat: StandardMaterial3D = StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_mat.vertex_color_use_as_albedo = true
	m_mat.albedo_texture = get_shared_smoke_puff_texture(true)
	m_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_mat.billboard_keep_scale = true
	m_mat.proximity_fade_enabled = true
	m_mat.proximity_fade_distance = 1.8
	m_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m_mat.distance_fade_min_distance = 2.2
	m_mat.distance_fade_max_distance = 6.0

	var m_quad: QuadMesh = QuadMesh.new()
	m_quad.size = Vector2(3.6, 3.6)
	m_quad.material = m_mat

	_mist_trail_particles = GPUParticles3D.new()
	_mist_trail_particles.name = "EngineMistCloud"
	_mist_trail_particles.amount = 360
	_mist_trail_particles.lifetime = 9.0
	_mist_trail_particles.local_coords = false
	_mist_trail_particles.emitting = false
	_mist_trail_particles.visibility_aabb = AABB(Vector3(-1400.0, -1400.0, -1400.0), Vector3(2800.0, 2800.0, 2800.0))
	_mist_trail_particles.process_material = m_proc
	_mist_trail_particles.draw_pass_1 = m_quad
	add_child(_mist_trail_particles)


func _ensure_ribbon_trail_node() -> void:
	if is_practice_dummy or _ribbon_mesh_inst != null:
		return
	var scene_root: Node = get_tree().current_scene if get_tree() != null and get_tree().current_scene != null else get_parent()
	if scene_root == null:
		return
	_ribbon_immediate_mesh = ImmediateMesh.new()
	_ribbon_material = StandardMaterial3D.new()
	_ribbon_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_ribbon_material.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	_ribbon_material.roughness = 0.92
	_ribbon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ribbon_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ribbon_material.vertex_color_use_as_albedo = true
	_ribbon_material.albedo_texture = get_shared_smoke_puff_texture(true)
	_ribbon_material.backlight_enabled = true
	_ribbon_material.backlight = Color(0.42, 0.56, 0.70, 1.0)
	_ribbon_material.proximity_fade_enabled = true
	_ribbon_material.proximity_fade_distance = 1.6

	_ribbon_mesh_inst = MeshInstance3D.new()
	_ribbon_mesh_inst.name = "UnifiedSmokeRibbon_%d" % get_instance_id()
	_ribbon_mesh_inst.mesh = _ribbon_immediate_mesh
	_ribbon_mesh_inst.material_override = _ribbon_material
	_ribbon_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	scene_root.add_child(_ribbon_mesh_inst)


func _apply_ribbon_density_repulsion(delta: float, cell_size: float = 4.2, repulsion_strength: float = 18.0) -> void:
	var n: int = _ribbon_points.size()
	if n < 4:
		return
	var max_samples: int = mini(n, 72)
	var start_idx: int = maxi(0, n - max_samples)
	var grid: Dictionary = {}
	var inv_cell: float = 1.0 / maxf(cell_size, 0.5)
	for i: int in range(start_idx, n):
		var p: Vector3 = _ribbon_points[i]
		var key: Vector3i = Vector3i(floori(p.x * inv_cell), floori(p.y * inv_cell), floori(p.z * inv_cell))
		var bucket: Array = grid.get(key, [])
		bucket.append(i)
		grid[key] = bucket

	var r_sq: float = cell_size * cell_size
	for i: int in range(start_idx, n):
		var pi: Vector3 = _ribbon_points[i]
		var key: Vector3i = Vector3i(floori(pi.x * inv_cell), floori(pi.y * inv_cell), floori(pi.z * inv_cell))
		var push: Vector3 = Vector3.ZERO
		var checks: int = 0
		for dx: int in range(-1, 2):
			for dy: int in range(-1, 2):
				for dz: int in range(-1, 2):
					var nkey: Vector3i = Vector3i(key.x + dx, key.y + dy, key.z + dz)
					if not grid.has(nkey):
						continue
					var bucket: Array = grid[nkey]
					for j_val: Variant in bucket:
						var j: int = int(j_val)
						if j == i:
							continue
						var diff: Vector3 = pi - _ribbon_points[j]
						var d2: float = diff.length_squared()
						if d2 > 0.001 and d2 < r_sq:
							var d: float = sqrt(d2)
							push += (diff / d) * (1.0 - d / cell_size)
						checks += 1
						if checks >= 14:
							break
					if checks >= 14:
						break
			if checks >= 14:
				break
		if push.length_squared() > 0.0001:
			_ribbon_points[i] = pi + push.limit_length(cell_size) * repulsion_strength * delta


func _update_unified_smoke_ribbon(delta: float, is_emitting: bool, boosting_now: bool, current_spd: float) -> void:
	if not _is_ultra_unified_trail_enabled() or is_dead:
		_ribbon_points.clear()
		_ribbon_ages.clear()
		if is_instance_valid(_ribbon_immediate_mesh):
			_ribbon_immediate_mesh.clear_surfaces()
		if is_instance_valid(_ribbon_mesh_inst):
			_ribbon_mesh_inst.visible = false
		return

	_ensure_ribbon_trail_node()
	if not is_instance_valid(_ribbon_mesh_inst) or not is_instance_valid(_ribbon_immediate_mesh):
		return
	_ribbon_mesh_inst.visible = true

	var max_age: float = 23.0 if boosting_now else 16.0
	var nozzle_pos: Vector3 = (
		engine_thruster.global_position
		if is_instance_valid(engine_thruster)
		else (global_position + global_transform.basis.z * 2.1)
	)

	_apply_ribbon_density_repulsion(delta, 4.4 if boosting_now else 3.6, 22.0 if boosting_now else 12.0)
	# Age existing ribbon nodes and naturally advect them with ship wake/reverse-thrust physics
	var ship_pos: Vector3 = global_position
	var wake_radius: float = 11.5
	var signed_fwd: float = velocity.dot(-global_transform.basis.z)
	var reverse_push_dir: Vector3 = global_transform.basis.z * maxf(0.0, -signed_fwd) * 0.35

	var i: int = 0
	while i < _ribbon_points.size():
		_ribbon_ages[i] = float(_ribbon_ages[i]) + delta
		if float(_ribbon_ages[i]) > max_age:
			_ribbon_points.remove_at(i)
			_ribbon_ages.remove_at(i)
			continue
		var pt: Vector3 = _ribbon_points[i]
		# Natural physics interaction: hull displaces ribbon outward & reverse thrust builds a cloud behind
		var offset: Vector3 = pt - ship_pos
		var dist: float = offset.length()
		if dist < wake_radius and dist > 0.05:
			var push_strength: float = (1.0 - dist / wake_radius) * (18.0 + current_spd * 0.35) * delta
			pt += (offset / dist) * push_strength
		if reverse_push_dir.length_squared() > 0.01 and dist < 24.0:
			pt += reverse_push_dir * delta
		_ribbon_points[i] = pt
		i += 1

	_ribbon_sample_timer -= delta
	if is_emitting and _ribbon_sample_timer <= 0.0:
		_ribbon_sample_timer = 0.045
		var should_append: bool = _ribbon_points.is_empty() or _ribbon_points[_ribbon_points.size() - 1].distance_to(nozzle_pos) > 0.85
		if should_append:
			_ribbon_points.append(nozzle_pos)
			_ribbon_ages.append(0.0)
			if _ribbon_points.size() > 140:
				_ribbon_points.remove_at(0)
				_ribbon_ages.remove_at(0)

	_ribbon_immediate_mesh.clear_surfaces()
	if _ribbon_points.size() < 2:
		return

	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() != null else null
	var cam_pos: Vector3 = cam.global_position if cam != null else (ship_pos + Vector3(0.0, 6.0, 18.0))

	_ribbon_immediate_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _ribbon_material)
	for idx: int in range(_ribbon_points.size()):
		var p: Vector3 = _ribbon_points[idx]
		var age: float = float(_ribbon_ages[idx])
		var t_age: float = clampf(age / max_age, 0.0, 1.0)
		var seg_dir: Vector3
		if idx == 0:
			seg_dir = (_ribbon_points[1] - p).normalized()
		elif idx == _ribbon_points.size() - 1:
			seg_dir = (p - _ribbon_points[idx - 1]).normalized()
		else:
			seg_dir = (_ribbon_points[idx + 1] - _ribbon_points[idx - 1]).normalized()
		if seg_dir.length_squared() < 0.0001:
			seg_dir = global_transform.basis.z

		var to_cam: Vector3 = (cam_pos - p).normalized()
		var side_vec: Vector3 = seg_dir.cross(to_cam).normalized()
		if side_vec.length_squared() < 0.0001:
			side_vec = global_transform.basis.x

		var base_half_w: float = (1.35 if boosting_now else 0.72)
		var disperse_curve: float = pow(t_age, 0.52)
		var half_w: float = lerpf(base_half_w, base_half_w * (7.2 if boosting_now else 4.8), disperse_curve)
		var fade_out: float = 1.0 if t_age <= 0.5 else pow(maxf(0.0, 1.0 - ((t_age - 0.5) / 0.5)), 2.2)
		var alpha: float = fade_out * (0.62 if boosting_now else 0.28)
		var tint: Color = Color(0.76, 0.94, 1.0, alpha) if boosting_now else Color(0.68, 0.76, 0.86, alpha)
		tint = tint.lerp(Color(0.46, 0.54, 0.64, alpha), clampf(t_age * 1.4, 0.0, 1.0))

		var left_v: Vector3 = p - side_vec * half_w
		var right_v: Vector3 = p + side_vec * half_w
		var u_coord: float = float(idx) / float(maxi(1, _ribbon_points.size() - 1))

		_ribbon_immediate_mesh.surface_set_color(tint)
		_ribbon_immediate_mesh.surface_set_normal(to_cam)
		_ribbon_immediate_mesh.surface_set_uv(Vector2(u_coord, 0.0))
		_ribbon_immediate_mesh.surface_add_vertex(left_v)

		_ribbon_immediate_mesh.surface_set_color(tint)
		_ribbon_immediate_mesh.surface_set_normal(to_cam)
		_ribbon_immediate_mesh.surface_set_uv(Vector2(u_coord, 1.0))
		_ribbon_immediate_mesh.surface_add_vertex(right_v)
	_ribbon_immediate_mesh.surface_end()

func _apply_ship_variant(index: int) -> void:
	selected_ship_index = SettingsManager.clamp_ship_index(index)
	_applied_variant_index = selected_ship_index
	var archetype: ShipArchetype = SettingsManager.get_ship_archetype(selected_ship_index)
	var visual_variant_index: int = SettingsManager.get_ship_visual_variant_index(selected_ship_index)
	ship_tier = archetype.tier
	ship_ability_id = archetype.ability_id
	max_forward_speed = _base_max_forward_speed * archetype.speed_multiplier
	forward_acceleration = _base_forward_acceleration * archetype.acceleration_multiplier
	_reverse_braking_acceleration = _base_forward_acceleration * archetype.deceleration_multiplier
	_deceleration_drag_scale = clampf(archetype.deceleration_multiplier / 1.05, 0.45, 1.0)
	_reversal_resistance_multiplier = archetype.reversal_resistance_multiplier
	strafe_acceleration = _base_strafe_acceleration * archetype.lateral_grip_multiplier
	pitch_speed = _base_pitch_speed * archetype.turn_multiplier
	yaw_speed = _base_yaw_speed * archetype.turn_multiplier
	roll_speed = _base_roll_speed * archetype.turn_multiplier
	_lateral_grip_multiplier = archetype.lateral_grip_multiplier
	_angular_response_multiplier = archetype.angular_response_multiplier
	max_hull = archetype.max_hull
	max_shield = archetype.max_shield
	max_missiles = archetype.max_missiles

	var active_variant: Node3D = null
	for variant_index: int in range(SettingsManager.VISUAL_SHIP_VARIANT_COUNT):
		var variant: Node3D = _get_ship_variant(variant_index)
		if variant == null:
			push_error("Missing ship variant container: ShipVariant%d" % variant_index)
			return
		variant.visible = variant_index == visual_variant_index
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
		push_error("ShipVariant%d is missing a required Marker3D mount." % visual_variant_index)
		return

	_configure_remote_ship_presentation()
	cockpit_camera_3d.global_transform = camera_mount.global_transform
	chase_camera_3d.global_transform = chase_mount.global_transform
	_update_camera_mode()
	_attach_effect_to_mount(engine_trail, thruster_mount)
	_attach_effect_to_mount(boost_engine_trail, thruster_mount)
	_attach_effect_to_mount(_mist_trail_particles, thruster_mount)
	_attach_effect_to_mount(engine_light, thruster_mount)
	_attach_effect_to_mount(engine_thruster, thruster_mount)
	if is_instance_valid(_thruster_wash_attractor):
		_thruster_wash_attractor.position = thruster_mount.position + Vector3(0.0, 0.0, -1.8)
	if engine_thruster:
		engine_thruster.rotation_degrees.x = 90.0
	_ensure_muzzle_flash_lights()
	_attach_effect_to_mount(_left_muzzle_light, left_muzzle)
	_attach_effect_to_mount(_right_muzzle_light, right_muzzle)


func get_max_overloaded_shield() -> float:
	return max_shield * (1.0 + SHIELD_OVERLOAD_BONUS_RATIO)


func is_shield_overloaded() -> bool:
	return current_shield > max_shield + 0.01


func reset_stats_for_archetype() -> void:
	current_hull = max_hull
	current_shield = max_shield
	laser_heat = 0.0
	is_laser_overheated = false
	_laser_cool_delay_timer = 0.0
	_laser_overheat_pause_timer = 0.0
	_shield_fast_regen_active = false
	current_missiles = max_missiles
	_prev_replicated_hull = current_hull
	_prev_replicated_shield = current_shield
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func _attach_effect_to_mount(effect: Node3D, mount: Marker3D) -> void:
	if effect == null or mount == null:
		return
	if effect.get_parent() == null:
		mount.add_child(effect)
	elif effect.get_parent() != mount:
		effect.reparent(mount, false)
	effect.transform = Transform3D.IDENTITY


func _ensure_muzzle_flash_lights() -> void:
	if _left_muzzle_light == null or not is_instance_valid(_left_muzzle_light):
		_left_muzzle_light = _create_muzzle_omni_light("LeftMuzzleLight")
	if _right_muzzle_light == null or not is_instance_valid(_right_muzzle_light):
		_right_muzzle_light = _create_muzzle_omni_light("RightMuzzleLight")


func _create_muzzle_omni_light(light_name: String) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = light_name
	light.light_color = Color(0.22, 0.90, 1.0)
	light.light_energy = 0.0
	light.omni_range = 14.5
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.visible = false
	return light


func _trigger_muzzle_flash() -> void:
	if is_dead:
		return
	_ensure_muzzle_flash_lights()
	_muzzle_flash_energy = MUZZLE_FLASH_PEAK_ENERGY
	if is_instance_valid(_left_muzzle_light):
		_left_muzzle_light.light_energy = _muzzle_flash_energy
		_left_muzzle_light.visible = true
	if is_instance_valid(_right_muzzle_light):
		_right_muzzle_light.light_energy = _muzzle_flash_energy
		_right_muzzle_light.visible = true


func _update_weapon_lights(delta: float) -> void:
	if is_dead or _muzzle_flash_energy <= 0.001:
		_muzzle_flash_energy = 0.0
		if is_instance_valid(_left_muzzle_light):
			_left_muzzle_light.light_energy = 0.0
			_left_muzzle_light.visible = false
		if is_instance_valid(_right_muzzle_light):
			_right_muzzle_light.light_energy = 0.0
			_right_muzzle_light.visible = false
		return

	_muzzle_flash_energy = maxf(0.0, _muzzle_flash_energy - MUZZLE_FLASH_DECAY_RATE * delta)
	var active: bool = _muzzle_flash_energy > 0.01
	if is_instance_valid(_left_muzzle_light):
		_left_muzzle_light.light_energy = _muzzle_flash_energy
		_left_muzzle_light.visible = active
	if is_instance_valid(_right_muzzle_light):
		_right_muzzle_light.light_energy = _muzzle_flash_energy
		_right_muzzle_light.visible = active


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


func _build_detailed_visual_model() -> void:
	var hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.48, 0.58, 0.68, 1.0)
	hull_mat.metallic = 0.78
	hull_mat.roughness = 0.28

	var dark_hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	dark_hull_mat.albedo_color = Color(0.09, 0.13, 0.18, 1.0)
	dark_hull_mat.metallic = 0.82
	dark_hull_mat.roughness = 0.22

	var canopy_mat: StandardMaterial3D = StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.025, 0.16, 0.28, 0.92)
	canopy_mat.metallic = 0.42
	canopy_mat.roughness = 0.08
	canopy_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var fuselage: MeshInstance3D = $VisualModel/Fuselage
	var fuselage_mesh: SphereMesh = SphereMesh.new()
	fuselage_mesh.radius = 0.72
	fuselage_mesh.height = 4.8
	fuselage_mesh.radial_segments = 64
	fuselage_mesh.rings = 32
	fuselage.mesh = fuselage_mesh
	fuselage.material_override = hull_mat
	fuselage.scale = Vector3(0.82, 0.64, 1.0)

	var nose: MeshInstance3D = $VisualModel/NoseCone
	var nose_mesh: CylinderMesh = nose.mesh as CylinderMesh
	if nose_mesh:
		nose_mesh.radial_segments = 64
		nose_mesh.rings = 32
	nose.material_override = hull_mat

	var cockpit: MeshInstance3D = $VisualModel/Cockpit
	var canopy_mesh: SphereMesh = SphereMesh.new()
	canopy_mesh.radius = 0.62
	canopy_mesh.height = 1.55
	canopy_mesh.radial_segments = 48
	canopy_mesh.rings = 24
	cockpit.mesh = canopy_mesh
	cockpit.material_override = canopy_mat
	cockpit.scale = Vector3(0.82, 0.42, 1.0)

	var left_wing: MeshInstance3D = $VisualModel/LeftWing
	var right_wing: MeshInstance3D = $VisualModel/RightWing
	left_wing.mesh = _build_sculpted_wing(-1.0)
	right_wing.mesh = _build_sculpted_wing(1.0)
	left_wing.material_override = hull_mat
	right_wing.material_override = hull_mat

	var thruster_mesh: CylinderMesh = engine_thruster.mesh as CylinderMesh
	if thruster_mesh:
		thruster_mesh.radial_segments = 64
		thruster_mesh.rings = 24

	_add_engine_nacelle(Vector3(-0.82, -0.08, 1.55), -1.0, hull_mat, dark_hull_mat)
	_add_engine_nacelle(Vector3(0.82, -0.08, 1.55), 1.0, hull_mat, dark_hull_mat)
	_add_hull_trim(hull_mat)
	_add_navigation_lights()


func _build_sculpted_wing(side: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root_x: float = side * 0.42
	var tip_x: float = side * 3.55
	var mid_x: float = side * 2.25
	var upper: float = 0.12
	var lower: float = -0.12
	var a: Vector3 = Vector3(root_x, upper, -0.95)
	var b: Vector3 = Vector3(root_x, upper, 1.55)
	var c: Vector3 = Vector3(mid_x, upper, 1.28)
	var d: Vector3 = Vector3(tip_x, upper, 0.55)
	var e: Vector3 = Vector3(tip_x, upper, -0.18)
	var f: Vector3 = Vector3(root_x, lower, -0.95)
	var g: Vector3 = Vector3(root_x, lower, 1.55)
	var h: Vector3 = Vector3(mid_x, lower, 1.28)
	var i: Vector3 = Vector3(tip_x, lower, 0.55)
	var j: Vector3 = Vector3(tip_x, lower, -0.18)
	var top_points: Array[Vector3] = [a, b, c, d, e]
	var bottom_points: Array[Vector3] = [j, i, h, g, f]
	for index: int in range(top_points.size() - 1):
		_add_quad(st, top_points[index], top_points[index + 1], bottom_points[index + 1], bottom_points[index])
	_add_quad(st, a, f, g, b)
	_add_quad(st, e, j, i, d)
	st.generate_normals()
	return st.commit()


func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex: Vector3 in [a, b, c, a, c, d]:
		st.set_normal((vertex - Vector3.ZERO).normalized())
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(vertex)


func _add_engine_nacelle(
	nacelle_pos: Vector3,
	side: float,
	hull_mat: StandardMaterial3D,
	dark_mat: StandardMaterial3D
) -> void:
	var nacelle: MeshInstance3D = MeshInstance3D.new()
	nacelle.name = "EngineNacelle%s" % ("L" if side < 0.0 else "R")
	var nacelle_mesh: CylinderMesh = CylinderMesh.new()
	nacelle_mesh.top_radius = 0.44
	nacelle_mesh.bottom_radius = 0.34
	nacelle_mesh.height = 1.55
	nacelle_mesh.radial_segments = 64
	nacelle_mesh.rings = 24
	nacelle.mesh = nacelle_mesh
	nacelle.material_override = hull_mat
	nacelle.transform = Transform3D.IDENTITY
	nacelle.position = nacelle_pos
	nacelle.rotation_degrees.x = 90.0
	visual_model.add_child(nacelle)

	var nozzle: MeshInstance3D = MeshInstance3D.new()
	nozzle.name = "ThrusterCone%s" % ("L" if side < 0.0 else "R")
	var nozzle_mesh: CylinderMesh = CylinderMesh.new()
	nozzle_mesh.top_radius = 0.12
	nozzle_mesh.bottom_radius = 0.38
	nozzle_mesh.height = 0.62
	nozzle_mesh.radial_segments = 64
	nozzle_mesh.rings = 24
	nozzle.mesh = nozzle_mesh
	nozzle.material_override = dark_mat
	nozzle.position = nacelle_pos + Vector3(0.0, 0.0, 1.0)
	nozzle.rotation_degrees.x = 90.0
	visual_model.add_child(nozzle)


func _add_hull_trim(_hull_mat: StandardMaterial3D) -> void:
	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.16, 0.78, 0.96, 1.0)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(0.16, 0.78, 0.96, 1.0)
	trim_mat.emission_energy_multiplier = 3.0
	for side: float in [-1.0, 1.0]:
		var trim: MeshInstance3D = MeshInstance3D.new()
		trim.name = "HullTrim"
		var strip: BoxMesh = BoxMesh.new()
		strip.size = Vector3(0.12, 0.08, 2.25)
		trim.mesh = strip
		trim.material_override = trim_mat
		trim.position = Vector3(side * 0.72, -0.18, 0.15)
		visual_model.add_child(trim)


func _add_navigation_lights() -> void:
	var nav_colors: Array[Color] = [Color(1.0, 0.12, 0.08), Color(0.12, 0.55, 1.0)]
	for index: int in range(2):
		var light_mesh: MeshInstance3D = MeshInstance3D.new()
		light_mesh.name = "NavigationLight"
		var sphere: SphereMesh = SphereMesh.new()
		sphere.radius = 0.12
		sphere.height = 0.24
		sphere.radial_segments = 24
		sphere.rings = 12
		light_mesh.mesh = sphere
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = nav_colors[index]
		mat.emission_enabled = true
		mat.emission = nav_colors[index]
		mat.emission_energy_multiplier = 6.0
		light_mesh.material_override = mat
		light_mesh.position = Vector3(-3.35 if index == 0 else 3.35, 0.05, 0.55)
		visual_model.add_child(light_mesh)


func set_as_local_player(is_local: bool) -> void:
	var has_local_ownership: bool = (
		not multiplayer.has_multiplayer_peer()
		or owner_peer_id == multiplayer.get_unique_id()
	)
	_is_local_player = is_local and has_local_ownership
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


func _physics_process(delta: float) -> void:
	if is_practice_dummy:
		_process_practice_dummy(delta)
		return

	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_set_combat_hitboxes_enabled(not is_dead)
	if not is_dead and is_node_ready():
		var vm: Node3D = _get_visual_model()
		if not visible or (vm != null and not vm.visible):
			_enforce_active_variant_visibility()

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		if spawn_protection_timer > 0.0:
			spawn_protection_timer = maxf(0.0, spawn_protection_timer - delta)
		if not is_dead:
			_update_flare_burst_sequence(delta)
		else:
			_cancel_flare_burst()
		_update_spawn_protection_visual()
		_update_weapon_lights(delta)
		_update_engine_vfx(delta)
		_update_rcs_thrusters(delta, true)
		_update_damage_vfx()
		return

	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		_step_active_plasma_bolts(delta)

	if is_dead:
		_cancel_flare_burst()
		_stop_all_rcs_jets()
		_refresh_interactive_field_states()
		_replicate_authoritative_state()
		_update_spawn_protection_visual()
		_update_weapon_lights(delta)
		_update_engine_vfx(delta)
		_update_damage_vfx()
		return

	if multiplayer.has_multiplayer_peer():
		if is_multiplayer_authority():
			_update_timers(delta)
			_update_missile_lock(delta)
			if not race_countdown_locked:
				_apply_rotation(delta)
				_apply_thrust_and_inertia(delta)
				_handle_weapons(delta)
			else:
				_angular_torque_demand = Vector3.ZERO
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
			_angular_torque_demand = Vector3.ZERO
			rotation_input = Vector3.ZERO
			throttle_input = 0.0
			strafe_input = Vector2.ZERO
			is_boosting = false
			fire_primary_input = false
		var pre_slide_velocity: Vector3 = velocity
		move_and_slide()
		_check_collisions(delta, pre_slide_velocity)

	_update_spawn_protection_visual()
	_update_weapon_lights(delta)
	_update_engine_vfx(delta)
	_update_rcs_thrusters(delta, false)
	_update_damage_vfx()


func _process_practice_dummy(delta: float) -> void:
	if is_dead:
		_clear_missile_lock_state()
		if SettingsManager.test_dummy_auto_respawn:
			_dummy_respawn_timer -= delta
			if _dummy_respawn_timer <= 0.0:
				reset_stats_for_archetype()
				is_dead = false
				global_transform = _spawn_transform
				velocity = Vector3.ZERO
				_set_ship_visibility(true)
		_update_engine_vfx(delta)
		_update_damage_vfx()
		return

	_set_combat_hitboxes_enabled(true)
	if _shield_regen_timer > 0.0:
		_shield_regen_timer = maxf(0.0, _shield_regen_timer - delta)
	elif current_shield < max_shield:
		current_shield = minf(max_shield, current_shield + shield_regen_rate * delta)

	if dummy_patrol_radius > 0.5:
		dummy_patrol_phase += dummy_patrol_speed * delta
		var next_pos: Vector3 = dummy_patrol_origin + Vector3(
			cos(dummy_patrol_phase) * dummy_patrol_radius,
			sin(dummy_patrol_phase * 2.0) * (dummy_patrol_radius * 0.24),
			sin(dummy_patrol_phase) * dummy_patrol_radius
		)
		var move_vec: Vector3 = next_pos - global_position
		if delta > 0.0001:
			velocity = move_vec / delta
		if move_vec.length_squared() > 0.0001:
			var dir: Vector3 = move_vec.normalized()
			var up_v: Vector3 = Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
			global_transform = Transform3D(Basis.looking_at(dir, up_v), next_pos)
		throttle_input = 0.55
	else:
		velocity = Vector3.ZERO
		throttle_input = 0.0

	_update_practice_dummy_rwr_simulation(delta)
	_update_weapon_lights(delta)
	_update_engine_vfx(delta)
	_update_damage_vfx()


func _update_practice_dummy_rwr_simulation(delta: float) -> void:
	if (
		SettingsManager.selected_game_mode != SettingsManager.GameMode.TEST_ENVIRONMENT
		or not SettingsManager.test_lock_turret_enabled
	):
		_clear_missile_lock_state()
		return

	if _dummy_lock_cooldown_timer > 0.0:
		_dummy_lock_cooldown_timer = maxf(0.0, _dummy_lock_cooldown_timer - delta)
		_clear_missile_lock_state()
		return

	var player_ship: BaseShip = null
	for node_val: Node in get_tree().get_nodes_in_group("base_ship"):
		if node_val is BaseShip:
			var cand: BaseShip = node_val as BaseShip
			if cand != self and not cand.is_practice_dummy and not cand.is_dead:
				player_ship = cand
				break

	if (
		player_ship == null
		or player_ship.flares_active
		or player_ship.is_spawn_protected()
		or SpawnHub.is_inside_spawn_hub(player_ship.global_position)
	):
		_clear_missile_lock_state()
		return

	var engage_range: float = 320.0
	var my_dist_sq: float = global_position.distance_squared_to(player_ship.global_position)
	if my_dist_sq > engage_range * engage_range:
		_clear_missile_lock_state()
		return

	# Tylko najblizszy manekin w skrzydle aktywnie namierza gracza, aby nie nakladac 3 sygnalow naraz
	for other_val: Node in get_tree().get_nodes_in_group("base_ship"):
		if other_val is BaseShip:
			var other: BaseShip = other_val as BaseShip
			if other != self and other.is_practice_dummy and not other.is_dead and other._dummy_lock_cooldown_timer <= 0.0:
				if other.global_position.distance_squared_to(player_ship.global_position) < my_dist_sq - 0.5:
					_clear_missile_lock_state()
					return

	if missile_lock_target != player_ship:
		missile_lock_target = player_ship
		missile_lock_progress = 0.0
		_dummy_lock_hold_timer = 2.6

	locked_target_peer_id = player_ship.owner_peer_id
	if missile_lock_progress < MISSILE_LOCK_TIME:
		missile_lock_progress = minf(MISSILE_LOCK_TIME, missile_lock_progress + delta)
	else:
		_dummy_lock_hold_timer -= delta
		if _dummy_lock_hold_timer <= 0.0:
			_clear_missile_lock_state()
			_dummy_lock_cooldown_timer = 3.5


func _update_spawn_protection_visual() -> void:
	if not shield_bubble or not _shield_material:
		return
	if is_dead or (visual_model and not visual_model.visible):
		return
	if _shield_flare_tween != null and _shield_flare_tween.is_running():
		return
	if spawn_protection_timer > 0.01:
		var pulse: float = 0.26 + 0.16 * absf(sin(float(Time.get_ticks_msec()) * 0.009))
		_shield_material.set_shader_parameter("hit_local_dir", Vector3.FORWARD)
		_shield_material.set_shader_parameter("hit_intensity", pulse)
		shield_bubble.visible = true
	else:
		_shield_material.set_shader_parameter("hit_intensity", 0.0)
		shield_bubble.visible = false

func _exit_tree() -> void:
	if is_instance_valid(_ribbon_mesh_inst):
		_ribbon_mesh_inst.queue_free()
		_ribbon_mesh_inst = null


func _on_joy_connection_changed(_device_id: int, _connected: bool) -> void:
	_refresh_connected_joypads()


func _refresh_connected_joypads() -> void:
	connected_joypads = Input.get_connected_joypads()


func _replicate_authoritative_state() -> void:
	if not _is_arena_player_ship():
		return
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _is_remote_ship() and not is_dead:
		_configure_remote_ship_presentation()
	NetworkManager.replicate_ship_state(
		self,
		global_transform,
		velocity,
		current_hull,
		current_shield,
		is_dead
	)
	for peer_id_value: Variant in NetworkManager.active_arena_peers.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1:
			continue
		_replicate_combat_state.rpc_id(
			peer_id,
			is_missile_mode,
			missile_lock_target.get_path() if is_instance_valid(missile_lock_target) else NodePath(""),
			missile_lock_progress,
			locked_target_peer_id,
			flares_ready,
			flare_cooldown_remaining,
			flares_active,
			spawn_protection_timer,
			laser_heat,
			is_laser_overheated
		)


func _update_damage_vfx() -> void:
	if is_dead or (visual_model and not visual_model.visible):
		if damage_smoke:
			damage_smoke.emitting = false
		if damage_sparks:
			damage_sparks.emitting = false
		return

	var hull_ratio: float = clampf(current_hull / maxf(max_hull, 1.0), 0.0, 1.0)
	var particle_budget: float = SettingsManager.get_particle_budget_multiplier()
	var is_potato: bool = SettingsManager.is_potato_particles_enabled()
	if hull_ratio <= 0.65:
		var severity: float = clampf((0.65 - hull_ratio) / 0.65, 0.0, 1.0)
		var smoke_ratio: float = lerpf(0.32, 1.0, pow(severity, 0.72))
		if is_potato:
			smoke_ratio *= 0.60
		if damage_smoke:
			damage_smoke.emitting = true
			damage_smoke.amount_ratio = clampf(smoke_ratio * particle_budget, 0.08, 1.0)
			var smoke_proc: ParticleProcessMaterial = damage_smoke.process_material as ParticleProcessMaterial
			if smoke_proc != null:
				var scale_boost: float = lerpf(1.0, 2.35, severity)
				smoke_proc.scale_min = 0.75 * scale_boost
				smoke_proc.scale_max = 1.95 * scale_boost
				smoke_proc.color = Color(0.72, 0.70, 0.70, 1.0).lerp(Color(0.14, 0.12, 0.12, 1.0), severity)
		if damage_sparks:
			var show_sparks: bool = hull_ratio <= 0.50
			damage_sparks.emitting = show_sparks
			if show_sparks:
				damage_sparks.amount_ratio = clampf(lerpf(0.3, 1.0, severity) * particle_budget, 0.05, 1.0)
	else:
		if damage_smoke:
			damage_smoke.emitting = false
		if damage_sparks:
			damage_sparks.emitting = false


func _update_engine_vfx(delta: float) -> void:
	if is_dead or (visual_model and not visual_model.visible):
		if engine_light:
			engine_light.visible = false
		if engine_trail:
			engine_trail.emitting = false
		if boost_engine_trail:
			boost_engine_trail.emitting = false
		if engine_thruster:
			engine_thruster.visible = false
		return

	var is_remote_replica: bool = (
		multiplayer.has_multiplayer_peer()
		and not multiplayer.is_server()
		and not _is_local_player
	)
	var forward_throttle: float = maxf(0.0, throttle_input)
	var reverse_throttle: float = maxf(0.0, -throttle_input)
	var boosting_now: bool = is_boosting

	if is_remote_replica:
		forward_throttle = clampf(_remote_inferred_thrust, 0.0, 1.0)
		var fwd_speed: float = velocity.dot(-global_transform.basis.z)
		boosting_now = (
			_remote_inferred_thrust > 1.08
			or (fwd_speed > max_forward_speed * 1.06 and _remote_forward_accel >= -4.0)
		)

	var thrust_drive: float = 0.0
	if boosting_now:
		thrust_drive = boost_multiplier
	elif forward_throttle > 0.01:
		thrust_drive = forward_throttle
	elif reverse_throttle > 0.01:
		thrust_drive = reverse_throttle * 0.35

	var is_accelerating: bool = thrust_drive > 0.02
	var normalized_thrust: float = clampf(thrust_drive / maxf(boost_multiplier, 1.0), 0.0, 1.0)
	var lerp_rate: float = 13.0 if is_accelerating else 8.0

	if engine_light:
		engine_light.visible = true
		engine_light.shadow_enabled = false
		var target_energy: float = 0.16
		var target_range: float = 5.2
		var target_color: Color = Color(0.18, 0.72, 1.0)
		if boosting_now:
			target_energy = 6.4
			target_range = 24.0
			target_color = Color(0.46, 0.95, 1.0)
		elif forward_throttle > 0.01:
			target_energy = lerpf(0.32, 3.85, forward_throttle)
			target_range = lerpf(6.0, 16.5, forward_throttle)
			target_color = Color(0.24, 0.86, 1.0)
		elif reverse_throttle > 0.01:
			target_energy = lerpf(0.22, 1.35, reverse_throttle)
			target_range = lerpf(5.5, 9.5, reverse_throttle)
			target_color = Color(0.20, 0.78, 1.0)
		var blend: float = clampf(lerp_rate * delta, 0.0, 1.0)
		engine_light.light_energy = lerpf(engine_light.light_energy, target_energy, blend)
		engine_light.omni_range = lerpf(engine_light.omni_range, target_range, blend)
		engine_light.light_color = engine_light.light_color.lerp(target_color, blend)

	if engine_thruster:
		engine_thruster.visible = true
		var target_scale: float = (
			0.46
			if not is_accelerating
			else lerpf(0.64, 1.18, normalized_thrust)
		)
		engine_thruster.scale = engine_thruster.scale.lerp(
			Vector3.ONE * target_scale,
			clampf(lerp_rate * delta, 0.0, 1.0)
		)

	var current_spd: float = velocity.length()
	var signed_fwd_speed: float = velocity.dot(-global_transform.basis.z)
	var reverse_slip_speed: float = maxf(0.0, -signed_fwd_speed)
	var particle_budget: float = SettingsManager.get_particle_budget_multiplier()

	var interactive_on: bool = SettingsManager.are_interactive_trail_physics_enabled() and not is_practice_dummy
	if is_instance_valid(_hull_wake_attractor):
		_hull_wake_attractor.visible = interactive_on
		if interactive_on:
			_hull_wake_attractor.strength = -lerpf(14.0, 118.0, clampf(current_spd / 125.0, 0.0, 1.0))
			_hull_wake_attractor.radius = lerpf(7.2, 10.4, clampf(current_spd / 125.0, 0.0, 1.0))

	if is_instance_valid(_thruster_wash_attractor):
		_thruster_wash_attractor.visible = interactive_on and is_accelerating
		if interactive_on and is_accelerating:
			var wash_power: float = 82.0 if boosting_now else lerpf(18.0, 44.0, forward_throttle)
			_thruster_wash_attractor.strength = -wash_power
			_thruster_wash_attractor.radius = 14.5 if boosting_now else 10.5

	# When flying backwards while thrusting/boosting, match exhaust velocity to reverse slip so a cloud builds behind the ship and wraps around the hull
	var reversing_into_plume: bool = reverse_slip_speed > 2.5 and (boosting_now or forward_throttle > 0.05)

	var sharp_turn_slip: float = get_drift_speed()
	var piling_up_smoke: bool = reversing_into_plume or (boosting_now and sharp_turn_slip > 18.0)

	if is_instance_valid(_hull_wake_attractor) and interactive_on:
		_hull_wake_attractor.strength = -lerpf(22.0, 155.0, clampf(current_spd / 110.0, 0.0, 1.0))
		_hull_wake_attractor.radius = lerpf(8.5, 13.0, clampf(current_spd / 110.0, 0.0, 1.0))

	if is_instance_valid(_thruster_wash_attractor) and interactive_on and is_accelerating:
		var wash_power: float = 115.0 if boosting_now else lerpf(26.0, 56.0, forward_throttle)
		_thruster_wash_attractor.strength = -wash_power
		_thruster_wash_attractor.radius = 16.5 if boosting_now else 12.0

	if engine_trail:
		engine_trail.amount_ratio = particle_budget * (0.42 if not boosting_now else 0.22)
		engine_trail.emitting = (not boosting_now) and (is_accelerating or current_spd > 8.0)
		var proc_mat: ParticleProcessMaterial = engine_trail.process_material as ParticleProcessMaterial
		if proc_mat:
			if piling_up_smoke:
				proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				proc_mat.emission_sphere_radius = 1.15
				proc_mat.spread = 32.0
				proc_mat.damping_min = 1.8
				proc_mat.damping_max = 3.6
				proc_mat.initial_velocity_min = reverse_slip_speed * 0.72 + 4.5
				proc_mat.initial_velocity_max = reverse_slip_speed * 1.10 + 9.5
			else:
				proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
				proc_mat.spread = 15.0
				proc_mat.damping_min = 7.8
				proc_mat.damping_max = 12.5
				proc_mat.initial_velocity_min = lerpf(2.2, 6.5, clampf(forward_throttle, 0.0, 1.0))
				proc_mat.initial_velocity_max = proc_mat.initial_velocity_min * 1.35

	if boost_engine_trail:
		boost_engine_trail.amount_ratio = particle_budget * (1.25 if _is_ultra_unified_trail_enabled() else 1.0)
		boost_engine_trail.emitting = boosting_now
		var b_proc: ParticleProcessMaterial = boost_engine_trail.process_material as ParticleProcessMaterial
		if b_proc:
			if piling_up_smoke:
				b_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
				b_proc.emission_sphere_radius = 1.45
				b_proc.spread = 38.0
				b_proc.damping_min = 2.0
				b_proc.damping_max = 4.2
				b_proc.initial_velocity_min = reverse_slip_speed * 0.75 + 6.5
				b_proc.initial_velocity_max = reverse_slip_speed * 1.15 + 14.0
			else:
				b_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINT
				b_proc.spread = 18.0
				b_proc.damping_min = 5.5
				b_proc.damping_max = 9.5
				b_proc.initial_velocity_min = 10.0
				b_proc.initial_velocity_max = 21.0

	if is_instance_valid(_mist_trail_particles):
		var show_mist: bool = (not SettingsManager.is_potato_particles_enabled()) and not is_practice_dummy
		_mist_trail_particles.visible = show_mist
		_mist_trail_particles.amount_ratio = particle_budget
		_mist_trail_particles.emitting = show_mist and (boosting_now or is_accelerating or current_spd > 4.0)

	_update_unified_smoke_ribbon(delta, is_accelerating or current_spd > 3.5, boosting_now, current_spd)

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
	p_flares_active: bool,
	p_spawn_protection_timer: float = 0.0,
	p_laser_heat: float = 0.0,
	p_laser_overheated: bool = false
) -> void:
	if is_multiplayer_authority():
		return
	is_missile_mode = p_missile_mode
	laser_heat = clampf(p_laser_heat, 0.0, LASER_HEAT_MAX)
	is_laser_overheated = p_laser_overheated
	missile_lock_target = (
		get_node_or_null(p_lock_target_path) as Node3D
		if not p_lock_target_path.is_empty()
		else null
	)
	missile_lock_progress = clampf(p_lock_progress, 0.0, MISSILE_LOCK_TIME)
	locked_target_peer_id = p_locked_target_peer_id
	spawn_protection_timer = maxf(0.0, p_spawn_protection_timer)
	if _flare_salvos_remaining <= 0:
		var flare_readiness_changed: bool = flares_ready != p_flares_ready
		flares_ready = p_flares_ready
		flare_cooldown_remaining = maxf(0.0, p_flare_cooldown_remaining)
		flares_active = p_flares_active
		if flares_ready:
			flares_remaining_in_magazine = FLARE_TOTAL_COUNT
		if flare_readiness_changed:
			flares_changed.emit(flares_ready, flare_cooldown_remaining)
	else:
		if not p_flares_ready:
			flare_cooldown_remaining = maxf(0.0, p_flare_cooldown_remaining)

func _update_timers(delta: float) -> void:
	if spawn_protection_timer > 0.0:
		spawn_protection_timer = maxf(0.0, spawn_protection_timer - delta)
	if spotted_timer > 0.0:
		spotted_timer = maxf(0.0, spotted_timer - delta)
	if ability_cooldown > 0.0:
		ability_cooldown = maxf(0.0, ability_cooldown - delta)
	if slowdown_timer > 0.0:
		slowdown_timer = maxf(0.0, slowdown_timer - delta)
		if slowdown_timer <= 0.0:
			slowdown_multiplier = 1.0
	if _fire_timer > 0.0:
		_fire_timer = maxf(0.0, _fire_timer - delta)
	if is_laser_overheated:
		if _laser_overheat_pause_timer > 0.0:
			_laser_overheat_pause_timer = maxf(0.0, _laser_overheat_pause_timer - delta)
		else:
			laser_heat = maxf(0.0, laser_heat - LASER_OVERHEAT_COOL_RATE * delta)
			if laser_heat <= 0.001:
				laser_heat = 0.0
				is_laser_overheated = false
	elif laser_heat > 0.0:
		if _laser_cool_delay_timer > 0.0:
			_laser_cool_delay_timer = maxf(0.0, _laser_cool_delay_timer - delta)
		else:
			laser_heat = maxf(0.0, laser_heat - LASER_COOL_RATE * delta)
	if _missile_fire_timer > 0.0:
		_missile_fire_timer = maxf(0.0, _missile_fire_timer - delta)
	_update_flare_burst_sequence(delta)
	if not flares_ready:
		flare_cooldown_remaining = maxf(0.0, flare_cooldown_remaining - delta)
		if flare_cooldown_remaining <= 0.0:
			flares_ready = true
			flares_remaining_in_magazine = FLARE_TOTAL_COUNT
			flares_changed.emit(true, 0.0)
	if _flare_visual_timer > 0.0:
		_flare_visual_timer = maxf(0.0, _flare_visual_timer - delta)
		if _flare_visual_timer <= 0.0 and _flare_salvos_remaining <= 0:
			flares_active = false

	if current_shield > max_shield:
		_shield_fast_regen_active = false
		current_shield = maxf(max_shield, current_shield - SHIELD_OVERLOAD_DECAY_PER_SEC * delta)
		health_changed.emit(current_hull, max_hull, current_shield, max_shield)
	elif _shield_fast_regen_active:
		current_shield = minf(max_shield, current_shield + SHIELD_FAST_REGEN_RATE * delta)
		if current_shield >= max_shield - 0.001:
			current_shield = max_shield
			_shield_fast_regen_active = false
		health_changed.emit(current_hull, max_hull, current_shield, max_shield)
	elif _shield_regen_timer > 0.0:
		_shield_regen_timer = maxf(0.0, _shield_regen_timer - delta)
	elif current_shield < max_shield:
		current_shield = minf(max_shield, current_shield + shield_regen_rate * delta)
		health_changed.emit(current_hull, max_hull, current_shield, max_shield)


func _clear_missile_lock_state() -> void:
	missile_lock_target = null
	missile_lock_progress = 0.0
	locked_target_peer_id = 0
	_lock_switch_candidate = null
	_lock_switch_hold_timer = 0.0


func _update_missile_lock(delta: float) -> void:
	if not is_missile_mode or is_dead:
		_clear_missile_lock_state()
		return

	var center_target: Node3D = _find_center_lock_target()
	var current_still_in_inner_zone: bool = (
		is_instance_valid(missile_lock_target)
		and _is_valid_missile_target(missile_lock_target)
	)

	if not current_still_in_inner_zone:
		_lock_switch_candidate = null
		_lock_switch_hold_timer = 0.0
		if not is_instance_valid(center_target):
			_clear_missile_lock_state()
			return
		missile_lock_target = center_target
		missile_lock_progress = 0.0
	else:
		if is_instance_valid(center_target) and center_target != missile_lock_target:
			if _lock_switch_candidate != center_target:
				_lock_switch_candidate = center_target
				_lock_switch_hold_timer = delta
			else:
				_lock_switch_hold_timer += delta
			if _lock_switch_hold_timer >= MISSILE_TARGET_SWITCH_HOLD_SEC:
				missile_lock_target = center_target
				missile_lock_progress = 0.0
				_lock_switch_candidate = null
				_lock_switch_hold_timer = 0.0
		else:
			_lock_switch_candidate = null
			_lock_switch_hold_timer = 0.0

	missile_lock_progress = minf(MISSILE_LOCK_TIME, missile_lock_progress + delta)
	if (
		missile_lock_progress > 0.0
		and missile_lock_target is BaseShip
		and not (missile_lock_target as BaseShip).is_dead
	):
		locked_target_peer_id = (missile_lock_target as BaseShip).owner_peer_id
	else:
		locked_target_peer_id = 0


func _find_center_lock_target() -> Node3D:
	var lock_camera: Camera3D = camera_3d
	if lock_camera == null:
		return null
	var camera_transform: Transform3D = lock_camera.global_transform
	var best_target: Node3D
	var best_center_error: float = INF
	var camera_viewport: Viewport = lock_camera.get_viewport()
	if camera_viewport == null:
		return null
	var screen_center: Vector2 = camera_viewport.get_visible_rect().size * 0.5
	var candidates: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	for candidate_value: Node in candidates:
		var candidate: Node3D = candidate_value as Node3D
		if candidate == null or candidate == self or not is_instance_valid(candidate):
			continue
		if (
			SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
			and SpawnHub.is_inside_spawn_hub(candidate.global_position)
		):
			continue
		if candidate is BaseShip:
			var ship_target: BaseShip = candidate as BaseShip
			if ship_target.is_dead or ship_target.flares_active or ship_target.is_spawn_protected():
				continue
		var target_offset: Vector3 = candidate.global_position - camera_transform.origin
		var target_distance: float = target_offset.length()
		if target_distance <= 0.0 or target_distance > MISSILE_LOCK_RANGE:
			continue
		if not _is_inside_missile_lock_box(candidate, lock_camera):
			continue
		var target_screen_point: Vector2 = lock_camera.unproject_position(
			candidate.global_position
		)
		var center_error: float = target_screen_point.distance_squared_to(screen_center)
		if center_error < best_center_error:
			best_center_error = center_error
			best_target = candidate
	return best_target


static func get_hud_inner_zone_radius(viewport_size: Vector2) -> float:
	return clampf(minf(viewport_size.x, viewport_size.y) * HUD_INNER_ZONE_HEIGHT_RATIO, 96.0, 320.0)


static func get_hud_outer_zone_radius(viewport_size: Vector2) -> float:
	return clampf(minf(viewport_size.x, viewport_size.y) * HUD_OUTER_ZONE_HEIGHT_RATIO, 200.0, 680.0)


func _is_inside_missile_lock_box(
	target_node: Node3D,
	lock_camera: Camera3D
) -> bool:
	if lock_camera == null:
		return false
	var camera_local_target: Vector3 = (
		lock_camera.global_transform.basis.inverse()
		* (target_node.global_position - lock_camera.global_position)
	)
	if camera_local_target.z >= 0.0:
		return false
	var lock_viewport: Viewport = lock_camera.get_viewport()
	if lock_viewport == null:
		return false
	var vp_size: Vector2 = lock_viewport.get_visible_rect().size
	var screen_center: Vector2 = vp_size * 0.5
	var inner_radius: float = get_hud_inner_zone_radius(vp_size)
	var target_screen_point: Vector2 = lock_camera.unproject_position(
		target_node.global_position
	)
	return target_screen_point.distance_squared_to(screen_center) <= inner_radius * inner_radius


func _get_mass_responsiveness_factor() -> float:
	return 1.0 / (1.0 + maxf(0.0, current_mass_penalty))


func get_drift_speed() -> float:
	var forward_dir: Vector3 = -global_transform.basis.z
	var lateral_velocity: Vector3 = velocity - forward_dir * velocity.dot(forward_dir)
	return lateral_velocity.length()


func get_drift_angle_deg() -> float:
	var speed: float = velocity.length()
	if speed < 0.5:
		return 0.0
	var forward_dir: Vector3 = -global_transform.basis.z
	var alignment: float = clampf(velocity.normalized().dot(forward_dir), -1.0, 1.0)
	return rad_to_deg(acos(alignment))


func _apply_rotation(delta: float) -> void:
	var pitch_cmd: float = clampf(rotation_input.x, -1.0, 1.0)
	var yaw_cmd: float = clampf(rotation_input.y, -1.0, 1.0)
	var roll_cmd: float = clampf(rotation_input.z, -1.0, 1.0)

	var mass_factor: float = _get_mass_responsiveness_factor()
	var speed_load: float = clampf(velocity.length() / maxf(max_forward_speed, 1.0), 0.0, 1.5)
	var turn_stiffness: float = 1.0 - 0.16 * (speed_load / 1.5)
	var target_angular: Vector3 = Vector3(
		pitch_cmd * pitch_speed * turn_stiffness,
		yaw_cmd * yaw_speed * turn_stiffness,
		roll_cmd * roll_speed
	) * mass_factor

	var base_response: float = angular_drag * _angular_response_multiplier * turn_stiffness * mass_factor
	var damping_scale: float = (
		1.15
		if target_angular.length_squared() < _angular_velocity.length_squared()
		else 1.0
	)
	_angular_torque_demand = target_angular - _angular_velocity
	var angular_blend: float = 1.0 - exp(-base_response * damping_scale * delta)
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
	var mass_factor: float = _get_mass_responsiveness_factor()

	var current_max_forward: float = max_forward_speed * (boost_multiplier if is_boosting else 1.0) * propulsion_factor
	var current_reverse_limit: float = max_forward_speed * propulsion_factor
	var current_strafe_speed: float = strafe_speed * propulsion_factor
	var current_strafe_acceleration: float = strafe_acceleration * propulsion_factor * mass_factor

	var forward_speed: float = velocity.dot(forward_dir)
	var right_speed: float = velocity.dot(right_dir)
	var up_speed: float = velocity.dot(up_dir)

	var current_total_speed: float = velocity.length()
	var velocity_alignment: float = (
		forward_speed / current_total_speed
		if current_total_speed > 0.5
		else 1.0
	)
	# High-angle slip retention makes 180-degree direction reversals preserve old momentum
	var high_angle_grip_scale: float = 0.36 + 0.64 * clampf((velocity_alignment + 0.15) / 1.15, 0.0, 1.0)

	var forward_drag_factor: float = exp(-linear_drag * _deceleration_drag_scale * mass_factor * delta)
	var effective_drift_drag: float = (
		lateral_drift_drag
		* _lateral_grip_multiplier
		* high_angle_grip_scale
		* mass_factor
	)
	var lateral_drag_factor: float = exp(-effective_drift_drag * delta)

	if not is_zero_approx(effective_throttle):
		if effective_throttle > 0.0:
			var active_accel: float = forward_acceleration * (1.45 if is_boosting else 1.0)
			if forward_speed < -1.5:
				active_accel = forward_acceleration * _reversal_resistance_multiplier * (1.32 if is_boosting else 1.0)
			active_accel *= propulsion_factor * mass_factor
			var next_forward: float = forward_speed + effective_throttle * active_accel * delta
			if forward_speed <= current_max_forward:
				forward_speed = minf(next_forward, current_max_forward)
		else:
			var brake_accel: float = _reverse_braking_acceleration * propulsion_factor * mass_factor
			var next_reverse: float = forward_speed + effective_throttle * brake_accel * delta
			if forward_speed >= -current_reverse_limit:
				forward_speed = maxf(next_reverse, -current_reverse_limit)
	else:
		forward_speed *= forward_drag_factor

	if forward_speed > current_max_forward:
		var overspeed_blend: float = 1.0 - exp(-overspeed_drag * delta)
		forward_speed = lerpf(forward_speed, current_max_forward, overspeed_blend)

	right_speed = _apply_axis_strafe_with_drift(
		right_speed,
		strafe.x,
		current_strafe_speed,
		current_strafe_acceleration,
		lateral_drag_factor,
		delta
	)
	up_speed = _apply_axis_strafe_with_drift(
		up_speed,
		strafe.y,
		current_strafe_speed,
		current_strafe_acceleration,
		lateral_drag_factor,
		delta
	)

	velocity = forward_dir * forward_speed + right_dir * right_speed + up_dir * up_speed
	var absolute_speed_cap: float = max_forward_speed * boost_multiplier * propulsion_factor
	if slowdown_timer > 0.0:
		velocity = velocity.limit_length(current_max_forward)
	elif velocity.length() > absolute_speed_cap:
		var cap_blend: float = 1.0 - exp(-overspeed_drag * delta)
		var cur_len: float = velocity.length()
		velocity = velocity * (lerpf(cur_len, absolute_speed_cap, cap_blend) / cur_len)


func _apply_axis_strafe_with_drift(
	axis_speed: float,
	strafe_cmd: float,
	max_strafe_speed: float,
	strafe_accel: float,
	lateral_drag_factor: float,
	delta: float
) -> float:
	if is_zero_approx(strafe_cmd):
		return axis_speed * lateral_drag_factor

	var delta_speed: float = strafe_cmd * strafe_accel * delta
	var next_speed: float = axis_speed + delta_speed
	var pushing_into_drift: bool = signf(strafe_cmd) == signf(axis_speed) and absf(axis_speed) > max_strafe_speed
	if pushing_into_drift:
		return axis_speed * lateral_drag_factor
	if signf(strafe_cmd) != signf(axis_speed) and absf(axis_speed) > max_strafe_speed:
		return next_speed * lateral_drag_factor
	return clampf(next_speed, -max_strafe_speed, max_strafe_speed)

func _handle_weapons(_delta: float) -> void:
	if not fire_primary_input:
		return
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE and not SettingsManager.race_weapons_enabled:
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
	if is_laser_overheated or _fire_timer > 0.0:
		return

	_fire_timer = fire_cooldown
	var heat_mult: float = (
		BASTION_LASER_HEAT_MULTIPLIER
		if SettingsManager.clamp_ship_index(selected_ship_index) == 2
		else 1.0
	)
	laser_heat = minf(LASER_HEAT_MAX, laser_heat + LASER_HEAT_PER_SHOT * heat_mult)
	_laser_cool_delay_timer = LASER_COOL_DELAY_SEC
	if laser_heat >= LASER_HEAT_MAX - 0.001:
		laser_heat = LASER_HEAT_MAX
		is_laser_overheated = true
		_laser_overheat_pause_timer = LASER_OVERHEAT_PAUSE_SEC

	var active_variant: Node3D = _get_ship_variant(SettingsManager.get_ship_visual_variant_index(selected_ship_index))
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
	var ray_dir: Vector3 = (-cam_transform.basis.z).normalized()
	var max_ray_end: Vector3 = ray_origin + ray_dir * laser_range

	var static_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, max_ray_end)
	static_query.collision_mask = 1
	static_query.collide_with_areas = false
	static_query.collide_with_bodies = true
	var static_res: Dictionary = space_state.intersect_ray(static_query)
	var max_travel_dist: float = laser_range
	var visual_end_point: Vector3 = max_ray_end
	var outside_protected_hub: bool = (
		_is_spawn_hub_protection_enabled()
		and not SpawnHub.is_inside_spawn_hub(global_position)
	)
	if not static_res.is_empty():
		visual_end_point = static_res.position as Vector3
		max_travel_dist = ray_origin.distance_to(visual_end_point)
	if outside_protected_hub:
		var barrier_pt: Vector3 = (
			ray_origin
			if SpawnHub.is_inside_spawn_hub(ray_origin)
			else SpawnHub.spawn_hub_entry_point(ray_origin, visual_end_point)
		)
		if barrier_pt != Vector3.INF:
			var b_dist: float = ray_origin.distance_to(barrier_pt)
			if b_dist <= max_travel_dist:
				max_travel_dist = b_dist
				visual_end_point = barrier_pt

	_active_plasma_bolts.append({
		"pos": ray_origin,
		"dir": ray_dir,
		"traveled": 0.0,
		"max_dist": maxf(0.5, max_travel_dist),
		"outside_hub": outside_protected_hub
	})

	var left_origin: Vector3 = left_muzzle.global_transform.origin if left_muzzle else global_transform.origin
	var right_origin: Vector3 = right_muzzle.global_transform.origin if right_muzzle else global_transform.origin
	if multiplayer.has_multiplayer_peer():
		_spawn_tracer.rpc(left_origin, visual_end_point)
		_spawn_tracer.rpc(right_origin, visual_end_point)
		weapon_fired.emit(visual_end_point, false)
	else:
		_spawn_tracer(left_origin, visual_end_point)
		_spawn_tracer(right_origin, visual_end_point)
		weapon_fired.emit(visual_end_point, false)


func _step_active_plasma_bolts(delta: float) -> void:
	if _active_plasma_bolts.is_empty():
		return
	var world_3d: World3D = get_world_3d()
	if world_3d == null:
		_active_plasma_bolts.clear()
		return
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var targets: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	var idx: int = _active_plasma_bolts.size() - 1
	while idx >= 0:
		var bolt: Dictionary = _active_plasma_bolts[idx]
		var cur_pos: Vector3 = bolt["pos"] as Vector3
		var dir: Vector3 = bolt["dir"] as Vector3
		var traveled: float = float(bolt["traveled"])
		var max_dist: float = float(bolt["max_dist"])
		var outside_hub: bool = bool(bolt["outside_hub"])

		var step_len: float = minf(maxf(laser_speed, 50.0) * delta, max_dist - traveled)
		if step_len <= 0.001:
			_active_plasma_bolts.remove_at(idx)
			idx -= 1
			continue

		var next_pos: Vector3 = cur_pos + dir * step_len
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cur_pos, next_pos)
		query.collision_mask = 3
		query.exclude = [get_rid()]
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var res: Dictionary = space_state.intersect_ray(query)

		var hit_collider: Object = null
		var hit_point: Vector3 = next_pos

		if not res.is_empty():
			hit_point = res.position as Vector3
			hit_collider = res.collider
		else:
			var best_dist_sq: float = PLASMA_BOLT_PROXIMITY_RADIUS * PLASMA_BOLT_PROXIMITY_RADIUS
			for cand_val: Node in targets:
				var cand: Node3D = cand_val as Node3D
				if cand == null or cand == self or not is_instance_valid(cand):
					continue
				if outside_hub and SpawnHub.is_inside_spawn_hub(cand.global_position):
					continue
				if cand is BaseShip:
					var cand_ship: BaseShip = cand as BaseShip
					if cand_ship.is_dead or cand_ship.is_spawn_protected():
						continue
				var closest_pt: Vector3 = Geometry3D.get_closest_point_to_segment(
					cand.global_position,
					cur_pos,
					next_pos
				)
				var d_sq: float = closest_pt.distance_squared_to(cand.global_position)
				if d_sq <= best_dist_sq:
					best_dist_sq = d_sq
					hit_point = closest_pt
					hit_collider = cand

		if hit_collider != null:
			var hit_success: bool = false
			if hit_collider is BaseShip:
				var hit_ship: BaseShip = hit_collider as BaseShip
				if hit_ship != self:
					var prev_hull: float = hit_ship.current_hull
					var prev_shd: float = hit_ship.current_shield
					hit_ship.apply_damage(laser_damage, owner_peer_id, hit_point)
					hit_success = hit_ship.current_hull < prev_hull or hit_ship.current_shield < prev_shd
			elif hit_collider.has_method("apply_damage"):
				hit_success = true
				hit_collider.apply_damage(laser_damage, owner_peer_id, hit_point)

			if hit_success:
				if multiplayer.has_multiplayer_peer():
					if owner_peer_id == 1:
						weapon_fired.emit(hit_point, true)
					elif owner_peer_id > 1:
						_notify_hit_success.rpc_id(owner_peer_id, hit_point)
				else:
					weapon_fired.emit(hit_point, true)

			_active_plasma_bolts.remove_at(idx)
			idx -= 1
			continue

		traveled += step_len
		if traveled >= max_dist - 0.01:
			_active_plasma_bolts.remove_at(idx)
		else:
			bolt["pos"] = next_pos
			bolt["traveled"] = traveled
			_active_plasma_bolts[idx] = bolt
		idx -= 1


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
	if not enabled:
		_clear_missile_lock_state()


func break_lock_on_target(target_node: Node3D) -> void:
	if _lock_switch_candidate == target_node:
		_lock_switch_candidate = null
		_lock_switch_hold_timer = 0.0
	if missile_lock_target == target_node:
		_clear_missile_lock_state()
		if is_practice_dummy:
			_dummy_lock_cooldown_timer = 4.0


func is_flare_decoy_active() -> bool:
	return flares_active


func is_flare_burst_in_progress() -> bool:
	return _flare_salvos_remaining > 0


func _launch_homing_missile(target_node: Node3D) -> void:
	if current_missiles <= 0 or not _is_valid_missile_target(target_node):
		missile_lock_target = null
		missile_lock_progress = 0.0
		return
	var camera_transform: Transform3D = camera_3d.global_transform
	var launch_position: Vector3 = global_position - global_transform.basis.z * 4.0
	var launch_direction: Vector3 = -camera_transform.basis.z
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			if not (SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT and SettingsManager.test_infinite_ammo):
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
		if not (SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT and SettingsManager.test_infinite_ammo):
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


func _is_valid_missile_target(target_node: Node3D) -> bool:
	if (
		not is_instance_valid(target_node)
		or not target_node.is_in_group("missile_target")
	):
		return false
	if (
		target_node == self
		or global_position.distance_to(target_node.global_position) > MISSILE_LOCK_RANGE
		or (
			SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
			and SpawnHub.is_inside_spawn_hub(target_node.global_position)
		)
	):
		return false
	if target_node is BaseShip:
		var ship_target: BaseShip = target_node as BaseShip
		if ship_target.is_dead or ship_target.flares_active or ship_target.is_spawn_protected():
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
	if not (SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT and SettingsManager.test_infinite_ammo):
		current_missiles -= 1
	_sync_missile_ammo.rpc(current_missiles)
	_spawn_homing_missile.rpc(
		target_path,
		global_position - global_transform.basis.z * 4.0,
		-camera_3d.global_transform.basis.z,
		owner_peer_id,
		(target_node as BaseShip).owner_peer_id if target_node is BaseShip else 0
	)


@rpc("authority", "call_local", "reliable")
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
	if is_dead:
		return
	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_deploy_flares.rpc()
		elif is_multiplayer_authority():
			_deploy_flares.rpc_id(1)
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
	flare_cooldown_remaining = 2.6 if (SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT and SettingsManager.test_infinite_ammo) else FLARE_RECHARGE_SEC
	flares_active = true
	flares_remaining_in_magazine = FLARE_TOTAL_COUNT
	_flare_salvos_remaining = FLARE_SALVO_COUNT
	_flare_salvo_index = 0
	_flare_salvo_timer = 0.0
	_eject_flare_salvo_pair()
	flares_changed.emit(false, flare_cooldown_remaining)


func _update_flare_burst_sequence(delta: float) -> void:
	if _flare_salvos_remaining <= 0:
		return
	if is_dead:
		_cancel_flare_burst()
		return
	_flare_salvo_timer -= delta
	while _flare_salvos_remaining > 0 and _flare_salvo_timer <= 0.0:
		_eject_flare_salvo_pair()


func _cancel_flare_burst() -> void:
	_flare_salvos_remaining = 0
	_flare_salvo_timer = 0.0


func _eject_flare_salvo_pair() -> void:
	if _flare_salvos_remaining <= 0 or is_dead:
		return
	var current_salvo: int = _flare_salvo_index
	_flare_salvo_index += 1
	_flare_salvos_remaining -= 1
	if not flares_ready:
		flares_remaining_in_magazine = maxi(0, _flare_salvos_remaining * FLARES_PER_SALVO)
	if _flare_salvos_remaining > 0:
		_flare_salvo_timer += FLARE_SALVO_INTERVAL_SEC
	else:
		_flare_salvo_timer = 0.0

	flares_active = true
	_flare_visual_timer = FLARE_BURN_DURATION
	_spawn_flare_salvo_pair(current_salvo)
	_break_active_locks_and_missiles()
	flares_changed.emit(flares_ready, flare_cooldown_remaining)


func _break_active_locks_and_missiles() -> void:
	for attacker_value: Node in get_tree().get_nodes_in_group("missile_lock_source"):
		if attacker_value == self:
			continue
		if attacker_value.has_method("break_lock_on_target"):
			attacker_value.call("break_lock_on_target", self)
	for missile_value: Node in get_tree().get_nodes_in_group("homing_missile"):
		var missile: HomingMissile = missile_value as HomingMissile
		if is_instance_valid(missile):
			missile.break_tracking_for(self)


func _spawn_flare_salvo_pair(salvo_index: int) -> void:
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		push_error("BaseShip cannot deploy flares without a current scene.")
		return
	var backward_direction: Vector3 = global_transform.basis.z
	var right_direction: Vector3 = global_transform.basis.x
	var ship_up_axis: Vector3 = global_transform.basis.y
	var lateral_angle: float = 0.50 + 0.07 * float(salvo_index % 3)
	var vertical_angle: float = -0.14 + 0.07 * float(salvo_index)
	var inherited_velocity: Vector3 = velocity * 0.45

	for side: int in [-1, 1]:
		var ejection_direction: Vector3 = (
			backward_direction
			+ right_direction * (float(side) * lateral_angle)
			+ ship_up_axis * vertical_angle
		).normalized()
		var flare: FlareDecoy = FlareDecoy.new()
		flare.name = "FlareDecoy_%d_%d_%d_%d" % [owner_peer_id, salvo_index, 0 if side < 0 else 1, Time.get_ticks_msec()]
		scene_root.add_child(flare)
		var spawn_pos: Vector3 = (
			global_position
			+ backward_direction * 3.6
			+ right_direction * (float(side) * 1.15)
			- ship_up_axis * 0.22
		)
		flare.configure(
			spawn_pos,
			inherited_velocity + ejection_direction * 22.0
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


@rpc("authority", "call_local", "reliable")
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


@rpc("authority", "call_local", "reliable")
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
	flares_remaining_in_magazine = FLARE_TOTAL_COUNT
	flares_changed.emit(true, 0.0)
	if multiplayer.has_multiplayer_peer():
		_sync_flare_state.rpc(true, 0.0, flares_active)


@rpc("authority", "call_local", "reliable")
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
	if flares_ready and _flare_salvos_remaining <= 0:
		flares_remaining_in_magazine = FLARE_TOTAL_COUNT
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
		var forward_delta_v: float = (p_velocity - _prev_replicated_velocity).dot(-safe_transform.basis.z)
		_prev_replicated_velocity = p_velocity
		var est_accel: float = forward_delta_v * 60.0
		_remote_forward_accel = lerpf(_remote_forward_accel, est_accel, 0.40)
		var target_inferred: float = clampf(est_accel / maxf(forward_acceleration, 1.0), 0.0, boost_multiplier)
		_remote_inferred_thrust = lerpf(_remote_inferred_thrust, target_inferred, 0.35)
		global_transform = safe_transform
		velocity = p_velocity
		var was_dead: bool = is_dead
		is_dead = p_is_dead
		if was_dead != p_is_dead:
			_set_ship_visibility(not p_is_dead)
		elif not p_is_dead:
			var vm_check: Node3D = _get_visual_model()
			if not visible or (vm_check != null and not vm_check.visible):
				_apply_visual_visibility(true)
		if not _is_local_player and is_node_ready():
			cockpit_camera_3d.current = false
			chase_camera_3d.current = false
		var took_hull_dmg: bool = p_hull < _prev_replicated_hull - 0.01
		var shield_drop: float = _prev_replicated_shield - p_shield
		var is_overload_decay: bool = (
			_prev_replicated_shield > max_shield
			and p_shield >= max_shield - 0.01
			and shield_drop < 0.25
		)
		var took_shield_dmg: bool = shield_drop > 0.01 and not is_overload_decay
		_prev_replicated_hull = p_hull
		_prev_replicated_shield = p_shield
		var clamped_hull: float = clampf(p_hull, 0.0, max_hull)
		var clamped_shield: float = clampf(p_shield, 0.0, get_max_overloaded_shield())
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
	_trigger_muzzle_flash()
	var total_distance: float = start_pos.distance_to(end_pos)
	if total_distance <= 0.05:
		return

	var scene_root: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	var beam_dir: Vector3 = (end_pos - start_pos) / total_distance
	var safe_up: Vector3 = Vector3.RIGHT if absf(beam_dir.dot(Vector3.UP)) > 0.98 else Vector3.UP

	# 1. Short crisp muzzle discharge streak (plasma bolt travels at laser_speed)
	var muzzle_streak_len: float = minf(12.0, total_distance)
	var wake_inst: MeshInstance3D = MeshInstance3D.new()
	var wake_cylinder: CylinderMesh = CylinderMesh.new()
	wake_cylinder.top_radius = 0.065
	wake_cylinder.bottom_radius = 0.035
	wake_cylinder.height = muzzle_streak_len

	var wake_mat: StandardMaterial3D = StandardMaterial3D.new()
	wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.albedo_color = Color(0.28, 0.92, 1.0, 0.62)
	wake_mat.emission_enabled = true
	wake_mat.emission = Color(0.14, 0.85, 1.0, 1.0)
	wake_mat.emission_energy_multiplier = 4.6
	wake_inst.material_override = wake_mat
	wake_inst.mesh = wake_cylinder

	scene_root.add_child(wake_inst)
	wake_inst.global_position = start_pos + beam_dir * (muzzle_streak_len * 0.5)
	wake_inst.look_at(end_pos, safe_up)
	wake_inst.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var wake_tween: Tween = wake_inst.create_tween()
	wake_tween.set_parallel(true)
	wake_tween.tween_property(wake_inst, "scale", Vector3(0.08, 1.0, 0.08), 0.11)
	wake_tween.tween_property(wake_mat, "albedo_color:a", 0.0, 0.11)
	wake_tween.chain().tween_callback(wake_inst.queue_free)

	# 2. Thicker high-velocity plasma bolt + outer glow halo traveling at laser_speed (650 m/s)
	var bolt_length: float = minf(26.0, total_distance)
	var bolt_inst: MeshInstance3D = MeshInstance3D.new()
	var bolt_cylinder: CylinderMesh = CylinderMesh.new()
	bolt_cylinder.top_radius = 0.145
	bolt_cylinder.bottom_radius = 0.145
	bolt_cylinder.height = bolt_length

	var bolt_mat: StandardMaterial3D = StandardMaterial3D.new()
	bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt_mat.albedo_color = Color(0.76, 0.99, 1.0, 1.0)
	bolt_mat.emission_enabled = true
	bolt_mat.emission = Color(0.22, 0.90, 1.0, 1.0)
	bolt_mat.emission_energy_multiplier = 8.0
	bolt_inst.material_override = bolt_mat
	bolt_inst.mesh = bolt_cylinder

	var halo_inst: MeshInstance3D = MeshInstance3D.new()
	var halo_cylinder: CylinderMesh = CylinderMesh.new()
	halo_cylinder.top_radius = 0.26
	halo_cylinder.bottom_radius = 0.26
	halo_cylinder.height = bolt_length
	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.albedo_color = Color(0.18, 0.86, 1.0, 0.34)
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.14, 0.82, 1.0, 1.0)
	halo_mat.emission_energy_multiplier = 3.6
	halo_inst.material_override = halo_mat
	halo_inst.mesh = halo_cylinder
	bolt_inst.add_child(halo_inst)

	scene_root.add_child(bolt_inst)
	var bolt_start: Vector3 = start_pos + beam_dir * (bolt_length * 0.5)
	var bolt_end: Vector3 = end_pos - beam_dir * (bolt_length * 0.5)
	bolt_inst.global_position = bolt_start
	bolt_inst.look_at(end_pos, safe_up)
	bolt_inst.rotate_object_local(Vector3.RIGHT, PI * 0.5)

	var travel_time: float = clampf(total_distance / maxf(laser_speed, 1.0), 0.025, 0.6)
	var bolt_tween: Tween = bolt_inst.create_tween()
	bolt_tween.tween_property(bolt_inst, "global_position", bolt_end, travel_time)
	bolt_tween.tween_callback(bolt_inst.queue_free)

	# 3. Dynamic shadowless impact flash when hitting obstacles, dummies, or shields within range
	if total_distance < laser_range - 0.5 and SettingsManager.are_dynamic_combat_lights_enabled():
		var hit_light: OmniLight3D = OmniLight3D.new()
		hit_light.light_color = Color(0.25, 0.90, 1.0)
		hit_light.light_energy = 3.8
		hit_light.omni_range = 14.0
		hit_light.omni_attenuation = 1.4
		hit_light.shadow_enabled = false
		scene_root.add_child(hit_light)
		hit_light.global_position = end_pos - beam_dir * 0.35
		var light_tween: Tween = hit_light.create_tween()
		light_tween.tween_property(hit_light, "light_energy", 0.0, 0.09).set_ease(Tween.EASE_OUT)
		light_tween.tween_callback(hit_light.queue_free)


func apply_damage(amount: float, attacker_peer_id: int = 0, hit_pos: Vector3 = Vector3.INF) -> void:
	if (
		is_dead
		or is_spawn_protected()
		or (
			_is_spawn_hub_protection_enabled()
			and SpawnHub.is_inside_spawn_hub(global_position)
		)
	):
		return

	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	_shield_regen_timer = shield_regen_delay
	_shield_fast_regen_active = false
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
		_cancel_flare_burst()
		_stop_all_rcs_jets()
		velocity = Vector3.ZERO
		_angular_velocity = Vector3.ZERO
		throttle_input = 0.0
		strafe_input = Vector2.ZERO
		rotation_input = Vector3.ZERO
		is_boosting = false
		fire_primary_input = false
		if is_practice_dummy:
			_dummy_respawn_timer = DUMMY_RESPAWN_DELAY_SEC
		elif _is_arena_player_ship():
			if attacker_peer_id > 0 and attacker_peer_id != owner_peer_id:
				NetworkManager.record_kill(attacker_peer_id, owner_peer_id)
			else:
				NetworkManager.record_death(owner_peer_id)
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

		# Only auto-respawn in RACE mode
		if SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL:
			_respawn_authoritative.call_deferred(attacker_peer_id)


func recharge_shield(_amount: float = 0.0) -> void:
	if is_dead:
		return
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if current_shield < max_shield - 0.05:
		_shield_regen_timer = 0.0
		_shield_fast_regen_active = true
	else:
		_shield_fast_regen_active = false
		_shield_regen_timer = 0.0
		current_shield = get_max_overloaded_shield()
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
	current_shield = clampf(shield, 0.0, get_max_overloaded_shield())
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

	# 3. Spawn glowing impact flash sphere at hit_pos
	var spark: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.45
	sphere.height = 0.9
	spark.mesh = sphere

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

	if SettingsManager.are_dynamic_combat_lights_enabled():
		var impact_light: OmniLight3D = OmniLight3D.new()
		impact_light.shadow_enabled = false
		impact_light.light_color = (
			Color(0.20, 0.88, 1.0)
			if (is_shield_hit and not hull_hit)
			else Color(1.0, 0.58, 0.16)
		)
		impact_light.light_energy = 5.4
		impact_light.omni_range = 18.0
		impact_light.omni_attenuation = 1.35
		scene_root.add_child(impact_light)
		impact_light.global_position = hit_pos
		var impact_light_tween: Tween = impact_light.create_tween()
		impact_light_tween.tween_property(impact_light, "light_energy", 0.0, 0.12).set_ease(Tween.EASE_OUT)
		impact_light_tween.tween_callback(impact_light.queue_free)

	# 4. Flash target ship's hull mesh material emission cleanly for 0.12s
	if not visual_model:
		return

	if not _is_hit_flashing:
		_original_material_overrides.clear()
	var model_meshes: Array[Node] = visual_model.find_children("*", "MeshInstance3D", true, false)
	if not _is_hit_flashing:
		for mesh_node_value: Node in model_meshes:
			var mesh_node: MeshInstance3D = mesh_node_value as MeshInstance3D
			if mesh_node != shield_bubble:
				_original_material_overrides[mesh_node] = mesh_node.material_override
		_is_hit_flashing = true

	var flash_color: Color = Color(0.15, 0.85, 1.0, 1.0) if (is_shield_hit and not hull_hit) else Color(1.0, 0.3, 0.08, 1.0)
	for mesh_node_value: Node in model_meshes:
		var mesh_node: MeshInstance3D = mesh_node_value as MeshInstance3D
		if mesh_node == shield_bubble:
			continue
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

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.96, 0.75, 1.0), Color(1.0, 0.58, 0.15, 0.95), Color(0.5, 0.12, 0.02, 0.0)])
	var grad_tex: GradientTexture1D = GradientTexture1D.new()
	grad_tex.gradient = grad
	proc_mat.color_ramp = grad_tex
	sparks.process_material = proc_mat

	var streak_mesh: BoxMesh = BoxMesh.new()
	streak_mesh.size = Vector3(0.045, 0.42, 0.045)
	var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.vertex_color_use_as_albedo = true
	streak_mat.emission_enabled = true
	streak_mat.emission = Color(1.0, 0.65, 0.2, 1.0)
	streak_mat.emission_energy_multiplier = 6.0
	streak_mesh.material = streak_mat
	sparks.draw_pass_1 = streak_mesh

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
	_spawn_explosion_smoking_chunks(pos, scene_root)


func _spawn_explosion_flash_and_shockwave(pos: Vector3, scene_root: Node) -> void:
	# 1. Bright initial OmniLight3D flash decaying over 0.25s
	var flash_light: OmniLight3D = OmniLight3D.new()
	flash_light.light_color = Color(1.0, 0.78, 0.45, 1.0)
	flash_light.light_energy = 16.0
	flash_light.omni_range = 65.0
	flash_light.omni_attenuation = 1.4
	scene_root.add_child(flash_light)
	flash_light.global_position = pos

	var light_tween: Tween = flash_light.create_tween()
	light_tween.tween_property(flash_light, "light_energy", 0.0, 0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	light_tween.tween_callback(flash_light.queue_free)

	# 2. Expanding emissive shockwave torus ring
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.75
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 16
	ring.mesh = torus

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
	var fireball: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	fireball.mesh = sphere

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

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.96, 0.82, 1.0),
		Color(1.0, 0.55, 0.12, 0.95),
		Color(0.65, 0.14, 0.03, 0.7),
		Color(0.25, 0.04, 0.01, 0.0)
	])
	var grad_tex: GradientTexture1D = GradientTexture1D.new()
	grad_tex.gradient = grad
	proc_mat.color_ramp = grad_tex
	core.process_material = proc_mat

	var sphere_mesh: SphereMesh = SphereMesh.new()
	sphere_mesh.radius = 0.75
	sphere_mesh.height = 1.5
	sphere_mesh.radial_segments = 8
	sphere_mesh.rings = 4
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.vertex_color_use_as_albedo = true
	core_mat.emission_enabled = true
	core_mat.emission = Color(1.0, 0.55, 0.1, 1.0)
	core_mat.emission_energy_multiplier = 3.5
	sphere_mesh.material = core_mat
	core.draw_pass_1 = sphere_mesh

	scene_root.add_child(core)
	core.global_position = pos
	core.emitting = true

	var cleanup_tween: Tween = core.create_tween()
	cleanup_tween.tween_interval(1.0)
	cleanup_tween.tween_callback(core.queue_free)


func _spawn_explosion_smoke_cloud(pos: Vector3, scene_root: Node) -> void:
	var budget: float = SettingsManager.get_particle_budget_multiplier()
	var is_potato: bool = SettingsManager.is_potato_particles_enabled()
	var is_ultra: bool = _is_ultra_unified_trail_enabled()
	var is_high_plus: bool = SettingsManager.is_high_realism_particles_enabled()

	var smoke: GPUParticles3D = GPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.58 if is_ultra else 0.74
	var base_amount: float = 280.0 if is_ultra else (140.0 if is_high_plus else 68.0)
	smoke.amount = maxi(22, roundi(base_amount * budget))
	var hold_sec: float = 12.0 if is_ultra else (7.5 if is_high_plus else 4.5)
	var fade_sec: float = 6.4 if is_ultra else (5.2 if is_high_plus else (3.0 if is_potato else 3.8))
	smoke.lifetime = hold_sec + fade_sec

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc_mat.emission_sphere_radius = 16.0 if is_ultra else 11.0
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 2.2
	proc_mat.initial_velocity_max = 12.5
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 3.6
	proc_mat.damping_max = 6.4
	proc_mat.scale_min = 2.8 if is_ultra else 3.8
	proc_mat.scale_max = 8.4 if is_ultra else 11.5

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.30))
	scale_curve.add_point(Vector2(0.18, 1.75))
	scale_curve.add_point(Vector2(0.65, 3.20))
	scale_curve.add_point(Vector2(1.0, 5.4))
	var scale_curve_tex: CurveTexture = CurveTexture.new()
	scale_curve_tex.curve = scale_curve
	proc_mat.scale_curve = scale_curve_tex

	var hold_t: float = clampf(hold_sec / smoke.lifetime, 0.40, 0.72)
	var mid_fade_t: float = lerpf(hold_t, 1.0, 0.48)
	var late_fade_t: float = lerpf(hold_t, 1.0, 0.80)
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.05, hold_t, mid_fade_t, late_fade_t, 1.0])
	var peak_a: float = 0.76 if is_ultra else 0.54
	var hold_a: float = 0.70 if is_ultra else 0.44
	grad.colors = PackedColorArray([
		Color(0.84, 0.91, 0.99, 0.0),
		Color(0.78, 0.86, 0.95, peak_a),
		Color(0.68, 0.76, 0.86, hold_a),
		Color(0.58, 0.66, 0.76, hold_a * 0.42),
		Color(0.48, 0.55, 0.65, hold_a * 0.11),
		Color(0.40, 0.46, 0.55, 0.0)
	])
	var grad_tex: GradientTexture1D = GradientTexture1D.new()
	grad_tex.gradient = grad
	proc_mat.color_ramp = grad_tex
	proc_mat.attractor_interaction_enabled = not is_potato
	if is_high_plus or is_ultra:
		proc_mat.turbulence_enabled = true
		proc_mat.turbulence_noise_strength = 1.9
		proc_mat.turbulence_noise_scale = 4.2
		proc_mat.turbulence_influence_min = 0.02
		proc_mat.turbulence_influence_max = 0.16
	smoke.process_material = proc_mat

	var smoke_mat: StandardMaterial3D = StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if (is_high_plus or is_ultra) else BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.albedo_texture = get_shared_smoke_puff_texture(is_high_plus or is_ultra)
	if is_high_plus or is_ultra:
		smoke_mat.backlight_enabled = true
		smoke_mat.backlight = Color(0.45, 0.56, 0.68, 1.0)
		smoke_mat.albedo_color = Color(0.96, 1.02, 1.08, 0.88)

	var smoke_quad: QuadMesh = QuadMesh.new()
	smoke_quad.size = Vector2(12.5, 12.5) if is_ultra else Vector2(9.5, 9.5)
	smoke_quad.material = smoke_mat
	smoke.draw_pass_1 = smoke_quad

	scene_root.add_child(smoke)
	smoke.global_position = pos
	smoke.emitting = true

	var cleanup_tween: Tween = smoke.create_tween()
	cleanup_tween.tween_interval(smoke.lifetime + 0.8)
	cleanup_tween.tween_callback(smoke.queue_free)


func _spawn_explosion_debris_streaks(pos: Vector3, scene_root: Node) -> void:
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

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.95, 0.72, 1.0),
		Color(1.0, 0.55, 0.15, 0.95),
		Color(0.35, 0.08, 0.02, 0.0)
	])
	var grad_tex: GradientTexture1D = GradientTexture1D.new()
	grad_tex.gradient = grad
	proc_mat.color_ramp = grad_tex
	debris.process_material = proc_mat

	var streak_mesh: BoxMesh = BoxMesh.new()
	streak_mesh.size = Vector3(0.08, 0.85, 0.08)
	var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.vertex_color_use_as_albedo = true
	streak_mat.emission_enabled = true
	streak_mat.emission = Color(1.0, 0.65, 0.18, 1.0)
	streak_mat.emission_energy_multiplier = 6.5
	streak_mesh.material = streak_mat
	debris.draw_pass_1 = streak_mesh

	scene_root.add_child(debris)
	debris.global_position = pos
	debris.emitting = true

	var cleanup_tween: Tween = debris.create_tween()
	cleanup_tween.tween_interval(1.1)
	cleanup_tween.tween_callback(debris.queue_free)


func _spawn_explosion_smoking_chunks(pos: Vector3, scene_root: Node) -> void:
	var is_potato: bool = SettingsManager.is_potato_particles_enabled()
	var is_ultra: bool = _is_ultra_unified_trail_enabled()
	var is_high_plus: bool = SettingsManager.is_high_realism_particles_enabled()
	var budget: float = SettingsManager.get_particle_budget_multiplier()

	var chunk_count: int = 3 if is_potato else (8 if is_ultra else (6 if is_high_plus else 4))
	var smoke_lifetime: float = 2.6 if is_potato else (7.5 if is_ultra else (5.4 if is_high_plus else 3.8))
	var flight_duration: float = 1.65 if is_potato else 2.5
	var golden_angle: float = PI * (3.0 - sqrt(5.0))

	var chunk_mesh: BoxMesh = BoxMesh.new()
	chunk_mesh.size = Vector3(0.52, 0.24, 0.78)
	var chunk_mat: StandardMaterial3D = StandardMaterial3D.new()
	chunk_mat.albedo_color = Color(0.24, 0.26, 0.30, 1.0)
	chunk_mat.metallic = 0.65
	chunk_mat.roughness = 0.42
	chunk_mat.emission_enabled = true
	chunk_mat.emission = Color(1.0, 0.44, 0.10, 1.0)
	chunk_mat.emission_energy_multiplier = 4.2
	chunk_mesh.material = chunk_mat

	var smoke_mat: StandardMaterial3D = StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if (is_high_plus or is_ultra) else BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.albedo_texture = get_shared_smoke_puff_texture(is_high_plus or is_ultra)
	if is_high_plus or is_ultra:
		smoke_mat.backlight_enabled = true
		smoke_mat.backlight = Color(0.45, 0.56, 0.68, 1.0)
		smoke_mat.albedo_color = Color(0.96, 1.02, 1.08, 0.85)
	var trail_quad: QuadMesh = QuadMesh.new()
	trail_quad.size = Vector2(2.6, 2.6) if is_ultra else Vector2(2.1, 2.1)
	trail_quad.material = smoke_mat

	var scale_curve: Curve = Curve.new()
	scale_curve.add_point(Vector2(0.0, 0.24))
	scale_curve.add_point(Vector2(0.25, 0.92))
	scale_curve.add_point(Vector2(0.65, 1.95))
	scale_curve.add_point(Vector2(1.0, 3.3))
	var scale_curve_tex: CurveTexture = CurveTexture.new()
	scale_curve_tex.curve = scale_curve

	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.08, 0.35, 0.72, 1.0])
	var start_a: float = 0.68 if is_ultra else 0.50
	grad.colors = PackedColorArray([
		Color(1.0, 0.68, 0.30, start_a * 0.95),
		Color(0.82, 0.88, 0.96, start_a),
		Color(0.70, 0.78, 0.88, start_a * 0.72),
		Color(0.56, 0.64, 0.74, start_a * 0.26),
		Color(0.42, 0.48, 0.58, 0.0)
	])
	var grad_tex: GradientTexture1D = GradientTexture1D.new()
	grad_tex.gradient = grad

	var proc_mat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	proc_mat.emission_sphere_radius = 0.32
	proc_mat.spread = 180.0
	proc_mat.initial_velocity_min = 0.6
	proc_mat.initial_velocity_max = 2.6
	proc_mat.angular_velocity_min = -28.0
	proc_mat.angular_velocity_max = 28.0
	proc_mat.gravity = Vector3.ZERO
	proc_mat.damping_min = 2.2
	proc_mat.damping_max = 4.4
	proc_mat.scale_min = 0.95
	proc_mat.scale_max = 1.95 if is_ultra else 1.65
	proc_mat.scale_curve = scale_curve_tex
	proc_mat.color_ramp = grad_tex
	proc_mat.attractor_interaction_enabled = not is_potato
	if is_high_plus or is_ultra:
		proc_mat.turbulence_enabled = true
		proc_mat.turbulence_noise_strength = 1.6
		proc_mat.turbulence_noise_scale = 4.6
		proc_mat.turbulence_influence_min = 0.02
		proc_mat.turbulence_influence_max = 0.16

	var trail_amount: int = maxi(18, roundi((96.0 if is_ultra else 58.0) * budget))

	for idx: int in range(chunk_count):
		var t_fib: float = (float(idx) + 0.5) / float(chunk_count)
		var y_dir: float = clampf(1.0 - 2.0 * t_fib + randf_range(-0.18, 0.18), -0.96, 0.96)
		var r_xz: float = sqrt(maxf(0.0, 1.0 - y_dir * y_dir))
		var theta: float = golden_angle * float(idx) + randf_range(-0.35, 0.35)
		var fly_dir: Vector3 = Vector3(cos(theta) * r_xz, y_dir, sin(theta) * r_xz).normalized()
		if fly_dir.length_squared() < 0.001:
			fly_dir = Vector3.UP

		var travel_dist: float = randf_range(34.0, 68.0) if not is_potato else randf_range(26.0, 48.0)
		var start_pos: Vector3 = pos + fly_dir * 1.3
		var end_pos: Vector3 = pos + fly_dir * travel_dist

		var holder: Node3D = Node3D.new()
		holder.name = "ExplosionChunk_%d" % idx
		scene_root.add_child(holder)
		holder.global_position = start_pos

		var mesh_inst: MeshInstance3D = MeshInstance3D.new()
		mesh_inst.mesh = chunk_mesh
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_inst.scale = Vector3(
			randf_range(0.7, 1.5),
			randf_range(0.6, 1.3),
			randf_range(0.8, 1.6)
		)
		mesh_inst.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
		holder.add_child(mesh_inst)

		var smoke_trail: GPUParticles3D = GPUParticles3D.new()
		smoke_trail.amount = trail_amount
		smoke_trail.lifetime = smoke_lifetime
		smoke_trail.local_coords = false
		smoke_trail.visibility_aabb = AABB(Vector3(-220.0, -220.0, -220.0), Vector3(440.0, 440.0, 440.0))
		smoke_trail.process_material = proc_mat
		smoke_trail.draw_pass_1 = trail_quad
		smoke_trail.emitting = true
		holder.add_child(smoke_trail)

		var spin_target: Vector3 = mesh_inst.rotation + Vector3(
			randf_range(-11.0, 11.0),
			randf_range(-11.0, 11.0),
			randf_range(-11.0, 11.0)
		)
		var move_tw: Tween = holder.create_tween()
		move_tw.set_parallel(true)
		move_tw.tween_property(holder, "global_position", end_pos, flight_duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		move_tw.tween_property(mesh_inst, "rotation", spin_target, flight_duration)
		move_tw.tween_property(mesh_inst, "scale", Vector3.ONE * 0.05, flight_duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		move_tw.chain().tween_callback(func() -> void:
			if is_instance_valid(mesh_inst):
				mesh_inst.visible = false
			if is_instance_valid(smoke_trail):
				smoke_trail.emitting = false
		)
		move_tw.tween_interval(smoke_lifetime + 0.5)
		move_tw.tween_callback(holder.queue_free)


@rpc("authority", "call_local", "reliable")
func _set_ship_visibility(visible_state: bool) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	is_dead = not visible_state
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
	if engine_trail:
		if not visible_state:
			engine_trail.emitting = false
		else:
			engine_trail.restart()
	if boost_engine_trail:
		boost_engine_trail.emitting = false
		if visible_state:
			boost_engine_trail.restart()
			boost_engine_trail.emitting = false
	_apply_visual_visibility(visible_state)
	_set_combat_hitboxes_enabled(visible_state)
	_refresh_interactive_field_states()


func _set_combat_hitboxes_enabled(enabled: bool) -> void:
	collision_layer = 2
	collision_mask = 3
	collision_shape.disabled = not enabled
	for child: Node in get_children():
		if child is CollisionShape3D:
			var shape_node: CollisionShape3D = child as CollisionShape3D
			if shape_node.name == "LeftWingCollider" or shape_node.name == "RightWingCollider":
				shape_node.disabled = not enabled
			elif shape_node == collision_shape:
				continue
			else:
				shape_node.disabled = not enabled


func _is_spawn_hub_protection_enabled() -> bool:
	return (
		SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
		and SettingsManager.test_hub_protection
	)


func _publish_respawn_countdown(seconds_remaining: float) -> void:
	if multiplayer.has_multiplayer_peer():
		_sync_respawn_countdown.rpc(seconds_remaining)
	else:
		respawn_countdown_changed.emit(seconds_remaining)


@rpc("authority", "call_local", "reliable")
func _sync_respawn_countdown(seconds_remaining: float) -> void:
	if multiplayer.has_multiplayer_peer():
		var sender_id: int = multiplayer.get_remote_sender_id()
		if sender_id != 0 and sender_id != 1:
			return
	respawn_countdown_changed.emit(maxf(0.0, seconds_remaining))


@rpc("authority", "call_local", "reliable")
func _sync_respawn_state(
	respawn_transform: Transform3D,
	hull: float,
	shield: float,
	protection_sec: float = 0.0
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
	_set_combat_hitboxes_enabled(true)
	_cancel_flare_burst()
	flares_ready = true
	flare_cooldown_remaining = 0.0
	flares_active = false
	flares_remaining_in_magazine = FLARE_TOTAL_COUNT
	current_missiles = max_missiles
	spawn_protection_timer = maxf(0.0, protection_sec)
	spotted_timer = 0.0
	ability_cooldown = 0.0
	slowdown_timer = 0.0
	slowdown_multiplier = 1.0
	_flare_visual_timer = 0.0
	_fire_timer = 0.0
	laser_heat = 0.0
	is_laser_overheated = false
	_laser_cool_delay_timer = 0.0
	_laser_overheat_pause_timer = 0.0
	_missile_fire_timer = 0.0
	_shield_regen_timer = 0.0
	_shield_fast_regen_active = false
	_collision_damage_cooldown = 0.0
	_angular_velocity = Vector3.ZERO
	throttle_input = 0.0
	strafe_input = Vector2.ZERO
	rotation_input = Vector3.ZERO
	is_boosting = false
	fire_primary_input = false
	missile_lock_target = null
	missile_lock_progress = 0.0
	_prev_replicated_hull = current_hull
	_prev_replicated_shield = current_shield
	health_changed.emit(current_hull, max_hull, current_shield, max_shield)
	flares_changed.emit(true, 0.0)


func _choose_open_respawn_transform() -> Transform3D:
	if _respawn_spawn_transforms.is_empty():
		return _spawn_transform

	var ships: Array[Node] = get_tree().get_nodes_in_group("base_ship")
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.DEATHMATCH or SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		var best_idx: int = randi_range(0, _respawn_spawn_transforms.size() - 1)
		var best_min_enemy_dist: float = -1.0
		for offset: int in range(_respawn_spawn_transforms.size()):
			var idx: int = posmod(best_idx + offset, _respawn_spawn_transforms.size())
			var pos: Vector3 = _respawn_spawn_transforms[idx].origin
			var nearest_enemy: float = 999999.0
			for ship_val: Node in ships:
				var other: BaseShip = ship_val as BaseShip
				if (
					other == null
					or other == self
					or not is_instance_valid(other)
					or other.is_dead
					or other.is_practice_dummy
				):
					continue
				nearest_enemy = minf(nearest_enemy, other.global_position.distance_to(pos))
			if nearest_enemy > best_min_enemy_dist:
				best_min_enemy_dist = nearest_enemy
				best_idx = idx
		return _respawn_spawn_transforms[best_idx]

	var first_index: int = randi_range(0, _respawn_spawn_transforms.size() - 1)
	var selected_index: int = first_index
	var fewest_occupants: int = 2147483647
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
				or other_ship.is_practice_dummy
			):
				continue
			if other_ship.global_position.distance_to(candidate_position) < 14.0:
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
		for variant_index: int in range(SettingsManager.VISUAL_SHIP_VARIANT_COUNT):
			var variant: Node3D = _get_ship_variant(variant_index)
			if variant != null:
				variant.visible = false
		return

	_enforce_active_variant_visibility()


func _enforce_active_variant_visibility() -> void:
	var vm: Node3D = _get_visual_model()
	if vm == null:
		return

	visible = true
	vm.visible = true

	var idx: int = SettingsManager.get_ship_visual_variant_index(selected_ship_index)
	var active_variant: Node3D = null

	for i: int in range(SettingsManager.VISUAL_SHIP_VARIANT_COUNT):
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
	if is_remote and active_variant != null:
		_force_remote_variant_mesh_visibility(active_variant)
		if not _has_logged_remote_ship_vis and is_inside_tree():
			_has_logged_remote_ship_vis = true
			var mesh_count: int = _count_visible_meshes(active_variant)
			print(
				"[ShipVis] ship=%s selected=%d variant=%s visible=%s visible_meshes=%d"
				% [name, idx, active_variant.get_path(), str(active_variant.visible), mesh_count]
			)


func _force_remote_variant_mesh_visibility(node: Node) -> void:
	if node is Node3D:
		var node_3d: Node3D = node as Node3D
		node_3d.visible = true
		if node_3d.scale.is_zero_approx() or not node_3d.scale.is_finite():
			node_3d.scale = Vector3.ONE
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
		_force_remote_variant_mesh_visibility(child)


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


func _respawn_authoritative(_attacker_peer_id: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return

	await get_tree().create_timer(RESPAWN_DELAY_SEC).timeout

	_complete_authoritative_respawn()


func respawn_with_ship_authoritative(ship_index: int) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if not is_dead:
		return
	set_selected_ship_index(ship_index)
	_complete_authoritative_respawn()


func _complete_authoritative_respawn() -> void:
	if _applied_variant_index != selected_ship_index:
		_apply_ship_variant(selected_ship_index)
	reset_stats_for_archetype()
	is_dead = false
	_set_combat_hitboxes_enabled(true)
	_cancel_flare_burst()
	flares_ready = true
	flare_cooldown_remaining = 0.0
	flares_active = false
	flares_remaining_in_magazine = FLARE_TOTAL_COUNT
	current_missiles = max_missiles
	spawn_protection_timer = 0.0
	spotted_timer = 0.0
	ability_cooldown = 0.0
	slowdown_timer = 0.0
	slowdown_multiplier = 1.0
	_flare_visual_timer = 0.0
	missile_lock_target = null
	missile_lock_progress = 0.0
	_shield_regen_timer = 0.0
	_shield_fast_regen_active = false
	_fire_timer = 0.0
	laser_heat = 0.0
	is_laser_overheated = false
	_laser_cool_delay_timer = 0.0
	_laser_overheat_pause_timer = 0.0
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

	var respawn_prot: float = (
		SettingsManager.dm_spawn_protection_sec
		if SettingsManager.selected_game_mode == SettingsManager.GameMode.DEATHMATCH
		else 0.0
	)
	spawn_protection_timer = maxf(0.0, respawn_prot)
	_refresh_interactive_field_states()
	_publish_respawn_countdown(0.0)
	if multiplayer.has_multiplayer_peer():
		_sync_respawn_state.rpc(global_transform, current_hull, current_shield, spawn_protection_timer)
		_set_ship_visibility.rpc(true)
	else:
		_set_ship_visibility(true)
