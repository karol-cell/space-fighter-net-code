class_name FlightHUD
extends CanvasLayer

## Minimalist sci-fi flight HUD displaying crosshair, hitmarker, shield/hull bars,
## speed, boost status, gate feedback, and top-right K/D scoreboard.

@export var target_ship: BaseShip = null

var _damage_vignette_tween: Tween = null
var _gate_feedback_tween: Tween = null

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
	hitmarker.modulate.a = 0.0
	NetworkManager.scores_updated.connect(_on_scores_updated)
	_on_scores_updated(NetworkManager.player_scores)

	if target_ship:
		set_target_ship(target_ship)
	else:
		var root: Node = get_tree().current_scene
		if root:
			var found_ship: BaseShip = root.get_node_or_null("BaseShip") as BaseShip
			if found_ship:
				set_target_ship(found_ship)


func _set_mouse_filter_recursive(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_set_mouse_filter_recursive(child)


func set_as_local_player(ship: BaseShip) -> void:
	set_target_ship(ship)


func set_target_ship(ship: BaseShip) -> void:
	if target_ship and target_ship.health_changed.is_connected(_on_health_changed):
		target_ship.health_changed.disconnect(_on_health_changed)
	if target_ship and target_ship.weapon_fired.is_connected(_on_weapon_fired):
		target_ship.weapon_fired.disconnect(_on_weapon_fired)
	if target_ship and target_ship.damage_taken.is_connected(_on_damage_taken):
		target_ship.damage_taken.disconnect(_on_damage_taken)

	target_ship = ship
	if target_ship:
		target_ship.health_changed.connect(_on_health_changed)
		target_ship.weapon_fired.connect(_on_weapon_fired)
		target_ship.damage_taken.connect(_on_damage_taken)
		_on_health_changed(
			target_ship.current_hull,
			target_ship.max_hull,
			target_ship.current_shield,
			target_ship.max_shield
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
	if control_mode_label:
		if mouse_flight_enabled:
			control_mode_label.text = "CTRL: MOUSE FLIGHT [M]"
			control_mode_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
		else:
			control_mode_label.text = "CTRL: KEYBOARD [M]"
			control_mode_label.modulate = Color(0.6, 0.7, 0.8, 0.7)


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


func _process(_delta: float) -> void:
	if not target_ship or target_ship.is_queued_for_deletion():
		return

	var spd: float = target_ship.velocity.length()
	if is_instance_valid(speed_label):
		speed_label.text = "SPD: %3.0f m/s" % spd

	if is_instance_valid(boost_label):
		if target_ship.is_boosting:
			boost_label.text = "BOOST [ACTIVE]"
			boost_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
		else:
			boost_label.text = "BOOST [READY]"
			boost_label.modulate = Color(0.6, 0.7, 0.8, 0.7)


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

	var text: String = "=== DEATHMATCH ==="
	for peer_id_value: Variant in scores:
		var peer_id: int = int(peer_id_value)
		var stats: Dictionary = scores[peer_id_value] as Dictionary
		var k: int = int(stats.get("kills", 0))
		var d: int = int(stats.get("deaths", 0))
		var player_name: String = NetworkManager.get_player_name(peer_id)
		var label: String = "%s (%d)" % [player_name, peer_id]
		if multiplayer.has_multiplayer_peer() and peer_id == multiplayer.get_unique_id():
			label += " [YOU]"
		text += "\n%s — K: %d | D: %d" % [label, k, d]
	scoreboard_label.text = text