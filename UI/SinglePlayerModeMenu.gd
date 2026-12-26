class_name SinglePlayerModeMenu
extends Control

signal start_time_trial_requested(checkpoint_count: int, seed_value: int)
signal start_duel_ai_requested(ship_index: int, difficulty: int, target_kills: int)
signal back_requested

const SHIP_SCENES: Array[PackedScene] = [preload("res://Assets/Models/ship_1.glb"), preload("res://Assets/Models/ship_2.glb"), preload("res://Assets/Models/ship_3.glb")]
const STAT_NAMES: Array[String] = ["AGILITY", "SPEED", "DURABILITY"]
const DIFF_NAMES: Array[String] = ["CADET", "ACE", "VETERAN"]
const KILL_OPTS: Array[int] = [1, 3, 5]

var _submode: int = 0
var _cp_count: int = 7
var _ship_idx: int = 0
var _diff_idx: int = 1
var _kills_target: int = 3
var _loaded_variant: int = -1
var _ship_name_lbl: Label = null
var _ship_role_lbl: Label = null
var _payload_lbl: Label = null
var _mode_badge: Label = null
var _count_lbl: Label = null
var _best_lbl: Label = null
var _diff_lbl: Label = null
var _kills_lbl: Label = null
var _seed_in: LineEdit = null
var _tt_box: VBoxContainer = null
var _duel_box: VBoxContainer = null
var _btn_tt: Button = null
var _btn_duel: Button = null
var _btn_launch: Button = null
var _stat_bars: Array[ProgressBar] = []
var _stat_vals: Array[Label] = []
var _ship_btns: Array[Button] = []
var _vp: SubViewport = null
var _pivot: Node3D = null
var _model: Node3D = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	close()

func _process(delta: float) -> void:
	if is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if visible else SubViewport.UPDATE_DISABLED
	if visible and is_instance_valid(_pivot):
		_pivot.rotate_y(0.42 * delta)

func open() -> void:
	_cp_count = clampi(SettingsManager.solo_time_trial_checkpoints, 5, 10)
	_ship_idx = SettingsManager.clamp_ship_index(SettingsManager.selected_ship_index)
	_diff_idx = clampi(SettingsManager.solo_duel_ai_difficulty, 0, 2)
	_kills_target = SettingsManager.solo_duel_ai_target_kills if KILL_OPTS.has(SettingsManager.solo_duel_ai_target_kills) else 3
	if SettingsManager.selected_game_mode == SettingsManager.GameMode.SOLO_DUEL_AI:
		_submode = 1
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_set_submode(_submode)
	_select_ship(_ship_idx)
	if is_instance_valid(_btn_launch):
		_btn_launch.grab_focus()

func close() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	release_focus()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and not event.is_echo():
		close()
		back_requested.emit()
		get_viewport().set_input_as_handled()

