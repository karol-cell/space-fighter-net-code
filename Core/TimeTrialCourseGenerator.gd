class_name TimeTrialCourseGenerator
extends RefCounted

## Generates fresh, flyable 3D Time Trial courses inside a spherical arena volume
## with 5-10 checkpoints, zero power-up gates, bounded inter-gate turn angles,
## and optional touching 2-gate (hairpin/split-S) or 3-gate (chicane/slalom) clusters.

const MIN_CHECKPOINTS: int = 5
const MAX_CHECKPOINTS: int = 10


static func generate_course_plan(
	sphere_radius: float,
	checkpoint_count: int = 7,
	seed_value: int = 0,
	origin_pos: Vector3 = Vector3.ZERO,
	obstacle_positions: Array[Vector3] = [],
	obstacle_radii: Array[float] = []
) -> Dictionary:
	var count: int = clampi(checkpoint_count, MIN_CHECKPOINTS, MAX_CHECKPOINTS)
	var actual_seed: int = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system() * 1000.0) ^ randi()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = actual_seed

	var safe_sphere_r: float = maxf(260.0, sphere_radius * 0.72)
	var current_pos: Vector3 = origin_pos + Vector3(0.0, 25.0, -145.0)
	var current_dir: Vector3 = Vector3(0.0, 0.0, -1.0).normalized()

	var entries: Array[Dictionary] = []
	var cluster_budget: int = 2 if count >= 7 else 1
	var idx: int = 0

	while idx < count:
		var remaining: int = count - idx
		var can_cluster: bool = (
			cluster_budget > 0
			and remaining >= 2
			and idx >= 1
			and idx < count - 1
			and rng.randf() < 0.36
		)

		if can_cluster and remaining >= 3 and rng.randf() < 0.45:
			# 3-gate touching chicane/slalom cluster requiring fast S-turns
			var step_d: float = rng.randf_range(125.0, 175.0)
			var anchor: Vector3 = _advance_safe_point(
				current_pos, current_dir, step_d, safe_sphere_r, origin_pos,
				obstacle_positions, obstacle_radii, rng
			)
			var tangent_right: Vector3 = current_dir.cross(Vector3.UP)
			if tangent_right.length_squared() < 0.01:
				tangent_right = Vector3.RIGHT
			tangent_right = tangent_right.normalized()
			var gate_diam: float = 34.0
			var sign_side: float = -1.0 if rng.randf() < 0.5 else 1.0

			for c_i: int in range(3):
				if idx >= count:
					break
				var offset_vec: Vector3 = tangent_right * (float(c_i - 1) * gate_diam * sign_side)
				var g_pos: Vector3 = _clamp_to_sphere(anchor + offset_vec, safe_sphere_r * 0.92, origin_pos)
				var g_dir: Vector3 = (current_dir + tangent_right * (0.28 * float(c_i - 1) * sign_side)).normalized()
				entries.append({
					"index": idx,
					"position": g_pos,
					"forward": g_dir,
					"cluster_type": "CHICANE_3",
					"gate_size": "MEDIUM"
				})
				idx += 1
			cluster_budget -= 1
			current_pos = entries[entries.size() - 1]["position"] as Vector3
			current_dir = _steer_direction(current_dir, current_pos, safe_sphere_r, origin_pos, rng)
		elif can_cluster:
			# 2-gate touching hairpin/reversal pair (fly through gate A, reverse 180 deg, fly back through gate B)
			var step_d: float = rng.randf_range(140.0, 195.0)
			var anchor: Vector3 = _advance_safe_point(
				current_pos, current_dir, step_d, safe_sphere_r, origin_pos,
				obstacle_positions, obstacle_radii, rng
			)
			var tangent_right: Vector3 = current_dir.cross(Vector3.UP)
			if tangent_right.length_squared() < 0.01:
				tangent_right = Vector3.RIGHT
			tangent_right = tangent_right.normalized()
			var gate_diam: float = 36.0
			var pos_a: Vector3 = _clamp_to_sphere(anchor - tangent_right * (gate_diam * 0.5), safe_sphere_r * 0.92, origin_pos)
			var pos_b: Vector3 = _clamp_to_sphere(anchor + tangent_right * (gate_diam * 0.5), safe_sphere_r * 0.92, origin_pos)

			entries.append({
				"index": idx,
				"position": pos_a,
				"forward": current_dir,
				"cluster_type": "HAIRPIN_2A",
				"gate_size": "MEDIUM"
			})
			idx += 1
			if idx < count:
				entries.append({
					"index": idx,
					"position": pos_b,
					"forward": -current_dir,
					"cluster_type": "HAIRPIN_2B",
					"gate_size": "MEDIUM"
				})
				idx += 1
			cluster_budget -= 1
			current_pos = pos_b
			current_dir = (-current_dir + tangent_right * rng.randf_range(-0.35, 0.35)).normalized()
		else:
			var step_d: float = rng.randf_range(145.0, 235.0)
			current_dir = _steer_direction(current_dir, current_pos, safe_sphere_r, origin_pos, rng)
			var next_pos: Vector3 = _advance_safe_point(
				current_pos, current_dir, step_d, safe_sphere_r, origin_pos,
				obstacle_positions, obstacle_radii, rng
			)
			entries.append({
				"index": idx,
				"position": next_pos,
				"forward": current_dir,
				"cluster_type": "SINGLE",
				"gate_size": "LARGE" if idx == count - 1 else "MEDIUM"
			})
			current_pos = next_pos
			idx += 1

	return {
		"seed": actual_seed,
		"checkpoint_count": entries.size(),
		"gates": entries
	}


