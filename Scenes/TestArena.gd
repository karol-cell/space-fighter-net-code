class_name TestArena
extends Node3D

var match_seed: int = 0
var checkpoint_gates: Array[FPVGate] = []
var spawn_transforms: Array[Transform3D] = []

var _arena_generator: ArenaGenerator
var _generated_arena: Node3D
var _seed_request_timer: Timer
var _arena_generated: bool = false
var _arena_generation_started: bool = false
var _flight_rig: PCRig
var _loading_layer: CanvasLayer
var _loading_root: Control
var _loading_seed_label: Label
var _loading_status_label: Label
var _loading_progress_bar: ProgressBar
var _progress_tween: Tween


func _ready() -> void:
	_create_loading_overlay()
	_configure_celestial_lighting()
	_clear_static_placeholders()
	_flight_rig = get_node_or_null("PCRig") as PCRig
	if _flight_rig != null:
		_flight_rig.set_controls_paused(true)

	_generated_arena = Node3D.new()
	_generated_arena.name = "GeneratedArena"
	add_child(_generated_arena)

	if multiplayer.has_multiplayer_peer():
		if multiplayer.is_server():
			await _initialize_arena(_generate_match_seed())
		else:
			_set_loading_progress(5.0, "Awaiting host sector coordinates...")
			_seed_request_timer = Timer.new()
			_seed_request_timer.name = "MatchSeedRequestTimer"
			_seed_request_timer.wait_time = 0.75
			_seed_request_timer.timeout.connect(_request_match_seed_from_server)
			add_child(_seed_request_timer)
			_seed_request_timer.start()
			_request_match_seed.rpc_id(1)
	else:
		_set_loading_progress(5.0, "Preparing 1.4 km spherical arena...")
		await _initialize_arena(_generate_match_seed())


func _generate_match_seed() -> int:
	var seed_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	seed_rng.randomize()
	return seed_rng.randi()


func _clear_static_placeholders() -> void:
	var reference_objects: Node = get_node_or_null("ReferenceObjects")
	if reference_objects != null:
		remove_child(reference_objects)
		reference_objects.free()

	var celestial_bodies: Node = get_node_or_null("Landmarks/CelestialBodies")
	if celestial_bodies != null:
		for child: Node in celestial_bodies.get_children():
			if child.name.to_lower().begins_with("moon"):
				celestial_bodies.remove_child(child)
				child.free()

	var race_course: Node = get_node_or_null("Landmarks/RaceCourse")
	if race_course != null:
		var landmarks: Node = race_course.get_parent()
		landmarks.remove_child(race_course)
		race_course.free()


func _initialize_arena(seed_value: int) -> void:
	if _arena_generation_started or _arena_generated:
		if match_seed != seed_value:
			push_error("TestArena received a conflicting match seed.")
		return

	_arena_generation_started = true
	match_seed = seed_value
	_loading_seed_label.text = "SECTOR SEED: %d" % match_seed
	_arena_generator = ArenaGenerator.new()
	_arena_generator.progress_updated.connect(_on_arena_generation_progress)
	var generation_succeeded: bool = await _arena_generator.generate_arena(
		match_seed,
		_generated_arena
	)
	if not generation_succeeded:
		push_error("TestArena could not generate the arena layout.")
		return

	checkpoint_gates = _arena_generator.checkpoint_gates
	spawn_transforms = _arena_generator.spawn_transforms
	if checkpoint_gates.is_empty() or spawn_transforms.size() != 8:
		push_error("TestArena failed to generate a complete arena layout.")
		return

	_arena_generated = true
	_position_local_ship()
	await _fade_out_loading_overlay()


func _on_arena_generation_progress(percent: float, status_text: String) -> void:
	_set_loading_progress(percent, status_text)


@rpc("any_peer", "call_remote", "reliable")
func _request_match_seed() -> void:
	if not multiplayer.is_server():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		return
	_receive_match_seed.rpc_id(sender_id, match_seed)


@rpc("authority", "call_remote", "reliable")
func _receive_match_seed(seed_value: int) -> void:
	if _seed_request_timer != null:
		_seed_request_timer.stop()
	await _initialize_arena(seed_value)