func _make_card() -> PanelContainer:
	var p: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.055, 0.11, 0.97)
	sb.border_color = Color(0.18, 0.86, 1.0, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(22.0)
	p.add_theme_stylebox_override("panel", sb)
	return p

func _build_ui() -> void:
	top_level = true
	z_index = 200
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.008, 0.02, 0.048, 0.98)
	add_child(bg)
	var m: MarginContainer = MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 36)
	add_child(m)
	var cols: HBoxContainer = HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	m.add_child(cols)

	var left_card: PanelContainer = _make_card()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left_card)
	var lv: VBoxContainer = VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left_card.add_child(lv)
	_ship_name_lbl = Label.new()
	_ship_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ship_name_lbl.add_theme_font_size_override("font_size", 24)
	lv.add_child(_ship_name_lbl)
	_ship_role_lbl = Label.new()
	_ship_role_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(_ship_role_lbl)
	var vpw: SubViewportContainer = SubViewportContainer.new()
	vpw.custom_minimum_size = Vector2(380.0, 260.0)
	vpw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vpw.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vpw.stretch = true
	lv.add_child(vpw)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vpw.add_child(_vp)
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.025, 0.055, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.50, 0.72)
	env.ambient_light_energy = 0.7
	we.environment = env
	_vp.add_child(we)
	var cam: Camera3D = Camera3D.new()
	var cpos: Vector3 = Vector3(0.0, 0.25, 10.8)
	cam.transform = Transform3D(Basis.looking_at((-cpos).normalized(), Vector3.UP), cpos)
	cam.current = true
	_vp.add_child(cam)
	var kl: DirectionalLight3D = DirectionalLight3D.new()
	kl.rotation_degrees = Vector3(-32.0, -35.0, 0.0)
	kl.light_color = Color(0.58, 0.88, 1.0)
	kl.light_energy = 2.3
	_vp.add_child(kl)
	var fl: DirectionalLight3D = DirectionalLight3D.new()
	fl.rotation_degrees = Vector3(-10.0, 145.0, 0.0)
	fl.light_color = Color(1.0, 0.48, 0.22)
	fl.light_energy = 0.85
	_vp.add_child(fl)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	for s_i: int in range(STAT_NAMES.size()):
		var sr: HBoxContainer = HBoxContainer.new()
		lv.add_child(sr)
		var sl: Label = Label.new()
		sl.text = STAT_NAMES[s_i]
		sl.custom_minimum_size = Vector2(110.0, 0.0)
		sr.add_child(sl)
		var bar: ProgressBar = ProgressBar.new()
		bar.max_value = 10.0
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sr.add_child(bar)
		_stat_bars.append(bar)
		var vl: Label = Label.new()
		vl.custom_minimum_size = Vector2(32.0, 0.0)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sr.add_child(vl)
		_stat_vals.append(vl)
	_payload_lbl = Label.new()
	_payload_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(_payload_lbl)

	var right_card: PanelContainer = _make_card()
	right_card.custom_minimum_size = Vector2(440.0, 0.0)
	cols.add_child(right_card)
	var rv: VBoxContainer = VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right_card.add_child(rv)
	var ttl: Label = Label.new()
	ttl.text = "SINGLE PLAYER MODE"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_size_override("font_size", 24)
	rv.add_child(ttl)
	_mode_badge = Label.new()
	_mode_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(_mode_badge)
	var mr: HBoxContainer = HBoxContainer.new()
	mr.add_theme_constant_override("separation", 10)
	rv.add_child(mr)
	_btn_tt = Button.new()
	_btn_tt.text = "TIME TRIAL"
	_btn_tt.toggle_mode = true
	_btn_tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_tt.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_tt.pressed.connect(_set_submode.bind(0))
	mr.add_child(_btn_tt)
	_btn_duel = Button.new()
	_btn_duel.text = "1v1 AI DUEL"
	_btn_duel.toggle_mode = true
	_btn_duel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_duel.custom_minimum_size = Vector2(0.0, 42.0)
	_btn_duel.pressed.connect(_set_submode.bind(1))
	mr.add_child(_btn_duel)
	rv.add_child(HSeparator.new())
	for i: int in range(SettingsManager.get_ship_archetype_count()):
		var arch: ShipArchetype = SettingsManager.get_ship_archetype(i)
		var sb_btn: Button = Button.new()
		sb_btn.text = "SHIP %d [T%d]  /  %s" % [i + 1, arch.tier, arch.display_name.to_upper()]
		sb_btn.toggle_mode = true
		sb_btn.custom_minimum_size = Vector2(0.0, 38.0)
		sb_btn.pressed.connect(_select_ship.bind(i))
		rv.add_child(sb_btn)
		_ship_btns.append(sb_btn)
	rv.add_child(HSeparator.new())

	_tt_box = VBoxContainer.new()
	_tt_box.add_theme_constant_override("separation", 8)
	rv.add_child(_tt_box)
	var cr: HBoxContainer = HBoxContainer.new()
	_tt_box.add_child(cr)
	var cl: Label = Label.new()
	cl.text = "CHECKPOINTS (5-10):"
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	var bm: Button = Button.new()
	bm.text = "-"
	bm.custom_minimum_size = Vector2(40.0, 34.0)
	bm.pressed.connect(func() -> void: _cp_count = maxi(5, _cp_count - 1); _refresh_labels())
	cr.add_child(bm)
	_count_lbl = Label.new()
	_count_lbl.custom_minimum_size = Vector2(52.0, 0.0)
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cr.add_child(_count_lbl)
	var bp: Button = Button.new()
	bp.text = "+"
	bp.custom_minimum_size = Vector2(40.0, 34.0)
	bp.pressed.connect(func() -> void: _cp_count = mini(10, _cp_count + 1); _refresh_labels())
	cr.add_child(bp)
	var sr2: HBoxContainer = HBoxContainer.new()
	_tt_box.add_child(sr2)
	var sl2: Label = Label.new()
	sl2.text = "SEED (0 = RANDOM):"
	sl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sr2.add_child(sl2)
	_seed_in = LineEdit.new()
	_seed_in.text = "0"
	_seed_in.custom_minimum_size = Vector2(140.0, 34.0)
	_seed_in.alignment = HORIZONTAL_ALIGNMENT_CENTER
	sr2.add_child(_seed_in)
	_best_lbl = Label.new()
	_best_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tt_box.add_child(_best_lbl)

	_duel_box = VBoxContainer.new()
	_duel_box.add_theme_constant_override("separation", 8)
	rv.add_child(_duel_box)
	var dr: HBoxContainer = HBoxContainer.new()
	_duel_box.add_child(dr)
	var dl: Label = Label.new()
	dl.text = "AI SKILL:"
	dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr.add_child(dl)
	var dp: Button = Button.new()
	dp.text = "<"
	dp.custom_minimum_size = Vector2(40.0, 34.0)
	dp.pressed.connect(func() -> void: _diff_idx = posmod(_diff_idx - 1, 3); _refresh_labels())
	dr.add_child(dp)
	_diff_lbl = Label.new()
	_diff_lbl.custom_minimum_size = Vector2(110.0, 0.0)
	_diff_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dr.add_child(_diff_lbl)
	var dn: Button = Button.new()
	dn.text = ">"
	dn.custom_minimum_size = Vector2(40.0, 34.0)
	dn.pressed.connect(func() -> void: _diff_idx = posmod(_diff_idx + 1, 3); _refresh_labels())
	dr.add_child(dn)
	var kr: HBoxContainer = HBoxContainer.new()
	_duel_box.add_child(kr)
	var klb: Label = Label.new()
	klb.text = "TARGET KILLS:"
	klb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kr.add_child(klb)
	var kp: Button = Button.new()
	kp.text = "<"
	kp.custom_minimum_size = Vector2(40.0, 34.0)
	kp.pressed.connect(func() -> void: _kills_target = KILL_OPTS[posmod(maxi(0, KILL_OPTS.find(_kills_target)) - 1, 3)]; _refresh_labels())
	kr.add_child(kp)
	_kills_lbl = Label.new()
	_kills_lbl.custom_minimum_size = Vector2(110.0, 0.0)
	_kills_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kr.add_child(_kills_lbl)
	var kn: Button = Button.new()
	kn.text = ">"
	kn.custom_minimum_size = Vector2(40.0, 34.0)
	kn.pressed.connect(func() -> void: _kills_target = KILL_OPTS[posmod(maxi(0, KILL_OPTS.find(_kills_target)) + 1, 3)]; _refresh_labels())
	kr.add_child(kn)

	var spc: Control = Control.new()
	spc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spc)
	_btn_launch = Button.new()
	_btn_launch.text = "LAUNCH MISSION"
	_btn_launch.custom_minimum_size = Vector2(0.0, 52.0)
	_btn_launch.pressed.connect(_on_launch)
	rv.add_child(_btn_launch)
	var btn_back: Button = Button.new()
	btn_back.text = "BACK TO MAIN MENU"
	btn_back.custom_minimum_size = Vector2(0.0, 40.0)
	btn_back.pressed.connect(func() -> void: close(); back_requested.emit())
	rv.add_child(btn_back)

