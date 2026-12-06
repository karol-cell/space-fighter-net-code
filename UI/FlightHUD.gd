class_name FlightHUD
extends CanvasLayer

## Minimalist sci-fi flight HUD displaying crosshair, hitmarker, shield/hull bars,
## speed, boost status, and top-right K/D scoreboard.

@export var target_ship: BaseShip = null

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
	for child in node.get_children():
		_set_mouse_filter_recursive(child)


func set_as_local_player(ship: BaseShip) -> void:
	set_target_ship(ship)


func set_target_ship(ship: BaseShip) -> void:
	if target_ship and target_ship.health_changed.is_connected(_on_health_changed):
		target_ship.health_changed.disconnect(_on_health_changed)
	if target_ship and target_ship.weapon_fired.is_connected(_on_weapon_fired):
		target_ship.weapon_fired.disconnect(_on_weapon_fired)

	target_ship = ship
	if target_ship:
		target_ship.health_changed.connect(_on_health_changed)
		target_ship.weapon_fired.connect(_on_weapon_fired)
		_on_health_changed(target_ship.current_hull, target_ship.max_hull, target_ship.current_shield, target_ship.max_shield)


func update_control_mode(mouse_flight_enabled: bool) -> void:
	if control_mode_label:
		if mouse_flight_enabled:
			control_mode_label.text = "CTRL: MOUSE FLIGHT [M]"
			control_mode_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
		else:
			control_mode_label.text = "CTRL: KEYBOARD [M]"
			control_mode_label.modulate = Color(0.6, 0.7, 0.8, 0.7)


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
	for peer_id in scores:
		var stats: Dictionary = scores[peer_id]
		var k: int = stats.get("kills", 0)
		var d: int = stats.get("deaths", 0)
		var label: String = "Host (1)" if peer_id == 1 else "Player (%d)" % peer_id
		if multiplayer.has_multiplayer_peer() and peer_id == multiplayer.get_unique_id():
			label += " [YOU]"
		text += "\n%s — K: %d | D: %d" % [label, k, d]
	scoreboard_label.text = text
