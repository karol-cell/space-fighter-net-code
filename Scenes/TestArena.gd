class_name TestArena
extends Node3D

var match_seed: int = 0
var checkpoint_gates: Array[FPVGate] = []
var spawn_transforms: Array[Transform3D] = []

var _arena_generator: ArenaGenerator
var _generated_arena: Node3D
var _seed_request_timer: Timer
var _arena_generated: bool = false


func _ready() -> void:
	_configure_celestial_lighting()
	_clear_static_placeholders()

	_generated_arena = Node3D.new()
	_generated_arena.name = "GeneratedArena"
	add_child(_generated_arena)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_initialize_arena(_generate_match_seed())
		else:
			_seed_request_timer = Timer.new()
			_seed_request_timer.name = "MatchSeedRequestTimer"
			_seed_request_timer.wait_time = 0.75
			_seed_request_timer.timeout.connect(_request_match_seed_from_server)
			add_child(_seed_request_timer)
			_seed_request_timer.start()
			_request_match_seed.rpc_id(1)
	else:
		_initialize_arena(_generate_match_seed())


func _generate_match_seed() -> int:
	var seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	seed_rng.randomize()
	return seed_rng.randi()


func _clear_static_placeholders() -> void:
	var reference_objects: Node = get_node_or_null("ReferenceObjects")
	if reference_objects != null:
		remove_child(reference_objects)
		reference_objects.free()

	var celestial_bodies: Node = get_node_or_null("Landmarks/CelestialBodies")
	if celestial_bodies != null:
		for child: Node in celestial_bodies.get_children():
			if child.name.to_lower().begins_with("moon"):
				celestial_bodies.remove_child(child)
				child.free()

	var race_course: Node = get_node_or_null("Landmarks/RaceCourse")
	if race_course != null:
		var landmarks: Node = race_course.get_parent()
		landmarks.remove_child(race_course)
		race_course.free()


func _initialize_arena(seed_value: int) -> void:
	if _arena_generated:
		if match_seed != seed_value:
			push_error("TestArena received a conflicting match seed.")
		return

	match_seed = seed_value
	_arena_generator = ArenaGenerator.new()
	_arena_generator.generate_arena(match_seed, _generated_arena)
	checkpoint_gates = _arena_generator.checkpoint_gates
	spawn_transforms = _arena_generator.spawn_transforms
	if checkpoint_gates.is_empty() or spawn_transforms.size() != 8:
		push_error("TestArena failed to generate a complete arena layout.")
		return

	_arena_generated = true
	_configure_surface_materials()


@rpc("any_peer", "call_remote", "reliable")
func _request_match_seed() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_receive_match_seed.rpc_id(sender_id, match_seed)


@rpc("authority", "call_remote", "reliable")
func _receive_match_seed(seed_value: int) -> void:
	if _seed_request_timer != null:
		_seed_request_timer.stop()
	_initialize_arena(seed_value)


func _request_match_seed_from_server() -> void:
	if not multiplayer.has_multiplayer_peer():
		_seed_request_timer.stop()
		return
	_request_match_seed.rpc_id(1)


func _configure_celestial_lighting() -> void:
	var sun: Node3D = get_node_or_null("Landmarks/CelestialBodies/Sun") as Node3D
	var directional_light: DirectionalLight3D = get_node_or_null(
		"DirectionalLight3D"
	) as DirectionalLight3D
	if sun == null or directional_light == null:
		push_error("TestArena requires a Sun landmark and DirectionalLight3D.")
		return

	var solar_material: StandardMaterial3D = StandardMaterial3D.new()
	solar_material.albedo_color = Color(1.0, 0.82, 0.56)
	solar_material.emission_enabled = true
	solar_material.emission = Color(1.0, 0.68, 0.34)
	solar_material.emission_energy_multiplier = 1.4
	var sun_meshes: Array[Node] = sun.find_children("*", "MeshInstance3D", true, false)
	for sun_mesh_value: Node in sun_meshes:
		var sun_mesh: MeshInstance3D = sun_mesh_value as MeshInstance3D
		sun_mesh.material_override = solar_material
		sun_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	directional_light.global_position = sun.global_position
	directional_light.light_energy = 3.0
	directional_light.light_color = Color(1.0, 0.96, 0.9)
	directional_light.shadow_enabled = true
	directional_light.directional_shadow_max_distance = 2500.0
	directional_light.look_at(Vector3.ZERO, Vector3.UP)


