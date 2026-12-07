class_name ArenaGenerator
extends RefCounted

signal progress_updated(percent: float, status_text: String)

const MOON_SCENE: PackedScene = preload("res://Assets/Models/moon.glb")
const MEDIUM_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateMedium.tscn")
const LARGE_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateLarge.tscn")
const CHECKPOINT_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateCheckpoint.tscn")

const HUB_RADIUS: float = 42.0
const SPAWN_RADIUS: float = 24.0
const SAFE_ZONE_RADIUS: float = 125.0
const CHECKPOINT_MIN_RADIUS: float = 620.0
const CHECKPOINT_MAX_RADIUS: float = 740.0
const CHECKPOINT_MIN_SEPARATION: float = 200.0
const MOON_MIN_RADIUS: float = 140.0
const MOON_MAX_RADIUS: float = 510.0
const MOON_BASE_COLLISION_RADIUS: float = 38.0
const MOON_MIN_CLEARANCE: float = 34.0
const MOON_GATE_CLEARANCE: float = 42.0
const POWER_GATE_MIN_RADIUS: float = 150.0
const POWER_GATE_MAX_RADIUS: float = 490.0
const POWER_GATE_MIN_CLEARANCE: float = 42.0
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
var _moon_mesh_cache: Dictionary[Mesh, Mesh] = {}
var _moon_material: StandardMaterial3D


func generate_arena(match_seed: int, generated_arena: Node3D) -> bool:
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
	_moon_mesh_cache.clear()
	_moon_material = null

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
	var moons_generated: bool = await _generate_moons(moon_field, tree)
	if not moons_generated:
		return false

	progress_updated.emit(90.0, "Calibrating shield & hull power-up gates...")
	await tree.process_frame
	var power_gates_generated: bool = await _generate_power_up_gates(
		power_up_zone,
		tree
	)
	if not power_gates_generated:
		return false

	_generate_spawn_transforms(spawn_hub)
	progress_updated.emit(100.0, "Sector ready")
	var elapsed_ms: int = Time.get_ticks_msec() - start_time
	print("[ArenaGenerator] Built arena seed=%d in %d ms" % [match_seed, elapsed_ms])
	return true


func _build_moon_assets() -> bool:
	var moon_sample: Node3D = MOON_SCENE.instantiate() as Node3D
	if moon_sample == null:
		push_error("ArenaGenerator could not instantiate the moon model for asset preparation.")
		return false

	var moon_mesh_nodes: Array[Node] = moon_sample.find_children(
		"*", "MeshInstance3D", true, false
	)
	if moon_sample is MeshInstance3D:
		_cache_moon_mesh(moon_sample as MeshInstance3D)
	for moon_mesh_node: Node in moon_mesh_nodes:
		_cache_moon_mesh(moon_mesh_node as MeshInstance3D)
	moon_sample.free()

	if _moon_mesh_cache.is_empty():
		push_error("ArenaGenerator found no meshes in the moon model.")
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
	_moon_material.bump_enabled = true
	_moon_material.bump_texture = crater_texture
	_moon_material.bump_scale = 4.0
	return true


