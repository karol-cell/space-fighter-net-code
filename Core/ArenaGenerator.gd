class_name ArenaGenerator
extends RefCounted

signal progress_updated(percent: float, status_text: String)

const MOON_SCENE: PackedScene = preload("res://Assets/Models/moon.glb")
const MEDIUM_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateMedium.tscn")
const LARGE_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateLarge.tscn")
const CHECKPOINT_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateCheckpoint.tscn")

const CANONICAL_MOON_RADIUS: float = 18.0
const OBSTACLE_COLLISION_LAYER: int = 1
const HUB_RADIUS: float = SpawnHub.HUB_RADIUS
const SPAWN_RADIUS: float = 24.0
const SAFE_ZONE_RADIUS: float = 125.0
const CHECKPOINT_MIN_RADIUS: float = 620.0
const CHECKPOINT_MAX_RADIUS: float = 740.0
const CHECKPOINT_MIN_SEPARATION: float = 200.0
const MOON_MIN_RADIUS: float = 125.0
const MOON_MAX_RADIUS: float = 525.0
const MOON_MIN_CENTER_RADIUS: float = 115.0
const MOON_MIN_CLEARANCE: float = 14.0
const MOON_GATE_CLEARANCE: float = 28.0
const MOON_MAX_ATTEMPTS: int = 220
const MOON_YIELD_INTERVAL: int = 16
const POWER_GATE_MIN_RADIUS: float = 155.0
const POWER_GATE_MAX_RADIUS: float = 470.0
const POWER_GATE_MIN_CLEARANCE: float = 42.0
const DM_OUTER_SPAWN_RADIUS: float = 610.0
const DM_BOUNDARY_SHELL_RADIUS: float = 650.0
const DM_SPAWN_POINT_COUNT: int = 16
const MAX_ATTEMPTS: int = 150

var checkpoint_gates: Array[FPVGate] = []
var spawn_transforms: Array[Transform3D] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _checkpoint_positions: Array[Vector3] = []
var _moon_positions: Array[Vector3] = []
var _moon_radii: Array[float] = []
var _power_gate_positions: Array[Vector3] = []
var _power_gate_radii: Array[float] = []
var _all_gate_positions: Array[Vector3] = []
var _all_gate_radii: Array[float] = []
var _canonical_moon_mesh: ArrayMesh
var _moon_material: StandardMaterial3D
var _moon_normal_texture: NoiseTexture2D


func generate_arena(
	match_seed: int,
	generated_arena: Node3D,
	moon_density: int = 1,
	powerups_enabled: bool = true
) -> bool:
	var tree: SceneTree = generated_arena.get_tree()
	if tree == null:
		push_error("ArenaGenerator requires the generated arena to be inside the scene tree.")
		return false

	var start_time: int = Time.get_ticks_msec()
	_rng.seed = match_seed
	checkpoint_gates.clear()
	spawn_transforms.clear()
	_checkpoint_positions.clear()
	_moon_positions.clear()
	_moon_radii.clear()
	_power_gate_positions.clear()
	_power_gate_radii.clear()
	_all_gate_positions.clear()
	_all_gate_radii.clear()
	_canonical_moon_mesh = null
	_moon_material = null
	_moon_normal_texture = null

	progress_updated.emit(15.0, "Synthesizing lunar terrain & crater textures...")
	await tree.process_frame
	if not _build_moon_assets():
		return false

	var spawn_hub: Node3D = Node3D.new()
	spawn_hub.name = "CentralSpawnHub"
	generated_arena.add_child(spawn_hub)

	var checkpoint_zone: Node3D = Node3D.new()
	checkpoint_zone.name = "CheckpointZone"
	generated_arena.add_child(checkpoint_zone)

	var moon_field: Node3D = Node3D.new()
	moon_field.name = "MoonField"
	generated_arena.add_child(moon_field)

	var power_up_zone: Node3D = Node3D.new()
	power_up_zone.name = "PowerUpZone"
	generated_arena.add_child(power_up_zone)

	progress_updated.emit(40.0, "Deploying central spawn hub & outer checkpoints...")
	await tree.process_frame
	_create_hub_marker(spawn_hub)
	var checkpoints_generated: bool = await _generate_checkpoint_gates(
		checkpoint_zone,
		tree
	)
	if not checkpoints_generated:
		return false

	progress_updated.emit(70.0, "Populating inner asteroid & moon field...")
	await tree.process_frame
	var moons_generated: bool = await _generate_moons(moon_field, tree, moon_density, MOON_MIN_CENTER_RADIUS)
	if not moons_generated:
		return false

	if powerups_enabled:
		progress_updated.emit(90.0, "Calibrating shield & hull power-up gates...")
		await tree.process_frame
		var power_gates_generated: bool = await _generate_power_up_gates(
			power_up_zone,
			tree,
			POWER_GATE_MIN_RADIUS,
			POWER_GATE_MAX_RADIUS
		)
		if not power_gates_generated:
			return false

	_generate_spawn_transforms(spawn_hub)
	progress_updated.emit(100.0, "Sector ready")
	var elapsed_ms: int = Time.get_ticks_msec() - start_time
	print("[ArenaGenerator] Built arena seed=%d in %d ms" % [match_seed, elapsed_ms])
	return true


