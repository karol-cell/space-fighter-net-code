class_name TestArena
extends Node3D

const BASE_SHIP_SCENE: PackedScene = preload("res://Entities/Ship/BaseShip.tscn")

@onready var ships_node: Node3D = $Ships
@onready var ship_spawner: MultiplayerSpawner = $ShipSpawner
@onready var flight_hud: FlightHUD = $FlightHUD
@onready var pause_overlay: PauseOverlay = $PauseOverlay

var _spawned_rig_peer_id: int = 0

func _ready() -> void:
	_configure_celestial_lighting()
	_configure_surface_materials()

	ship_spawner.spawn_function = Callable(self, "_create_spawned_ship")
	ship_spawner.spawned.connect(_on_ship_spawned)

	if NetworkManager:
		NetworkManager.player_connected.connect(_on_player_connected)
		NetworkManager.player_disconnected.connect(_on_player_disconnected)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_spawn_existing_players()
		else:
			_request_player_ship.rpc_id(1, clampi(SettingsManager.selected_ship_index, 0, 2))
			call_deferred("_bind_local_ship_when_ready")
	else:
		_spawn_ship(1)
		call_deferred("_bind_local_ship_when_ready")


func _spawn_existing_players() -> void:
	_spawn_ship(1)
	for peer_id: int in multiplayer.get_peers():
		_spawn_ship(peer_id)


func _on_player_connected(peer_id: int) -> void:
	if multiplayer.is_server():
		_spawn_ship(peer_id)


func _on_player_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		_despawn_ship(peer_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_player_ship(requested_ship_index: int) -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id != 0:
		var ship_index: int = clampi(requested_ship_index, 0, 2)
		NetworkManager.player_ship_selections[sender_id] = ship_index
		_spawn_ship(sender_id, ship_index)


func _spawn_ship(peer_id: int, requested_ship_index: int = -1) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if _find_ship(peer_id) != null:
		if requested_ship_index >= 0:
			var existing_ship: BaseShip = _find_ship(peer_id)
			existing_ship.set_selected_ship_index(requested_ship_index)
			existing_ship.sync_ship_selection.rpc(requested_ship_index)
		return
	var ship_index: int = int(NetworkManager.player_ship_selections.get(peer_id, SettingsManager.selected_ship_index))
	var spawn_data: Dictionary = {
		"peer_id": peer_id,
		"ship_index": clampi(ship_index, 0, 2),
	}
	if multiplayer.has_multiplayer_peer():
		ship_spawner.spawn(spawn_data)
		if peer_id == multiplayer.get_unique_id():
			call_deferred("_bind_local_ship_when_ready")
	else:
		var ship: BaseShip = _create_spawned_ship(spawn_data) as BaseShip
		ships_node.add_child(ship)
		call_deferred("_bind_local_ship_when_ready")


func _create_spawned_ship(spawn_data: Variant) -> Node:
	var spawn_map: Dictionary = spawn_data as Dictionary
	var peer_id: int = int(spawn_map.get("peer_id", 1))
	var ship_index: int = clampi(int(spawn_map.get("ship_index", 0)), 0, 2)
	var ship: BaseShip = BASE_SHIP_SCENE.instantiate() as BaseShip
	ship.name = "Ship_%d" % peer_id
	ship.owner_peer_id = peer_id
	ship.set_multiplayer_authority(1)
	ship.global_position = _get_spawn_position(peer_id)
	ship.set_selected_ship_index(ship_index)
	return ship


func _get_spawn_position(peer_id: int) -> Vector3:
	var peer_index: int = peer_id - 1
	var row: int = peer_index / 4
	var column: int = peer_index % 4
	return Vector3(float(column - 1) * 12.0, 0.0, float(row) * -12.0)


func _despawn_ship(peer_id: int) -> void:
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		ship.queue_free()


func _find_ship(peer_id: int) -> BaseShip:
	for child: Node in ships_node.get_children():
		if child is BaseShip:
			var ship: BaseShip = child as BaseShip
			if ship.owner_peer_id == peer_id:
				return ship
	return null


func _on_ship_spawned(spawned_node: Node) -> void:
	if not spawned_node is BaseShip:
		return
	var local_peer_id: int = multiplayer.get_unique_id()
	call_deferred("_try_bind_local_ship", local_peer_id)


func _bind_local_ship_when_ready() -> void:
	var local_peer_id: int = 1
	if multiplayer.has_multiplayer_peer():
		local_peer_id = multiplayer.get_unique_id()
	call_deferred("_try_bind_local_ship", local_peer_id)


func _try_bind_local_ship(peer_id: int) -> bool:
	if _spawned_rig_peer_id == peer_id:
		return true
	var ship: BaseShip = _find_ship(peer_id)
	if ship == null:
		return false

	var existing_rig: PCRig = get_node_or_null("PCRig_%d" % peer_id) as PCRig
	if existing_rig:
		existing_rig.queue_free()

	var rig: PCRig = PCRig.new()
	rig.name = "PCRig_%d" % peer_id
	rig.target_ship = ship
	add_child(rig)
	_spawned_rig_peer_id = peer_id

	ship.set_as_local_player(true)
	flight_hud.set_target_ship(ship)
	pause_overlay.flight_rig = rig
	return true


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


