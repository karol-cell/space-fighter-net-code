class_name AIRig
extends Node

## Server-only 6DOF AI combat controller for 1v1 Duel in a spherical arena.
## Drives a BaseShip via normalized control vectors without touching BaseShip input code.

@export var ship: BaseShip = null
@export var target_ship: BaseShip = null
@export var arena_radius: float = 480.0
@export var difficulty: int = 1 # 0: Cadet, 1: Ace, 2: Veteran

var _strafe_timer: float = 0.0
var _strafe_dir: Vector2 = Vector2.ZERO
var _burst_timer: float = 0.0
var _burst_firing: bool = false
var _flare_reaction_timer: float = 0.0
var _decision_timer: float = 0.0


func _ready() -> void:
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		return
	if not is_instance_valid(ship) or ship.is_dead:
		return
	if not is_instance_valid(target_ship) or target_ship.is_dead:
		_idle_ship()
		return

	_decision_timer -= delta
	_strafe_timer -= delta
	_burst_timer -= delta
	_flare_reaction_timer -= delta

	var to_target: Vector3 = target_ship.global_position - ship.global_position
	var dist: float = to_target.length()
	var dir_to_target: Vector3 = to_target / maxf(dist, 0.001)

	# Soft spherical boundary containment (keep duel inside arena)
	var dist_from_center: float = ship.global_position.length()
	var desired_dir: Vector3 = dir_to_target
	if dist_from_center > arena_radius * 0.78:
		var to_center: Vector3 = (-ship.global_position).normalized()
		var blend: float = clampf((dist_from_center - arena_radius * 0.78) / maxf(arena_radius * 0.18, 1.0), 0.0, 1.0)
		desired_dir = dir_to_target.lerp(to_center, blend).normalized()

	# Ballistic intercept lead for 650 m/s cannons
	var intercept_pos: Vector3 = _compute_lead_point(ship.global_position, target_ship.global_position, target_ship.velocity, maxf(ship.laser_speed, 50.0))
	var aim_dir: Vector3 = (intercept_pos - ship.global_position).normalized()
	if dist_from_center > arena_radius * 0.86:
		aim_dir = desired_dir

	var fwd_c: Vector3 = -ship.global_transform.basis.z
	var rq: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ship.global_position, ship.global_position + fwd_c * 115.0)
	rq.collision_mask = 1
	var obs: Dictionary = ship.get_world_3d().direct_space_state.intersect_ray(rq)
	if not obs.is_empty():
		aim_dir = ((obs.get("normal", Vector3.UP) as Vector3) + fwd_c * 0.35).normalized()
	var local_aim: Vector3 = ship.global_transform.basis.inverse() * aim_dir
	var pitch_err: float = clampf(local_aim.y * 2.4, -1.0, 1.0)
	var yaw_err: float = clampf(-local_aim.x * 2.4, -1.0, 1.0)
	var roll_err: float = clampf(local_aim.x * 0.65 + _strafe_dir.x * 0.35, -1.0, 1.0)

	var deadzone: float = 0.05
	ship.rotation_input = Vector3(
		0.0 if absf(pitch_err) < deadzone else pitch_err,
		0.0 if absf(yaw_err) < deadzone else yaw_err,
		0.0 if absf(roll_err) < deadzone else roll_err
	)

	if _strafe_timer <= 0.0:
		_strafe_timer = randf_range(1.1, 2.4)
		_strafe_dir = Vector2(randf_range(-0.85, 0.85), randf_range(-0.55, 0.55))

	ship.strafe_input = _strafe_dir
	if dist > 260.0:
		ship.throttle_input = 1.0
		ship.is_boosting = dist > 380.0
	elif dist < 110.0:
		ship.throttle_input = -0.35
		ship.is_boosting = false
	else:
		ship.throttle_input = 0.65
		ship.is_boosting = false

	# Weapon & heat management
	var align_dot: float = (-ship.global_transform.basis.z).dot(aim_dir)
	var min_align: float = 0.84 if difficulty >= 1 else 0.75
	var heat_limit: float = 78.0 if difficulty >= 1 else 62.0

	if ship.is_missile_mode:
		if ship.current_missiles <= 0 or ship.laser_heat < 25.0:
			ship.set_missile_mode(false)
		ship.fire_primary_input = (
			is_instance_valid(ship.missile_lock_target)
			and ship.missile_lock_progress >= BaseShip.MISSILE_LOCK_TIME
		)
	else:
		if _burst_timer <= 0.0:
			_burst_firing = not _burst_firing
			_burst_timer = randf_range(0.45, 1.15) if _burst_firing else randf_range(0.35, 0.85)
		var can_shoot: bool = (
			dist <= ship.laser_range
			and align_dot >= min_align
			and not ship.is_laser_overheated
			and ship.laser_heat < heat_limit
			and _burst_firing
		)
		ship.fire_primary_input = can_shoot
		if ship.laser_heat >= 88.0 and ship.current_missiles > 0 and dist <= BaseShip.MISSILE_LOCK_RANGE * 0.85:
			ship.set_missile_mode(true)

	# Defensive flares when targeted or incoming missile detected
	if _flare_reaction_timer <= 0.0 and ship.flares_ready:
		if _has_incoming_missile_to_bot():
			_flare_reaction_timer = randf_range(1.6, 3.2)
			ship.deploy_flares()


func _has_incoming_missile_to_bot() -> bool:
	if not is_instance_valid(ship):
		return false
	for node_val: Node in get_tree().get_nodes_in_group("homing_missile"):
		if node_val is HomingMissile:
			var hm: HomingMissile = node_val as HomingMissile
			if hm.shooter_peer_id != ship.owner_peer_id and (hm.target_peer_id == ship.owner_peer_id or hm.target == ship):
				return true
	return false


func _compute_lead_point(shooter_pos: Vector3, target_pos: Vector3, target_vel: Vector3, speed: float) -> Vector3:
	var rel: Vector3 = target_pos - shooter_pos
	var dist: float = rel.length()
	var t_flight: float = clampf(dist / maxf(speed, 1.0), 0.0, 1.8)
	var spread_scale: float = 1.0 if difficulty >= 2 else (0.65 if difficulty == 1 else 0.35)
	return target_pos + target_vel * (t_flight * spread_scale)


func _idle_ship() -> void:
	if not is_instance_valid(ship):
		return
	ship.rotation_input = Vector3.ZERO
	ship.strafe_input = Vector2.ZERO
	ship.throttle_input = 0.0
	ship.is_boosting = false
	ship.fire_primary_input = false
