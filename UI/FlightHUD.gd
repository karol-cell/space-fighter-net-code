class_name FlightHUD
extends CanvasLayer

## Minimalist sci-fi flight HUD displaying crosshair, hitmarker, shield/hull bars,
## speed, boost status, gate feedback, and top-right K/D scoreboard.

const LOCK_SQUARE_SIZE: float = 240.0
const LOCK_CORNER_ARM_LENGTH: float = 24.0
const LOCK_CORNER_THICKNESS: float = 3.0
const LOCK_TARGET_COLOR: Color = Color(1.0, 0.15, 0.15)

@export var target_ship: BaseShip = null

var _damage_vignette_tween: Tween = null
var _gate_feedback_tween: Tween = null
var _waypoint_root: Control = null
var _waypoint_diamond: Line2D = null
var _waypoint_arrow: Polygon2D = null
var _waypoint_info_label: Label = null
var _waypoint_progress_label: Label = null
var _waypoint_callout_label: Label = null
var _waypoint_audio: AudioStreamPlayer = null
var _race_target_position: Vector3 = Vector3.ZERO
var _race_target_progress: String = ""
var _has_race_target: bool = false
var _waypoint_callout_remaining: float = 0.0
var _weapon_mode_label: Label
var _missile_ammo_label: Label
var _flare_status_label: Label
var _slowdown_status_label: Label
var _lock_root: Control
var _lock_corner_segments: Array[ColorRect] = []
var _lock_progress_bar: ColorRect
var _lock_status_label: Label
var _lock_target_diamond: Line2D
var _lock_target_distance_label: Label
var _lock_target_state_label: Label
var _missile_lock_warning: Label
var _incoming_missile_warning: Label
var _spawn_protection_warning: Label
var _match_header_panel: PanelContainer
var _match_timer_label: Label
var _match_subinfo_label: Label
var _respawn_countdown_label: Label
var _respawn_countdown_remaining: float = 0.0
var _race_countdown_label: Label
var _fps_counter_label: Label
var _fps_counter_refresh_remaining: float = 0.0
var _mouse_flight_enabled: bool = true
var _boost_binding_hint: String = ""

@onready var shield_progress: TextureProgressBar = $MarginContainer/VBoxContainer/Bars/ShieldBar
@onready var hull_progress: TextureProgressBar = $MarginContainer/VBoxContainer/Bars/HullBar
@onready var shield_label: Label = $MarginContainer/VBoxContainer/Bars/ShieldBar/ShieldLabel
@onready var hull_label: Label = $MarginContainer/VBoxContainer/Bars/HullBar/HullLabel
@onready var speed_label: Label = $MarginContainer/VBoxContainer/Info/SpeedLabel
@onready var boost_label: Label = $MarginContainer/VBoxContainer/Info/BoostLabel
@onready var control_mode_label: Label = $MarginContainer/VBoxContainer/Info/ControlModeLabel
@onready var crosshair: Control = $CrosshairCenter/Crosshair
@onready var hitmarker: Control = $CrosshairCenter/Hitmarker
@onready var scoreboard_label: Label = $TopRightContainer/ScoreboardLabel
@onready var damage_vignette: ColorRect = $DamageVignette if has_node("DamageVignette") else null
@onready var gate_feedback_label: Label = (
	$GateFeedbackLabel if has_node("GateFeedbackLabel") else null
)


func _ready() -> void:
	_set_mouse_filter_recursive(self)
	_create_waypoint_tracker()
	_create_combat_hud()
	_create_match_timer_header()
	_create_fps_counter()
	_set_focus_mode_recursive(self)
	hitmarker.modulate.a = 0.0
	NetworkManager.scores_updated.connect(_on_scores_updated)
	SettingsManager.settings_changed.connect(_on_settings_changed)
	_on_scores_updated(NetworkManager.player_scores)
	_update_fps_counter()
	_update_hud_key_hints()

	if (
		target_ship != null
		and (
			not multiplayer.has_multiplayer_peer()
			or target_ship.owner_peer_id == multiplayer.get_unique_id()
		)
	):
		set_target_ship(target_ship)
	else:
		target_ship = null
		var root: Node = get_tree().current_scene
		if root:
			var local_peer_id: int = (
				multiplayer.get_unique_id()
				if multiplayer.has_multiplayer_peer()
				else 1
			)
			var found_ship: BaseShip = root.find_child(
				"Ship_%d" % local_peer_id,
				true,
				false
			) as BaseShip
			if found_ship:
				set_target_ship(found_ship)


func _set_mouse_filter_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_set_mouse_filter_recursive(child)


func release_flight_ui_focus() -> void:
	get_viewport().gui_release_focus()
	_set_focus_mode_recursive(self)


func _set_focus_mode_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).focus_mode = Control.FOCUS_NONE
	for child: Node in node.get_children():
		_set_focus_mode_recursive(child)


func set_as_local_player(ship: BaseShip) -> void:
	set_target_ship(ship)


