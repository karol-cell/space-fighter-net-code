class_name TestArena
extends Node3D

const BASE_SHIP_SCENE: PackedScene = preload("res://Entities/Ship/BaseShip.tscn")
const SERVER_PEER_ID: int = 1

@onready var ships_node: Node3D = $Ships
@onready var flight_hud: FlightHUD = $FlightHUD
@onready var pause_overlay: PauseOverlay = $PauseOverlay

var _spawned_rig_peer_id: int = 0
var _arena_ready_peer_ids: Dictionary = {}
var _spawn_slots: Dictionary = {}
var _local_ship_received: bool = false
var _host_ship_received: bool = false
var _ship_sync_retry_timer: float = 0.0
var _full_sync_request_pending: bool = false
var _full_sync_retry_timer: float = 0.0
var _arena_setup_complete: bool = false
var _pending_ship_snapshots: Array[Callable] = []

func _ready() -> void:
	_configure_celestial_lighting()
	_configure_surface_materials()

	if NetworkManager:
		NetworkManager.player_disconnected.connect(_on_player_disconnected)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			_arena_ready_peer_ids[1] = true
			NetworkManager.register_arena_peer(1)
			_spawn_ship(1)
		else:
			print("[SteamNet] Client arena setup started; delaying ship request until ready.")
		call_deferred("_finish_arena_setup")
	else:
		_spawn_ship(1)
		call_deferred("_finish_arena_setup")


func _process(delta: float) -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
	):
		return

	if _full_sync_request_pending:
		_full_sync_retry_timer -= delta
		if _full_sync_retry_timer <= 0.0:
			_full_sync_request_pending = false
			_request_full_sync()

	if _local_ship_received and _host_ship_received:
		return

	_ship_sync_retry_timer -= delta
	if _ship_sync_retry_timer <= 0.0:
		_request_local_ship_sync()


func _finish_arena_setup() -> void:
	_arena_setup_complete = true
	print("[SteamNet] TestArena setup complete; applying %d queued snapshots." % _pending_ship_snapshots.size())
	for snapshot_apply: Callable in _pending_ship_snapshots:
		snapshot_apply.call()
	_pending_ship_snapshots.clear()

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			NetworkManager.call_deferred("fulfill_pending_ship_requests")
		else:
			_request_local_ship_sync()
			call_deferred("_bind_local_ship_when_ready")
	else:
		call_deferred("_bind_local_ship_when_ready")


func is_arena_setup_complete() -> bool:
	return _arena_setup_complete


func _request_local_ship_sync() -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
	):
		return
	NetworkManager.request_player_ship.rpc_id(
		1,
		clampi(SettingsManager.selected_ship_index, 0, 2)
	)
	_ship_sync_retry_timer = 1.0


func _request_full_sync() -> void:
	if (
		not _arena_setup_complete
		or not multiplayer.has_multiplayer_peer()
		or multiplayer.is_server()
		or _full_sync_request_pending
	):
		return
	NetworkManager.request_full_sync.rpc_id(1)
	_full_sync_request_pending = true
	_full_sync_retry_timer = 2.0


func _on_player_disconnected(peer_id: int) -> void:
	if multiplayer.is_server():
		NetworkManager.unregister_arena_peer(peer_id)
		_despawn_ship(peer_id)


func handle_player_ship_request(peer_id: int, requested_ship_index: int) -> void:
	if not multiplayer.is_server() or peer_id <= 1 or not _arena_setup_complete:
		return
	print("[SteamNet] Arena-ready handshake accepted from peer=%d." % peer_id)
	if _find_ship(1) == null:
		_spawn_ship(1)
	var ship_index: int = clampi(requested_ship_index, 0, 2)
	NetworkManager.player_ship_selections[peer_id] = ship_index
	var requested_ship: BaseShip = _find_ship(peer_id)
	if requested_ship == null:
		_spawn_ship(peer_id, ship_index)
	elif requested_ship.selected_ship_index != ship_index:
		requested_ship.set_selected_ship_index(ship_index)

	_arena_ready_peer_ids[peer_id] = true
	_send_ship_snapshots(peer_id)
	NetworkManager.register_arena_peer(peer_id)


