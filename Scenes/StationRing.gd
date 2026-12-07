class_name StationRing
extends Node3D

## Architectural space-station ring landmark for high-speed FPV flight.
## Uses strictly uniform Vector3(1, 1, 1) scale for all StaticBody3D / CollisionShape3D
## children to guarantee zero Jolt Physics shape errors.

@export var trim_color: Color = Color(0.15, 0.85, 1.0, 1.0)
@export var trim_energy: float = 4.5
@export var rotation_speed: float = 0.025
@export var ring_radius: float = 20.0
@export var ring_tube_radius: float = 1.15

func _ready() -> void:
	_apply_trim_material()
	_build_ring_mesh()
	_build_structural_ribs()
	_build_docking_gantry()


func _process(delta: float) -> void:
	rotate_z(rotation_speed * delta)


func _apply_trim_material() -> void:
	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = trim_color
	trim_mat.emission_enabled = true
	trim_mat.emission = trim_color
	trim_mat.emission_energy_multiplier = trim_energy

	for child in find_children("TrimStrip*", "MeshInstance3D", true, false):
		var mesh_inst: MeshInstance3D = child as MeshInstance3D
		if mesh_inst:
			mesh_inst.material_override = trim_mat


func _build_ring_mesh() -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var major_segments: int = 64
	var minor_segments: int = 32
	for major_index: int in range(major_segments):
		var u0: float = TAU * float(major_index) / float(major_segments)
		var u1: float = TAU * float(major_index + 1) / float(major_segments)
		for minor_index: int in range(minor_segments):
			var v0: float = TAU * float(minor_index) / float(minor_segments)
			var v1: float = TAU * float(minor_index + 1) / float(minor_segments)
			var p00: Vector3 = _torus_point(u0, v0)
			var p10: Vector3 = _torus_point(u1, v0)
			var p11: Vector3 = _torus_point(u1, v1)
			var p01: Vector3 = _torus_point(u0, v1)
			_add_torus_triangle(st, p00, p10, p11)
			_add_torus_triangle(st, p00, p11, p01)
	st.generate_normals()

	var mesh_instance: MeshInstance3D = MeshInstance3D.new()
	mesh_instance.name = "HighPolyRing"
	mesh_instance.mesh = st.commit()
	var hull_mat: StandardMaterial3D = StandardMaterial3D.new()
	hull_mat.vertex_color_use_as_albedo = false
	hull_mat.albedo_color = Color(0.28, 0.32, 0.38, 1.0)
	hull_mat.metallic = 0.75
	hull_mat.roughness = 0.28
	mesh_instance.material_override = hull_mat
	add_child(mesh_instance)


func _torus_point(major_angle: float, minor_angle: float) -> Vector3:
	var radial: float = ring_radius + ring_tube_radius * cos(minor_angle)
	return Vector3(radial * cos(major_angle), radial * sin(major_angle), ring_tube_radius * sin(minor_angle))


func _add_torus_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal: Vector3 = (b - a).cross(c - a).normalized()
	for vertex: Vector3 in [a, b, c]:
		st.set_normal(normal)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(vertex)


func _build_structural_ribs() -> void:
	var rib_mat: StandardMaterial3D = StandardMaterial3D.new()
	rib_mat.albedo_color = Color(0.32, 0.36, 0.42, 1.0)
	rib_mat.metallic = 0.72
	rib_mat.roughness = 0.38
	for index: int in range(12):
		var angle: float = TAU * float(index) / 12.0
		var rib: MeshInstance3D = MeshInstance3D.new()
		rib.name = "StructuralRib"
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.42, 3.2, 2.8)
		rib.mesh = box
		rib.material_override = rib_mat
		rib.position = Vector3(cos(angle) * ring_radius, sin(angle) * ring_radius, 0.0)
		rib.rotation.z = angle
		add_child(rib)


func _build_docking_gantry() -> void:
	var trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	trim_mat.albedo_color = trim_color
	trim_mat.emission_enabled = true
	trim_mat.emission = trim_color
	trim_mat.emission_energy_multiplier = trim_energy
	for side: float in [-1.0, 1.0]:
		var gantry: MeshInstance3D = MeshInstance3D.new()
		gantry.name = "DockingGantry"
		var beam: BoxMesh = BoxMesh.new()
		beam.size = Vector3(8.0, 0.28, 0.32)
		gantry.mesh = beam
		gantry.material_override = trim_mat
		gantry.position = Vector3(side * (ring_radius + 4.5), 0.0, 0.0)
		add_child(gantry)