func set_target_ship(ship: BaseShip) -> void:
	if (
		ship != null
		and multiplayer.has_multiplayer_peer()
		and ship.owner_peer_id != multiplayer.get_unique_id()
	):
		return
	if target_ship and target_ship.health_changed.is_connected(_on_health_changed):
		target_ship.health_changed.disconnect(_on_health_changed)
	if target_ship and target_ship.weapon_fired.is_connected(_on_weapon_fired):
		target_ship.weapon_fired.disconnect(_on_weapon_fired)
	if target_ship and target_ship.damage_taken.is_connected(_on_damage_taken):
		target_ship.damage_taken.disconnect(_on_damage_taken)
	if target_ship and target_ship.flares_changed.is_connected(_on_flares_changed):
		target_ship.flares_changed.disconnect(_on_flares_changed)
	if target_ship and target_ship.respawn_countdown_changed.is_connected(
		_on_respawn_countdown_changed
	):
		target_ship.respawn_countdown_changed.disconnect(
			_on_respawn_countdown_changed
		)

	target_ship = ship
	if target_ship:
		if not target_ship.health_changed.is_connected(_on_health_changed):
			target_ship.health_changed.connect(_on_health_changed)
		if not target_ship.weapon_fired.is_connected(_on_weapon_fired):
			target_ship.weapon_fired.connect(_on_weapon_fired)
		if not target_ship.damage_taken.is_connected(_on_damage_taken):
			target_ship.damage_taken.connect(_on_damage_taken)
		if not target_ship.flares_changed.is_connected(_on_flares_changed):
			target_ship.flares_changed.connect(_on_flares_changed)
		if not target_ship.respawn_countdown_changed.is_connected(
			_on_respawn_countdown_changed
		):
			target_ship.respawn_countdown_changed.connect(
				_on_respawn_countdown_changed
			)
		_on_health_changed(
			target_ship.current_hull,
			target_ship.max_hull,
			target_ship.current_shield,
			target_ship.max_shield
		)
		_on_flares_changed(
			target_ship.flares_ready,
			target_ship.flare_cooldown_remaining
		)


func _on_damage_taken(is_shield_hit: bool, hull_hit: bool) -> void:
	if not is_instance_valid(damage_vignette):
		return
	var vignette_mat: ShaderMaterial = damage_vignette.material as ShaderMaterial
	if not vignette_mat:
		return

	var peak_intensity: float = 0.72 if hull_hit else (0.34 if is_shield_hit else 0.5)
	var edge_color: Color = Color(0.95, 0.08, 0.06, 0.9) if hull_hit else Color(0.85, 0.2, 0.14, 0.6)
	vignette_mat.set_shader_parameter("vignette_color", edge_color)
	vignette_mat.set_shader_parameter("intensity", peak_intensity)

	if _damage_vignette_tween and _damage_vignette_tween.is_valid():
		_damage_vignette_tween.kill()
	_damage_vignette_tween = create_tween()
	_damage_vignette_tween.tween_method(
		func(val: float) -> void:
			if is_instance_valid(vignette_mat):
				vignette_mat.set_shader_parameter("intensity", val),
		peak_intensity,
		0.0,
		0.32
	).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


func update_control_mode(mouse_flight_enabled: bool) -> void:
	_mouse_flight_enabled = mouse_flight_enabled
	if control_mode_label:
		if mouse_flight_enabled:
			control_mode_label.text = "CTRL: MOUSE FLIGHT [%s]" % (
				_get_action_hint("ship_toggle_mouse_flight")
			)
			control_mode_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
		else:
			control_mode_label.text = "CTRL: KEYBOARD [%s]" % (
				_get_action_hint("ship_toggle_mouse_flight")
			)
			control_mode_label.modulate = Color(0.6, 0.7, 0.8, 0.7)


func set_race_countdown(text: String) -> void:
	if not is_instance_valid(_race_countdown_label):
		return
	_race_countdown_label.visible = not text.is_empty()
	_race_countdown_label.text = text


func show_gate_feedback(message: String, color: Color) -> void:
	if not is_instance_valid(gate_feedback_label):
		return
	gate_feedback_label.text = message
	gate_feedback_label.modulate = Color(color.r, color.g, color.b, 1.0)
	gate_feedback_label.visible = true
	if _gate_feedback_tween and _gate_feedback_tween.is_valid():
		_gate_feedback_tween.kill()
	_gate_feedback_tween = create_tween()
	_gate_feedback_tween.tween_property(gate_feedback_label, "modulate:a", 1.0, 0.08)
	_gate_feedback_tween.tween_interval(1.2)
	_gate_feedback_tween.tween_property(gate_feedback_label, "modulate:a", 0.0, 0.35)


func set_race_target(world_target: Vector3, progress_text: String, callout_text: String) -> void:
	_race_target_position = world_target
	_race_target_progress = progress_text
	_has_race_target = true
	_waypoint_callout_remaining = 3.5
	if is_instance_valid(_waypoint_callout_label):
		_waypoint_callout_label.text = callout_text
		_waypoint_callout_label.visible = true
	_play_waypoint_confirmation()


func update_race_target_position(world_target: Vector3) -> void:
	_race_target_position = world_target


func show_race_finish_msg(placement: int) -> void:
	var msg: String = "FINISHED: #%d" % placement
	show_gate_feedback(msg, Color(1.0, 0.9, 0.1))


