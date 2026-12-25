class_name FlareDecoy
extends Node3D

const FLARE_BURN_DURATION: float = 5.0
const FLARE_SMOKE_LIFETIME: float = 12.5
const FLARE_DRAG: float = 0.38
const FLARE_DRIFT_PULL: float = 0.85

static var _cached_core_mesh: SphereMesh = null
static var _cached_smoke_mesh: SphereMesh = null
static var _cached_smoke_quad_high: QuadMesh = null
static var _cached_spark_mesh: SphereMesh = null
static var _cached_smoke_curve: Curve = null
static var _cached_smoke_ramp: Gradient = null

var _remaining_burn: float = FLARE_BURN_DURATION
var _smoke_linger_remaining: float = FLARE_SMOKE_LIFETIME + 0.5
var _burn_finished: bool = false
var _flare_velocity: Vector3 = Vector3.ZERO
var _core_mesh_instance: MeshInstance3D
var _core_material: StandardMaterial3D
var _flare_light: OmniLight3D
var _smoke_trail: CPUParticles3D
var _spark_trail: CPUParticles3D


func _ready() -> void:
	_create_visuals()


func configure(start_position: Vector3, initial_velocity: Vector3) -> void:
	global_position = start_position
	_flare_velocity = initial_velocity
	if _flare_velocity.length_squared() > 0.001:
		var dir: Vector3 = _flare_velocity.normalized()
		var safe_up: Vector3 = Vector3.RIGHT if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
		look_at(global_position + _flare_velocity, safe_up)


func _process(delta: float) -> void:
	if not _burn_finished:
		_remaining_burn = maxf(0.0, _remaining_burn - delta)
		global_position += _flare_velocity * delta
		_flare_velocity += Vector3.DOWN * FLARE_DRIFT_PULL * delta
		_flare_velocity *= exp(-FLARE_DRAG * delta)

		var flicker: float = 0.82 + 0.18 * absf(
			sin(float(Time.get_ticks_msec()) * 0.038 + float(get_instance_id() % 997))
		)
		var final_second_fade: float = clampf(_remaining_burn / 1.1, 0.0, 1.0)
		if _core_material != null:
			_core_material.emission_energy_multiplier = 7.2 * flicker * final_second_fade
		if is_instance_valid(_flare_light):
			_flare_light.light_energy = 4.2 * flicker * final_second_fade

		if _remaining_burn <= 0.0:
			_burn_finished = true
			if is_instance_valid(_core_mesh_instance):
				_core_mesh_instance.visible = false
			if is_instance_valid(_flare_light):
				_flare_light.light_energy = 0.0
				_flare_light.visible = false
			if is_instance_valid(_smoke_trail):
				_smoke_trail.emitting = false
			if is_instance_valid(_spark_trail):
				_spark_trail.emitting = false
		return

	_smoke_linger_remaining -= delta
	if _smoke_linger_remaining <= 0.0:
		queue_free()


static func _ensure_shared_assets() -> void:
	if _cached_core_mesh == null:
		_cached_core_mesh = SphereMesh.new()
		_cached_core_mesh.radius = 0.26
		_cached_core_mesh.height = 0.52
		_cached_core_mesh.radial_segments = 8
		_cached_core_mesh.rings = 4

	if _cached_smoke_quad_high == null:
		var high_mat: StandardMaterial3D = StandardMaterial3D.new()
		high_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		high_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		high_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		high_mat.vertex_color_use_as_albedo = true
		high_mat.albedo_texture = BaseShip.get_shared_smoke_puff_texture(true)
		high_mat.backlight_enabled = true
		high_mat.backlight = Color(0.62, 0.66, 0.74, 1.0)
		high_mat.emission_enabled = true
		high_mat.emission = Color(0.28, 0.25, 0.24, 1.0)
		high_mat.emission_energy_multiplier = 0.45
		high_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		high_mat.billboard_keep_scale = true
		_cached_smoke_quad_high = QuadMesh.new()
		_cached_smoke_quad_high.size = Vector2(0.75, 0.75)
		_cached_smoke_quad_high.material = high_mat

	if _cached_smoke_mesh == null:
		var trail_material: StandardMaterial3D = StandardMaterial3D.new()
		trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		trail_material.vertex_color_use_as_albedo = true
		trail_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_cached_smoke_mesh = SphereMesh.new()
		_cached_smoke_mesh.radius = 0.24
		_cached_smoke_mesh.height = 0.48
		_cached_smoke_mesh.radial_segments = 6
		_cached_smoke_mesh.rings = 3
		_cached_smoke_mesh.material = trail_material

	if _cached_spark_mesh == null:
		var spark_material: StandardMaterial3D = StandardMaterial3D.new()
		spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		spark_material.vertex_color_use_as_albedo = true
		spark_material.emission_enabled = true
		spark_material.emission = Color(1.0, 0.54, 0.14)
		spark_material.emission_energy_multiplier = 3.2
		_cached_spark_mesh = SphereMesh.new()
		_cached_spark_mesh.radius = 0.07
		_cached_spark_mesh.height = 0.14
		_cached_spark_mesh.radial_segments = 6
		_cached_spark_mesh.rings = 3
		_cached_spark_mesh.material = spark_material

	if _cached_smoke_curve == null:
		_cached_smoke_curve = Curve.new()
		_cached_smoke_curve.add_point(Vector2(0.0, 0.14))
		_cached_smoke_curve.add_point(Vector2(0.18, 0.36))
		_cached_smoke_curve.add_point(Vector2(0.65, 0.72))
		_cached_smoke_curve.add_point(Vector2(1.0, 1.0))

	if _cached_smoke_ramp == null:
		_cached_smoke_ramp = Gradient.new()
		_cached_smoke_ramp.offsets = PackedFloat32Array([0.0, 0.07, 0.25, 0.68, 1.0])
		_cached_smoke_ramp.colors = PackedColorArray([
			Color(1.0, 0.90, 0.60, 0.92),
			Color(1.0, 0.54, 0.20, 0.68),
			Color(0.56, 0.58, 0.62, 0.38),
			Color(0.42, 0.45, 0.50, 0.18),
			Color(0.32, 0.35, 0.40, 0.0)
		])