func generate_deathmatch_arena(
	match_seed: int,
	generated_arena: Node3D,
	moon_density: int = 1,
	powerups_enabled: bool = true
) -> bool:
	var tree: SceneTree = generated_arena.get_tree()
	if tree == null:
		push_error("ArenaGenerator requires the generated arena to be inside the scene tree.")
		return false

	var start_time: int = Time.get_ticks_msec()
	_rng.seed = match_seed
	checkpoint_gates.clear()
	spawn_transforms.clear()
	_checkpoint_positions.clear()
	_moon_positions.clear()
	_moon_radii.clear()
	_power_gate_positions.clear()
	_power_gate_radii.clear()
	_all_gate_positions.clear()
	_all_gate_radii.clear()
	_canonical_moon_mesh = null
	_moon_material = null
	_moon_normal_texture = null

	progress_updated.emit(15.0, "Synthesizing combat sector lunar terrain...")
	await tree.process_frame
	if not _build_moon_assets():
		return false

	var outer_spawn_zone: Node3D = Node3D.new()
	outer_spawn_zone.name = "OuterSpawnSphere"
	generated_arena.add_child(outer_spawn_zone)

	var moon_field: Node3D = Node3D.new()
	moon_field.name = "InnerMoonSphere"
	generated_arena.add_child(moon_field)

	var power_up_zone: Node3D = Node3D.new()
	power_up_zone.name = "InnerPowerUpGates"
	generated_arena.add_child(power_up_zone)

	progress_updated.emit(45.0, "Generating inner combat sphere moons...")
	await tree.process_frame
	var moons_generated: bool = await _generate_moons(moon_field, tree, moon_density, 36.0)
	if not moons_generated:
		return false

	if powerups_enabled:
		progress_updated.emit(78.0, "Deploying inner sphere tactical power-up gates...")
		await tree.process_frame
		var power_gates_generated: bool = await _generate_power_up_gates(
			power_up_zone,
			tree,
			55.0,
			POWER_GATE_MAX_RADIUS
		)
		if not power_gates_generated:
			return false

	progress_updated.emit(92.0, "Calibrating outer spawn sphere perimeter...")
	await tree.process_frame
	_create_outer_deathmatch_shell(outer_spawn_zone)
	_generate_deathmatch_outer_spawns(outer_spawn_zone)
	progress_updated.emit(100.0, "Deathmatch sector ready")
	var elapsed_ms: int = Time.get_ticks_msec() - start_time
	print("[ArenaGenerator] Built 2-sphere Deathmatch arena seed=%d in %d ms" % [match_seed, elapsed_ms])
	return true


func _create_outer_deathmatch_shell(parent: Node3D) -> void:
	var shell_mesh: SphereMesh = SphereMesh.new()
	shell_mesh.radius = DM_BOUNDARY_SHELL_RADIUS
	shell_mesh.height = DM_BOUNDARY_SHELL_RADIUS * 2.0
	shell_mesh.radial_segments = 20
	shell_mesh.rings = 10

	var wire_material: StandardMaterial3D = StandardMaterial3D.new()
	wire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wire_material.albedo_color = Color(1.0, 0.34, 0.20, 0.16)
	wire_material.emission_enabled = true
	wire_material.emission = Color(1.0, 0.28, 0.14)
	wire_material.emission_energy_multiplier = 0.75

	var faces: PackedVector3Array = shell_mesh.get_faces()
	var wire_mesh: ImmediateMesh = ImmediateMesh.new()
	wire_mesh.surface_begin(Mesh.PRIMITIVE_LINES, wire_material)
	var seen_edges: Dictionary[String, bool] = {}
	for face_index: int in range(0, faces.size(), 3):
		for edge_index: int in range(3):
			var start_vertex: Vector3 = faces[face_index + edge_index]
			var end_vertex: Vector3 = faces[face_index + ((edge_index + 1) % 3)]
			var start_key: String = _sphere_vertex_key(start_vertex)
			var end_key: String = _sphere_vertex_key(end_vertex)
			var edge_key: String = start_key + "|" + end_key
			var reverse_edge_key: String = end_key + "|" + start_key
			if seen_edges.has(edge_key) or seen_edges.has(reverse_edge_key):
				continue
			seen_edges[edge_key] = true
			wire_mesh.surface_add_vertex(start_vertex)
			wire_mesh.surface_add_vertex(end_vertex)
	wire_mesh.surface_end()

	var wire_instance: MeshInstance3D = MeshInstance3D.new()
	wire_instance.name = "OuterPerimeterWireframe"
	wire_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wire_instance.mesh = wire_mesh
	parent.add_child(wire_instance)