func _create_waypoint_tracker() -> void:
	_waypoint_root = Control.new()
	_waypoint_root.name = "RaceWaypointTracker"
	_waypoint_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_waypoint_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_waypoint_root)

	_waypoint_diamond = Line2D.new()
	_waypoint_diamond.name = "TargetDiamond"
	_waypoint_diamond.points = PackedVector2Array([
		Vector2(0.0, -18.0),
		Vector2(18.0, 0.0),
		Vector2(0.0, 18.0),
		Vector2(-18.0, 0.0),
		Vector2(0.0, -18.0)
	])
	_waypoint_diamond.width = 2.5
	_waypoint_diamond.default_color = Color(1.0, 0.82, 0.2, 0.96)
	_waypoint_diamond.antialiased = true
	_waypoint_diamond.visible = false
	_waypoint_root.add_child(_waypoint_diamond)

	_waypoint_arrow = Polygon2D.new()
	_waypoint_arrow.name = "TargetDirectionArrow"
	_waypoint_arrow.polygon = PackedVector2Array([
		Vector2(16.0, 0.0),
		Vector2(-9.0, -9.0),
		Vector2(-5.0, 0.0),
		Vector2(-9.0, 9.0)
	])
	_waypoint_arrow.color = Color(1.0, 0.78, 0.18, 0.98)
	_waypoint_arrow.visible = false
	_waypoint_root.add_child(_waypoint_arrow)

	_waypoint_info_label = Label.new()
	_waypoint_info_label.name = "TargetDistanceLabel"
	_waypoint_info_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.62))
	_waypoint_info_label.add_theme_font_size_override("font_size", 17)
	_waypoint_info_label.visible = false
	_waypoint_root.add_child(_waypoint_info_label)

	_waypoint_progress_label = Label.new()
	_waypoint_progress_label.name = "TargetProgressLabel"
	_waypoint_progress_label.add_theme_color_override("font_color", Color(0.82, 0.92, 1.0))
	_waypoint_progress_label.add_theme_font_size_override("font_size", 14)
	_waypoint_progress_label.visible = false
	_waypoint_root.add_child(_waypoint_progress_label)

	_waypoint_callout_label = Label.new()
	_waypoint_callout_label.name = "TargetCallout"
	_waypoint_callout_label.anchor_left = 0.5
	_waypoint_callout_label.anchor_right = 0.5
	_waypoint_callout_label.offset_left = -240.0
	_waypoint_callout_label.offset_right = 240.0
	_waypoint_callout_label.offset_top = 150.0
	_waypoint_callout_label.offset_bottom = 190.0
	_waypoint_callout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waypoint_callout_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.2))
	_waypoint_callout_label.add_theme_font_size_override("font_size", 28)
	_waypoint_callout_label.visible = false
	_waypoint_root.add_child(_waypoint_callout_label)

	_waypoint_audio = AudioStreamPlayer.new()
	_waypoint_audio.name = "WaypointConfirmation"
	_waypoint_audio.stream = _create_waypoint_audio_stream()
	_waypoint_audio.volume_db = -6.0
	add_child(_waypoint_audio)
	_set_mouse_filter_recursive(_waypoint_root)


