class_name DrinkData
extends Resource

enum Rarity { COMMON, RARE, LEGENDARY, KEY_ITEM }

@export var id: StringName
@export var display_name: String
@export var rarity: Rarity = Rarity.COMMON
@export var generation: int = 1
@export var enabled: bool = true
@export var max_stacks: int = 5 # 1 for Rare/Legendary/Key
@export var base_cost: int = 6
@export var fangshi_cost: int = 25
@export_multiline var base_desc: String
@export_multiline var fangshi_desc: String
@export var oc_descs: Array[String] = ["", "", ""] # [OC1 $25, OC2 $50, OC3 $100]
@export var icon_path: String = ""
@export var badge_targets: Array[float] = [5.0, 5.0] # [Evo 1 target, Evo 2 target]
@export var badge_descs: Array[String] = ["", ""]     # [Evo 1 feat text, Evo 2 feat text]