func _generate_deathmatch_outer_spawns(parent: Node3D) -> void:
	var golden_angle: float = PI * (3.0 - sqrt(5.0))
	for i: int in range(DM_SPAWN_POINT_COUNT):
		var y: float = 1.0 - (float(i) / float(DM_SPAWN_POINT_COUNT - 1)) * 1.75 + 0.0
		y = clampf(1.0 - (2.0 * (float(i) + 0.5) / float(DM_SPAWN_POINT_COUNT)), -0.88, 0.88)
		var r_xz: float = sqrt(maxf(0.0, 1.0 - y * y))
		var theta: float = golden_angle * float(i)
		var unit_dir: Vector3 = Vector3(cos(theta) * r_xz, y, sin(theta) * r_xz).normalized()
		var spawn_pos: Vector3 = unit_dir * DM_OUTER_SPAWN_RADIUS

		# Push outward slightly if any moon happens to sit near the outer shell
		for m_idx: int in range(_moon_positions.size()):
			var clearance: float = _moon_radii[m_idx] + 28.0
			if spawn_pos.distance_to(_moon_positions[m_idx]) < clearance:
				var push_dir: Vector3 = (spawn_pos - _moon_positions[m_idx]).normalized()
				if push_dir.length_squared() < 0.01:
					push_dir = unit_dir
				spawn_pos = _moon_positions[m_idx] + push_dir * clearance

		var inward_dir: Vector3 = (Vector3.ZERO - spawn_pos).normalized()
		var spawn_transform: Transform3D = Transform3D(
			Basis.looking_at(inward_dir, _safe_up_for_direction(inward_dir)),
			spawn_pos
		)
		spawn_transforms.append(spawn_transform)

		var marker: Marker3D = Marker3D.new()
		marker.name = "OuterSpawnPoint%02d" % (i + 1)
		marker.transform = spawn_transform
		parent.add_child(marker)


func generate_player_routes(
	player_ids: Array[int],
	checkpoints: Array[FPVGate],
	legs_count: int = 6
) -> Dictionary:
	if player_ids.is_empty() or checkpoints.size() < legs_count or legs_count <= 0:
		push_error("ArenaGenerator requires players and enough checkpoints for race routes.")
		return {}
	if spawn_transforms.is_empty():
		push_error("ArenaGenerator must generate spawn transforms before race routes.")
		return {}

	var candidate_count: int = 256
	var candidate_routes: Array[PackedInt32Array] = []
	var route_average_distances: Array[float] = []
	var candidate_attempts: int = 0
	while candidate_routes.size() < candidate_count and candidate_attempts < 8192:
		candidate_attempts += 1
		var route_indices: PackedInt32Array = _build_route_candidate(checkpoints, legs_count)
		if route_indices.size() != legs_count:
			continue
		candidate_routes.append(route_indices)
		route_average_distances.append(_average_route_distance(route_indices, checkpoints))

	if candidate_routes.is_empty():
		push_error("ArenaGenerator could not construct a valid cross-center checkpoint route.")
		return {}

	route_average_distances.sort()
	var median_index: int = floori(float(route_average_distances.size()) / 2.0)
	var target_distance: float = route_average_distances[median_index]
	var selected_route_indices: Array[int] = []
	for peer_id: int in player_ids:
		var spawn_index: int = posmod(peer_id - 1, spawn_transforms.size())
		var spawn_point: Vector3 = spawn_transforms[spawn_index].origin
		var best_candidate_index: int = 0
		var best_distance_error: float = INF
		for candidate_index: int in range(candidate_routes.size()):
			var total_distance: float = _route_total_distance(
				candidate_routes[candidate_index],
				checkpoints,
				spawn_point
			)
			var distance_error: float = absf(total_distance - target_distance)
			if distance_error < best_distance_error:
				best_candidate_index = candidate_index
				best_distance_error = distance_error
		selected_route_indices.append(best_candidate_index)

	var all_spawn_distances: Array[float] = []
	for spawn_index: int in range(spawn_transforms.size()):
		var best_candidate_index: int = 0
		var best_distance_error: float = INF
		for candidate_index: int in range(candidate_routes.size()):
			var total_distance: float = _route_total_distance(
				candidate_routes[candidate_index],
				checkpoints,
				spawn_transforms[spawn_index].origin
			)
			var distance_error: float = absf(total_distance - target_distance)
			if distance_error < best_distance_error:
				best_candidate_index = candidate_index
				best_distance_error = distance_error
		all_spawn_distances.append(_route_total_distance(
			candidate_routes[best_candidate_index],
			checkpoints,
			spawn_transforms[spawn_index].origin
		))

	if _distance_spread_ratio(all_spawn_distances) > 0.03:
		var fairest_candidate_index: int = 0
		var fairest_spread_ratio: float = INF
		for candidate_index: int in range(candidate_routes.size()):
			var candidate_distances: Array[float] = []
			for spawn_index: int in range(spawn_transforms.size()):
				candidate_distances.append(_route_total_distance(
					candidate_routes[candidate_index],
					checkpoints,
					spawn_transforms[spawn_index].origin
				))
			var spread_ratio: float = _distance_spread_ratio(candidate_distances)
			if spread_ratio < fairest_spread_ratio:
				fairest_candidate_index = candidate_index
				fairest_spread_ratio = spread_ratio
		if fairest_spread_ratio > 0.03:
			push_error("ArenaGenerator could not equalize route lengths within 3 percent.")
			return {}
		for player_index: int in range(selected_route_indices.size()):
			selected_route_indices[player_index] = fairest_candidate_index

	var routes_by_player: Dictionary[int, Array] = {}
	for player_index: int in range(player_ids.size()):
		var route: Array[FPVGate] = []
		var route_indices: PackedInt32Array = candidate_routes[selected_route_indices[player_index]]
		for checkpoint_index: int in route_indices:
			route.append(checkpoints[checkpoint_index])
		routes_by_player[player_ids[player_index]] = route
	return routes_by_player


