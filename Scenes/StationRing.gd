class_name StationRing
extends Node3D

## Architectural space-station ring landmark for high-speed FPV flight.
## Uses strictly uniform Vector3(1, 1, 1) scale for all StaticBody3D / CollisionShape3D
## children to guarantee zero Jolt Physics shape errors.

@export var trim_color: Color = Color(0.15, 0.85, 1.0, 1.0)
@export var trim_energy: float = 4.5

func _ready() -> void:
	_apply_trim_material()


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