func _create_combat_hud() -> void:
	var status_stack: VBoxContainer = $MarginContainer/VBoxContainer
	_weapon_mode_label = Label.new()
	_weapon_mode_label.name = "WeaponModeLabel"
	_weapon_mode_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
	_weapon_mode_label.add_theme_font_size_override("font_size", 13)
	status_stack.add_child(_weapon_mode_label)

	_missile_ammo_label = Label.new()
	_missile_ammo_label.name = "MissileAmmoLabel"
	_missile_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.65, 0.22))
	_missile_ammo_label.add_theme_font_size_override("font_size", 13)
	status_stack.add_child(_missile_ammo_label)

	_flare_status_label = Label.new()
	_flare_status_label.name = "FlareStatusLabel"
	_flare_status_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.48))
	_flare_status_label.add_theme_font_size_override("font_size", 13)
	status_stack.add_child(_flare_status_label)

	_slowdown_status_label = Label.new()
	_slowdown_status_label.name = "EngineSlowdownStatusLabel"
	_slowdown_status_label.text = "ENGINE SLOWED"
	_slowdown_status_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.16))
	_slowdown_status_label.add_theme_font_size_override("font_size", 13)
	_slowdown_status_label.visible = false
	status_stack.add_child(_slowdown_status_label)

	_lock_root = Control.new()
	_lock_root.name = "MissileLockReticle"
	_lock_root.anchor_left = 0.5
	_lock_root.anchor_top = 0.5
	_lock_root.anchor_right = 0.5
	_lock_root.anchor_bottom = 0.5
	_lock_root.offset_left = -LOCK_SQUARE_SIZE * 0.5
	_lock_root.offset_top = -LOCK_SQUARE_SIZE * 0.5
	_lock_root.offset_right = LOCK_SQUARE_SIZE * 0.5
	_lock_root.offset_bottom = LOCK_SQUARE_SIZE * 0.5
	_lock_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lock_root.visible = false
	add_child(_lock_root)

	var segment_positions: Array[Vector2] = [
		Vector2.ZERO,
		Vector2.ZERO,
		Vector2(LOCK_SQUARE_SIZE - LOCK_CORNER_ARM_LENGTH, 0.0),
		Vector2(LOCK_SQUARE_SIZE - LOCK_CORNER_THICKNESS, 0.0),
		Vector2(0.0, LOCK_SQUARE_SIZE - LOCK_CORNER_THICKNESS),
		Vector2(0.0, LOCK_SQUARE_SIZE - LOCK_CORNER_ARM_LENGTH),
		Vector2(
			LOCK_SQUARE_SIZE - LOCK_CORNER_ARM_LENGTH,
			LOCK_SQUARE_SIZE - LOCK_CORNER_THICKNESS
		),
		Vector2(
			LOCK_SQUARE_SIZE - LOCK_CORNER_THICKNESS,
			LOCK_SQUARE_SIZE - LOCK_CORNER_ARM_LENGTH
		)
	]
	var segment_sizes: Array[Vector2] = [
		Vector2(LOCK_CORNER_ARM_LENGTH, LOCK_CORNER_THICKNESS),
		Vector2(LOCK_CORNER_THICKNESS, LOCK_CORNER_ARM_LENGTH),
		Vector2(LOCK_CORNER_ARM_LENGTH, LOCK_CORNER_THICKNESS),
		Vector2(LOCK_CORNER_THICKNESS, LOCK_CORNER_ARM_LENGTH),
		Vector2(LOCK_CORNER_ARM_LENGTH, LOCK_CORNER_THICKNESS),
		Vector2(LOCK_CORNER_THICKNESS, LOCK_CORNER_ARM_LENGTH),
		Vector2(LOCK_CORNER_ARM_LENGTH, LOCK_CORNER_THICKNESS),
		Vector2(LOCK_CORNER_THICKNESS, LOCK_CORNER_ARM_LENGTH)
	]
	for segment_index: int in range(segment_positions.size()):
		var corner_segment: ColorRect = ColorRect.new()
		corner_segment.name = "LockCorner%02d" % segment_index
		corner_segment.color = Color(0.2, 0.9, 1.0, 0.95)
		corner_segment.position = segment_positions[segment_index]
		corner_segment.size = segment_sizes[segment_index]
		_lock_root.add_child(corner_segment)
		_lock_corner_segments.append(corner_segment)

	_lock_progress_bar = ColorRect.new()
	_lock_progress_bar.name = "LockProgress"
	_lock_progress_bar.position = Vector2(
		0.0,
		LOCK_SQUARE_SIZE - LOCK_CORNER_THICKNESS
	)
	_lock_progress_bar.size = Vector2(0.0, LOCK_CORNER_THICKNESS)
	_lock_progress_bar.color = Color(0.2, 0.9, 1.0)
	_lock_root.add_child(_lock_progress_bar)

	_lock_status_label = Label.new()
	_lock_status_label.name = "LockStatus"
	_lock_status_label.position = Vector2(40.0, LOCK_SQUARE_SIZE + 12.0)
	_lock_status_label.size = Vector2(160.0, 24.0)
	_lock_status_label.add_theme_font_size_override("font_size", 14)
	_lock_status_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
	_lock_root.add_child(_lock_status_label)

	_lock_target_diamond = Line2D.new()
	_lock_target_diamond.name = "LockedTargetDiamond"
	_lock_target_diamond.points = PackedVector2Array([
		Vector2(0.0, -18.0),
		Vector2(18.0, 0.0),
		Vector2(0.0, 18.0),
		Vector2(-18.0, 0.0),
		Vector2(0.0, -18.0)
	])
	_lock_target_diamond.width = 3.0
	_lock_target_diamond.default_color = LOCK_TARGET_COLOR
	_lock_target_diamond.antialiased = true
	_lock_target_diamond.visible = false
	_waypoint_root.add_child(_lock_target_diamond)

	_lock_target_distance_label = Label.new()
	_lock_target_distance_label.name = "LockedTargetDistance"
	_lock_target_distance_label.add_theme_color_override("font_color", LOCK_TARGET_COLOR)
	_lock_target_distance_label.add_theme_font_size_override("font_size", 15)
	_lock_target_distance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lock_target_distance_label.visible = false
	_waypoint_root.add_child(_lock_target_distance_label)

	_lock_target_state_label = Label.new()
	_lock_target_state_label.name = "LockedTargetState"
	_lock_target_state_label.add_theme_color_override("font_color", LOCK_TARGET_COLOR)
	_lock_target_state_label.add_theme_font_size_override("font_size", 14)
	_lock_target_state_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lock_target_state_label.visible = false
	_waypoint_root.add_child(_lock_target_state_label)

	_missile_lock_warning = _create_alert_label(
		"MissileLockWarning",
		"WARNING: MISSILE LOCK",
		24.0,
		Color(1.0, 0.68, 0.12)
	)
	_incoming_missile_warning = _create_alert_label(
		"IncomingMissileWarning",
		"INCOMING MISSILE — DEPLOY FLARES",
		62.0,
		Color(1.0, 0.12, 0.08)
	)
	_respawn_countdown_label = _create_alert_label(
		"RespawnCountdown",
		"RESPAWNING IN 3.0s...",
		106.0,
		Color(1.0, 0.76, 0.24)
	)
	_race_countdown_label = _create_alert_label(
		"RaceStartCountdown",
		"3",
		180.0,
		Color(0.35, 0.95, 1.0)
	)
	_race_countdown_label.visible = false
	_set_mouse_filter_recursive(_lock_root)


