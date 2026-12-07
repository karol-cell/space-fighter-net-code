class_name ArenaGenerator
extends RefCounted

const MOON_SCENE: PackedScene = preload("res://Assets/Models/moon.glb")
const SMALL_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateSmall.tscn")
const MEDIUM_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateMedium.tscn")
const LARGE_GATE_SCENE: PackedScene = preload("res://Entities/Course/FPVGateLarge.tscn")

const HUB_RADIUS: float = 32.0
const SPAWN_RADIUS: float = 18.0
const SAFE_ZONE_RADIUS: float = 85.0
const CHECKPOINT_MIN_RADIUS: float = 400.0
const CHECKPOINT_MAX_RADIUS: float = 480.0
const CHECKPOINT_MIN_SEPARATION: float = 110.0
const CHECKPOINT_MIN_ANGLE_SEPARATION: float = 0.27925268
const MOON_MIN_RADIUS: float = 100.0
const MOON_MAX_RADIUS: float = 320.0
const MOON_BASE_COLLISION_RADIUS: float = 38.0
const MOON_EXTRA_CLEARANCE: float = 8.0
const MOON_GATE_CLEARANCE: float = 48.0
const POWER_GATE_MIN_RADIUS: float = 115.0
const POWER_GATE_MAX_RADIUS: float = 295.0
const POWER_GATE_CLEARANCE: float = 42.0
const PLACEMENT_ATTEMPTS: int = 4096

var checkpoint_gates: Array[FPVGate] = []
var spawn_transforms: Array[Transform3D] = []

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _checkpoint_positions: Array[Vector3] = []
var _checkpoint_angles: Array[float] = []
var _moon_positions: Array[Vector3] = []
var _moon_radii: Array[float] = []
var _power_gate_positions: Array[Vector3] = []
var _power_gate_radii: Array[float] = []
var _all_gate_positions: Array[Vector3] = []
var _all_gate_radii: Array[float] = []


func generate_arena(match_seed: int, generated_arena: Node3D) -> void:
	_rng.seed = match_seed
	checkpoint_gates.clear()
	spawn_transforms.clear()
	_checkpoint_positions.clear()
	_checkpoint_angles.clear()
	_moon_positions.clear()
	_moon_radii.clear()
	_power_gate_positions.clear()
	_power_gate_radii.clear()
	_all_gate_positions.clear()
	_all_gate_radii.clear()

	var spawn_hub: Node3D = Node3D.new()
	spawn_hub.name = "CentralSpawnHub"
	generated_arena.add_child(spawn_hub)
	_create_hub_marker(spawn_hub)

	var checkpoint_zone: Node3D = Node3D.new()
	checkpoint_zone.name = "CheckpointZone"
	generated_arena.add_child(checkpoint_zone)

	var moon_field: Node3D = Node3D.new()
	moon_field.name = "MoonField"
	generated_arena.add_child(moon_field)

	var power_up_zone: Node3D = Node3D.new()
	power_up_zone.name = "PowerUpZone"
	generated_arena.add_child(power_up_zone)

	if not _generate_checkpoint_gates(checkpoint_zone):
		return
	if not _generate_moons(moon_field):
		return
	if not _generate_power_up_gates(power_up_zone):
		return
	_generate_spawn_transforms(spawn_hub)


