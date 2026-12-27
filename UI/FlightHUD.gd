class_name FlightHUD
extends CanvasLayer

## Dual-mode sci-fi FlightHUD (Phase 2.1 v3):
## - FPP: clean, full-screen 2-zone combat HUD (Outer Tracking Zone + Inner Engagement Zone).
## - Power-up Gate Symbols: renders crisp vector icons (SHIELD, HEALTH, FLARES, MISSILE, CUSTOM)
##   on every non-waypoint (non-PATH) FPVGate visible inside the entire Outer + Inner HUD circles,
##   reflecting active/recharging state in real time.
## - Full HUD Settings Menu support: every HUD layer/option can be individually toggled on/off.

const LOCK_SQUARE_SIZE: float = 240.0
const LOCK_CORNER_ARM_LENGTH: float = 24.0
const LOCK_CORNER_THICKNESS: float = 3.0
const LOCK_TARGET_COLOR: Color = Color(1.0, 0.15, 0.15)
const GATE_SYMBOL_MAX_RANGE: float = 1150.0
const HUD_CYAN: Color = Color(0.22, 0.90, 1.0, 0.88)
const HUD_CYAN_DIM: Color = Color(0.18, 0.78, 0.96, 0.30)
const HUD_AMBER: Color = Color(1.0, 0.70, 0.20, 0.95)
const HUD_RED: Color = Color(1.0, 0.24, 0.18, 0.95)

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
var _match_header_requested_visible: bool = false
var _respawn_countdown_label: Label
var _respawn_countdown_remaining: float = 0.0
var _race_countdown_label: Label
var _fps_counter_label: Label
var _fps_counter_refresh_remaining: float = 0.0
var _mouse_flight_enabled: bool = true
var _boost_binding_hint: String = ""

var _is_tpp_mode: bool = false
var _dual_overlay_canvas: _DualHudCanvas = null

# Multi-target tracking, War Thunder lead & Power-Up Gate symbols state
var _tracked_hud_targets: Array[Dictionary] = []
var _tracked_hud_gates: Array[Dictionary] = []
var _active_hud_threats: Array[Dictionary] = []
var _prev_target_positions: Dictionary = {}
var _smoothed_target_velocities: Dictionary = {}

# FPP minimal edge readouts
var _fpp_root: Control = null
var _fpp_bl_status: Label = null
var _fpp_br_weapons: Label = null

# TPP Controls (4 corners)
var _tpp_root: Control = null
var _tpp_tl_ship_title: Label = null
var _tpp_tl_speed_label: Label = null
var _tpp_tl_boost_label: Label = null
var _tpp_tl_flares_label: Label = null
var _tpp_tl_ctrl_label: Label = null
var _tpp_tr_mode_title: Label = null
var _tpp_tr_stats_label: Label = null
var _tpp_bl_hull_label: Label = null
var _tpp_bl_shield_label: Label = null
var _tpp_bl_missiles_label: Label = null
var _tpp_bl_flares_label: Label = null
var _tpp_br_primary_label: Label = null
var _tpp_br_secondary_label: Label = null
var _tpp_br_tertiary_label: Label = null

var _cached_local_kills: int = 0
var _cached_local_deaths: int = 0
var _cached_fps_value: int = 60

@onready var legacy_margin_container: MarginContainer = (
	$MarginContainer if has_node("MarginContainer") else null
)
@onready var legacy_top_right_container: MarginContainer = (
	$TopRightContainer if has_node("TopRightContainer") else null
)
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