func _build_route_candidate(
	checkpoints: Array[FPVGate],
	legs_count: int
) -> PackedInt32Array:
	var route_indices: PackedInt32Array = PackedInt32Array()
	for leg_index: int in range(legs_count):
		var eligible_indices: Array[int] = []
		for checkpoint_index: int in range(checkpoints.size()):
			if route_indices.has(checkpoint_index):
				continue
			if leg_index == 0:
				eligible_indices.append(checkpoint_index)
				continue
			var previous_direction: Vector3 = checkpoints[route_indices[-1]].global_position.normalized()
			var next_direction: Vector3 = checkpoints[checkpoint_index].global_position.normalized()
			if previous_direction.dot(next_direction) <= -0.65:
				eligible_indices.append(checkpoint_index)
		if eligible_indices.is_empty():
			return PackedInt32Array()
		route_indices.append(eligible_indices[_rng.randi_range(0, eligible_indices.size() - 1)])
	return route_indices


func _average_route_distance(
	route_indices: PackedInt32Array,
	checkpoints: Array[FPVGate]
) -> float:
	var total_distance: float = 0.0
	for spawn_transform: Transform3D in spawn_transforms:
		total_distance += _route_total_distance(route_indices, checkpoints, spawn_transform.origin)
	return total_distance / float(spawn_transforms.size())


func _route_total_distance(
	route_indices: PackedInt32Array,
	checkpoints: Array[FPVGate],
	spawn_point: Vector3
) -> float:
	var previous_point: Vector3 = spawn_point
	var total_distance: float = 0.0
	for checkpoint_index: int in route_indices:
		var checkpoint_point: Vector3 = checkpoints[checkpoint_index].global_position
		total_distance += previous_point.distance_to(checkpoint_point)
		previous_point = checkpoint_point
	return total_distance + previous_point.distance_to(spawn_point)


func _distance_spread_ratio(distances: Array[float]) -> float:
	if distances.size() < 2:
		return 0.0
	var minimum_distance: float = distances[0]
	var maximum_distance: float = distances[0]
	var average_distance: float = 0.0
	for distance: float in distances:
		minimum_distance = minf(minimum_distance, distance)
		maximum_distance = maxf(maximum_distance, distance)
		average_distance += distance
	average_distance /= float(distances.size())
	return (maximum_distance - minimum_distance) / maxf(average_distance, 0.001)


func _build_moon_assets() -> bool:
	var moon_sample: Node3D = MOON_SCENE.instantiate() as Node3D
	if moon_sample == null:
		push_error("ArenaGenerator could not instantiate the moon model for asset preparation.")
		return false

	var moon_mesh_nodes: Array[Node] = moon_sample.find_children(
		"*", "MeshInstance3D", true, false
	)
	if moon_sample is MeshInstance3D:
		moon_mesh_nodes.push_front(moon_sample)
	var mesh_built: bool = _build_canonical_moon_mesh(moon_mesh_nodes, moon_sample)
	moon_sample.free()
	if not mesh_built:
		return false

	_moon_material = StandardMaterial3D.new()
	_moon_material.vertex_color_use_as_albedo = false
	_moon_material.albedo_color = Color(0.75, 0.77, 0.82)
	_moon_material.roughness = 0.85
	_moon_material.metallic = 0.0

	var crater_noise: FastNoiseLite = FastNoiseLite.new()
	crater_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	crater_noise.frequency = 0.035
	crater_noise.fractal_octaves = 4
	crater_noise.fractal_gain = 0.45
	var crater_ramp: Gradient = Gradient.new()
	crater_ramp.set_color(0, Color(0.55, 0.55, 0.55, 1.0))
	crater_ramp.set_color(1, Color(0.95, 0.95, 0.95, 1.0))
	var crater_texture: NoiseTexture2D = NoiseTexture2D.new()
	crater_texture.width = 256
	crater_texture.height = 256
	crater_texture.noise = crater_noise
	crater_texture.color_ramp = crater_ramp
	_moon_material.albedo_texture = crater_texture
	_moon_normal_texture = NoiseTexture2D.new()
	_moon_normal_texture.width = 256
	_moon_normal_texture.height = 256
	_moon_normal_texture.noise = crater_noise
	_moon_normal_texture.color_ramp = crater_ramp
	_moon_normal_texture.as_normal_map = true
	_moon_material.normal_texture = _moon_normal_texture
	_moon_material.normal_scale = 4.0
	refresh_graphics_quality()
	return true