func _exit_tree() -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for peer_id_value: Variant in _arena_ready_peer_ids.keys():
		NetworkManager.unregister_arena_peer(int(peer_id_value))

func _spawn_ship(peer_id: int, requested_ship_index: int = -1) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	var existing_ship: BaseShip = _find_ship(peer_id)
	if existing_ship != null:
		_set_ship_locality(existing_ship)
		if requested_ship_index >= 0:
			existing_ship.set_selected_ship_index(requested_ship_index)
		_announce_ship_to_active_peers(existing_ship)
		return
	var ship_index: int = int(NetworkManager.player_ship_selections.get(peer_id, SettingsManager.selected_ship_index))
	if requested_ship_index >= 0:
		ship_index = requested_ship_index
	var new_ship: BaseShip = _instantiate_ship(peer_id, clampi(ship_index, 0, 2))
	ships_node.add_child(new_ship)
	_set_ship_locality(new_ship)
	if peer_id == 1:
		call_deferred("_try_bind_local_ship", 1)
	if multiplayer.has_multiplayer_peer():
		_announce_ship_to_active_peers(new_ship)
	else:
		call_deferred("_try_bind_local_ship", 1)


func _announce_ship_to_active_peers(ship: BaseShip) -> void:
	for peer_id_value: Variant in _arena_ready_peer_ids.keys():
		var peer_id: int = int(peer_id_value)
		if peer_id == 1 or peer_id == ship.owner_peer_id:
			continue
		NetworkManager.send_ship_snapshot(
			peer_id,
			ship.owner_peer_id,
			ship.selected_ship_index,
			ship.global_transform,
			ship.velocity,
			ship.current_hull,
			ship.current_shield,
			ship.is_dead
		)


func _instantiate_ship(peer_id: int, ship_index: int) -> BaseShip:
	var ship: BaseShip = BASE_SHIP_SCENE.instantiate() as BaseShip
	ship.name = "Ship_%d" % peer_id
	ship.owner_peer_id = peer_id
	ship.set_multiplayer_authority(SERVER_PEER_ID)
	if multiplayer.has_multiplayer_peer():
		var spawn_position: Vector3 = _get_spawn_position(peer_id)
		ship.transform = Transform3D(
			Basis.looking_at(-spawn_position, Vector3.UP),
			spawn_position
		)
	else:
		ship.transform = Transform3D.IDENTITY
	ship.set_selected_ship_index(ship_index)
	return ship


func _get_spawn_position(peer_id: int) -> Vector3:
	var spawn_slot: int = int(_spawn_slots.get(peer_id, -1))
	if spawn_slot < 0:
		var occupied_slots: Dictionary = {}
		for slot_value: Variant in _spawn_slots.values():
			occupied_slots[int(slot_value)] = true
		spawn_slot = 0
		while occupied_slots.has(spawn_slot):
			spawn_slot += 1
		_spawn_slots[peer_id] = spawn_slot

	if spawn_slot == 0:
		return Vector3(-12.0, 0.0, 0.0)
	if spawn_slot == 1:
		return Vector3(12.0, 0.0, 0.0)

	var ring_slot: int = spawn_slot - 2
	var angle: float = TAU * float(ring_slot) / float(NetworkManager.MAX_CLIENTS)
	return Vector3(sin(angle) * 24.0, 0.0, cos(angle) * 24.0)


func _despawn_ship(peer_id: int) -> void:
	_arena_ready_peer_ids.erase(peer_id)
	_spawn_slots.erase(peer_id)
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		print("[SteamNet] Removing server ship replica Ship_%d." % peer_id)
		if multiplayer.has_multiplayer_peer():
			for active_peer_value: Variant in _arena_ready_peer_ids.keys():
				var active_peer_id: int = int(active_peer_value)
				if active_peer_id != 1:
					NetworkManager.remove_ship_replica(active_peer_id, peer_id)
		ship.queue_free()