class _DualHudCanvas extends Control:
	var hud: FlightHUD = null

	func _draw() -> void:
		if hud == null or not is_instance_valid(hud.target_ship):
			return
		if not SettingsManager.hud_enabled:
			return
		var vp_size: Vector2 = size
		var center: Vector2 = vp_size * 0.5
		if hud._is_tpp_mode:
			_draw_tpp_hud_geometry(vp_size, center)
		else:
			_draw_fpp_hud_geometry(vp_size, center)
		if SettingsManager.hud_show_gate_symbols:
			_draw_powerup_gate_symbols()
		_draw_combat_targets_and_lead(vp_size, center)
		if SettingsManager.hud_show_warnings:
			_draw_directional_threat_indicators(vp_size, center)

	func _draw_arc_poly(
		center_pt: Vector2,
		radius: float,
		start_deg: float,
		end_deg: float,
		col: Color,
		width: float,
		segments: int = 40
	) -> void:
		draw_arc(center_pt, radius, deg_to_rad(start_deg), deg_to_rad(end_deg), segments, col, width, true)

	func _draw_corner_frame(rect: Rect2, arm: float, col: Color, width: float = 2.0) -> void:
		var tl: Vector2 = rect.position
		var tr_pt: Vector2 = Vector2(rect.end.x, rect.position.y)
		var bl: Vector2 = Vector2(rect.position.x, rect.end.y)
		var br: Vector2 = rect.end
		draw_line(tl, tl + Vector2(arm, 0.0), col, width, true)
		draw_line(tl, tl + Vector2(0.0, arm), col, width, true)
		draw_line(tr_pt, tr_pt + Vector2(-arm, 0.0), col, width, true)
		draw_line(tr_pt, tr_pt + Vector2(0.0, arm), col, width, true)
		draw_line(bl, bl + Vector2(arm, 0.0), col, width, true)
		draw_line(bl, bl + Vector2(0.0, -arm), col, width, true)
		draw_line(br, br + Vector2(-arm, 0.0), col, width, true)
		draw_line(br, br + Vector2(0.0, -arm), col, width, true)

	func _draw_diamond(pt: Vector2, r: float, col: Color, width: float = 2.0) -> void:
		var pts: PackedVector2Array = PackedVector2Array([
			pt + Vector2(0.0, -r),
			pt + Vector2(r, 0.0),
			pt + Vector2(0.0, r),
			pt + Vector2(-r, 0.0),
			pt + Vector2(0.0, -r)
		])
		draw_polyline(pts, col, width, true)

	func _draw_laser_heat_bar(center_pt: Vector2, inner_r: float, ship: BaseShip) -> void:
		var heat_ratio: float = clampf(ship.laser_heat / BaseShip.LASER_HEAT_MAX, 0.0, 1.0)
		var overheated: bool = ship.is_laser_overheated
		var heat_r: float = inner_r + 10.0
		var arc_top_deg: float = -34.0
		var arc_bot_deg: float = 34.0
		var total_span: float = arc_bot_deg - arc_top_deg

		_draw_arc_poly(center_pt, heat_r, arc_top_deg, arc_bot_deg, Color(0.10, 0.22, 0.32, 0.34), 3.4, 24)
		for cap_deg: float in [arc_top_deg, arc_bot_deg]:
			var c_rad: float = deg_to_rad(cap_deg)
			var c_dir: Vector2 = Vector2(cos(c_rad), sin(c_rad))
			draw_line(center_pt + c_dir * (heat_r - 3.0), center_pt + c_dir * (heat_r + 3.0), Color(0.22, 0.82, 1.0, 0.45), 1.3, true)

		if heat_ratio > 0.005:
			var pulse: float = 0.55 + 0.45 * absf(sin(float(Time.get_ticks_msec()) * 0.018))
			var bar_col: Color = Color(0.26, 0.94, 1.0, 0.90)
			if overheated:
				bar_col = Color(1.0, 0.20, 0.16, pulse)
			elif heat_ratio >= 0.80:
				bar_col = HUD_AMBER.lerp(HUD_RED, (heat_ratio - 0.80) / 0.20)
			elif heat_ratio >= 0.50:
				bar_col = HUD_CYAN.lerp(HUD_AMBER, (heat_ratio - 0.50) / 0.30)

			var fill_span: float = total_span * heat_ratio
			_draw_arc_poly(center_pt, heat_r, arc_bot_deg - fill_span, arc_bot_deg, bar_col, 3.6, 24)

			if overheated:
				var font: Font = ThemeDB.fallback_font
				if font != null:
					draw_string(
						font,
						center_pt + Vector2(heat_r + 9.0, 4.0),
						"OVERHEAT",
						HORIZONTAL_ALIGNMENT_LEFT,
						84.0,
						11,
						Color(1.0, 0.26, 0.20, pulse)
					)

	func _draw_bottom_weapon_symbol(
		pos: Vector2,
		is_missile: bool,
		cur_missiles: int,
		max_missiles_cap: int,
		overheated: bool,
		col: Color
	) -> void:
		if not is_missile:
			var l_col: Color = HUD_RED if overheated else col
			for side: float in [-5.5, 5.5]:
				draw_rect(Rect2(pos + Vector2(side - 1.4, -1.0), Vector2(2.8, 9.5)), l_col, true)
				draw_line(pos + Vector2(side, -1.5), pos + Vector2(side, -10.5), l_col, 2.0, true)
				draw_circle(pos + Vector2(side, -11.5), 1.4, Color(1.0, 1.0, 1.0, l_col.a))
			draw_line(pos + Vector2(-8.0, 8.5), pos + Vector2(8.0, 8.5), l_col, 1.8, true)
			draw_line(pos + Vector2(-3.5, 4.0), pos + Vector2(3.5, 4.0), Color(l_col.r, l_col.g, l_col.b, l_col.a * 0.65), 1.4, true)
		else:
			var has_ammo: bool = cur_missiles > 0
			var m_col: Color = col if has_ammo else Color(0.65, 0.35, 0.30, 0.55)
			var nose: PackedVector2Array = PackedVector2Array([
				pos + Vector2(0.0, -11.5),
				pos + Vector2(3.2, -5.0),
				pos + Vector2(-3.2, -5.0)
			])
			draw_colored_polygon(nose, m_col)
			draw_rect(Rect2(pos + Vector2(-2.6, -5.0), Vector2(5.2, 12.0)), m_col, true)
			var left_fin: PackedVector2Array = PackedVector2Array([
				pos + Vector2(-2.6, 1.0),
				pos + Vector2(-8.2, 6.6),
				pos + Vector2(-2.6, 6.6)
			])
			var right_fin: PackedVector2Array = PackedVector2Array([
				pos + Vector2(2.6, 1.0),
				pos + Vector2(8.2, 6.6),
				pos + Vector2(2.6, 6.6)
			])
			draw_colored_polygon(left_fin, m_col)
			draw_colored_polygon(right_fin, m_col)
			if has_ammo:
				draw_line(pos + Vector2(-2.2, 8.8), pos + Vector2(0.0, 12.6), Color(1.0, 0.86, 0.35, m_col.a), 1.6, true)
				draw_line(pos + Vector2(2.2, 8.8), pos + Vector2(0.0, 12.6), Color(1.0, 0.86, 0.35, m_col.a), 1.6, true)

			var slot_count: int = clampi(max_missiles_cap, 1, 6)
			var dot_spacing: float = 9.0
			var start_x: float = -0.5 * float(slot_count - 1) * dot_spacing
			for slot_i: int in range(slot_count):
				var dot_pt: Vector2 = pos + Vector2(start_x + float(slot_i) * dot_spacing, -17.5)
				if slot_i < cur_missiles:
					draw_circle(dot_pt, 3.0, col)
					draw_circle(dot_pt, 1.3, Color(1.0, 0.98, 0.90, col.a))
				else:
					draw_arc(dot_pt, 3.0, 0.0, TAU, 16, Color(0.75, 0.55, 0.40, 0.52), 1.35, true)

	func _draw_gate_powerup_icon(pos: Vector2, gate_type: int, col: Color, s: float) -> void:
		# Subtle dark backdrop circle so the symbol pops cleanly over bright portal glow & smoke
		draw_circle(pos, 11.5 * s, Color(0.01, 0.04, 0.08, 0.58 * col.a))
		draw_arc(pos, 11.5 * s, 0.0, TAU, 24, Color(col.r, col.g, col.b, col.a * 0.55), 1.4, true)

		match gate_type:
			FPVGate.GateType.SHIELD:
				# Energy Shield Crest / Hexagon emblem
				var crest: PackedVector2Array = PackedVector2Array([
					pos + Vector2(0.0, -7.2) * s,
					pos + Vector2(6.2, -4.2) * s,
					pos + Vector2(5.4, 2.2) * s,
					pos + Vector2(0.0, 7.4) * s,
					pos + Vector2(-5.4, 2.2) * s,
					pos + Vector2(-6.2, -4.2) * s,
					pos + Vector2(0.0, -7.2) * s
				])
				draw_polyline(crest, col, 2.0, true)
				draw_line(pos + Vector2(0.0, -4.2) * s, pos + Vector2(0.0, 4.2) * s, Color(col.r, col.g, col.b, col.a * 0.65), 1.4, true)
			FPVGate.GateType.HEALTH:
				# Hull Repair Plus Cross
				draw_rect(Rect2(pos + Vector2(-2.0, -6.6) * s, Vector2(4.0, 13.2) * s), col, true)
				draw_rect(Rect2(pos + Vector2(-6.6, -2.0) * s, Vector2(13.2, 4.0) * s), col, true)
			FPVGate.GateType.FLARES:
				# Countermeasure 3-Burst Star / Decoy Spark
				for angle_deg: float in [0.0, 60.0, 120.0]:
					var rad: float = deg_to_rad(angle_deg)
					var dv: Vector2 = Vector2(cos(rad), sin(rad)) * 6.8 * s
					draw_line(pos - dv, pos + dv, col, 1.9, true)
				draw_circle(pos, 2.4 * s, Color(1.0, 1.0, 1.0, col.a))
			FPVGate.GateType.MISSILE:
				# Compact Warhead Silhouette
				var nose: PackedVector2Array = PackedVector2Array([
					pos + Vector2(0.0, -7.5) * s,
					pos + Vector2(2.6, -2.8) * s,
					pos + Vector2(-2.6, -2.8) * s
				])
				draw_colored_polygon(nose, col)
				draw_rect(Rect2(pos + Vector2(-2.0, -2.8) * s, Vector2(4.0, 8.2) * s), col, true)
				draw_line(pos + Vector2(-2.0, 2.0) * s, pos + Vector2(-5.8, 5.8) * s, col, 1.8, true)
				draw_line(pos + Vector2(2.0, 2.0) * s, pos + Vector2(5.8, 5.8) * s, col, 1.8, true)
			_:
				# Custom Gate Diamond Emblem
				_draw_diamond(pos, 6.2 * s, col, 2.0)
				draw_circle(pos, 2.0 * s, col)

	func _draw_powerup_gate_symbols() -> void:
		if hud._tracked_hud_gates.is_empty():
			return
		var font: Font = ThemeDB.fallback_font
		for g_entry: Dictionary in hud._tracked_hud_gates:
			var pos: Vector2 = g_entry["screen_pos"] as Vector2
			var g_type: int = int(g_entry["gate_type"])
			var is_active: bool = bool(g_entry["is_active"])
			var cd_rem: float = float(g_entry["cooldown"])
			var base_col: Color = g_entry["color"] as Color
			var is_in_inner: bool = bool(g_entry["in_inner"])
			var alpha: float = (0.95 if is_in_inner else 0.78) if is_active else 0.36
			var draw_col: Color = Color(base_col.r, base_col.g, base_col.b, alpha)
			var icon_scale: float = 1.08 if is_in_inner else 0.90

			_draw_gate_powerup_icon(pos, g_type, draw_col, icon_scale)

			if not is_active and cd_rem > 0.05:
				var cd_frac: float = clampf(1.0 - (cd_rem / FPVGate.POWERUP_COOLDOWN_SEC), 0.0, 1.0)
				_draw_arc_poly(pos, 13.5 * icon_scale, -90.0, -90.0 + 360.0 * cd_frac, Color(base_col.r, base_col.g, base_col.b, 0.75), 1.8, 24)
				if font != null and is_in_inner:
					draw_string(
						font,
						pos + Vector2(-36.0, 24.0 * icon_scale),
						"%.0fs" % ceili(cd_rem),
						HORIZONTAL_ALIGNMENT_CENTER,
						72.0,
						11,
						Color(0.85, 0.92, 1.0, 0.75)
					)

	func _draw_directional_threat_indicators(vp_size: Vector2, center: Vector2) -> void:
		if hud._active_hud_threats.is_empty():
			return
		var inner_r: float = BaseShip.get_hud_inner_zone_radius(vp_size)
		var rwr_r: float = inner_r + 24.0
		var now_sec: float = float(Time.get_ticks_msec()) * 0.001
		var font: Font = ThemeDB.fallback_font

		for threat: Dictionary in hud._active_hud_threats:
			var state: int = int(threat["state"])
			var dir_2d: Vector2 = threat["dir_2d"] as Vector2
			var on_screen: bool = bool(threat["on_screen"])
			var scr_pos: Vector2 = threat["screen_pos"] as Vector2
			var dist_m: float = float(threat["distance"])
			var angle_rad: float = dir_2d.angle()
			var n_dir: Vector2 = Vector2(cos(angle_rad), sin(angle_rad))
			var t_dir: Vector2 = Vector2(-n_dir.y, n_dir.x)
			var anchor: Vector2 = center + n_dir * rwr_r

			if state == 1:
				# STAN 1: TRACKING / NAMIERZANIE W TOKU — zolty przerywany luk + otwarty szewron '>'
				var trk_pulse: float = 0.45 + 0.55 * absf(sin(now_sec * 7.5))
				var trk_col: Color = Color(1.0, 0.82, 0.18, trk_pulse)
				var deg_c: float = rad_to_deg(angle_rad)
				_draw_arc_poly(center, rwr_r, deg_c - 13.0, deg_c - 3.5, trk_col, 2.2, 10)
				_draw_arc_poly(center, rwr_r, deg_c + 3.5, deg_c + 13.0, trk_col, 2.2, 10)
				var tip1: Vector2 = anchor + n_dir * 9.0
				draw_line(anchor - t_dir * 7.0, tip1, trk_col, 2.1, true)
				draw_line(anchor + t_dir * 7.0, tip1, trk_col, 2.1, true)
				if on_screen:
					_draw_arc_poly(scr_pos, 22.0, 0.0, 360.0, Color(1.0, 0.82, 0.18, trk_pulse * 0.65), 1.6, 24)
			elif state == 2:
				# STAN 2: PELNY LOCK — pomaranczowy pelny luk + podwojny trojkat z wykrzyknikiem '!'
				var lck_pulse: float = 0.72 + 0.28 * absf(sin(now_sec * 13.0))
				var lck_col: Color = Color(1.0, 0.46, 0.10, lck_pulse)
				var deg_l: float = rad_to_deg(angle_rad)
				_draw_arc_poly(center, rwr_r, deg_l - 15.0, deg_l + 15.0, lck_col, 3.0, 16)
				var tri_l: PackedVector2Array = PackedVector2Array([
					anchor + n_dir * 12.0,
					anchor - n_dir * 2.0 + t_dir * 8.0,
					anchor - n_dir * 2.0 - t_dir * 8.0
				])
				draw_colored_polygon(tri_l, lck_col)
				draw_line(anchor + n_dir * 13.0 - t_dir * 9.0, anchor + n_dir * 17.5, lck_col, 1.8, true)
				draw_line(anchor + n_dir * 13.0 + t_dir * 9.0, anchor + n_dir * 17.5, lck_col, 1.8, true)
				if on_screen:
					_draw_diamond(scr_pos, 23.0, lck_col, 2.2)
			else:
				# STAN 3: LECACA RAKIETA — szybki czerwony grot + symbol rakiety + dystans (lub pozycja 3D)
				var msl_pulse: float = 0.50 + 0.50 * absf(sin(now_sec * 24.0))
				var msl_col: Color = Color(1.0, 0.14, 0.12, msl_pulse)
				var deg_m: float = rad_to_deg(angle_rad)
				_draw_arc_poly(center, rwr_r, deg_m - 17.0, deg_m + 17.0, msl_col, 3.8, 18)
				var spear: PackedVector2Array = PackedVector2Array([
					anchor + n_dir * 17.0,
					anchor + n_dir * 2.0 + t_dir * 10.0,
					anchor + n_dir * 5.5,
					anchor + n_dir * 2.0 - t_dir * 10.0
				])
				draw_colored_polygon(spear, msl_col)
				draw_circle(anchor + n_dir * 9.0, 2.2, Color(1.0, 0.95, 0.88, msl_pulse))
				if font != null:
					draw_string(
						font,
						anchor + n_dir * 26.0 + Vector2(-36.0, 4.0),
						"MSL %dm" % roundi(dist_m),
						HORIZONTAL_ALIGNMENT_CENTER,
						72.0,
						11,
						Color(1.0, 0.32, 0.26, 0.96)
					)
				if on_screen:
					_draw_diamond(scr_pos, 14.0, msl_col, 2.4)
					_draw_diamond(scr_pos, 20.0, Color(1.0, 0.25, 0.18, msl_pulse * 0.65), 1.5)

	func _draw_fpp_hud_geometry(vp_size: Vector2, center: Vector2) -> void:
		var ship: BaseShip = hud.target_ship
		var inner_r: float = BaseShip.get_hud_inner_zone_radius(vp_size)
		var outer_r: float = BaseShip.get_hud_outer_zone_radius(vp_size)
		var font: Font = ThemeDB.fallback_font

		var shd_ratio: float = clampf(ship.current_shield / maxf(ship.max_shield, 1.0), 0.0, 1.0)
		var hull_ratio: float = clampf(ship.current_hull / maxf(ship.max_hull, 1.0), 0.0, 1.0)

		# 1. OUTER ZONE
		if SettingsManager.hud_show_outer_zone:
			var outer_col: Color = Color(0.20, 0.86, 1.0, 0.28)
			for arc_span: Vector2 in [
				Vector2(146.0, 214.0),
				Vector2(-34.0, 34.0),
				Vector2(-118.0, -62.0),
				Vector2(62.0, 118.0)
			]:
				_draw_arc_poly(center, outer_r, arc_span.x, arc_span.y, outer_col, 1.6, 36)

		# 2. SHIELD & HULL CURVED ARCS (+25% overload layer)
		var shd_overload_ratio: float = clampf(
			(ship.current_shield - ship.max_shield) / maxf(ship.max_shield * BaseShip.SHIELD_OVERLOAD_BONUS_RATIO, 1.0),
			0.0,
			1.0
		)
		if SettingsManager.hud_show_shield_hull_arcs:
			var bar_r: float = outer_r + 8.0
			_draw_arc_poly(center, bar_r, 154.0, 206.0, Color(0.10, 0.26, 0.38, 0.32), 3.2, 28)
			if shd_ratio > 0.005:
				var s_span: float = 52.0 * shd_ratio
				_draw_arc_poly(center, bar_r, 206.0 - s_span, 206.0, Color(0.26, 0.92, 1.0, 0.86), 3.4, 28)
			if shd_overload_ratio > 0.005:
				var ov_span: float = 52.0 * shd_overload_ratio
				_draw_arc_poly(center, bar_r + 5.0, 206.0 - ov_span, 206.0, Color(0.68, 1.0, 0.96, 0.96), 3.0, 24)

			_draw_arc_poly(center, bar_r, -26.0, 26.0, Color(0.28, 0.14, 0.10, 0.32), 3.2, 28)
			if hull_ratio > 0.005:
				var h_col: Color = HUD_CYAN if hull_ratio > 0.45 else (HUD_AMBER if hull_ratio > 0.25 else HUD_RED)
				var h_span: float = 52.0 * hull_ratio
				_draw_arc_poly(center, bar_r, 26.0 - h_span, 26.0, h_col, 3.4, 28)

			if font != null:
				draw_string(
					font,
					center + Vector2(-outer_r - 82.0, 5.0),
					("OVR %d" if shd_overload_ratio > 0.005 else "SHD %d") % roundi(ship.current_shield),
					HORIZONTAL_ALIGNMENT_RIGHT,
					74.0,
					12,
					Color(0.72, 1.0, 0.96, 0.98) if shd_overload_ratio > 0.005 else Color(0.38, 0.94, 1.0, 0.85)
				)
				draw_string(
					font,
					center + Vector2(outer_r + 16.0, 5.0),
					"HUL %d" % roundi(ship.current_hull),
					HORIZONTAL_ALIGNMENT_LEFT,
					70.0,
					12,
					Color(0.92, 0.97, 1.0, 0.85)
				)

		# 3. INNER ENGAGEMENT ZONE
		if SettingsManager.hud_show_inner_zone:
			var inner_col: Color = Color(1.0, 0.62, 0.20, 0.62) if ship.is_missile_mode else Color(0.22, 0.90, 1.0, 0.54)
			if ship.is_missile_mode and ship.missile_lock_progress >= BaseShip.MISSILE_LOCK_TIME and is_instance_valid(ship.missile_lock_target):
				inner_col = Color(1.0, 0.22, 0.18, 0.88)

			var bottom_gap_left: float = 75.0 if SettingsManager.hud_show_weapon_symbol else 80.0
			var bottom_gap_right: float = 105.0 if SettingsManager.hud_show_weapon_symbol else 100.0
			for seg_deg: Vector2 in [
				Vector2(-80.0, -10.0),
				Vector2(10.0, bottom_gap_left),
				Vector2(bottom_gap_right, 170.0),
				Vector2(190.0, 260.0)
			]:
				_draw_arc_poly(center, inner_r, seg_deg.x, seg_deg.y, inner_col, 1.8, 28)

			if ship.is_missile_mode and ship.missile_lock_progress > 0.01 and is_instance_valid(ship.missile_lock_target):
				var lock_frac: float = clampf(ship.missile_lock_progress / BaseShip.MISSILE_LOCK_TIME, 0.0, 1.0)
				var lock_col: Color = HUD_RED if lock_frac >= 1.0 else HUD_AMBER
				_draw_arc_poly(center, inner_r + 4.0, -90.0, -90.0 + 360.0 * lock_frac, lock_col, 3.0, 48)

		if SettingsManager.hud_show_inner_zone:
			_draw_laser_heat_bar(center, inner_r, ship)

		# 4. ACTIVE WEAPON SYMBOL AT BOTTOM OF INNER CIRCLE
		if SettingsManager.hud_show_weapon_symbol:
			var icon_col: Color = (
				(HUD_RED if (ship.missile_lock_progress >= BaseShip.MISSILE_LOCK_TIME and is_instance_valid(ship.missile_lock_target)) else HUD_AMBER)
				if ship.is_missile_mode
				else HUD_CYAN
			)
			_draw_bottom_weapon_symbol(
				center + Vector2(0.0, inner_r),
				ship.is_missile_mode,
				ship.current_missiles,
				ship.max_missiles,
				ship.is_laser_overheated,
				icon_col
			)

		# 5. CENTER BORESIGHT CROSSHAIR (compact precision '+')
		if SettingsManager.hud_show_crosshair:
			var cross_col: Color = Color(0.90, 0.99, 1.0, 0.92)
			draw_circle(center, 1.1, Color(1.0, 1.0, 1.0, 0.96))
			draw_line(center + Vector2(-8.0, 0.0), center + Vector2(-2.2, 0.0), cross_col, 1.35, true)
			draw_line(center + Vector2(2.2, 0.0), center + Vector2(8.0, 0.0), cross_col, 1.35, true)
			draw_line(center + Vector2(0.0, -8.0), center + Vector2(0.0, -2.2), cross_col, 1.35, true)
			draw_line(center + Vector2(0.0, 2.2), center + Vector2(0.0, 8.0), cross_col, 1.35, true)

	func _draw_combat_targets_and_lead(_vp_size: Vector2, _center: Vector2) -> void:
		if hud._tracked_hud_targets.is_empty():
			return
		var show_markers: bool = SettingsManager.hud_show_target_markers
		var show_lead: bool = SettingsManager.hud_show_lead_pip
		var show_names: bool = SettingsManager.hud_show_player_names
		if not show_markers and not show_lead and not show_names:
			return

		var ship: BaseShip = hud.target_ship
		var font: Font = ThemeDB.fallback_font
		var pulse: float = 0.70 + 0.30 * absf(sin(float(Time.get_ticks_msec()) * 0.012))

		for entry: Dictionary in hud._tracked_hud_targets:
			var pos: Vector2 = entry["screen_pos"] as Vector2
			var dist_m: float = float(entry["distance"])
			var is_primary: bool = bool(entry["is_primary"])
			var hull_frac: float = float(entry["hull_ratio"])
			var pilot_nick: String = str(entry.get("pilot_name", "")) if show_names else ""

			if not is_primary:
				if show_markers:
					var passive_col: Color = Color(0.24, 0.90, 1.0, 0.72)
					_draw_corner_frame(Rect2(pos - Vector2(12.0, 12.0), Vector2(24.0, 24.0)), 6.0, passive_col, 1.5)
					_draw_diamond(pos, 5.0, Color(0.24, 0.90, 1.0, 0.48), 1.3)
					if font != null:
						draw_string(
							font,
							pos + Vector2(16.0, 4.0),
							"%dm" % roundi(dist_m),
							HORIZONTAL_ALIGNMENT_LEFT,
							72.0,
							11,
							Color(0.66, 0.92, 1.0, 0.76)
						)
				if font != null and not pilot_nick.is_empty():
					draw_string(
						font,
						pos + Vector2(-90.0, -17.0),
						pilot_nick,
						HORIZONTAL_ALIGNMENT_CENTER,
						180.0,
						11,
						Color(0.84, 0.96, 1.0, 0.88)
					)
			else:
				var is_locked_msl: bool = (
					ship.is_missile_mode
					and ship.missile_lock_progress >= BaseShip.MISSILE_LOCK_TIME
				)
				var pri_col: Color = HUD_RED if is_locked_msl else HUD_AMBER
				var box_half: float = 18.0

				if show_markers:
					_draw_corner_frame(
						Rect2(pos - Vector2(box_half, box_half), Vector2(box_half * 2.0, box_half * 2.0)),
						8.0,
						Color(pri_col.r, pri_col.g, pri_col.b, pulse),
						2.2
					)
					_draw_diamond(pos, 11.5, pri_col, 2.0)

					var bar_w: float = 32.0
					var bar_tl: Vector2 = pos + Vector2(-bar_w * 0.5, -box_half - 7.0)
					draw_rect(Rect2(bar_tl, Vector2(bar_w, 3.0)), Color(0.08, 0.12, 0.16, 0.75), true)
					draw_rect(Rect2(bar_tl, Vector2(bar_w * clampf(hull_frac, 0.0, 1.0), 3.0)), pri_col, true)

					if font != null:
						var tag_txt: String = "%dm" % roundi(dist_m)
						if ship.is_missile_mode:
							var l_pct: int = roundi(clampf(ship.missile_lock_progress / BaseShip.MISSILE_LOCK_TIME, 0.0, 1.0) * 100.0)
							tag_txt += "  [LOCKED]" if is_locked_msl else ("  [LOCK %d%%]" % l_pct)
						draw_string(
							font,
							pos + Vector2(box_half + 7.0, 4.0),
							tag_txt,
							HORIZONTAL_ALIGNMENT_LEFT,
							150.0,
							12,
							pri_col
						)

				if font != null and not pilot_nick.is_empty():
					draw_string(
						font,
						pos + Vector2(-100.0, -box_half - 13.0),
						pilot_nick,
						HORIZONTAL_ALIGNMENT_CENTER,
						200.0,
						12,
						Color(0.98, 0.96, 0.88, 0.96)
					)

				# WAR THUNDER BALLISTIC LEAD INDICATOR
				if show_lead and not ship.is_missile_mode and bool(entry["has_lead"]):
					var lead_pt: Vector2 = entry["lead_pos"] as Vector2
					var in_cannon_range: bool = dist_m <= ship.laser_range
					var lead_col: Color = (
						Color(0.32, 1.0, 0.68, 0.94)
						if in_cannon_range
						else Color(1.0, 0.66, 0.22, 0.55)
					)
					var lead_offset: Vector2 = lead_pt - pos
					var lead_len: float = lead_offset.length()
					if lead_len > 10.0:
						var dir_v: Vector2 = lead_offset / lead_len
						var cur_d: float = 12.0
						var end_d: float = maxf(12.0, lead_len - 11.0)
						while cur_d < end_d:
							var seg_end: float = minf(cur_d + 7.0, end_d)
							draw_line(
								pos + dir_v * cur_d,
								pos + dir_v * seg_end,
								Color(lead_col.r, lead_col.g, lead_col.b, lead_col.a * 0.55),
								1.5,
								true
							)
							cur_d += 12.0

					draw_arc(lead_pt, 10.5, 0.0, TAU, 28, lead_col, 2.0, true)
					draw_circle(lead_pt, 2.2, lead_col)
					draw_line(lead_pt + Vector2(-14.5, 0.0), lead_pt + Vector2(-10.5, 0.0), lead_col, 1.6, true)
					draw_line(lead_pt + Vector2(10.5, 0.0), lead_pt + Vector2(14.5, 0.0), lead_col, 1.6, true)
					draw_line(lead_pt + Vector2(0.0, -14.5), lead_pt + Vector2(0.0, -10.5), lead_col, 1.6, true)
					draw_line(lead_pt + Vector2(0.0, 10.5), lead_pt + Vector2(0.0, 14.5), lead_col, 1.6, true)

	func _draw_tpp_hud_geometry(vp_size: Vector2, center: Vector2) -> void:
		var ship: BaseShip = hud.target_ship
		var main_col: Color = HUD_CYAN
		var dim_col: Color = HUD_CYAN_DIM
		var inner_r: float = BaseShip.get_hud_inner_zone_radius(vp_size)
		var outer_r: float = BaseShip.get_hud_outer_zone_radius(vp_size)

		if SettingsManager.hud_show_outer_zone:
			_draw_arc_poly(center, outer_r, 156.0, 204.0, Color(0.20, 0.86, 1.0, 0.18), 1.3, 24)
			_draw_arc_poly(center, outer_r, -24.0, 24.0, Color(0.20, 0.86, 1.0, 0.18), 1.3, 24)

		if SettingsManager.hud_show_inner_zone:
			_draw_arc_poly(center, inner_r, -35.0, 35.0, Color(0.22, 0.90, 1.0, 0.24), 1.4, 20)
			_draw_arc_poly(center, inner_r, 145.0, 215.0, Color(0.22, 0.90, 1.0, 0.24), 1.4, 20)

		if SettingsManager.hud_show_inner_zone:
			_draw_laser_heat_bar(center, inner_r, ship)

		if SettingsManager.hud_show_weapon_symbol:
			var tpp_icon_col: Color = HUD_AMBER if ship.is_missile_mode else Color(0.22, 0.90, 1.0, 0.75)
			_draw_bottom_weapon_symbol(
				center + Vector2(0.0, inner_r),
				ship.is_missile_mode,
				ship.current_missiles,
				ship.max_missiles,
				ship.is_laser_overheated,
				tpp_icon_col
			)

		if SettingsManager.hud_show_crosshair:
			var cross_col: Color = Color(0.90, 0.99, 1.0, 0.92)
			draw_circle(center, 1.1, Color(1.0, 1.0, 1.0, 0.96))
			draw_line(center + Vector2(-8.0, 0.0), center + Vector2(-2.2, 0.0), cross_col, 1.35, true)
			draw_line(center + Vector2(2.2, 0.0), center + Vector2(8.0, 0.0), cross_col, 1.35, true)
			draw_line(center + Vector2(0.0, -8.0), center + Vector2(0.0, -2.2), cross_col, 1.35, true)
			draw_line(center + Vector2(0.0, 2.2), center + Vector2(0.0, 8.0), cross_col, 1.35, true)
			if not ship.is_missile_mode:
				var half_box: float = 18.0
				_draw_corner_frame(
					Rect2(center - Vector2(half_box, half_box), Vector2(half_box * 2.0, half_box * 2.0)),
					6.0,
					dim_col,
					1.4
				)

		if SettingsManager.hud_show_telemetry_corners:
			var tl_origin: Vector2 = Vector2(22.0, 20.0)
			var tl_pts: PackedVector2Array = PackedVector2Array([
				tl_origin + Vector2(12.0, 118.0),
				tl_origin + Vector2(0.0, 108.0),
				tl_origin + Vector2(0.0, 10.0),
				tl_origin + Vector2(10.0, 0.0),
				tl_origin + Vector2(188.0, 0.0)
			])
			draw_polyline(tl_pts, main_col, 2.0, true)

			var br_rect: Rect2 = Rect2(Vector2(vp_size.x - 236.0, vp_size.y - 118.0), Vector2(212.0, 94.0))
			_draw_corner_frame(br_rect, 13.0, main_col, 2.0)

		if SettingsManager.hud_show_scoreboard or SettingsManager.show_fps_counter:
			var tr_right: float = vp_size.x - 22.0
			var tr_top: float = 20.0
			var tr_pts: PackedVector2Array = PackedVector2Array([
				Vector2(tr_right - 188.0, tr_top),
				Vector2(tr_right - 10.0, tr_top),
				Vector2(tr_right, tr_top + 10.0),
				Vector2(tr_right, tr_top + 108.0),
				Vector2(tr_right - 12.0, tr_top + 118.0)
			])
			draw_polyline(tr_pts, main_col, 2.0, true)

		if SettingsManager.hud_show_shield_hull_arcs:
			var bl_arc_center: Vector2 = Vector2(148.0, vp_size.y - 78.0)
			var bl_arc_r: float = 122.0
			_draw_arc_poly(bl_arc_center, bl_arc_r, 154.0, 206.0, Color(0.12, 0.34, 0.48, 0.42), 6.0, 24)
			var shd_ratio: float = clampf(ship.current_shield / maxf(ship.max_shield, 1.0), 0.0, 1.0)
			if shd_ratio > 0.005:
				var span: float = 52.0 * shd_ratio
				_draw_arc_poly(bl_arc_center, bl_arc_r, 154.0 + (52.0 - span), 206.0, Color(0.28, 0.94, 1.0, 0.95), 5.5, 24)
			var tpp_ov_ratio: float = clampf(
				(ship.current_shield - ship.max_shield) / maxf(ship.max_shield * BaseShip.SHIELD_OVERLOAD_BONUS_RATIO, 1.0),
				0.0,
				1.0
			)
			if tpp_ov_ratio > 0.005:
				var ov_span_tpp: float = 52.0 * tpp_ov_ratio
				_draw_arc_poly(bl_arc_center, bl_arc_r + 7.0, 154.0 + (52.0 - ov_span_tpp), 206.0, Color(0.68, 1.0, 0.96, 0.96), 3.6, 24)
			var hull_ratio: float = clampf(ship.current_hull / maxf(ship.max_hull, 1.0), 0.0, 1.0)
			_draw_arc_poly(bl_arc_center, bl_arc_r - 8.0, 156.0, 204.0, Color(0.28, 0.16, 0.10, 0.36), 3.2, 20)
			if hull_ratio > 0.005:
				var h_span: float = 48.0 * hull_ratio
				var h_col: Color = HUD_CYAN if hull_ratio > 0.45 else (HUD_AMBER if hull_ratio > 0.25 else HUD_RED)
				_draw_arc_poly(bl_arc_center, bl_arc_r - 8.0, 156.0 + (48.0 - h_span), 204.0, h_col, 3.2, 20)