func refresh_graphics_quality() -> void:
	if _moon_material == null:
		return
	_moon_material.normal_enabled = SettingsManager.are_moon_normal_maps_enabled()


func _build_canonical_moon_mesh(mesh_nodes: Array[Node], moon_root: Node3D) -> bool:
	var transformed_vertices: Array[Vector3] = []
	for mesh_node: Node in mesh_nodes:
		var mesh_instance: MeshInstance3D = mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_to_root: Transform3D = _get_transform_to_root(mesh_instance, moon_root)
		for surface_idx: int in range(mesh_instance.mesh.get_surface_count()):
			if mesh_instance.mesh.surface_get_primitive_type(surface_idx) != Mesh.PRIMITIVE_TRIANGLES:
				push_error("ArenaGenerator moon meshes must use triangle surfaces.")
				return false
			var surface_arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_idx)
			var vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				transformed_vertices.append(mesh_to_root * vertex)

	if transformed_vertices.is_empty():
		push_error("ArenaGenerator found no vertices in the moon model.")
		return false

	var centroid: Vector3 = Vector3.ZERO
	for vertex: Vector3 in transformed_vertices:
		centroid += vertex
	centroid /= float(transformed_vertices.size())

	var raw_radius: float = 0.0
	for vertex: Vector3 in transformed_vertices:
		raw_radius = maxf(raw_radius, vertex.distance_to(centroid))
	if raw_radius <= 0.0:
		push_error("ArenaGenerator calculated an invalid moon radius.")
		return false

	var normalization_scale: float = CANONICAL_MOON_RADIUS / raw_radius
	var surface_tool: SurfaceTool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vertex_offset: int = 0
	for mesh_node: Node in mesh_nodes:
		var mesh_instance: MeshInstance3D = mesh_node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var mesh_to_root: Transform3D = _get_transform_to_root(mesh_instance, moon_root)
		for surface_idx: int in range(mesh_instance.mesh.get_surface_count()):
			var surface_arrays: Array = mesh_instance.mesh.surface_get_arrays(surface_idx)
			var vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = PackedVector2Array()
			var uv_array: Variant = surface_arrays[Mesh.ARRAY_TEX_UV]
			if uv_array is PackedVector2Array:
				uvs = uv_array
			var indices: PackedInt32Array = PackedInt32Array()
			var index_array: Variant = surface_arrays[Mesh.ARRAY_INDEX]
			if index_array is PackedInt32Array:
				indices = index_array
			for vertex_idx: int in range(vertices.size()):
				_append_canonical_moon_vertex(
					surface_tool,
					vertices,
					uvs,
					vertex_idx,
					mesh_to_root,
					centroid,
					normalization_scale
				)
			if indices.is_empty():
				for vertex_idx: int in range(vertices.size()):
					surface_tool.add_index(vertex_offset + vertex_idx)
			else:
				for vertex_idx: int in indices:
					surface_tool.add_index(vertex_offset + vertex_idx)
			vertex_offset += vertices.size()

	surface_tool.generate_normals()
	surface_tool.generate_tangents()
	_canonical_moon_mesh = surface_tool.commit() as ArrayMesh
	if _canonical_moon_mesh == null or not _has_valid_outward_normals(_canonical_moon_mesh):
		push_error("ArenaGenerator could not rebuild valid moon normals.")
		return false
	return true


func _append_canonical_moon_vertex(
	surface_tool: SurfaceTool,
	vertices: PackedVector3Array,
	uvs: PackedVector2Array,
	vertex_idx: int,
	mesh_to_root: Transform3D,
	centroid: Vector3,
	normalization_scale: float
) -> void:
	if vertex_idx < uvs.size():
		surface_tool.set_uv(uvs[vertex_idx])
	else:
		surface_tool.set_uv(Vector2.ZERO)
	var root_vertex: Vector3 = mesh_to_root * vertices[vertex_idx]
	surface_tool.add_vertex((root_vertex - centroid) * normalization_scale)


func _get_transform_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var relative_transform: Transform3D = Transform3D.IDENTITY
	var current: Node = node
	while current != root:
		if current == null or not current is Node3D:
			push_error("ArenaGenerator found a moon mesh outside its model hierarchy.")
			return Transform3D.IDENTITY
		relative_transform = (current as Node3D).transform * relative_transform
		current = current.get_parent()
	if current != root:
		push_error("ArenaGenerator found a moon mesh outside its model hierarchy.")
		return Transform3D.IDENTITY
	return root.transform * relative_transform


