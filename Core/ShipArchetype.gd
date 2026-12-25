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
var tier: int
var visual_variant_index: int
var ability_id: StringName
var ai_default_pool: bool
var lateral_grip_multiplier: float
var angular_response_multiplier: float
var acceleration_multiplier: float
var deceleration_multiplier: float
var reversal_resistance_multiplier: float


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
	p_max_missiles: int,
	p_tier: int = 1,
	p_visual_variant_index: int = 0,
	p_ability_id: StringName = &"none",
	p_ai_default_pool: bool = true,
	p_lateral_grip_multiplier: float = 1.0,
	p_angular_response_multiplier: float = 1.0,
	p_acceleration_multiplier: float = 1.0,
	p_deceleration_multiplier: float = 1.0,
	p_reversal_resistance_multiplier: float = 0.78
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
	tier = maxi(1, p_tier)
	visual_variant_index = maxi(0, p_visual_variant_index)
	ability_id = p_ability_id
	ai_default_pool = p_ai_default_pool
	lateral_grip_multiplier = maxf(0.1, p_lateral_grip_multiplier)
	angular_response_multiplier = maxf(0.1, p_angular_response_multiplier)
	acceleration_multiplier = maxf(0.1, p_acceleration_multiplier)
	deceleration_multiplier = maxf(0.1, p_deceleration_multiplier)
	reversal_resistance_multiplier = clampf(p_reversal_resistance_multiplier, 0.2, 1.0)