func _cache_moon_mesh(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null or _moon_mesh_cache.has(mesh_instance.mesh):
		return
	_moon_mesh_cache[mesh_instance.mesh] = _rebuild_moon_mesh(mesh_instance.mesh)


func _assign_moon_assets(moon_model: Node3D) -> void:
	var moon_mesh_nodes: Array[Node] = moon_model.find_children(
		"*", "MeshInstance3D", true, false
	)
	if moon_model is MeshInstance3D:
		_apply_moon_assets(moon_model as MeshInstance3D)
	for moon_mesh_node: Node in moon_mesh_nodes:
		_apply_moon_assets(moon_mesh_node as MeshInstance3D)


func _apply_moon_assets(mesh_instance: MeshInstance3D) -> void:
	var source_mesh: Mesh = mesh_instance.mesh
	if source_mesh == null or not _moon_mesh_cache.has(source_mesh):
		return
	mesh_instance.mesh = _moon_mesh_cache[source_mesh]
	mesh_instance.layers = 1
	mesh_instance.material_override = _moon_material


func _rebuild_moon_mesh(source_mesh: Mesh) -> Mesh:
	for surface_idx: int in range(source_mesh.get_surface_count()):
		if source_mesh.surface_get_primitive_type(surface_idx) != Mesh.PRIMITIVE_TRIANGLES:
			return _create_fallback_sphere(source_mesh.get_aabb())

	var rebuilt_mesh: ArrayMesh = null
	for surface_idx: int in range(source_mesh.get_surface_count()):
		var surface_tool: SurfaceTool = SurfaceTool.new()
		surface_tool.create_from(source_mesh, surface_idx)
		surface_tool.generate_normals()
		surface_tool.generate_tangents()
		rebuilt_mesh = surface_tool.commit(rebuilt_mesh)

	if rebuilt_mesh == null or not _has_valid_outward_normals(rebuilt_mesh):
		return _create_fallback_sphere(source_mesh.get_aabb())
	return rebuilt_mesh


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


func _create_fallback_sphere(original_bounds: AABB) -> SphereMesh:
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
	push_warning("ArenaGenerator moon mesh has no valid outward normals; using a SphereMesh fallback.")
	return fallback_sphere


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


func _generate_moons(parent: Node3D, tree: SceneTree) -> bool:
	var moon_count: int = _rng.randi_range(38, 46)
	for moon_index: int in range(moon_count):
		var moon_scale: float = _rng.randf_range(0.40, 2.30)
		var moon_radius: float = MOON_BASE_COLLISION_RADIUS * moon_scale
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(MAX_ATTEMPTS):
			candidate = _random_sphere_position(MOON_MIN_RADIUS, MOON_MAX_RADIUS)
			if _is_moon_position_clear(candidate, moon_radius):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all generated moons.")
			return false

		var moon_body: StaticBody3D = StaticBody3D.new()
		moon_body.name = "GeneratedMoon%02d" % (moon_index + 1)
		moon_body.position = candidate
		moon_body.scale = Vector3.ONE * moon_scale
		moon_body.collision_layer = 1
		moon_body.collision_mask = 1

		var moon_model: Node3D = MOON_SCENE.instantiate() as Node3D
		if moon_model == null:
			push_error("ArenaGenerator could not instantiate the moon model.")
			return false
		moon_model.name = "MoonModel"
		moon_model.position = Vector3(0.0, -37.6, 0.0)
		moon_model.rotation = Vector3(
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU)
		)
		_assign_moon_assets(moon_model)
		moon_body.add_child(moon_model)

		var moon_collision: CollisionShape3D = CollisionShape3D.new()
		moon_collision.name = "CollisionShape3D"
		var sphere_shape: SphereShape3D = SphereShape3D.new()
		sphere_shape.radius = MOON_BASE_COLLISION_RADIUS
		moon_collision.shape = sphere_shape
		moon_body.add_child(moon_collision)
		parent.add_child(moon_body)

		_moon_positions.append(candidate)
		_moon_radii.append(moon_radius)
		await tree.process_frame

	return true


func _is_moon_position_clear(candidate: Vector3, moon_radius: float) -> bool:
	if candidate.length() - moon_radius < SAFE_ZONE_RADIUS:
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


func _generate_power_up_gates(parent: Node3D, tree: SceneTree) -> bool:
	var gate_count: int = _rng.randi_range(14, 18)
	var first_gate_type: int = FPVGate.GateType.SHIELD
	if _rng.randi_range(0, 1) == 1:
		first_gate_type = FPVGate.GateType.HEALTH

	for gate_index: int in range(gate_count):
		var gate_size_index: int = _rng.randi_range(
			FPVGate.GateSize.MEDIUM,
			FPVGate.GateSize.LARGE
		)
		var gate_radius: float = (
			FPVGate.BASE_TRIGGER_RADIUS
			* FPVGate.GATE_SCALE_FACTORS[gate_size_index]
		)
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(MAX_ATTEMPTS):
			candidate = _random_sphere_position(
				POWER_GATE_MIN_RADIUS,
				POWER_GATE_MAX_RADIUS
			)
			if _is_power_gate_position_clear(candidate, gate_radius):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all inner power-up gates.")
			return false

		var gate_type: int = first_gate_type
		if gate_index % 2 == 1:
			gate_type = (
				FPVGate.GateType.HEALTH
				if first_gate_type == FPVGate.GateType.SHIELD
				else FPVGate.GateType.SHIELD
			)
		var gate: FPVGate = _create_gate(
			parent,
			"PowerUpGate%02d" % (gate_index + 1),
			candidate,
			gate_size_index,
			gate_type
		)
		if gate == null:
			return false
		if gate_type == FPVGate.GateType.SHIELD:
			gate.effect_amount = 50.0
		else:
			gate.effect_amount = 40.0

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
	position: Vector3,
	gate_size_index: int,
	gate_type: int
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
	match gate_size_index:
		FPVGate.GateSize.LARGE:
			gate.gate_size = FPVGate.GateSize.LARGE
		FPVGate.GateSize.CHECKPOINT:
			gate.gate_size = FPVGate.GateSize.CHECKPOINT
		_:
			gate.gate_size = FPVGate.GateSize.MEDIUM
	match gate_type:
		FPVGate.GateType.SHIELD:
			gate.gate_type = FPVGate.GateType.SHIELD
		FPVGate.GateType.HEALTH:
			gate.gate_type = FPVGate.GateType.HEALTH
		_:
			gate.gate_type = FPVGate.GateType.PATH
	parent.add_child(gate)
	gate.position = position
	if gate_size_index == FPVGate.GateSize.CHECKPOINT:
		var dir_to_center: Vector3 = (Vector3.ZERO - gate.global_position).normalized()
		gate.look_at(Vector3.ZERO, _safe_up_for_direction(dir_to_center))
	else:
		gate.rotation = Vector3(
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU),
			_rng.randf_range(0.0, TAU)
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