static func _steer_direction(
	dir: Vector3,
	pos: Vector3,
	safe_sphere_r: float,
	origin_pos: Vector3,
	rng: RandomNumberGenerator
) -> Vector3:
	var to_center: Vector3 = origin_pos - pos
	var dist_center: float = to_center.length()
	var desired: Vector3 = dir
	if dist_center > safe_sphere_r * 0.72 and dist_center > 0.01:
		desired = dir.lerp(to_center.normalized(), 0.65).normalized()

	var yaw_rad: float = deg_to_rad(rng.randf_range(-34.0, 34.0))
	var pitch_rad: float = deg_to_rad(rng.randf_range(-18.0, 18.0))
	var rot_basis: Basis = Basis(Vector3.UP, yaw_rad) * Basis(desired.cross(Vector3.UP).normalized() if desired.cross(Vector3.UP).length_squared() > 0.01 else Vector3.RIGHT, pitch_rad)
	var steered: Vector3 = (rot_basis * desired).normalized()
	return steered if steered.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)


static func _advance_safe_point(
	pos: Vector3,
	dir: Vector3,
	dist: float,
	safe_sphere_r: float,
	origin_pos: Vector3,
	obs_positions: Array[Vector3],
	obs_radii: Array[float],
	rng: RandomNumberGenerator
) -> Vector3:
	var candidate: Vector3 = _clamp_to_sphere(pos + dir * dist, safe_sphere_r, origin_pos)
	for attempt: int in range(6):
		var blocked: bool = false
		for i: int in range(mini(obs_positions.size(), obs_radii.size())):
			var clearance: float = obs_radii[i] + 42.0
			if candidate.distance_to(obs_positions[i]) < clearance:
				blocked = true
				var away: Vector3 = (candidate - obs_positions[i]).normalized()
				if away.length_squared() < 0.01:
					away = Vector3.UP
				candidate = _clamp_to_sphere(candidate + away * 55.0, safe_sphere_r, origin_pos)
				break
		if not blocked:
			break
		var nudge: Vector3 = Vector3(rng.randf_range(-35.0, 35.0), rng.randf_range(-20.0, 20.0), rng.randf_range(-35.0, 35.0))
		candidate = _clamp_to_sphere(candidate + nudge, safe_sphere_r, origin_pos)
	return candidate


static func _clamp_to_sphere(pt: Vector3, radius: float, origin_pos: Vector3) -> Vector3:
	var offset: Vector3 = pt - origin_pos
	if offset.length() > radius:
		return origin_pos + offset.normalized() * radius
	return pt