func _select_ship(idx: int) -> void:
	_ship_idx = SettingsManager.clamp_ship_index(idx)
	SettingsManager.set_selected_ship_index(_ship_idx)
	var arch: ShipArchetype = SettingsManager.get_ship_archetype(_ship_idx)
	_ship_name_lbl.text = "TIER %d // %s" % [arch.tier, arch.display_name.to_upper()]
	_ship_role_lbl.text = arch.role_description
	_payload_lbl.text = "HULL: %.0f  •  SHIELD: %.0f  •  MISSILES: %d" % [arch.max_hull, arch.max_shield, arch.max_missiles]
	var ratings: Array[int] = [arch.agility_rating, arch.speed_rating, arch.durability_rating]
	for i: int in range(3):
		_stat_bars[i].value = float(ratings[i])
		_stat_vals[i].text = str(ratings[i])
	for b_i: int in range(_ship_btns.size()):
		_ship_btns[b_i].set_pressed_no_signal(b_i == _ship_idx)
	var v_idx: int = clampi(arch.visual_variant_index, 0, SHIP_SCENES.size() - 1)
	if v_idx != _loaded_variant and is_instance_valid(_pivot):
		_loaded_variant = v_idx
		if is_instance_valid(_model):
			_pivot.remove_child(_model)
			_model.queue_free()
		_model = SHIP_SCENES[v_idx].instantiate() as Node3D
		if _model != null:
			_pivot.add_child(_model)

func _set_submode(m: int) -> void:
	_submode = m
	_tt_box.visible = (m == 0)
	_duel_box.visible = (m == 1)
	_btn_tt.set_pressed_no_signal(m == 0)
	_btn_duel.set_pressed_no_signal(m == 1)
	_refresh_labels()

func _refresh_labels() -> void:
	_mode_badge.text = "Spherical Time Trial (no power-ups, 2/3-gate clusters)" if _submode == 0 else "Spherical 1v1 Arena vs 6DOF AI"
	_count_lbl.text = str(_cp_count)
	_diff_lbl.text = DIFF_NAMES[_diff_idx]
	_kills_lbl.text = "%d KILLS" % _kills_target
	var b_ms: int = SettingsManager.solo_time_trial_best_ms
	_best_lbl.text = ("BEST TIME: %.3f s" % (float(b_ms) / 1000.0)) if b_ms > 0 else "BEST TIME: --.-- s"

func _on_launch() -> void:
	SettingsManager.selected_ship_index = _ship_idx
	close()
	if _submode == 0:
		start_time_trial_requested.emit(_cp_count, int(_seed_in.text.strip_edges()))
	else:
		start_duel_ai_requested.emit(_ship_idx, _diff_idx, _kills_target)