func _create_hub_marker(parent: Node3D) -> void:
	var marker: Node3D = Node3D.new()
	marker.name = "HexagonalHubMarker"
	parent.add_child(marker)

	var ring_material: StandardMaterial3D = StandardMaterial3D.new()
	ring_material.albedo_color = Color(0.16, 0.30, 0.36)
	ring_material.metallic = 0.72
	ring_material.roughness = 0.34
	ring_material.emission_enabled = true
	ring_material.emission = Color(0.08, 0.42, 0.52)
	ring_material.emission_energy_multiplier = 0.65

	var edge_length: float = 2.0 * HUB_RADIUS * sin(PI / 6.0)
	for side_index: int in range(6):
		var start_angle: float = TAU * float(side_index) / 6.0
		var end_angle: float = TAU * float(side_index + 1) / 6.0
		var start_point: Vector3 = Vector3(
			cos(start_angle) * HUB_RADIUS,
			0.0,
			sin(start_angle) * HUB_RADIUS
		)
		var end_point: Vector3 = Vector3(
			cos(end_angle) * HUB_RADIUS,
			0.0,
			sin(end_angle) * HUB_RADIUS
		)

		var edge_mesh: BoxMesh = BoxMesh.new()
		edge_mesh.size = Vector3(edge_length, 0.16, 0.48)
		var edge_instance: MeshInstance3D = MeshInstance3D.new()
		edge_instance.name = "HexEdge%02d" % (side_index + 1)
		edge_instance.mesh = edge_mesh
		edge_instance.material_override = ring_material
		edge_instance.position = (start_point + end_point) * 0.5
		var edge_direction: Vector3 = end_point - start_point
		edge_instance.rotation.y = atan2(-edge_direction.z, edge_direction.x)
		marker.add_child(edge_instance)


func _generate_checkpoint_gates(parent: Node3D) -> bool:
	var gate_count: int = _rng.randi_range(10, 12)
	for gate_index: int in range(gate_count):
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(PLACEMENT_ATTEMPTS):
			var angle: float = _rng.randf_range(0.0, TAU)
			var radius: float = _rng.randf_range(
				CHECKPOINT_MIN_RADIUS,
				CHECKPOINT_MAX_RADIUS
			)
			candidate = Vector3(
				cos(angle) * radius,
				_rng.randf_range(-110.0, 110.0),
				sin(angle) * radius
			)
			if _is_checkpoint_position_clear(candidate, angle):
				accepted = true
				break

		if not accepted:
			push_error("ArenaGenerator could not place all checkpoint gates.")
			return false

		var gate_size_index: int = gate_index % 3
		if gate_index >= 3:
			gate_size_index = _rng.randi_range(0, 2)
		var gate: FPVGate = _create_gate(
			parent,
			"CheckpointGate%02d" % (gate_index + 1),
			candidate,
			gate_size_index,
			FPVGate.GateType.PATH
		)
		if gate == null:
			return false

		checkpoint_gates.append(gate)
		_checkpoint_positions.append(candidate)
		_checkpoint_angles.append(angle)
		_all_gate_positions.append(candidate)
		_all_gate_radii.append(gate.gate_inner_radius)

	return true


func _is_checkpoint_position_clear(candidate: Vector3, angle: float) -> bool:
	for index: int in range(_checkpoint_positions.size()):
		if candidate.distance_to(_checkpoint_positions[index]) < CHECKPOINT_MIN_SEPARATION:
			return false
		var angle_delta: float = absf(
			wrapf(angle - _checkpoint_angles[index], -PI, PI)
		)
		if angle_delta < CHECKPOINT_MIN_ANGLE_SEPARATION:
			return false
	return true


func _generate_moons(parent: Node3D) -> bool:
	var moon_count: int = _rng.randi_range(14, 18)
	for moon_index: int in range(moon_count):
		var moon_scale: float = _rng.randf_range(0.65, 2.35)
		var moon_radius: float = MOON_BASE_COLLISION_RADIUS * moon_scale
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(PLACEMENT_ATTEMPTS):
			var angle: float = _rng.randf_range(0.0, TAU)
			var radius: float = _rng.randf_range(MOON_MIN_RADIUS, MOON_MAX_RADIUS)
			candidate = Vector3(
				cos(angle) * radius,
				_rng.randf_range(-120.0, 120.0),
				sin(angle) * radius
			)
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

	return true