func _configure_surface_materials() -> void:
	var moon_material: StandardMaterial3D = StandardMaterial3D.new()
	moon_material.vertex_color_use_as_albedo = false
	moon_material.albedo_color = Color(0.75, 0.77, 0.82)
	moon_material.roughness = 0.85
	moon_material.metallic = 0.0

	var crater_noise: FastNoiseLite = FastNoiseLite.new()
	crater_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	crater_noise.frequency = 0.035
	crater_noise.fractal_octaves = 4
	crater_noise.fractal_gain = 0.45
	var crater_ramp: Gradient = Gradient.new()
	crater_ramp.set_color(0, Color(0.55, 0.55, 0.55, 1.0))
	crater_ramp.set_color(1, Color(0.95, 0.95, 0.95, 1.0))
	var crater_texture: NoiseTexture2D = NoiseTexture2D.new()
	crater_texture.width = 512
	crater_texture.height = 512
	crater_texture.noise = crater_noise
	crater_texture.color_ramp = crater_ramp
	moon_material.albedo_texture = crater_texture
	moon_material.bump_enabled = true
	moon_material.bump_texture = crater_texture
	moon_material.bump_scale = 4.0

	var moon_nodes: Array[Node] = find_children("*", "Node", true, false)
	var moon_meshes: Dictionary[int, MeshInstance3D] = {}
	for moon_node: Node in moon_nodes:
		var node_name: String = moon_node.name.to_lower()
		var scene_path: String = moon_node.scene_file_path.to_lower()
		if (
			not node_name.contains("moon")
			and not node_name.contains("planet")
			and not scene_path.contains("moon")
		):
			continue

		if moon_node is MeshInstance3D:
			var root_mesh: MeshInstance3D = moon_node as MeshInstance3D
			moon_meshes[root_mesh.get_instance_id()] = root_mesh
		for mesh_value: Node in moon_node.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance: MeshInstance3D = mesh_value as MeshInstance3D
			moon_meshes[mesh_instance.get_instance_id()] = mesh_instance

	for mesh_instance: MeshInstance3D in moon_meshes.values():
		mesh_instance.layers = 1
		mesh_instance.material_override = moon_material
		_rebuild_moon_mesh_normals(mesh_instance)


func _rebuild_moon_mesh_normals(mesh_instance: MeshInstance3D) -> void:
	var source_mesh: Mesh = mesh_instance.mesh
	if source_mesh == null:
		_replace_moon_mesh_with_sphere(mesh_instance, AABB())
		return

	var rebuilt_mesh: ArrayMesh = null
	for surface_idx: int in range(source_mesh.get_surface_count()):
		if source_mesh.surface_get_primitive_type(surface_idx) != Mesh.PRIMITIVE_TRIANGLES:
			_replace_moon_mesh_with_sphere(mesh_instance, source_mesh.get_aabb())
			return

		var surface_tool: SurfaceTool = SurfaceTool.new()
		surface_tool.create_from(source_mesh, surface_idx)
		surface_tool.generate_normals()
		surface_tool.generate_tangents()
		rebuilt_mesh = surface_tool.commit(rebuilt_mesh)

	if rebuilt_mesh == null or not _has_valid_outward_normals(rebuilt_mesh):
		_replace_moon_mesh_with_sphere(mesh_instance, source_mesh.get_aabb())
		return
	mesh_instance.mesh = rebuilt_mesh


func _has_valid_outward_normals(mesh: Mesh) -> bool:
	if mesh.get_surface_count() == 0:
		return false
	var mesh_center: Vector3 = mesh.get_aabb().get_center()
	var checked_vertex_count: int = 0

	for surface_idx: int in range(mesh.get_surface_count()):
		var surface_arrays: Array = mesh.surface_get_arrays(surface_idx)
		var vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = surface_arrays[Mesh.ARRAY_NORMAL]
		if vertices.is_empty() or vertices.size() != normals.size():
			return false

		for vertex_idx: int in range(vertices.size()):
			var normal: Vector3 = normals[vertex_idx]
			if not normal.is_finite() or normal.length_squared() < 0.25:
				return false
			var outward: Vector3 = vertices[vertex_idx] - mesh_center
			if outward.length_squared() < 0.000001:
				continue
			if normal.normalized().dot(outward.normalized()) <= 0.0:
				return false
			checked_vertex_count += 1

	return checked_vertex_count > 0


func _replace_moon_mesh_with_sphere(
	mesh_instance: MeshInstance3D,
	original_bounds: AABB
) -> void:
	push_warning(
		"Moon mesh '%s' has no valid outward normals; using a SphereMesh fallback."
		% mesh_instance.get_path()
	)
	var fallback_sphere: SphereMesh = SphereMesh.new()
	var diameter: float = maxf(
		original_bounds.size.x,
		maxf(original_bounds.size.y, original_bounds.size.z)
	)
	fallback_sphere.radius = maxf(diameter * 0.5, 1.0)
	fallback_sphere.height = fallback_sphere.radius * 2.0
	fallback_sphere.center_offset = original_bounds.get_center()
	fallback_sphere.radial_segments = 64
	fallback_sphere.rings = 32
	mesh_instance.mesh = fallback_sphere