func _create_visuals() -> void:
	_ensure_shared_assets()
	var budget: float = SettingsManager.get_particle_budget_multiplier()

	_core_mesh_instance = MeshInstance3D.new()
	_core_mesh_instance.name = "FlareCore"
	_core_mesh_instance.mesh = _cached_core_mesh
	_core_material = StandardMaterial3D.new()
	_core_material.albedo_color = Color(1.0, 0.78, 0.42)
	_core_material.emission_enabled = true
	_core_material.emission = Color(1.0, 0.58, 0.18)
	_core_material.emission_energy_multiplier = 7.2
	_core_mesh_instance.material_override = _core_material
	add_child(_core_mesh_instance)

	if SettingsManager.are_dynamic_combat_lights_enabled():
		_flare_light = OmniLight3D.new()
		_flare_light.name = "FlareLight"
		_flare_light.light_color = Color(1.0, 0.66, 0.24)
		_flare_light.light_energy = 4.2
		_flare_light.omni_range = 38.0
		_flare_light.omni_attenuation = 1.35
		_flare_light.shadow_enabled = false
		add_child(_flare_light)

	_smoke_trail = CPUParticles3D.new()
	_smoke_trail.name = "FlareSmokeTrail"
	_smoke_trail.mesh = _cached_smoke_quad_high if SettingsManager.is_high_realism_particles_enabled() else (_cached_smoke_mesh as Mesh)
	_smoke_trail.local_coords = false
	_smoke_trail.amount = maxi(16, roundi(84.0 * budget))
	_smoke_trail.lifetime = FLARE_SMOKE_LIFETIME
	_smoke_trail.direction = Vector3.BACK
	_smoke_trail.spread = 38.0
	_smoke_trail.initial_velocity_min = 0.8
	_smoke_trail.initial_velocity_max = 2.6
	_smoke_trail.damping_min = 1.4
	_smoke_trail.damping_max = 2.8
	_smoke_trail.gravity = Vector3.ZERO
	_smoke_trail.scale_amount_min = 1.10
	_smoke_trail.scale_amount_max = 3.05
	_smoke_trail.scale_amount_curve = _cached_smoke_curve
	_smoke_trail.color_ramp = _cached_smoke_ramp
	_smoke_trail.emitting = true
	add_child(_smoke_trail)

	_spark_trail = CPUParticles3D.new()
	_spark_trail.name = "FlareSparks"
	_spark_trail.mesh = _cached_spark_mesh
	_spark_trail.local_coords = false
	_spark_trail.amount = maxi(6, roundi(20.0 * budget))
	_spark_trail.lifetime = 0.65
	_spark_trail.direction = Vector3.BACK
	_spark_trail.spread = 62.0
	_spark_trail.initial_velocity_min = 6.5
	_spark_trail.initial_velocity_max = 14.5
	_spark_trail.gravity = Vector3.DOWN * 1.2
	_spark_trail.scale_amount_min = 0.06
	_spark_trail.scale_amount_max = 0.17
	_spark_trail.color = Color(1.0, 0.72, 0.28, 0.95)
	_spark_trail.emitting = true
	add_child(_spark_trail)