func _is_moon_position_clear(candidate: Vector3, moon_radius: float) -> bool:
	if candidate.length() - moon_radius < SAFE_ZONE_RADIUS:
		return false

	for index: int in range(_moon_positions.size()):
		var required_distance: float = (
			moon_radius + _moon_radii[index] + MOON_EXTRA_CLEARANCE
		)
		if candidate.distance_to(_moon_positions[index]) < required_distance:
			return false

	for gate_index: int in range(_checkpoint_positions.size()):
		var required_gate_distance: float = moon_radius + MOON_GATE_CLEARANCE
		if candidate.distance_to(_checkpoint_positions[gate_index]) < required_gate_distance:
			return false

	return true


func _generate_power_up_gates(parent: Node3D) -> bool:
	var gate_count: int = _rng.randi_range(8, 10)
	var first_gate_type: int = FPVGate.GateType.SHIELD
	if _rng.randi_range(0, 1) == 1:
		first_gate_type = FPVGate.GateType.HEALTH

	for gate_index: int in range(gate_count):
		var candidate: Vector3 = Vector3.ZERO
		var accepted: bool = false
		for _attempt: int in range(PLACEMENT_ATTEMPTS):
			var angle: float = _rng.randf_range(0.0, TAU)
			var radius: float = _rng.randf_range(
				POWER_GATE_MIN_RADIUS,
				POWER_GATE_MAX_RADIUS
			)
			candidate = Vector3(
				cos(angle) * radius,
				_rng.randf_range(-120.0, 120.0),
				sin(angle) * radius
			)
			if _is_power_gate_position_clear(candidate, 6.8):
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
		var gate_size_index: int = _rng.randi_range(
			FPVGate.GateSize.SMALL,
			FPVGate.GateSize.MEDIUM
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

	return true


func _is_power_gate_position_clear(
	candidate: Vector3,
	gate_radius: float
) -> bool:
	for index: int in range(_moon_positions.size()):
		var required_distance: float = (
			_moon_radii[index] + POWER_GATE_CLEARANCE + gate_radius
		)
		if candidate.distance_to(_moon_positions[index]) < required_distance:
			return false

	for index: int in range(_all_gate_positions.size()):
		var required_distance: float = (
			_all_gate_radii[index] + POWER_GATE_CLEARANCE + gate_radius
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
		FPVGate.GateSize.SMALL:
			gate_scene = SMALL_GATE_SCENE
		FPVGate.GateSize.LARGE:
			gate_scene = LARGE_GATE_SCENE

	var gate: FPVGate = gate_scene.instantiate() as FPVGate
	if gate == null:
		push_error("ArenaGenerator could not instantiate gate '%s'." % gate_name)
		return null
	gate.name = gate_name
	match gate_size_index:
		FPVGate.GateSize.SMALL:
			gate.gate_size = FPVGate.GateSize.SMALL
		FPVGate.GateSize.LARGE:
			gate.gate_size = FPVGate.GateSize.LARGE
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
	gate.look_at(Vector3.ZERO, Vector3.UP)
	return gate


func _generate_spawn_transforms(parent: Node3D) -> void:
	for spawn_index: int in range(8):
		var angle: float = TAU * float(spawn_index) / 8.0
		var spawn_position: Vector3 = Vector3(
			cos(angle) * SPAWN_RADIUS,
			0.0,
			sin(angle) * SPAWN_RADIUS
		)
		var assigned_gate: FPVGate = checkpoint_gates[spawn_index % checkpoint_gates.size()]
		var direction: Vector3 = assigned_gate.position - spawn_position
		var spawn_transform: Transform3D = Transform3D(
			Basis.looking_at(direction, Vector3.UP),
			spawn_position
		)
		spawn_transforms.append(spawn_transform)

		var spawn_marker: Marker3D = Marker3D.new()
		spawn_marker.name = "SpawnPoint%02d" % (spawn_index + 1)
		spawn_marker.transform = spawn_transform
		parent.add_child(spawn_marker)