func _get_action_hint(action_name: String) -> String:
	return SettingsManager.get_action_binding_label(action_name)


func _on_settings_changed() -> void:
	_update_fps_counter()
	_update_hud_key_hints()
	_on_scores_updated(NetworkManager.player_scores)


func _update_hud_key_hints() -> void:
	_boost_binding_hint = _get_action_hint("ship_boost")
	update_control_mode(_mouse_flight_enabled)
	if is_instance_valid(target_ship):
		_update_combat_hud()


func _create_match_timer_header() -> void:
	_match_header_panel = PanelContainer.new()
	_match_header_panel.name = "MatchTimerHeader"
	_match_header_panel.anchor_left = 0.5
	_match_header_panel.anchor_right = 0.5
	_match_header_panel.offset_left = -190.0
	_match_header_panel.offset_right = 190.0
	_match_header_panel.offset_top = 12.0
	_match_header_panel.offset_bottom = 68.0
	_match_header_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header_style: StyleBoxFlat = StyleBoxFlat.new()
	header_style.bg_color = Color(0.015, 0.042, 0.085, 0.80)
	header_style.border_color = Color(0.18, 0.84, 1.0, 0.72)
	header_style.set_border_width_all(1)
	header_style.set_corner_radius_all(6)
	header_style.content_margin_left = 14.0
	header_style.content_margin_top = 6.0
	header_style.content_margin_right = 14.0
	header_style.content_margin_bottom = 6.0
	_match_header_panel.add_theme_stylebox_override("panel", header_style)
	_match_header_panel.visible = false
	add_child(_match_header_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_match_header_panel.add_child(vbox)

	_match_timer_label = Label.new()
	_match_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_timer_label.add_theme_font_size_override("font_size", 18)
	_match_timer_label.add_theme_color_override("font_color", Color(0.86, 0.96, 1.0))
	_match_timer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_match_timer_label)

	_match_subinfo_label = Label.new()
	_match_subinfo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_subinfo_label.add_theme_font_size_override("font_size", 11)
	_match_subinfo_label.add_theme_color_override("font_color", Color(0.56, 0.82, 0.96))
	_match_subinfo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_match_subinfo_label)


func set_match_timer_display(
	primary_text: String,
	sub_text: String,
	primary_color: Color = Color(0.86, 0.96, 1.0),
	show_panel: bool = true
) -> void:
	if not is_instance_valid(_match_header_panel):
		return
	_match_header_panel.visible = show_panel and not primary_text.is_empty()
	if not _match_header_panel.visible:
		return
	_match_timer_label.text = primary_text
	_match_timer_label.add_theme_color_override("font_color", primary_color)
	_match_subinfo_label.text = sub_text
	_match_subinfo_label.visible = not sub_text.is_empty()


func _create_fps_counter() -> void:
	_fps_counter_label = Label.new()
	_fps_counter_label.name = "FpsCounter"
	_fps_counter_label.anchor_left = 1.0
	_fps_counter_label.anchor_right = 1.0
	_fps_counter_label.offset_left = -160.0
	_fps_counter_label.offset_top = 2.0
	_fps_counter_label.offset_right = -24.0
	_fps_counter_label.offset_bottom = 24.0
	_fps_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_counter_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
	_fps_counter_label.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.08))
	_fps_counter_label.add_theme_constant_override("outline_size", 4)
	_fps_counter_label.add_theme_font_size_override("font_size", 15)
	_fps_counter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fps_counter_label)


func _create_alert_label(
	node_name: String,
	message: String,
	top_offset: float,
	alert_color: Color
) -> Label:
	var alert: Label = Label.new()
	alert.name = node_name
	alert.anchor_left = 0.5
	alert.anchor_right = 0.5
	alert.offset_left = -280.0
	alert.offset_right = 280.0
	alert.offset_top = top_offset
	alert.offset_bottom = top_offset + 36.0
	alert.text = message
	alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	alert.add_theme_color_override("font_color", alert_color)
	alert.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	alert.add_theme_constant_override("outline_size", 5)
	alert.add_theme_font_size_override("font_size", 22)
	alert.visible = false
	add_child(alert)
	return alert


func _on_flares_changed(flares_available: bool, cooldown_remaining: float) -> void:
	if not is_instance_valid(_flare_status_label):
		return
	var flare_hint: String = _get_action_hint("ship_deploy_flares")
	if is_instance_valid(target_ship) and target_ship.is_flare_burst_in_progress() and not flares_available:
		_flare_status_label.text = "FLARES: SALVO %d / %d [%s]" % [
			target_ship.flares_remaining_in_magazine,
			BaseShip.FLARE_TOTAL_COUNT,
			flare_hint
		]
		_flare_status_label.add_theme_color_override(
			"font_color",
			Color(0.32, 0.94, 1.0)
		)
	elif flares_available:
		_flare_status_label.text = "FLARES: READY (%d) [%s]" % [
			BaseShip.FLARE_TOTAL_COUNT,
			flare_hint
		]
		_flare_status_label.add_theme_color_override(
			"font_color",
			Color(0.35, 1.0, 0.48)
		)
	else:
		_flare_status_label.text = "FLARES: %.1fs [%s]" % [
			maxf(0.0, cooldown_remaining),
			flare_hint
		]
		_flare_status_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.65, 0.2)
		)


