class_name SpawnHub
extends RefCounted

const HUB_RADIUS: float = 42.0


static func is_inside_spawn_hub(world_position: Vector3) -> bool:
	return world_position.distance_squared_to(Vector3.ZERO) <= HUB_RADIUS * HUB_RADIUS


static func spawn_hub_entry_point(start_position: Vector3, end_position: Vector3) -> Vector3:
	var segment: Vector3 = end_position - start_position
	var segment_length_squared: float = segment.length_squared()
	if segment_length_squared <= 0.000001:
		return Vector3.INF

	var quadratic_b: float = 2.0 * start_position.dot(segment)
	var quadratic_c: float = start_position.length_squared() - HUB_RADIUS * HUB_RADIUS
	var discriminant: float = (
		quadratic_b * quadratic_b
		- 4.0 * segment_length_squared * quadratic_c
	)
	if discriminant < 0.0:
		return Vector3.INF

	var root: float = sqrt(discriminant)
	var intersection_fraction: float = (
		-quadratic_b - root
	) / (2.0 * segment_length_squared)
	if intersection_fraction < 0.0 or intersection_fraction > 1.0:
		intersection_fraction = (
			-quadratic_b + root
		) / (2.0 * segment_length_squared)
	if intersection_fraction < 0.0 or intersection_fraction > 1.0:
		return Vector3.INF
	return start_position + segment * intersection_fraction