func _has_valid_outward_normals(mesh: Mesh) -> bool:
	if mesh.get_surface_count() == 0:
		return false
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
			var outward: Vector3 = vertices[vertex_idx]
			if outward.length_squared() < 0.000001:
				continue
			if normal.normalized().dot(outward.normalized()) <= 0.0:
				return false
			checked_vertex_count += 1

	return checked_vertex_count > 0


func _create_hub_marker(parent: Node3D) -> void:
	var marker: Node3D = Node3D.new()
	marker.name = "SpawnSphere"
	parent.add_child(marker)

	var sphere_mesh: SphereMesh = SphereMesh.new()
	sphere_mesh.radius = HUB_RADIUS
	sphere_mesh.height = HUB_RADIUS * 2.0
	sphere_mesh.radial_segments = 24
	sphere_mesh.rings = 12

	var sphere_material: StandardMaterial3D = StandardMaterial3D.new()
	sphere_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	sphere_material.albedo_color = Color(0.12, 0.62, 0.78, 0.08)
	sphere_material.emission_enabled = true
	sphere_material.emission = Color(0.08, 0.48, 0.68)
	sphere_material.emission_energy_multiplier = 0.35

	var sphere_instance: MeshInstance3D = MeshInstance3D.new()
	sphere_instance.name = "TranslucentSphere"
	sphere_instance.mesh = sphere_mesh
	sphere_instance.material_override = sphere_material
	marker.add_child(sphere_instance)

	var wire_material: StandardMaterial3D = StandardMaterial3D.new()
	wire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wire_material.albedo_color = Color(0.20, 0.82, 1.0, 0.8)
	wire_material.emission_enabled = true
	wire_material.emission = Color(0.08, 0.52, 0.82)
	wire_material.emission_energy_multiplier = 1.2
	var faces: PackedVector3Array = sphere_mesh.get_faces()
	var wire_mesh: ImmediateMesh = ImmediateMesh.new()
	wire_mesh.surface_begin(Mesh.PRIMITIVE_LINES, wire_material)
	var seen_edges: Dictionary[String, bool] = {}
	for face_index: int in range(0, faces.size(), 3):
		for edge_index: int in range(3):
			var start_vertex: Vector3 = faces[face_index + edge_index]
			var end_vertex: Vector3 = faces[face_index + ((edge_index + 1) % 3)]
			var start_key: String = _sphere_vertex_key(start_vertex)
			var end_key: String = _sphere_vertex_key(end_vertex)
			var edge_key: String = start_key + "|" + end_key
			var reverse_edge_key: String = end_key + "|" + start_key
			if seen_edges.has(edge_key) or seen_edges.has(reverse_edge_key):
				continue
			seen_edges[edge_key] = true
			wire_mesh.surface_add_vertex(start_vertex * 1.002)
			wire_mesh.surface_add_vertex(end_vertex * 1.002)
	wire_mesh.surface_end()

	var wire_instance: MeshInstance3D = MeshInstance3D.new()
	wire_instance.name = "GeodesicWireframe"
	wire_instance.mesh = wire_mesh
	marker.add_child(wire_instance)


func _sphere_vertex_key(vertex: Vector3) -> String:
	return "%d,%d,%d" % [
		roundi(vertex.x * 10000.0),
		roundi(vertex.y * 10000.0),
		roundi(vertex.z * 10000.0)
	]


func _generate_checkpoint_gates(parent: Node3D, tree: SceneTree) -> bool:
	var gate_count: int = _rng.randi_range(14, 16)
	for gate_index: int in range(gate_count):
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(MAX_ATTEMPTS):
			candidate = _random_sphere_position(
				CHECKPOINT_MIN_RADIUS,
				CHECKPOINT_MAX_RADIUS
			)
			if _is_checkpoint_position_clear(candidate):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all checkpoint gates.")
			return false

		var gate: FPVGate = _create_gate(
			parent,
			"CheckpointGate%02d" % (gate_index + 1),
			candidate,
			FPVGate.GateSize.CHECKPOINT,
			FPVGate.GateType.PATH
		)
		if gate == null:
			return false

		checkpoint_gates.append(gate)
		_checkpoint_positions.append(candidate)
		_all_gate_positions.append(candidate)
		_all_gate_radii.append(gate.gate_inner_radius)
		await tree.process_frame

	return true


func _is_checkpoint_position_clear(candidate: Vector3) -> bool:
	for index: int in range(_checkpoint_positions.size()):
		if candidate.distance_to(_checkpoint_positions[index]) < CHECKPOINT_MIN_SEPARATION:
			return false
	return true