func _request_match_seed_from_server() -> void:
	if not multiplayer.has_multiplayer_peer():
		_seed_request_timer.stop()
		return
	_request_match_seed.rpc_id(1)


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


func _create_loading_overlay() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.name = "ArenaLoadingOverlay"
	_loading_layer.layer = 100
	add_child(_loading_layer)

	_loading_root = Control.new()
	_loading_root.name = "LoadingRoot"
	_loading_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_layer.add_child(_loading_root)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.name = "SpaceBackdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.008, 0.015, 0.04, 0.97)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_root.add_child(backdrop)

	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ProgressPanel"
	panel.custom_minimum_size = Vector2(640.0, 250.0)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -320.0
	panel.offset_top = -125.0
	panel.offset_right = 320.0
	panel.offset_bottom = 125.0
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.105, 0.98)
	panel_style.border_color = Color(0.12, 0.78, 0.95, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_right = 30.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_loading_root.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title: Label = Label.new()
	title.text = "GENERATING ARENA SECTOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.72, 0.95, 1.0))
	title.add_theme_font_size_override("font_size", 26)
	content.add_child(title)

	_loading_seed_label = Label.new()
	_loading_seed_label.text = "SECTOR SEED: PENDING"
	_loading_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_seed_label.add_theme_color_override("font_color", Color(0.38, 0.72, 0.84))
	_loading_seed_label.add_theme_font_size_override("font_size", 14)
	content.add_child(_loading_seed_label)

	_loading_status_label = Label.new()
	_loading_status_label.text = "Preparing 1.4 km spherical arena..."
	_loading_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_status_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.96))
	content.add_child(_loading_status_label)

	_loading_progress_bar = ProgressBar.new()
	_loading_progress_bar.min_value = 0.0
	_loading_progress_bar.max_value = 100.0
	_loading_progress_bar.value = 5.0
	_loading_progress_bar.show_percentage = true
	_loading_progress_bar.custom_minimum_size = Vector2(0.0, 24.0)
	var progress_background: StyleBoxFlat = StyleBoxFlat.new()
	progress_background.bg_color = Color(0.035, 0.10, 0.16, 1.0)
	progress_background.set_corner_radius_all(5)
	var progress_fill: StyleBoxFlat = StyleBoxFlat.new()
	progress_fill.bg_color = Color(0.08, 0.78, 0.96, 1.0)
	progress_fill.set_corner_radius_all(5)
	_loading_progress_bar.add_theme_stylebox_override("background", progress_background)
	_loading_progress_bar.add_theme_stylebox_override("fill", progress_fill)
	_loading_progress_bar.add_theme_color_override("font_color", Color(0.9, 0.98, 1.0))
	content.add_child(_loading_progress_bar)


func _set_loading_progress(percent: float, status_text: String) -> void:
	if _loading_status_label == null or _loading_progress_bar == null:
		return
	_loading_status_label.text = status_text
	if _progress_tween != null and _progress_tween.is_running():
		_progress_tween.kill()
	_progress_tween = create_tween()
	_progress_tween.tween_property(
		_loading_progress_bar,
		"value",
		clampf(percent, 0.0, 100.0),
		0.35
	)


func _position_local_ship() -> void:
	var local_ship: BaseShip = get_node_or_null("BaseShip") as BaseShip
	if local_ship == null or spawn_transforms.is_empty():
		return
	var peer_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var spawn_index: int = posmod(peer_id - 1, spawn_transforms.size())
	local_ship.global_transform = spawn_transforms[spawn_index]


func _fade_out_loading_overlay() -> void:
	if _loading_root == null:
		return
	if _progress_tween != null and _progress_tween.is_running():
		await _progress_tween.finished
	var fade_tween: Tween = create_tween()
	fade_tween.tween_property(_loading_root, "modulate:a", 0.0, 0.3)
	await fade_tween.finished
	if _loading_layer != null:
		remove_child(_loading_layer)
		_loading_layer.free()
	_loading_layer = null
	_loading_root = null
	if _flight_rig != null:
		_flight_rig.set_controls_paused(false)


