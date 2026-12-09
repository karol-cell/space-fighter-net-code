class_name ShipArchetype
extends RefCounted

var display_name: String
var role_description: String
var agility_rating: int
var speed_rating: int
var durability_rating: int
var turn_multiplier: float
var speed_multiplier: float
var max_hull: float
var max_shield: float
var max_missiles: int


func _init(
	p_display_name: String,
	p_role_description: String,
	p_agility_rating: int,
	p_speed_rating: int,
	p_durability_rating: int,
	p_turn_multiplier: float,
	p_speed_multiplier: float,
	p_max_hull: float,
	p_max_shield: float,
	p_max_missiles: int
) -> void:
	display_name = p_display_name
	role_description = p_role_description
	agility_rating = p_agility_rating
	speed_rating = p_speed_rating
	durability_rating = p_durability_rating
	turn_multiplier = p_turn_multiplier
	speed_multiplier = p_speed_multiplier
	max_hull = p_max_hull
	max_shield = p_max_shield
	max_missiles = p_max_missiles
