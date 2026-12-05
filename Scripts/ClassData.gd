class_name ClassData extends Resource

@export_category("Flavor_Intro")
@export var display_name: String = "McName Missing"
@export_multiline var description: String = "N/A"
@export var artwork_path: String = ""
@export var icon_path: String = ""

@export_category("Meta_Progression")
@export var fang_cost: int = 0

@export_category("Starters/Modifiers")
@export var starting_bundles: Array[PulpBundleData] = []
@export var start_speed: float = 0.3
@export var speed_upgrade_mod: float = 0.9
@export var start_upgrades: Dictionary = {}
@export var start_stats: Dictionary = {}