func _generate_moons(
	parent: Node3D,
	tree: SceneTree,
	moon_density: int = 1,
	min_center_radius: float = MOON_MIN_CENTER_RADIUS
) -> bool:
	var min_moons: int = 120
	var max_moons: int = 150
	if moon_density <= 0:
		min_moons = 68
		max_moons = 88
	elif moon_density >= 2:
		min_moons = 155
		max_moons = 182
	var moon_count: int = _rng.randi_range(min_moons, max_moons)
	for moon_index: int in range(moon_count):
		var moon_scale: float = _rng.randf_range(0.45, 2.45)
		var moon_radius: float = CANONICAL_MOON_RADIUS * moon_scale
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(MOON_MAX_ATTEMPTS):
			candidate = _random_moon_position(min_center_radius)
			if _is_moon_position_clear(candidate, moon_radius, min_center_radius):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all generated moons.")
			return false

		var moon_body: StaticBody3D = StaticBody3D.new()
		moon_body.name = "GeneratedMoon%02d" % (moon_index + 1)
		moon_body.position = candidate
		moon_body.rotation = Vector3(
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU)
		)
		moon_body.scale = Vector3.ONE * moon_scale
		moon_body.collision_layer = OBSTACLE_COLLISION_LAYER
		moon_body.collision_mask = 0

		var moon_mesh_instance: MeshInstance3D = MeshInstance3D.new()
		moon_mesh_instance.name = "MoonSurface"
		moon_mesh_instance.transform = Transform3D.IDENTITY
		moon_mesh_instance.mesh = _canonical_moon_mesh
		moon_mesh_instance.material_override = _moon_material
		moon_mesh_instance.layers = 1
		moon_body.add_child(moon_mesh_instance)

		var moon_collision: CollisionShape3D = CollisionShape3D.new()
		moon_collision.name = "CollisionShape3D"
		var sphere_shape: SphereShape3D = SphereShape3D.new()
		sphere_shape.radius = CANONICAL_MOON_RADIUS * 0.96
		moon_collision.shape = sphere_shape
		moon_collision.transform = Transform3D.IDENTITY
		moon_body.add_child(moon_collision)
		parent.add_child(moon_body)

		_moon_positions.append(candidate)
		_moon_radii.append(moon_radius)
		if (moon_index + 1) % MOON_YIELD_INTERVAL == 0:
			await tree.process_frame

	return true


func _is_moon_position_clear(
	candidate: Vector3,
	moon_radius: float,
	min_center_radius: float = MOON_MIN_CENTER_RADIUS
) -> bool:
	if candidate.length() < min_center_radius:
		return false

	for index: int in range(_moon_positions.size()):
		var required_distance: float = (
			moon_radius + _moon_radii[index] + MOON_MIN_CLEARANCE
		)
		if candidate.distance_to(_moon_positions[index]) < required_distance:
			return false

	for gate_index: int in range(_all_gate_positions.size()):
		var required_gate_distance: float = (
			moon_radius + MOON_GATE_CLEARANCE + _all_gate_radii[gate_index]
		)
		if candidate.distance_to(_all_gate_positions[gate_index]) < required_gate_distance:
			return false

	return true


func _random_moon_position(min_center_radius: float = MOON_MIN_RADIUS) -> Vector3:
	var direction: Vector3 = Vector3(
		_rng.randfn(),
		_rng.randfn(),
		_rng.randfn()
	)
	if direction.length_squared() < 0.000001:
		direction = Vector3.UP
	var min_r: float = maxf(36.0, min_center_radius)
	var minimum_radius_cubed: float = pow(min_r, 3.0)
	var maximum_radius_cubed: float = pow(MOON_MAX_RADIUS, 3.0)
	var radius: float = pow(
		_rng.randf_range(minimum_radius_cubed, maximum_radius_cubed),
		1.0 / 3.0
	)
	return direction.normalized() * radius


func _generate_power_up_gates(
	parent: Node3D,
	tree: SceneTree,
	min_gate_radius: float = POWER_GATE_MIN_RADIUS,
	max_gate_radius: float = POWER_GATE_MAX_RADIUS
) -> bool:
	var gate_count: int = _rng.randi_range(15, 20)
	var powerup_types: Array[int] = [
		FPVGate.GateType.SHIELD,
		FPVGate.GateType.HEALTH,
		FPVGate.GateType.FLARES,
		FPVGate.GateType.MISSILE
	]
	var first_type_index: int = _rng.randi_range(0, powerup_types.size() - 1)

	for gate_index: int in range(gate_count):
		var gate_size_index: FPVGate.GateSize = _rng.randi_range(
			FPVGate.GateSize.MEDIUM,
			FPVGate.GateSize.LARGE
		) as FPVGate.GateSize
		var gate_radius: float = (
			FPVGate.BASE_TRIGGER_RADIUS
			* FPVGate.GATE_SCALE_FACTORS[int(gate_size_index)]
		)
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(MAX_ATTEMPTS):
			candidate = _random_sphere_position(
				min_gate_radius,
				max_gate_radius
			)
			if _is_power_gate_position_clear(candidate, gate_radius):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all inner power-up gates.")
			return false

		var gate_type: FPVGate.GateType = powerup_types[
			(first_type_index + gate_index) % powerup_types.size()
		] as FPVGate.GateType
		var gate: FPVGate = _create_gate(
			parent,
			"PowerUpGate%02d" % (gate_index + 1),
			candidate,
			gate_size_index,
			gate_type
		)
		if gate == null:
			return false
		match gate_type:
			FPVGate.GateType.SHIELD:
				gate.effect_amount = 50.0
			FPVGate.GateType.HEALTH:
				gate.effect_amount = 40.0
			FPVGate.GateType.FLARES:
				gate.effect_amount = 0.0

		_power_gate_positions.append(candidate)
		_power_gate_radii.append(gate.gate_inner_radius)
		_all_gate_positions.append(candidate)
		_all_gate_radii.append(gate.gate_inner_radius)
		await tree.process_frame

	return true