func _on_respawn_countdown_changed(seconds_remaining: float) -> void:
	_respawn_countdown_remaining = maxf(0.0, seconds_remaining)
	if not is_instance_valid(_respawn_countdown_label):
		return
	_respawn_countdown_label.visible = _respawn_countdown_remaining > 0.0
	if _respawn_countdown_remaining > 0.0:
		_respawn_countdown_label.text = "RESPAWNING IN %.1fs..." % (
			_respawn_countdown_remaining
		)


func _update_combat_hud() -> void:
	if not is_instance_valid(target_ship):
		_hide_lock_target_marker()
		return
	var missile_mode: bool = target_ship.is_missile_mode
	crosshair.visible = not missile_mode
	_lock_root.visible = missile_mode
	if is_instance_valid(_weapon_mode_label):
		var weapon_hint: String = _get_action_hint("ship_toggle_weapon")
		_weapon_mode_label.text = (
			"WEAPON: HOMING MISSILE [%s]"
			if missile_mode
			else "WEAPON: PRIMARY CANNONS [%s]"
		) % weapon_hint
	if is_instance_valid(_flare_status_label):
		_on_flares_changed(
			target_ship.flares_ready,
			target_ship.flare_cooldown_remaining
		)
	if is_instance_valid(_missile_ammo_label):
		_missile_ammo_label.text = "MISSILES: %d / %d" % [
			target_ship.current_missiles,
			target_ship.max_missiles
		]
	if is_instance_valid(_slowdown_status_label):
		_slowdown_status_label.visible = target_ship.slowdown_timer > 0.0
		if target_ship.slowdown_timer > 0.0:
			_slowdown_status_label.text = (
				"ENGINES SLOWED %.1fs" % target_ship.slowdown_timer
			)

	if missile_mode:
		var lock_progress: float = clampf(
			target_ship.missile_lock_progress / BaseShip.MISSILE_LOCK_TIME,
			0.0,
			1.0
		)
		_lock_root.scale = Vector2.ONE
		_lock_progress_bar.size.x = LOCK_SQUARE_SIZE * lock_progress
		var lock_is_valid: bool = is_instance_valid(target_ship.missile_lock_target)
		if lock_is_valid and lock_progress >= 1.0:
			_lock_status_label.text = "LOCKED"
			_set_lock_color(Color(1.0, 0.2, 0.16))
		elif lock_is_valid:
			_lock_status_label.text = "LOCKING %d%%" % roundi(lock_progress * 100.0)
			_set_lock_color(Color(0.2, 0.9, 1.0))
		else:
			_lock_status_label.text = "SEARCHING..."
			_lock_progress_bar.size.x = 0.0
			_set_lock_color(Color(0.2, 0.9, 1.0))

	var is_being_locked: bool = _is_target_locked()
	var incoming_missile: bool = _has_incoming_missile()
	var pulse: float = 0.58 + 0.42 * absf(sin(Time.get_ticks_msec() * 0.012))
	_missile_lock_warning.visible = is_being_locked
	_missile_lock_warning.modulate.a = pulse
	_incoming_missile_warning.visible = incoming_missile
	_incoming_missile_warning.modulate.a = 0.45 + 0.55 * absf(
		sin(Time.get_ticks_msec() * 0.025)
	)
	if is_instance_valid(_spawn_protection_warning):
		var sp_rem: float = target_ship.spawn_protection_timer
		_spawn_protection_warning.visible = sp_rem > 0.01
		if sp_rem > 0.01:
			_spawn_protection_warning.text = "SPAWN PROTECTION — %.1fs" % sp_rem
			_spawn_protection_warning.modulate.a = 0.72 + 0.28 * pulse
	_update_lock_target_marker()


func _update_lock_target_marker() -> void:
	if (
		not is_instance_valid(target_ship)
		or not target_ship.is_missile_mode
		or target_ship.missile_lock_progress <= 0.0
		or not is_instance_valid(target_ship.missile_lock_target)
	):
		_hide_lock_target_marker()
		return

	var active_camera: Camera3D = target_ship.camera_3d
	var locked_target: Node3D = target_ship.missile_lock_target
	if active_camera == null or active_camera.is_position_behind(locked_target.global_position):
		_hide_lock_target_marker()
		return
	var screen_point: Vector2 = active_camera.unproject_position(
		locked_target.global_position
	)
	if not get_viewport().get_visible_rect().has_point(screen_point):
		_hide_lock_target_marker()
		return

	var lock_fraction: float = clampf(
		target_ship.missile_lock_progress / BaseShip.MISSILE_LOCK_TIME,
		0.0,
		1.0
	)
	var is_fully_locked: bool = lock_fraction >= 1.0
	var pulse: float = (
		0.65 + 0.35 * absf(sin(Time.get_ticks_msec() * 0.012))
		if is_fully_locked
		else 1.0
	)
	var marker_scale: float = (
		1.0 + 0.12 * absf(sin(Time.get_ticks_msec() * 0.012))
		if is_fully_locked
		else 1.0
	)
	_lock_target_diamond.position = screen_point
	_lock_target_diamond.scale = Vector2.ONE * marker_scale
	_lock_target_diamond.modulate.a = pulse
	_lock_target_distance_label.position = screen_point + Vector2(24.0, -28.0)
	_lock_target_distance_label.text = "%0.0f m" % (
		active_camera.global_position.distance_to(locked_target.global_position)
	)
	_lock_target_distance_label.modulate.a = pulse
	_lock_target_state_label.position = screen_point + Vector2(24.0, -8.0)
	_lock_target_state_label.text = (
		"LOCKED"
		if is_fully_locked
		else "LOCKING %d%%" % roundi(lock_fraction * 100.0)
	)
	_lock_target_state_label.modulate.a = pulse
	_lock_target_diamond.visible = true
	_lock_target_distance_label.visible = true
	_lock_target_state_label.visible = true


