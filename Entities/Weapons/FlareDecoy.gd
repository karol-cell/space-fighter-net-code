class_name FlareDecoy
extends Node3D

const FLARE_BURN_DURATION: float = 5.0
const FLARE_DRAG: float = 0.45
const FLARE_GRAVITY: float = 2.5

var _remaining_burn: float = FLARE_BURN_DURATION
var _flare_velocity: Vector3 = Vector3.ZERO
var _core_material: StandardMaterial3D
var _flare_light: OmniLight3D


func _ready() -> void:
	_create_visuals()


func configure(start_position: Vector3, initial_velocity: Vector3) -> void:
	global_position = start_position
	_flare_velocity = initial_velocity
	if _flare_velocity.length_squared() > 0.001:
		look_at(global_position + _flare_velocity, Vector3.UP)


func _process(delta: float) -> void:
	_remaining_burn = maxf(0.0, _remaining_burn - delta)
	if _remaining_burn <= 0.0:
		queue_free()
		return

	global_position += _flare_velocity * delta
	_flare_velocity += Vector3.DOWN * FLARE_GRAVITY * delta
	_flare_velocity *= exp(-FLARE_DRAG * delta)

	var flicker: float = 0.84 + 0.16 * absf(
		sin(Time.get_ticks_msec() * 0.035 + float(get_instance_id() % 997))
	)
	var final_second_fade: float = minf(1.0, _remaining_burn)
	_core_material.emission_energy_multiplier = 6.0 * flicker * final_second_fade
	_flare_light.light_energy = 3.5 * flicker * final_second_fade


func _create_visuals() -> void:
	var core_mesh_instance: MeshInstance3D = MeshInstance3D.new()
	core_mesh_instance.name = "FlareCore"
	var core_mesh: SphereMesh = SphereMesh.new()
	core_mesh.radius = 0.24
	core_mesh.height = 0.48
	core_mesh_instance.mesh = core_mesh
	_core_material = StandardMaterial3D.new()
	_core_material.albedo_color = Color(1.0, 0.72, 0.36)
	_core_material.emission_enabled = true
	_core_material.emission = Color(1.0, 0.55, 0.2)
	_core_material.emission_energy_multiplier = 6.0
	core_mesh_instance.material_override = _core_material
	add_child(core_mesh_instance)

	_flare_light = OmniLight3D.new()
	_flare_light.name = "FlareLight"
	_flare_light.light_color = Color(1.0, 0.65, 0.25)
	_flare_light.light_energy = 3.5
	_flare_light.omni_range = 35.0
	_flare_light.shadow_enabled = false
	add_child(_flare_light)

	var trail: CPUParticles3D = CPUParticles3D.new()
	trail.name = "FlareSmokeTrail"
	trail.mesh = SphereMesh.new()
	trail.local_coords = false
	trail.amount = 28
	trail.lifetime = 1.6
	trail.direction = Vector3.BACK
	trail.spread = 42.0
	trail.initial_velocity_min = 1.2
	trail.initial_velocity_max = 3.6
	trail.gravity = Vector3.ZERO
	trail.scale_amount_min = 0.25
	trail.scale_amount_max = 0.85
	trail.color_ramp = _create_smoke_color_ramp()
	var trail_mesh: SphereMesh = trail.mesh as SphereMesh
	trail_mesh.radius = 0.16
	trail_mesh.height = 0.32
	var trail_material: StandardMaterial3D = StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo = true
	trail_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	trail_mesh.material = trail_material
	trail.emitting = true
	add_child(trail)
	_create_spark_trail()


func _create_spark_trail() -> void:
	var spark_trail: CPUParticles3D = CPUParticles3D.new()
	spark_trail.name = "FlareSparks"
	spark_trail.mesh = SphereMesh.new()
	spark_trail.local_coords = false
	spark_trail.amount = 16
	spark_trail.lifetime = 0.55
	spark_trail.direction = Vector3.BACK
	spark_trail.spread = 58.0
	spark_trail.initial_velocity_min = 6.0
	spark_trail.initial_velocity_max = 13.0
	spark_trail.gravity = Vector3.DOWN * 2.5
	spark_trail.scale_amount_min = 0.06
	spark_trail.scale_amount_max = 0.16
	spark_trail.color = Color(1.0, 0.68, 0.26, 0.95)
	var spark_mesh: SphereMesh = spark_trail.mesh as SphereMesh
	spark_mesh.radius = 0.07
	spark_mesh.height = 0.14
	var spark_material: StandardMaterial3D = StandardMaterial3D.new()
	spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_material.vertex_color_use_as_albedo = true
	spark_material.emission_enabled = true
	spark_material.emission = Color(1.0, 0.5, 0.12)
	spark_material.emission_energy_multiplier = 2.0
	spark_mesh.material = spark_material
	spark_trail.emitting = true
	add_child(spark_trail)


func _create_smoke_color_ramp() -> Gradient:
	var color_gradient: Gradient = Gradient.new()
	color_gradient.colors = PackedColorArray([
		Color(1.0, 0.88, 0.58, 0.95),
		Color(1.0, 0.48, 0.16, 0.82),
		Color(0.58, 0.58, 0.58, 0.42),
		Color(0.38, 0.4, 0.42, 0.0)
	])
	color_gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])
	return color_gradient