func _is_power_gate_position_clear(
	candidate: Vector3,
	gate_radius: float
) -> bool:
	for index: int in range(_moon_positions.size()):
		var required_distance: float = (
			_moon_radii[index] + POWER_GATE_MIN_CLEARANCE + gate_radius
		)
		if candidate.distance_to(_moon_positions[index]) < required_distance:
			return false

	for index: int in range(_all_gate_positions.size()):
		var required_distance: float = (
			_all_gate_radii[index] + POWER_GATE_MIN_CLEARANCE + gate_radius
		)
		if candidate.distance_to(_all_gate_positions[index]) < required_distance:
			return false

	return true


func _create_gate(
	parent: Node3D,
	gate_name: String,
	gate_position: Vector3,
	gate_size_index: FPVGate.GateSize,
	gate_type: FPVGate.GateType
) -> FPVGate:
	var gate_scene: PackedScene = MEDIUM_GATE_SCENE
	match gate_size_index:
		FPVGate.GateSize.LARGE:
			gate_scene = LARGE_GATE_SCENE
		FPVGate.GateSize.CHECKPOINT:
			gate_scene = CHECKPOINT_GATE_SCENE

	var gate: FPVGate = gate_scene.instantiate() as FPVGate
	if gate == null:
		push_error("ArenaGenerator could not instantiate gate '%s'." % gate_name)
		return null
	gate.name = gate_name
	gate.gate_size = gate_size_index
	gate.gate_type = gate_type
	parent.add_child(gate)
	gate.position = gate_position
	if gate_size_index == FPVGate.GateSize.CHECKPOINT:
		var dir_to_center: Vector3 = (Vector3.ZERO - gate.global_position).normalized()
		gate.look_at(Vector3.ZERO, _safe_up_for_direction(dir_to_center))
	else:
		var radial_direction: Vector3 = gate_position.normalized()
		var tangent_direction: Vector3 = radial_direction.cross(Vector3.UP)
		if tangent_direction.length_squared() < 0.0001:
			tangent_direction = radial_direction.cross(Vector3.RIGHT)
		tangent_direction = tangent_direction.normalized()
		var gate_up: Vector3 = tangent_direction.cross(radial_direction).normalized()
		var tilt_angle: float = _rng.randf_range(
			-deg_to_rad(15.0),
			deg_to_rad(15.0)
		)
		var facing_direction: Vector3 = tangent_direction.rotated(gate_up, tilt_angle).normalized()
		var roll_angle: float = _rng.randf_range(
			-deg_to_rad(15.0),
			deg_to_rad(15.0)
		)
		var up_direction: Vector3 = gate_up.rotated(facing_direction, roll_angle)
		gate.look_at(
			gate.global_position + facing_direction,
			up_direction
		)
	return gate


func _random_sphere_position(min_radius: float, max_radius: float) -> Vector3:
	var direction: Vector3 = Vector3(
		_rng.randfn(),
		_rng.randfn(),
		_rng.randfn()
	)
	if direction.length_squared() < 0.000001:
		direction = Vector3.UP
	return direction.normalized() * _rng.randf_range(min_radius, max_radius)


func _safe_up_for_direction(direction: Vector3) -> Vector3:
	if absf(direction.dot(Vector3.UP)) > 0.98:
		return Vector3.FORWARD
	return Vector3.UP


func _generate_spawn_transforms(parent: Node3D) -> void:
	for spawn_index: int in range(8):
		var spawn_offset: Vector3 = Vector3(
			1.0 if (spawn_index & 1) == 0 else -1.0,
			1.0 if (spawn_index & 2) == 0 else -1.0,
			1.0 if (spawn_index & 4) == 0 else -1.0
		).normalized() * SPAWN_RADIUS
		var spawn_position: Vector3 = spawn_offset
		var assigned_gate: FPVGate = checkpoint_gates[spawn_index % checkpoint_gates.size()]
		var direction: Vector3 = assigned_gate.position - spawn_position
		var spawn_transform: Transform3D = Transform3D(
			Basis.looking_at(direction, _safe_up_for_direction(direction.normalized())),
			spawn_position
		)
		spawn_transforms.append(spawn_transform)

		var spawn_marker: Marker3D = Marker3D.new()
		spawn_marker.name = "SpawnPoint%02d" % (spawn_index + 1)
		spawn_marker.transform = spawn_transform
		parent.add_child(spawn_marker)
