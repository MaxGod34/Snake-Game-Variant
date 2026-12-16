class_name DrinkSlot
extends RefCounted

var data: DrinkData
var stacks: int = 1
var oc_level: int = 0 # 0 = Base, 1 = OC1 ($25), 2 = OC2 ($50), 3 = OC3 ($100)
var is_overclocked: bool:
	get: return oc_level > 0
var tracked_value: float = 0.0 # Drives live HUD badges (+29 Base, X2.5, etc.)
var badge_progress: float = 0.0

func get_sell_value() -> int:
	if is_overclocked:
		match data.rarity:
			DrinkData.Rarity.COMMON: return 5 * stacks
			DrinkData.Rarity.RARE: return 10
			DrinkData.Rarity.LEGENDARY: return 20
	return maxi(1, int(floor(data.base_cost * 0.5)) * stacks)

func get_badge_text() -> String:
	# Override or branch by data.id for "+29", "X2.5", "x3", etc.
	return ""