func _ready() -> void:
	if is_instance_valid(legacy_margin_container):
		legacy_margin_container.visible = false
	if is_instance_valid(legacy_top_right_container):
		legacy_top_right_container.visible = false
	if is_instance_valid(crosshair):
		crosshair.visible = false

	_create_dual_hud_layers()
	_create_waypoint_tracker()
	_create_combat_hud()
	_create_match_timer_header()
	_create_fps_counter()
	_set_mouse_filter_recursive(self)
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


func _make_pill_style(border_col: Color, bg_alpha: float = 0.68) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.015, 0.05, 0.095, bg_alpha)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb


func _style_hud_label(lbl: Label, font_sz: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	lbl.horizontal_alignment = align
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.03, 0.07, 0.92))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _create_dual_hud_layers() -> void:
	_dual_overlay_canvas = _DualHudCanvas.new()
	_dual_overlay_canvas.name = "DualHudVectorCanvas"
	_dual_overlay_canvas.hud = self
	_dual_overlay_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dual_overlay_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dual_overlay_canvas)

	_fpp_root = Control.new()
	_fpp_root.name = "FppHudLayer"
	_fpp_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fpp_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fpp_root)

	_fpp_bl_status = Label.new()
	_fpp_bl_status.name = "FppBottomLeftStatus"
	_fpp_bl_status.anchor_top = 1.0
	_fpp_bl_status.anchor_bottom = 1.0
	_fpp_bl_status.offset_left = 28.0
	_fpp_bl_status.offset_right = 340.0
	_fpp_bl_status.offset_top = -94.0
	_fpp_bl_status.offset_bottom = -22.0
	_style_hud_label(_fpp_bl_status, 13, Color(0.80, 0.95, 1.0, 0.90), HORIZONTAL_ALIGNMENT_LEFT)
	_fpp_root.add_child(_fpp_bl_status)

	_fpp_br_weapons = Label.new()
	_fpp_br_weapons.name = "FppBottomRightWeapons"
	_fpp_br_weapons.anchor_left = 1.0
	_fpp_br_weapons.anchor_top = 1.0
	_fpp_br_weapons.anchor_right = 1.0
	_fpp_br_weapons.anchor_bottom = 1.0
	_fpp_br_weapons.offset_left = -340.0
	_fpp_br_weapons.offset_right = -28.0
	_fpp_br_weapons.offset_top = -94.0
	_fpp_br_weapons.offset_bottom = -22.0
	_style_hud_label(_fpp_br_weapons, 13, Color(0.80, 0.95, 1.0, 0.90), HORIZONTAL_ALIGNMENT_RIGHT)
	_fpp_root.add_child(_fpp_br_weapons)

	_tpp_root = Control.new()
	_tpp_root.name = "TppHudLayer"
	_tpp_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tpp_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tpp_root.visible = false
	add_child(_tpp_root)

	var tl_vbox: VBoxContainer = VBoxContainer.new()
	tl_vbox.name = "TppTopLeft"
	tl_vbox.position = Vector2(34.0, 28.0)
	tl_vbox.size = Vector2(230.0, 120.0)
	tl_vbox.add_theme_constant_override("separation", 3)
	_tpp_root.add_child(tl_vbox)

	var tl_badge: PanelContainer = PanelContainer.new()
	tl_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl_badge.add_theme_stylebox_override("panel", _make_pill_style(Color(0.24, 0.88, 1.0, 0.85), 0.78))
	tl_vbox.add_child(tl_badge)

	_tpp_tl_ship_title = Label.new()
	_tpp_tl_ship_title.text = "INTERCEPTOR"
	_style_hud_label(_tpp_tl_ship_title, 14, Color(0.95, 0.99, 1.0))
	tl_badge.add_child(_tpp_tl_ship_title)

	_tpp_tl_speed_label = Label.new()
	_style_hud_label(_tpp_tl_speed_label, 13, Color(0.86, 0.95, 1.0))
	tl_vbox.add_child(_tpp_tl_speed_label)

	_tpp_tl_boost_label = Label.new()
	_style_hud_label(_tpp_tl_boost_label, 13, Color(0.74, 0.90, 1.0))
	tl_vbox.add_child(_tpp_tl_boost_label)

	_tpp_tl_flares_label = Label.new()
	_style_hud_label(_tpp_tl_flares_label, 13, Color(0.68, 0.96, 0.80))
	tl_vbox.add_child(_tpp_tl_flares_label)

	_tpp_tl_ctrl_label = Label.new()
	_style_hud_label(_tpp_tl_ctrl_label, 11, Color(0.55, 0.76, 0.90, 0.82))
	tl_vbox.add_child(_tpp_tl_ctrl_label)

	var tr_vbox: VBoxContainer = VBoxContainer.new()
	tr_vbox.name = "TppTopRight"
	tr_vbox.anchor_left = 1.0
	tr_vbox.anchor_right = 1.0
	tr_vbox.offset_left = -254.0
	tr_vbox.offset_right = -34.0
	tr_vbox.offset_top = 28.0
	tr_vbox.offset_bottom = 152.0
	tr_vbox.add_theme_constant_override("separation", 3)
	_tpp_root.add_child(tr_vbox)

	var tr_badge: PanelContainer = PanelContainer.new()
	tr_badge.size_flags_horizontal = Control.SIZE_SHRINK_END
	tr_badge.add_theme_stylebox_override("panel", _make_pill_style(Color(0.24, 0.88, 1.0, 0.85), 0.78))
	tr_vbox.add_child(tr_badge)

	_tpp_tr_mode_title = Label.new()
	_tpp_tr_mode_title.text = "DEATHMATCH"
	_style_hud_label(_tpp_tr_mode_title, 14, Color(0.95, 0.99, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	tr_badge.add_child(_tpp_tr_mode_title)

	_tpp_tr_stats_label = Label.new()
	_style_hud_label(_tpp_tr_stats_label, 13, Color(0.86, 0.95, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	tr_vbox.add_child(_tpp_tr_stats_label)

	var bl_vbox: VBoxContainer = VBoxContainer.new()
	bl_vbox.name = "TppBottomLeft"
	bl_vbox.anchor_top = 1.0
	bl_vbox.anchor_bottom = 1.0
	bl_vbox.offset_left = 48.0
	bl_vbox.offset_right = 310.0
	bl_vbox.offset_top = -124.0
	bl_vbox.offset_bottom = -26.0
	bl_vbox.add_theme_constant_override("separation", 3)
	_tpp_root.add_child(bl_vbox)

	_tpp_bl_hull_label = Label.new()
	_style_hud_label(_tpp_bl_hull_label, 13, Color(0.92, 0.97, 1.0))
	bl_vbox.add_child(_tpp_bl_hull_label)

	_tpp_bl_shield_label = Label.new()
	_style_hud_label(_tpp_bl_shield_label, 13, Color(0.56, 0.94, 1.0))
	bl_vbox.add_child(_tpp_bl_shield_label)

	_tpp_bl_missiles_label = Label.new()
	_style_hud_label(_tpp_bl_missiles_label, 13, Color(1.0, 0.78, 0.36))
	bl_vbox.add_child(_tpp_bl_missiles_label)

	_tpp_bl_flares_label = Label.new()
	_style_hud_label(_tpp_bl_flares_label, 13, Color(0.76, 0.96, 0.86))
	bl_vbox.add_child(_tpp_bl_flares_label)

	var br_vbox: VBoxContainer = VBoxContainer.new()
	br_vbox.name = "TppBottomRight"
	br_vbox.anchor_left = 1.0
	br_vbox.anchor_top = 1.0
	br_vbox.anchor_right = 1.0
	br_vbox.anchor_bottom = 1.0
	br_vbox.offset_left = -226.0
	br_vbox.offset_right = -36.0
	br_vbox.offset_top = -108.0
	br_vbox.offset_bottom = -30.0
	br_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	br_vbox.add_theme_constant_override("separation", 3)
	_tpp_root.add_child(br_vbox)

	_tpp_br_primary_label = Label.new()
	_style_hud_label(_tpp_br_primary_label, 14, Color(0.92, 0.98, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	br_vbox.add_child(_tpp_br_primary_label)

	_tpp_br_secondary_label = Label.new()
	_style_hud_label(_tpp_br_secondary_label, 13, Color(0.68, 0.92, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	br_vbox.add_child(_tpp_br_secondary_label)

	_tpp_br_tertiary_label = Label.new()
	_style_hud_label(_tpp_br_tertiary_label, 13, Color(0.45, 0.96, 0.82), HORIZONTAL_ALIGNMENT_RIGHT)
	br_vbox.add_child(_tpp_br_tertiary_label)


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
	if not SettingsManager.hud_enabled or not SettingsManager.hud_show_damage_vignette:
		var mat_off: ShaderMaterial = damage_vignette.material as ShaderMaterial
		if mat_off:
			mat_off.set_shader_parameter("intensity", 0.0)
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


func set_race_countdown(text: String) -> void:
	if not is_instance_valid(_race_countdown_label):
		return
	_race_countdown_label.visible = SettingsManager.hud_enabled and not text.is_empty()
	_race_countdown_label.text = text


func show_gate_feedback(message: String, color: Color) -> void:
	if not is_instance_valid(gate_feedback_label):
		return
	if not SettingsManager.hud_enabled:
		gate_feedback_label.visible = false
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
		_waypoint_callout_label.visible = SettingsManager.hud_enabled and SettingsManager.hud_show_waypoints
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
	status_stack.add_child(_weapon_mode_label)

	_missile_ammo_label = Label.new()
	_missile_ammo_label.name = "MissileAmmoLabel"
	status_stack.add_child(_missile_ammo_label)

	_flare_status_label = Label.new()
	_flare_status_label.name = "FlareStatusLabel"
	status_stack.add_child(_flare_status_label)

	_slowdown_status_label = Label.new()
	_slowdown_status_label.name = "EngineSlowdownStatusLabel"
	status_stack.add_child(_slowdown_status_label)

	_lock_root = Control.new()
	_lock_root.name = "MissileLockReticle"
	_lock_root.visible = false
	add_child(_lock_root)

	_lock_progress_bar = ColorRect.new()
	_lock_root.add_child(_lock_progress_bar)
	_lock_status_label = Label.new()
	_lock_root.add_child(_lock_status_label)
	_lock_target_diamond = Line2D.new()
	_lock_target_diamond.visible = false
	_waypoint_root.add_child(_lock_target_diamond)
	_lock_target_distance_label = Label.new()
	_lock_target_distance_label.visible = false
	_waypoint_root.add_child(_lock_target_distance_label)
	_lock_target_state_label = Label.new()
	_lock_target_state_label.visible = false
	_waypoint_root.add_child(_lock_target_state_label)

	_missile_lock_warning = _create_alert_label(
		"MissileLockWarning",
		"MISSILE LOCKED",
		72.0,
		Color(1.0, 0.68, 0.12)
	)
	_incoming_missile_warning = _create_alert_label(
		"IncomingMissileWarning",
		"INCOMING MISSILE",
		96.0,
		Color(1.0, 0.12, 0.08)
	)
	_spawn_protection_warning = _create_alert_label(
		"SpawnProtectionWarning",
		"SPAWN PROTECTION",
		120.0,
		Color(0.28, 0.96, 1.0)
	)
	_respawn_countdown_label = _create_alert_label(
		"RespawnCountdown",
		"RESPAWNING IN 3.0s...",
		144.0,
		Color(1.0, 0.76, 0.24)
	)
	_race_countdown_label = _create_alert_label(
		"RaceStartCountdown",
		"3",
		206.0,
		Color(0.35, 0.95, 1.0)
	)
	_race_countdown_label.visible = false


func _get_action_hint(action_name: String) -> String:
	return SettingsManager.get_action_binding_label(action_name)


func _on_settings_changed() -> void:
	_update_fps_counter()
	_update_hud_key_hints()
	_on_scores_updated(NetworkManager.player_scores)
	if is_instance_valid(_match_header_panel):
		_match_header_panel.visible = (
			SettingsManager.hud_enabled
			and SettingsManager.hud_show_match_header
			and _match_header_requested_visible
			and not _match_timer_label.text.is_empty()
		)
	if is_instance_valid(damage_vignette) and (not SettingsManager.hud_enabled or not SettingsManager.hud_show_damage_vignette):
		var v_mat: ShaderMaterial = damage_vignette.material as ShaderMaterial
		if v_mat:
			v_mat.set_shader_parameter("intensity", 0.0)
	if is_instance_valid(_dual_overlay_canvas):
		_dual_overlay_canvas.queue_redraw()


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
	_match_header_panel.offset_bottom = 64.0
	_match_header_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header_style: StyleBoxFlat = StyleBoxFlat.new()
	header_style.bg_color = Color(0.015, 0.042, 0.085, 0.76)
	header_style.border_color = Color(0.18, 0.84, 1.0, 0.72)
	header_style.set_border_width_all(1)
	header_style.set_corner_radius_all(6)
	header_style.content_margin_left = 14.0
	header_style.content_margin_top = 5.0
	header_style.content_margin_right = 14.0
	header_style.content_margin_bottom = 5.0
	_match_header_panel.add_theme_stylebox_override("panel", header_style)
	_match_header_panel.visible = false
	add_child(_match_header_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_match_header_panel.add_child(vbox)

	_match_timer_label = Label.new()
	_match_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_timer_label.add_theme_font_size_override("font_size", 16)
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
	_match_header_requested_visible = show_panel and not primary_text.is_empty()
	_match_timer_label.text = primary_text
	_match_timer_label.add_theme_color_override("font_color", primary_color)
	_match_subinfo_label.text = sub_text
	_match_subinfo_label.visible = not sub_text.is_empty()
	_match_header_panel.visible = (
		SettingsManager.hud_enabled
		and SettingsManager.hud_show_match_header
		and _match_header_requested_visible
	)


func _create_fps_counter() -> void:
	_fps_counter_label = Label.new()
	_fps_counter_label.name = "FpsCounter"
	_fps_counter_label.anchor_left = 1.0
	_fps_counter_label.anchor_right = 1.0
	_fps_counter_label.offset_left = -160.0
	_fps_counter_label.offset_top = 8.0
	_fps_counter_label.offset_right = -24.0
	_fps_counter_label.offset_bottom = 28.0
	_fps_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_counter_label.add_theme_color_override("font_color", Color(0.2, 0.9, 1.0))
	_fps_counter_label.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.08))
	_fps_counter_label.add_theme_constant_override("outline_size", 4)
	_fps_counter_label.add_theme_font_size_override("font_size", 14)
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
	alert.offset_bottom = top_offset + 34.0
	alert.text = message
	alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	alert.add_theme_color_override("font_color", alert_color)
	alert.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.02))
	var is_countdown: bool = (node_name == "RaceStartCountdown")
	alert.add_theme_constant_override("outline_size", 5 if is_countdown else 4)
	alert.add_theme_font_size_override("font_size", 22 if is_countdown else 15)
	alert.visible = false
	add_child(alert)
	return alert


func _on_flares_changed(_flares_available: bool, _cooldown_remaining: float) -> void:
	pass


func _on_respawn_countdown_changed(seconds_remaining: float) -> void:
	_respawn_countdown_remaining = maxf(0.0, seconds_remaining)
	if not is_instance_valid(_respawn_countdown_label):
		return
	_respawn_countdown_label.visible = (
		SettingsManager.hud_enabled
		and SettingsManager.hud_show_warnings
		and _respawn_countdown_remaining > 0.0
	)
	if _respawn_countdown_remaining > 0.0:
		_respawn_countdown_label.text = "RESPAWNING IN %.1fs..." % (
			_respawn_countdown_remaining
		)


func _format_ascii_bar(ratio: float, slots: int = 4) -> String:
	var filled: int = clampi(roundi(clampf(ratio, 0.0, 1.0) * float(slots)), 0, slots)
	var out: String = "["
	for i: int in range(slots):
		out += "=" if i < filled else "-"
	out += "]"
	return out


func _get_mode_badge_title() -> String:
	match SettingsManager.selected_game_mode:
		SettingsManager.GameMode.DEATHMATCH:
			return "DEATHMATCH"
		SettingsManager.GameMode.RACE:
			return "ORB RACE"
		_:
			return "TEST SECTOR"


func _estimate_node_velocity(node: Node3D, delta: float) -> Vector3:
	var id_key: int = node.get_instance_id()
	var cur_pos: Vector3 = node.global_position
	if node is CharacterBody3D:
		_prev_target_positions[id_key] = cur_pos
		return (node as CharacterBody3D).velocity
	var prev_pos: Vector3 = _prev_target_positions.get(id_key, cur_pos) as Vector3
	_prev_target_positions[id_key] = cur_pos
	var raw_vel: Vector3 = (cur_pos - prev_pos) / maxf(delta, 0.001)
	var prev_smooth: Vector3 = _smoothed_target_velocities.get(id_key, raw_vel) as Vector3
	var smoothed: Vector3 = prev_smooth.lerp(raw_vel, clampf(12.0 * delta, 0.0, 1.0))
	_smoothed_target_velocities[id_key] = smoothed
	return smoothed


func _compute_ballistic_intercept_point(
	shooter_pos: Vector3,
	target_pos: Vector3,
	target_vel: Vector3,
	projectile_speed: float
) -> Vector3:
	var rel_pos: Vector3 = target_pos - shooter_pos
	var speed_sq: float = projectile_speed * projectile_speed
	var v_sq: float = target_vel.length_squared()
	var a: float = v_sq - speed_sq
	var b: float = 2.0 * rel_pos.dot(target_vel)
	var c: float = rel_pos.length_squared()
	var t_hit: float = 0.0

	if absf(a) < 0.001:
		if absf(b) > 0.001:
			t_hit = maxf(0.0, -c / b)
	else:
		var disc: float = b * b - 4.0 * a * c
		if disc >= 0.0:
			var root: float = sqrt(disc)
			var t1: float = (-b - root) / (2.0 * a)
			var t2: float = (-b + root) / (2.0 * a)
			if t1 > 0.0 and t2 > 0.0:
				t_hit = minf(t1, t2)
			elif t1 > 0.0:
				t_hit = t1
			elif t2 > 0.0:
				t_hit = t2

	if t_hit <= 0.0:
		t_hit = rel_pos.length() / maxf(projectile_speed, 1.0)
	t_hit = clampf(t_hit, 0.0, 2.5)
	return target_pos + target_vel * t_hit


func _get_gate_symbol_color(gate: FPVGate) -> Color:
	match gate.gate_type:
		FPVGate.GateType.SHIELD:
			return Color(0.22, 0.86, 1.0)
		FPVGate.GateType.HEALTH:
			return Color(1.0, 0.30, 0.32)
		FPVGate.GateType.FLARES:
			return Color(0.28, 1.0, 0.48)
		FPVGate.GateType.MISSILE:
			return Color(1.0, 0.56, 0.16)
		_:
			return gate.custom_color


func _update_powerup_gate_symbols() -> void:
	_tracked_hud_gates.clear()
	if not SettingsManager.hud_enabled or not SettingsManager.hud_show_gate_symbols:
		return
	if not is_instance_valid(target_ship) or target_ship.is_dead:
		return
	var cam: Camera3D = target_ship.camera_3d
	var vp: Viewport = get_viewport()
	if cam == null or vp == null:
		return

	var vp_size: Vector2 = vp.get_visible_rect().size
	var center: Vector2 = vp_size * 0.5
	var inner_r: float = BaseShip.get_hud_inner_zone_radius(vp_size)
	var outer_r: float = BaseShip.get_hud_outer_zone_radius(vp_size)
	var inner_r_sq: float = inner_r * inner_r
	var outer_r_sq: float = outer_r * outer_r

	var gates: Array[Node] = get_tree().get_nodes_in_group("fpv_gate")
	for gate_val: Node in gates:
		var gate: FPVGate = gate_val as FPVGate
		if gate == null or not is_instance_valid(gate) or not gate.is_visible_in_tree():
			continue
		# Exclude PATH / waypoint gates as requested
		if gate.gate_type == FPVGate.GateType.PATH:
			continue

		var g_pos: Vector3 = gate.global_position
		var dist_3d: float = cam.global_position.distance_to(g_pos)
		if dist_3d <= 2.0 or dist_3d > GATE_SYMBOL_MAX_RANGE:
			continue
		if cam.is_position_behind(g_pos):
			continue

		var screen_pt: Vector2 = cam.unproject_position(g_pos)
		var err_sq: float = screen_pt.distance_squared_to(center)
		# Show symbol anywhere inside the entire Outer + Inner HUD circle
		if err_sq > outer_r_sq:
			continue

		_tracked_hud_gates.append({
			"screen_pos": screen_pt,
			"gate_type": int(gate.gate_type),
			"is_active": gate.is_gate_active,
			"cooldown": gate.cooldown_remaining,
			"color": _get_gate_symbol_color(gate),
			"in_inner": err_sq <= inner_r_sq
		})


func _unhandled_input(event: InputEvent) -> void:
	if not visible or get_tree().paused or not is_instance_valid(target_ship):
		return
	if event.is_action_pressed("ship_toggle_targeting") and not event.is_echo():
		var next_state: bool = not SettingsManager.hud_show_target_markers
		SettingsManager.hud_show_target_markers = next_state
		SettingsManager.hud_show_lead_pip = next_state
		SettingsManager.save_settings()
		show_gate_feedback(
			"HUD TARGETING: ON" if next_state else "HUD TARGETING: OFF",
			Color(0.24, 0.92, 1.0) if next_state else Color(1.0, 0.58, 0.22)
		)
		get_viewport().set_input_as_handled()


func _project_threat_direction(world_pos: Vector3, cam: Camera3D, vp_size: Vector2) -> Dictionary:
	var center: Vector2 = vp_size * 0.5
	var offset_world: Vector3 = world_pos - cam.global_position
	var dist_m: float = offset_world.length()
	var cam_local: Vector3 = cam.global_transform.basis.inverse() * offset_world
	var dir_2d: Vector2 = Vector2(cam_local.x, -cam_local.y)
	if dir_2d.length_squared() < 0.0001:
		dir_2d = Vector2.UP if cam_local.z < 0.0 else Vector2.DOWN
	else:
		dir_2d = dir_2d.normalized()

	var behind: bool = cam.is_position_behind(world_pos)
	var scr_pt: Vector2 = center
	var on_scr: bool = false
	if not behind:
		scr_pt = cam.unproject_position(world_pos)
		on_scr = Rect2(Vector2(20.0, 20.0), vp_size - Vector2(40.0, 40.0)).has_point(scr_pt)
		var scr_vec: Vector2 = scr_pt - center
		if scr_vec.length_squared() > 4.0:
			dir_2d = scr_vec.normalized()
	return {
		"dir_2d": dir_2d,
		"on_screen": on_scr,
		"screen_pos": scr_pt,
		"distance": dist_m
	}


func _collect_directional_threats() -> int:
	_active_hud_threats.clear()
	if not is_instance_valid(target_ship) or target_ship.is_dead:
		return 0
	var cam: Camera3D = target_ship.camera_3d
	var vp: Viewport = get_viewport()
	if cam == null or vp == null:
		return 0
	var vp_size: Vector2 = vp.get_visible_rect().size
	var highest_state: int = 0

	# 1 & 2. Wrogie statki oraz wiezyczki treningowe (stan 1: namierzanie <100%, stan 2: pelny lock 100%)
	for src_val: Node in get_tree().get_nodes_in_group("missile_lock_source"):
		if src_val == target_ship or not is_instance_valid(src_val):
			continue
		if src_val is BaseShip:
			var enemy: BaseShip = src_val as BaseShip
			if enemy.is_dead:
				continue
			var targets_me: bool = (
				(target_ship.owner_peer_id > 0 and enemy.owner_peer_id != target_ship.owner_peer_id and enemy.locked_target_peer_id == target_ship.owner_peer_id)
				or enemy.missile_lock_target == target_ship
			)
			if targets_me and enemy.missile_lock_progress > 0.01:
				var st: int = 2 if enemy.missile_lock_progress >= BaseShip.MISSILE_LOCK_TIME - 0.01 else 1
				var proj: Dictionary = _project_threat_direction(enemy.global_position, cam, vp_size)
				proj["state"] = st
				_active_hud_threats.append(proj)
				highest_state = maxi(highest_state, st)
		elif src_val is TargetDummy:
			var dummy: TargetDummy = src_val as TargetDummy
			var dummy_locks_me: bool = (
				dummy.missile_lock_target == target_ship
				or (dummy.missile_lock_target == null and dummy.simulates_lock and (dummy.is_targeting_lock_on or dummy.missile_lock_progress > 0.01))
			)
			if dummy_locks_me and (dummy.is_targeting_lock_on or dummy.missile_lock_progress > 0.01):
				var d_st: int = 2 if (dummy.is_targeting_lock_on or dummy.missile_lock_progress >= TargetDummy.BEACON_LOCK_TIME - 0.01) else 1
				var d_proj: Dictionary = _project_threat_direction(dummy.global_position, cam, vp_size)
				d_proj["state"] = d_st
				_active_hud_threats.append(d_proj)
				highest_state = maxi(highest_state, d_st)

	# 3. Odpalone rakiety lecace w nas (stan 3: INCOMING MISSILE)
	for msl_val: Node in get_tree().get_nodes_in_group("homing_missile"):
		if msl_val is HomingMissile:
			var hm: HomingMissile = msl_val as HomingMissile
			if not is_instance_valid(hm):
				continue
			var aimed_at_me: bool = (
				(target_ship.owner_peer_id > 0 and hm.shooter_peer_id != target_ship.owner_peer_id and hm.target_peer_id == target_ship.owner_peer_id)
				or hm.get("target_node") == target_ship
				or hm.get("_target") == target_ship
				or hm.get("target") == target_ship
				or (not multiplayer.has_multiplayer_peer() and hm.shooter_peer_id == 0)
			)
			if aimed_at_me:
				var m_proj: Dictionary = _project_threat_direction(hm.global_position, cam, vp_size)
				m_proj["state"] = 3
				_active_hud_threats.append(m_proj)
				highest_state = 3

	return highest_state


func _update_two_zone_targets(delta: float) -> void:
	_tracked_hud_targets.clear()
	if not SettingsManager.hud_enabled:
		return
	if not is_instance_valid(target_ship) or target_ship.is_dead:
		return
	var cam: Camera3D = target_ship.camera_3d
	var vp: Viewport = get_viewport()
	if cam == null or vp == null:
		return

	var vp_size: Vector2 = vp.get_visible_rect().size
	var center: Vector2 = vp_size * 0.5
	var inner_r: float = BaseShip.get_hud_inner_zone_radius(vp_size)
	var outer_r: float = BaseShip.get_hud_outer_zone_radius(vp_size)
	var inner_r_sq: float = inner_r * inner_r
	var outer_r_sq: float = outer_r * outer_r
	var max_detect_range: float = BaseShip.MISSILE_LOCK_RANGE

	var best_inner_idx: int = -1
	var best_inner_dist_sq: float = INF
	var active_ids: Dictionary = {}

	var candidates: Array[Node] = get_tree().get_nodes_in_group("missile_target")
	for cand_val: Node in candidates:
		var cand: Node3D = cand_val as Node3D
		if cand == null or cand == target_ship or not is_instance_valid(cand):
			continue
		if (
			SettingsManager.selected_game_mode == SettingsManager.GameMode.TEST_ENVIRONMENT
			and SpawnHub.is_inside_spawn_hub(cand.global_position)
		):
			continue

		var hull_ratio: float = 1.0
		var pilot_name: String = ""
		if cand is BaseShip:
			var ship_cand: BaseShip = cand as BaseShip
			if ship_cand.is_dead or ship_cand.flares_active or ship_cand.is_spawn_protected():
				continue
			hull_ratio = (
				(ship_cand.current_hull + ship_cand.current_shield)
				/ maxf(ship_cand.max_hull + ship_cand.max_shield, 1.0)
			)
			if multiplayer.has_multiplayer_peer() and ship_cand.owner_peer_id > 0 and not ship_cand.is_practice_dummy:
				pilot_name = NetworkManager.get_player_name(ship_cand.owner_peer_id)
		elif cand is TargetDummy:
			var dummy_cand: TargetDummy = cand as TargetDummy
			hull_ratio = dummy_cand.current_hull / TargetDummy.MAX_HULL

		active_ids[cand.get_instance_id()] = true
		var target_vel: Vector3 = _estimate_node_velocity(cand, delta)
		var world_pos: Vector3 = cand.global_position
		var dist_3d: float = cam.global_position.distance_to(world_pos)
		if dist_3d <= 0.5 or dist_3d > max_detect_range:
			continue
		if cam.is_position_behind(world_pos):
			continue

		var screen_pt: Vector2 = cam.unproject_position(world_pos)
		var center_err_sq: float = screen_pt.distance_squared_to(center)
		if center_err_sq > outer_r_sq:
			continue

		var entry_idx: int = _tracked_hud_targets.size()
		_tracked_hud_targets.append({
			"node": cand,
			"screen_pos": screen_pt,
			"distance": dist_3d,
			"velocity": target_vel,
			"hull_ratio": hull_ratio,
			"pilot_name": pilot_name,
			"is_primary": false,
			"has_lead": false,
			"lead_pos": screen_pt
		})

		if center_err_sq <= inner_r_sq:
			if target_ship.is_missile_mode and is_instance_valid(target_ship.missile_lock_target):
				if cand == target_ship.missile_lock_target:
					best_inner_idx = entry_idx
					best_inner_dist_sq = -1.0
			elif center_err_sq < best_inner_dist_sq:
				best_inner_dist_sq = center_err_sq
				best_inner_idx = entry_idx

	if _prev_target_positions.size() > 32:
		for key_val: Variant in _prev_target_positions.keys():
			if not active_ids.has(key_val):
				_prev_target_positions.erase(key_val)
				_smoothed_target_velocities.erase(key_val)

	if best_inner_idx >= 0 and best_inner_idx < _tracked_hud_targets.size():
		var pri: Dictionary = _tracked_hud_targets[best_inner_idx]
		pri["is_primary"] = true
		var pri_node: Node3D = pri["node"] as Node3D
		if not target_ship.is_missile_mode and is_instance_valid(pri_node):
			var pri_vel: Vector3 = pri["velocity"] as Vector3
			var lead_world: Vector3 = _compute_ballistic_intercept_point(
				cam.global_position,
				pri_node.global_position,
				pri_vel,
				maxf(target_ship.laser_speed, 50.0)
			)
			if not cam.is_position_behind(lead_world):
				pri["has_lead"] = true
				pri["lead_pos"] = cam.unproject_position(lead_world)
		_tracked_hud_targets[best_inner_idx] = pri


func _update_dual_hud_telemetry(delta: float) -> void:
	if not is_instance_valid(target_ship):
		return
	var hud_master: bool = SettingsManager.hud_enabled
	_is_tpp_mode = target_ship.use_chase_camera

	if is_instance_valid(_dual_overlay_canvas):
		_dual_overlay_canvas.visible = hud_master

	if is_instance_valid(_fpp_root):
		_fpp_root.visible = hud_master and (not _is_tpp_mode) and SettingsManager.hud_show_telemetry_corners
	if is_instance_valid(_tpp_root):
		_tpp_root.visible = hud_master and _is_tpp_mode

	if is_instance_valid(_match_header_panel):
		_match_header_panel.visible = (
			hud_master
			and SettingsManager.hud_show_match_header
			and _match_header_requested_visible
			and not _match_timer_label.text.is_empty()
		)

	if is_instance_valid(_fps_counter_label):
		_fps_counter_label.visible = hud_master and (not _is_tpp_mode) and SettingsManager.show_fps_counter
	if is_instance_valid(legacy_top_right_container):
		legacy_top_right_container.visible = (
			hud_master
			and SettingsManager.hud_show_scoreboard
			and (not _is_tpp_mode)
			and SettingsManager.selected_game_mode != SettingsManager.GameMode.RACE
		)
		if legacy_top_right_container.visible:
			legacy_top_right_container.offset_top = 30.0

	if not hud_master:
		return

	_update_two_zone_targets(delta)
	_update_powerup_gate_symbols()

	var spd: float = target_ship.velocity.length()
	var hull_cur: float = target_ship.current_hull
	var hull_max: float = maxf(target_ship.max_hull, 1.0)
	var shd_cur: float = target_ship.current_shield
	var shd_max: float = maxf(target_ship.max_shield, 1.0)
	var hull_pct: int = roundi((hull_cur / hull_max) * 100.0)
	var shd_pct: int = roundi((shd_cur / shd_max) * 100.0)

	var arch: ShipArchetype = SettingsManager.get_ship_archetype(target_ship.selected_ship_index)
	var ship_title: String = arch.display_name.to_upper() if arch != null else "FIGHTER"

	var flare_short: String = "FLARES READY (%d)" % target_ship.flares_remaining_in_magazine
	var flare_count_txt: String = str(target_ship.flares_remaining_in_magazine)
	if target_ship.is_flare_burst_in_progress() and not target_ship.flares_ready:
		flare_short = "FLARES SALVO (%d)" % target_ship.flares_remaining_in_magazine
	elif not target_ship.flares_ready:
		flare_short = "FLARES %.1fs" % target_ship.flare_cooldown_remaining
		flare_count_txt = "%.1fs" % target_ship.flare_cooldown_remaining

	var lock_state_txt: String = "CANNON LEAD"
	if target_ship.is_missile_mode:
		var l_prog: float = clampf(target_ship.missile_lock_progress / BaseShip.MISSILE_LOCK_TIME, 0.0, 1.0)
		if is_instance_valid(target_ship.missile_lock_target) and l_prog >= 1.0:
			lock_state_txt = "LOCKED"
		elif is_instance_valid(target_ship.missile_lock_target):
			lock_state_txt = "%d%%" % roundi(l_prog * 100.0)
		else:
			lock_state_txt = "READY" if target_ship.current_missiles > 0 else "EMPTY"

	if not _is_tpp_mode:
		var boost_state: String = "BOOST ACTIVE" if target_ship.is_boosting else "BOOST READY"
		if target_ship.slowdown_timer > 0.0:
			boost_state = "SLOWED %.1fs" % target_ship.slowdown_timer
		_fpp_bl_status.text = "%s  •  SPD %d m/s
%s  |  %s" % [
			ship_title,
			roundi(spd),
			boost_state,
			"MOUSE" if _mouse_flight_enabled else "KEY/PAD"
		]
		var wpn_line: String = (
			"MODE: HOMING MISSILE [%s]" % lock_state_txt
			if target_ship.is_missile_mode
			else ("MODE: CANNONS (LEAD PIP)" if SettingsManager.hud_show_target_markers else "MODE: CANNONS [TGT OFF]")
		)
		_fpp_br_weapons.text = "%s
MSL [%d/%d]  |  %s" % [
			wpn_line,
			target_ship.current_missiles,
			target_ship.max_missiles,
			flare_short
		]
	else:
		var show_corners: bool = SettingsManager.hud_show_telemetry_corners
		var show_tr: bool = SettingsManager.hud_show_scoreboard or SettingsManager.show_fps_counter
		var tl_box: Control = _tpp_root.get_node_or_null("TppTopLeft") as Control
		var tr_box: Control = _tpp_root.get_node_or_null("TppTopRight") as Control
		var bl_box: Control = _tpp_root.get_node_or_null("TppBottomLeft") as Control
		var br_box: Control = _tpp_root.get_node_or_null("TppBottomRight") as Control
		if tl_box:
			tl_box.visible = show_corners
		if bl_box:
			bl_box.visible = show_corners
		if br_box:
			br_box.visible = show_corners
		if tr_box:
			tr_box.visible = show_tr

		_tpp_tl_ship_title.text = ship_title
		_tpp_tl_speed_label.text = "SPEED: %d m/s" % roundi(spd)
		if target_ship.slowdown_timer > 0.0:
			_tpp_tl_boost_label.text = "BOOST: SLOWED %.1fs" % target_ship.slowdown_timer
		else:
			_tpp_tl_boost_label.text = "BOOST: %s" % ("ACTIVE" if target_ship.is_boosting else "READY")
		_tpp_tl_flares_label.text = flare_short
		_tpp_tl_ctrl_label.text = "%s  •  TPP [%s]" % [
			"MOUSE" if _mouse_flight_enabled else "KEY/PAD",
			_get_action_hint("ship_toggle_camera")
		]

		_tpp_tr_mode_title.text = _get_mode_badge_title()
		var tr_lines: PackedStringArray = PackedStringArray()
		if SettingsManager.hud_show_scoreboard:
			if SettingsManager.selected_game_mode != SettingsManager.GameMode.RACE:
				tr_lines.append("KILLS: %d" % _cached_local_kills)
				tr_lines.append("DEATHS: %d" % _cached_local_deaths)
			else:
				tr_lines.append(_race_target_progress if not _race_target_progress.is_empty() else "COURSE ACTIVE")
		if SettingsManager.show_fps_counter:
			tr_lines.append("FPS: %d" % _cached_fps_value)
		_tpp_tr_stats_label.text = "
".join(tr_lines)

		_tpp_bl_hull_label.text = "HULL: %d%% %s" % [hull_pct, _format_ascii_bar(hull_cur / hull_max)]
		_tpp_bl_shield_label.text = ("SHIELD: %d%% [OVERLOAD]" % shd_pct) if shd_pct > 100 else ("SHIELD: %d%% %s" % [shd_pct, _format_ascii_bar(shd_cur / shd_max)])
		_tpp_bl_missiles_label.text = "MISSILES: [%d]" % target_ship.current_missiles
		_tpp_bl_flares_label.text = "FLARES: %s" % flare_count_txt

		if _has_race_target:
			var gate_dist: float = target_ship.global_position.distance_to(_race_target_position)
			var short_gate: String = _race_target_progress if not _race_target_progress.is_empty() else "WAYPOINT"
			_tpp_br_primary_label.text = "◇ %s" % short_gate
			_tpp_br_secondary_label.text = "%d m" % roundi(gate_dist)
			_tpp_br_tertiary_label.text = "SYS: %s" % lock_state_txt
		else:
			_tpp_br_primary_label.text = "◇ TARGETS: %d" % _tracked_hud_targets.size()
			_tpp_br_secondary_label.text = "RNG %d m" % roundi(target_ship.laser_range)
			_tpp_br_tertiary_label.text = "SYS: %s" % lock_state_txt

	if is_instance_valid(_dual_overlay_canvas):
		_dual_overlay_canvas.queue_redraw()


func _update_combat_hud() -> void:
	if not is_instance_valid(target_ship):
		return
	if is_instance_valid(crosshair):
		crosshair.visible = false
	if is_instance_valid(_lock_root):
		_lock_root.visible = false

	var allow_alerts: bool = SettingsManager.hud_enabled and SettingsManager.hud_show_warnings
	if not allow_alerts:
		_active_hud_threats.clear()
		_missile_lock_warning.visible = false
		_incoming_missile_warning.visible = false
		if is_instance_valid(_spawn_protection_warning):
			_spawn_protection_warning.visible = false
		return

	var threat_level: int = _collect_directional_threats()
	var pulse: float = 0.58 + 0.42 * absf(sin(Time.get_ticks_msec() * 0.012))
	if threat_level == 1:
		_missile_lock_warning.text = "TRACKING"
		_missile_lock_warning.add_theme_color_override("font_color", Color(1.0, 0.84, 0.20))
		_missile_lock_warning.visible = true
		_missile_lock_warning.modulate.a = pulse
	elif threat_level >= 2:
		_missile_lock_warning.text = "MISSILE LOCKED"
		_missile_lock_warning.add_theme_color_override("font_color", Color(1.0, 0.46, 0.10))
		_missile_lock_warning.visible = threat_level == 2
		_missile_lock_warning.modulate.a = 0.72 + 0.28 * absf(sin(Time.get_ticks_msec() * 0.020))
	else:
		_missile_lock_warning.visible = false

	_incoming_missile_warning.visible = threat_level == 3
	_incoming_missile_warning.modulate.a = 0.45 + 0.55 * absf(
		sin(Time.get_ticks_msec() * 0.028)
	)
	if is_instance_valid(_spawn_protection_warning):
		var sp_rem: float = target_ship.spawn_protection_timer
		_spawn_protection_warning.visible = sp_rem > 0.01
		if sp_rem > 0.01:
			_spawn_protection_warning.text = "SPAWN PROTECTION — %.1fs" % sp_rem
			_spawn_protection_warning.modulate.a = 0.72 + 0.28 * pulse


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
	var show_wp: bool = _has_race_target and SettingsManager.hud_enabled and SettingsManager.hud_show_waypoints
	if not show_wp or not is_instance_valid(target_ship):
		if is_instance_valid(_waypoint_diamond):
			_waypoint_diamond.visible = false
		if is_instance_valid(_waypoint_info_label):
			_waypoint_info_label.visible = false
		if is_instance_valid(_waypoint_progress_label):
			_waypoint_progress_label.visible = false
		if is_instance_valid(_waypoint_arrow):
			_waypoint_arrow.visible = false
		if is_instance_valid(_waypoint_callout_label):
			_waypoint_callout_label.visible = false
		return

	var active_camera: Camera3D = get_viewport().get_camera_3d()
	if active_camera == null:
		return
	var is_tt_hud: bool = (SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_TIME_TRIAL)
	var tt_wp_col: Color = Color(1.0, 0.82, 0.20, 0.96) if is_tt_hud else Color(1.0, 0.82, 0.20, 0.96)
	_waypoint_diamond.default_color = tt_wp_col
	_waypoint_arrow.color = tt_wp_col
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var center: Vector2 = viewport_size * 0.5
	var outer_r: float = BaseShip.get_hud_outer_zone_radius(viewport_size)
	var target_distance: float = target_ship.global_position.distance_to(_race_target_position)
	var is_behind: bool = active_camera.is_position_behind(_race_target_position)
	var projected_screen_point: Vector2 = center if is_behind else active_camera.unproject_position(_race_target_position)
	var screen_vec: Vector2 = projected_screen_point - center
	var inside_outer_ring: bool = (not is_behind) and (screen_vec.length_squared() <= outer_r * outer_r)

	_waypoint_diamond.visible = inside_outer_ring
	_waypoint_progress_label.visible = inside_outer_ring
	_waypoint_arrow.visible = not inside_outer_ring
	_waypoint_info_label.visible = true

	if inside_outer_ring:
		_waypoint_diamond.position = projected_screen_point
		_waypoint_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_waypoint_info_label.custom_minimum_size = Vector2.ZERO
		_waypoint_info_label.position = projected_screen_point + Vector2(24.0, -26.0)
		_waypoint_info_label.text = "%0.0f m" % target_distance
		_waypoint_progress_label.position = projected_screen_point + Vector2(24.0, -6.0)
		_waypoint_progress_label.text = _race_target_progress
	else:
		var screen_direction: Vector2 = Vector2.ZERO
		if not is_behind and screen_vec.length_squared() > 1.0:
			screen_direction = screen_vec.normalized()
		else:
			var cam_offset: Vector3 = _race_target_position - active_camera.global_position
			var camera_direction: Vector3 = active_camera.global_transform.basis.inverse() * cam_offset
			screen_direction = Vector2(camera_direction.x, -camera_direction.y)
			if screen_direction.length_squared() < 0.0001:
				screen_direction = Vector2.DOWN
			else:
				screen_direction = screen_direction.normalized()
		var arrow_r: float = maxf(32.0, outer_r - 18.0)
		_waypoint_arrow.position = center + screen_direction * arrow_r
		_waypoint_arrow.rotation = screen_direction.angle()
		var dist_anchor: Vector2 = center + screen_direction * maxf(18.0, outer_r - 56.0)
		_waypoint_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_waypoint_info_label.custom_minimum_size = Vector2(64.0, 20.0)
		_waypoint_info_label.size = Vector2(64.0, 20.0)
		_waypoint_info_label.position = dist_anchor - Vector2(32.0, 10.0)
		_waypoint_info_label.text = "%0.0f m" % target_distance

	if _waypoint_callout_remaining > 0.0:
		_waypoint_callout_remaining = maxf(0.0, _waypoint_callout_remaining - delta)
		var pulse: float = 0.84 + 0.16 * absf(sin(Time.get_ticks_msec() * 0.012))
		_waypoint_callout_label.modulate.a = pulse
		_waypoint_callout_label.scale = Vector2.ONE * (0.96 + pulse * 0.04)
		_waypoint_callout_label.visible = true
	else:
		_waypoint_callout_label.visible = false


func _process(delta: float) -> void:
	_fps_counter_refresh_remaining -= delta
	if _fps_counter_refresh_remaining <= 0.0:
		_fps_counter_refresh_remaining = 0.25
		_update_fps_counter()
	if not target_ship or target_ship.is_queued_for_deletion():
		return

	if _respawn_countdown_remaining > 0.0:
		_respawn_countdown_remaining = maxf(
			0.0,
			_respawn_countdown_remaining - delta
		)
		if is_instance_valid(_respawn_countdown_label):
			_respawn_countdown_label.visible = (
				SettingsManager.hud_enabled
				and SettingsManager.hud_show_warnings
				and _respawn_countdown_remaining > 0.0
			)
			_respawn_countdown_label.text = "RESPAWNING IN %.1fs..." % (
				_respawn_countdown_remaining
			)
	_update_combat_hud()
	_update_waypoint_tracker(delta)
	_update_dual_hud_telemetry(delta)


func _update_fps_counter() -> void:
	_cached_fps_value = roundi(Engine.get_frames_per_second())
	if not is_instance_valid(_fps_counter_label):
		return
	_fps_counter_label.visible = (
		SettingsManager.hud_enabled
		and (not _is_tpp_mode)
		and SettingsManager.show_fps_counter
	)
	if _fps_counter_label.visible:
		_fps_counter_label.text = "FPS: %d" % _cached_fps_value


func _on_health_changed(hull: float, max_h: float, shield: float, max_s: float) -> void:
	if is_instance_valid(shield_progress) and is_instance_valid(hull_progress):
		shield_progress.max_value = max_s
		shield_progress.value = shield
		hull_progress.max_value = max_h
		hull_progress.value = hull


func _on_weapon_fired(_hit_point: Vector3, hit_success: bool) -> void:
	if (
		hit_success
		and is_instance_valid(hitmarker)
		and SettingsManager.hud_enabled
		and SettingsManager.hud_show_hitmarker
	):
		hitmarker.modulate.a = 1.0
		var tween: Tween = create_tween()
		tween.tween_property(hitmarker, "modulate:a", 0.0, 0.12)


func _on_scores_updated(scores: Dictionary) -> void:
	var local_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if scores.has(local_id):
		var local_stats: Dictionary = scores[local_id] as Dictionary
		_cached_local_kills = int(local_stats.get("kills", 0))
		_cached_local_deaths = int(local_stats.get("deaths", 0))
	else:
		_cached_local_kills = 0
		_cached_local_deaths = 0

	if not is_instance_valid(scoreboard_label):
		return
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.RACE or not SettingsManager.hud_show_scoreboard:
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
	var text: String = header
	for entry: Dictionary in rows:
		var pid: int = int(entry["peer_id"])
		var player_name: String = NetworkManager.get_player_name(pid)
		var label: String = player_name
		if pid == local_id:
			label += " [YOU]"
		text += "\n%s — K: %d | D: %d" % [label, int(entry["kills"]), int(entry["deaths"])]
	scoreboard_label.text = text