func _find_ship(peer_id: int) -> BaseShip:
	for child: Node in ships_node.get_children():
		if child is BaseShip:
			var ship: BaseShip = child as BaseShip
			if ship.owner_peer_id == peer_id:
				return ship
	return null


func _send_ship_snapshots(peer_id: int) -> void:
	if not _arena_setup_complete or not _arena_ready_peer_ids.has(peer_id):
		return
	for child: Node in ships_node.get_children():
		if not child is BaseShip or child.is_queued_for_deletion():
			continue
		var ship: BaseShip = child as BaseShip
		NetworkManager.send_ship_snapshot(
			peer_id,
			ship.owner_peer_id,
			ship.selected_ship_index,
			ship.global_transform,
			ship.velocity,
			ship.current_hull,
			ship.current_shield,
			ship.is_dead
		)


func send_full_sync_to_peer(peer_id: int) -> void:
	if not multiplayer.is_server() or not _arena_setup_complete:
		return
	if not _arena_ready_peer_ids.has(peer_id):
		print("[SteamNet] Full sync skipped for unready peer=%d." % peer_id)
		return
	print("[SteamNet] Sending full sync to peer=%d." % peer_id)
	_send_ship_snapshots(peer_id)


func apply_ship_snapshot(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	if not _arena_setup_complete:
		print("[SteamNet] Queued early snapshot ship=Ship_%d until arena setup completes." % peer_id)
		_pending_ship_snapshots.append(
			_apply_ship_snapshot_now.bind(
				peer_id,
				ship_index,
				ship_transform,
				ship_velocity,
				hull,
				shield,
				dead
			)
		)
		return
	_apply_ship_snapshot_now(
		peer_id,
		ship_index,
		ship_transform,
		ship_velocity,
		hull,
		shield,
		dead
	)


func _apply_ship_snapshot_now(
	peer_id: int,
	ship_index: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	var ship: BaseShip = _find_ship(peer_id)
	if ship == null:
		ship = _instantiate_ship(peer_id, ship_index)
		ships_node.add_child(ship)
	else:
		ship.set_selected_ship_index(ship_index)
	_set_ship_locality(ship)
	ship.apply_replicated_state(ship_transform, ship_velocity, hull, shield, dead)
	print("[SteamNet] Applied snapshot ship=Ship_%d dead=%s." % [peer_id, str(dead)])
	_full_sync_request_pending = false
	if peer_id == multiplayer.get_unique_id():
		_local_ship_received = true
		call_deferred("_try_bind_local_ship", peer_id)
	if peer_id == 1:
		_host_ship_received = true


func apply_ship_state(
	peer_id: int,
	ship_transform: Transform3D,
	ship_velocity: Vector3,
	hull: float,
	shield: float,
	dead: bool
) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		ship.apply_replicated_state(ship_transform, ship_velocity, hull, shield, dead)
	else:
		print("[SteamNet] State references missing Ship_%d; requesting full sync." % peer_id)
		_request_full_sync()


func remove_ship_replica(peer_id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server():
		return
	_spawn_slots.erase(peer_id)
	var ship: BaseShip = _find_ship(peer_id)
	if ship:
		print("[SteamNet] Removing ship replica Ship_%d." % peer_id)
		ship.queue_free()
	else:
		print("[SteamNet] Replica removal received for missing Ship_%d." % peer_id)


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
	if not _is_local_ship_owner(ship):
		ship.set_as_local_player(false)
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


func _set_ship_locality(ship: BaseShip) -> void:
	ship.set_as_local_player(_is_local_ship_owner(ship))


func _is_local_ship_owner(ship: BaseShip) -> bool:
	if not multiplayer.has_multiplayer_peer():
		return ship.owner_peer_id == SERVER_PEER_ID
	return ship.owner_peer_id == multiplayer.get_unique_id()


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