func _hide_lock_target_marker() -> void:
	_lock_target_diamond.visible = false
	_lock_target_distance_label.visible = false
	_lock_target_state_label.visible = false


func _set_lock_color(lock_color: Color) -> void:
	for corner_segment: ColorRect in _lock_corner_segments:
		corner_segment.color = lock_color
	_lock_progress_bar.color = lock_color
	_lock_status_label.add_theme_color_override("font_color", lock_color)


func _is_target_locked() -> bool:
	if not is_instance_valid(target_ship) or target_ship.owner_peer_id <= 0:
		return false
	for enemy_value: Node in get_tree().get_nodes_in_group("base_ship"):
		if enemy_value is BaseShip:
			var enemy: BaseShip = enemy_value as BaseShip
			if (
				not enemy.is_dead
				and enemy.owner_peer_id != target_ship.owner_peer_id
				and enemy.locked_target_peer_id == target_ship.owner_peer_id
			):
				return true
	return false


func _has_incoming_missile() -> bool:
	if not is_instance_valid(target_ship) or target_ship.owner_peer_id <= 0:
		return false
	var missiles: Array[Node] = get_tree().get_nodes_in_group("homing_missile")
	for missile: Node in missiles:
		if missile is HomingMissile:
			var homing_missile: HomingMissile = missile as HomingMissile
			if (
				homing_missile.shooter_peer_id != target_ship.owner_peer_id
				and homing_missile.target_peer_id == target_ship.owner_peer_id
			):
				return true
	return false


func _create_waypoint_audio_stream() -> AudioStreamWAV:
	var audio_stream: AudioStreamWAV = AudioStreamWAV.new()
	audio_stream.format = AudioStreamWAV.FORMAT_16_BITS
	audio_stream.mix_rate = 22050
	audio_stream.stereo = false
	var sample_count: int = 3308
	var sample_data: PackedByteArray = PackedByteArray()
	sample_data.resize(sample_count * 2)
	for sample_index: int in range(sample_count):
		var elapsed: float = float(sample_index) / float(audio_stream.mix_rate)
		var envelope: float = 1.0 - float(sample_index) / float(sample_count)
		var sample_value: int = roundi(sin(TAU * 980.0 * elapsed) * envelope * 19000.0)
		sample_data.encode_s16(sample_index * 2, sample_value)
	audio_stream.data = sample_data
	return audio_stream


func _play_waypoint_confirmation() -> void:
	if not is_instance_valid(_waypoint_audio):
		return
	_waypoint_audio.stop()
	_waypoint_audio.play()


func _update_waypoint_tracker(delta: float) -> void:
	if not _has_race_target or not is_instance_valid(target_ship):
		return
	var active_camera: Camera3D = get_viewport().get_camera_3d()
	if active_camera == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var target_offset: Vector3 = _race_target_position - target_ship.global_position
	var target_distance: float = target_offset.length()
	var projected_screen_point: Vector2 = active_camera.unproject_position(_race_target_position)
	var view_bounds: Rect2 = Rect2(
		Vector2(24.0, 24.0),
		viewport_size - Vector2(48.0, 48.0)
	)
	var target_is_visible: bool = (
		not active_camera.is_position_behind(_race_target_position)
		and view_bounds.has_point(projected_screen_point)
	)

	_waypoint_diamond.visible = target_is_visible
	_waypoint_info_label.visible = target_is_visible
	_waypoint_progress_label.visible = target_is_visible
	_waypoint_arrow.visible = not target_is_visible
	if target_is_visible:
		_waypoint_diamond.position = projected_screen_point
		_waypoint_info_label.position = projected_screen_point + Vector2(26.0, -28.0)
		_waypoint_info_label.text = "%0.0f m" % target_distance
		_waypoint_progress_label.position = projected_screen_point + Vector2(26.0, -7.0)
		_waypoint_progress_label.text = _race_target_progress
	else:
		var camera_direction: Vector3 = (
			active_camera.global_transform.basis.inverse() * target_offset
		)
		var screen_direction: Vector2 = Vector2(camera_direction.x, -camera_direction.y)
		if screen_direction.length_squared() < 0.0001:
			screen_direction = Vector2.DOWN
		screen_direction = screen_direction.normalized()
		var border_center: Vector2 = viewport_size * 0.5
		var horizontal_limit: float = maxf(1.0, border_center.x - 34.0)
		var vertical_limit: float = maxf(1.0, border_center.y - 34.0)
		var horizontal_scale: float = (
			horizontal_limit / absf(screen_direction.x)
			if absf(screen_direction.x) > 0.0001
			else INF
		)
		var vertical_scale: float = (
			vertical_limit / absf(screen_direction.y)
			if absf(screen_direction.y) > 0.0001
			else INF
		)
		_waypoint_arrow.position = border_center + screen_direction * minf(
			horizontal_scale,
			vertical_scale
		)
		_waypoint_arrow.rotation = screen_direction.angle()

	if _waypoint_callout_remaining > 0.0:
		_waypoint_callout_remaining = maxf(0.0, _waypoint_callout_remaining - delta)
		var pulse: float = 0.84 + 0.16 * absf(sin(Time.get_ticks_msec() * 0.012))
		_waypoint_callout_label.modulate.a = pulse
		_waypoint_callout_label.scale = Vector2.ONE * (0.96 + pulse * 0.04)
		_waypoint_callout_label.visible = true
	else:
		_waypoint_callout_label.visible = false


