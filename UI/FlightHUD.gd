class_name FlightHUD
extends CanvasLayer

## Minimalist sci-fi flight HUD displaying crosshair, hitmarker, shield/hull bars,
## speed, and boost status. Modularly connects to any target BaseShip.

@export var target_ship: BaseShip = null

@onready var shield_progress: TextureProgressBar = $MarginContainer/VBoxContainer/Bars/ShieldBar
@onready var hull_progress: TextureProgressBar = $MarginContainer/VBoxContainer/Bars/HullBar
@onready var shield_label: Label = $MarginContainer/VBoxContainer/Bars/ShieldBar/ShieldLabel
@onready var hull_label: Label = $MarginContainer/VBoxContainer/Bars/HullBar/HullLabel
@onready var speed_label: Label = $MarginContainer/VBoxContainer/Info/SpeedLabel
@onready var boost_label: Label = $MarginContainer/VBoxContainer/Info/BoostLabel
@onready var crosshair: Control = $CrosshairCenter/Crosshair
@onready var hitmarker: Control = $CrosshairCenter/Hitmarker


func _ready() -> void:
	hitmarker.modulate.a = 0.0
	if target_ship:
		set_target_ship(target_ship)
	else:
		# Auto-find local ship in parent scene if not assigned
		var root: Node = get_tree().current_scene
		if root:
			var found_ship: BaseShip = root.get_node_or_null("BaseShip") as BaseShip
			if found_ship:
				set_target_ship(found_ship)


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


func _process(delta: float) -> void:
	if not target_ship or target_ship.is_queued_for_deletion():
		return

	var spd: float = target_ship.velocity.length()
	speed_label.text = "SPD: %3.0f m/s" % spd

	if target_ship.is_boosting:
		boost_label.text = "BOOST [ACTIVE]"
		boost_label.modulate = Color(0.2, 0.9, 1.0, 1.0)
	else:
		boost_label.text = "BOOST [READY]"
		boost_label.modulate = Color(0.6, 0.7, 0.8, 0.7)


func _on_health_changed(hull: float, max_h: float, shield: float, max_s: float) -> void:
	shield_progress.max_value = max_s
	shield_progress.value = shield
	shield_label.text = "SHD: %3.0f / %3.0f" % [shield, max_s]

	hull_progress.max_value = max_h
	hull_progress.value = hull
	hull_label.text = "HUL: %3.0f / %3.0f" % [hull, max_h]


func _on_weapon_fired(_hit_point: Vector3, hit_success: bool) -> void:
	if hit_success:
		hitmarker.modulate.a = 1.0
		var tween: Tween = create_tween()
		tween.tween_property(hitmarker, "modulate:a", 0.0, 0.12)