func _process(_delta: float) -> void:
	_fps_counter_refresh_remaining -= _delta
	if _fps_counter_refresh_remaining <= 0.0:
		_fps_counter_refresh_remaining = 0.25
		_update_fps_counter()
	if not target_ship or target_ship.is_queued_for_deletion():
		return

	var spd: float = target_ship.velocity.length()
	if is_instance_valid(speed_label):
		speed_label.text = "SPD: %3.0f m/s" % spd

	if is_instance_valid(boost_label):
		if target_ship.is_boosting:
			boost_label.text = "BOOST [ACTIVE] [%s]" % _boost_binding_hint
			boost_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
		else:
			boost_label.text = "BOOST [READY] [%s]" % _boost_binding_hint
			boost_label.modulate = Color(0.6, 0.7, 0.8, 0.7)
	if _respawn_countdown_remaining > 0.0:
		_respawn_countdown_remaining = maxf(
			0.0,
			_respawn_countdown_remaining - _delta
		)
		if is_instance_valid(_respawn_countdown_label):
			_respawn_countdown_label.visible = _respawn_countdown_remaining > 0.0
			_respawn_countdown_label.text = "RESPAWNING IN %.1fs..." % (
				_respawn_countdown_remaining
			)
	_update_combat_hud()
	_update_waypoint_tracker(_delta)


func _update_fps_counter() -> void:
	if not is_instance_valid(_fps_counter_label):
		return
	_fps_counter_label.visible = SettingsManager.show_fps_counter
	if _fps_counter_label.visible:
		_fps_counter_label.text = "FPS: %d" % Engine.get_frames_per_second()


func _on_health_changed(hull: float, max_h: float, shield: float, max_s: float) -> void:
	if not is_instance_valid(shield_progress) or not is_instance_valid(hull_progress):
		return

	shield_progress.max_value = max_s
	shield_progress.value = shield
	if is_instance_valid(shield_label):
		shield_label.text = "SHD: %3.0f / %3.0f" % [shield, max_s]

	hull_progress.max_value = max_h
	hull_progress.value = hull
	if is_instance_valid(hull_label):
		hull_label.text = "HUL: %3.0f / %3.0f" % [hull, max_h]


func _on_weapon_fired(_hit_point: Vector3, hit_success: bool) -> void:
	if hit_success and is_instance_valid(hitmarker):
		hitmarker.modulate.a = 1.0
		var tween: Tween = create_tween()
		tween.tween_property(hitmarker, "modulate:a", 0.0, 0.12)


func _on_scores_updated(scores: Dictionary) -> void:
	if not is_instance_valid(scoreboard_label):
		return
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE:
		scoreboard_label.visible = false
		return
	scoreboard_label.visible = true

	var rows: Array[Dictionary] = []
	for peer_id_value: Variant in scores.keys():
		var peer_id: int = int(peer_id_value)
		var stats: Dictionary = scores[peer_id_value] as Dictionary
		rows.append({
			"peer_id": peer_id,
			"kills": int(stats.get("kills", 0)),
			"deaths": int(stats.get("deaths", 0))
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["kills"]) != int(b["kills"]):
			return int(a["kills"]) > int(b["kills"])
		return int(a["deaths"]) < int(b["deaths"])
	)

	var kill_limit: int = SettingsManager.dm_kill_limit
	var header: String = (
		"=== DEATHMATCH (FIRST TO %d) ===" % kill_limit
		if (SettingsManager.selected_game_mode == SettingsManager.GameMode.DEATHMATCH and kill_limit > 0)
		else "=== SCOREBOARD ==="
	)
	var local_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var text: String = header
	for entry: Dictionary in rows:
		var pid: int = int(entry["peer_id"])
		var player_name: String = NetworkManager.get_player_name(pid)
		var label: String = player_name
		if pid == local_id:
			label += " [YOU]"
		text += "\n%s — K: %d | D: %d" % [label, int(entry["kills"]), int(entry["deaths"])]
	scoreboard_label.text = text