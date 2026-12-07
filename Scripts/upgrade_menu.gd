extends CanvasLayer

signal continue_to_next_garden
signal skip_garden_pressed

const MAX_BETS_PER_VISIT: int = 3
const DOUBLES_MAX_BETS_PER_VISIT: int = 3

const TIER_COLORS: Dictionary = {
	PulpBundleData.Tier.COMMON: Color("#b0b0b0"),
	PulpBundleData.Tier.RARE: Color.DODGER_BLUE,
	PulpBundleData.Tier.LEGENDARY: Color.GOLD,
	PulpBundleData.Tier.CURSE: Color("#ff4d4d"),
}

enum StandState { HIDDEN, REVEALED, CURSED, CLAIMED }
var _last_loot_history_size: int = -1
# === Exports ===
@export var mystery_question_icon: Texture2D
@export var ng_plus_data: MetaUpgradeData

# === Core State ===
var main_game: Node2D
var stand_state: StandState = StandState.HIDDEN
var current_bundle: PulpBundleData = null
var rolls_this_visit: int = 0
var claims_remaining_this_visit: int = 1
var bets_remaining_this_visit: int = MAX_BETS_PER_VISIT
var current_dice_guess: int = 1

var hovered_upgrade_key: String = ""
var hovered_pulp_bundle: PulpBundleData = null
var scalar_nodes: Dictionary = {}

# === Top-Level UI ===
@onready var top_tabs: TabContainer = $CenterContainer/PanelContainer/VBoxMain/TopTabs
@onready var description_panel = $PanelControl/DescriptionPanel
@onready var description_delay_timer: Timer = $DescriptionDelayTimer
@onready var juice_label: RichTextLabel = $BottomPanel/BottomRowHBox/JuiceLabel
@onready var next_garden_button: Button = $BottomPanel/BottomRowHBox/NextGardenButton
@onready var run_info_button: Button = $BottomPanel/BottomRowHBox/ButtonHbox/InformationButton

# === Stand Tab UI (adjust paths if your Stand tab child names differ) ===
@onready var core_row: Control = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/CoreCol
@onready var rotating_item_node = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/Middle/RouletteContainer/RotatingItemRow/RotatingItemNode
@onready var reroll_button: Button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/Middle/RouletteContainer/RotatingItemRow/VBoxContainer/RerollButton
@onready var reroll_cost_label: RichTextLabel = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/Middle/RouletteContainer/RotatingItemRow/VBoxContainer/RerollCostLabel
@onready var skip_garden_button: Button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/Middle/RouletteContainer/BnousButtonRow/SkipGardenButton
@onready var new_game_s_plus_button: Button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stand/PulpsicleStandMain/MainContainer/HBoxContainer/Middle/RouletteContainer/BnousButtonRow/NewGameSPlusButton

# === Stats Tab UI ===
@onready var stats_panel = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stats/StatsMain/StatsHBOX
@onready var side_stats_panel = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stats/StatsMain/MainRowHBOX/LevelUpStatsContainer/VBoxStats
@onready var pulp_loot_grid: GridContainer = $CenterContainer/PanelContainer/VBoxMain/TopTabs/Stats/StatsMain/MainRowHBOX/ScrollContainer/PulpLootGrid

# === Ticker Labels ===
@onready var headline_label_a: Label = $TickerPanel/TickerContainer/HeadlineStage/TopTickerLabelA
@onready var headline_label_b: Label = $TickerPanel/TickerContainer/HeadlineStage/TopTickerLabelB
@onready var stats_label_a: Label = $TickerPanel/TickerContainer/StatsStage/BottomTickerLabelA
@onready var stats_label_b: Label = $TickerPanel/TickerContainer/StatsStage/BottomTickerLabelB

# === Snake Eyes UI ===
@onready var snake_coin_wager_slider = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/SnakeCoinContainer/WagerInputRow2/SnakeCoinSlider
@onready var snake_coin_heads_button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/SnakeCoinContainer/WagerInputRow/CallHeadsButton
@onready var snake_coin_tails_button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/SnakeCoinContainer/WagerInputRow/CallTailsButton
@onready var dice_wager_slider = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/HouseSpecialContainer/HouseSpecialRow/HouseSpecialSlider
@onready var dice_roll_button = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/HouseSpecialContainer/GuessRow/RollDiceButton
@onready var dice_guess_label = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/HouseSpecialContainer/GuessRow/HBoxContainer/GuessLabel
@onready var dice_left_btn = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/HouseSpecialContainer/GuessRow/HBoxContainer/LeftArrowButton
@onready var dice_right_btn = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/RightColumn/HouseSpecialContainer/GuessRow/HBoxContainer/RightArrowButton

var die_faces: Array = [
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_1.png"),
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_2.png"),
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_3.png"),
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_4.png"),
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_5.png"),
	preload("res://Assets/PNGs/Dice/snake_dice_128_dice_6.png"),
]
# === FLAVOR TEXT ===
var headlines = [ # Add pools for defcon 1-5 with 5 being base
	"BREAKING: Local snake discovers 'left' turn, revolutionizes movement.",
	"The Pulp-sicle Stand reports record profits for the third garden in a row.",
	"OP-ED: Are 'Extra Lives' making our snakes soft? Overpaid blogger says so...",
	"Weather forecast: Partly cloudy with a 30% chance of Ghost Peppers.",
	"Anarchists claim responsibility for latest rock slide in Garden 6.",
	"The Snake Cup was claimed last night by the Cincinatti Slith marking back-to-back SnakeBall championships.",
	"Rock Market futures slip on shaky jobs report. Plum Block collapse may have ripple effects. More next...",
	"Oil at an all time low, AI scams are better than Snake Oil; new study shows.",
	"Garden 7 under construction still, do not, I repeat, do NOT go in there!",
	"Loading Round 2...It's not round 2 Larry, we use GARDENS, GARDENS, got it?!",
	"Gimme, Gimme, Gimme a man after Slithnight, why'd somebody let me go and type for so long.",
	"Loading Round 1...I mean...Garden 1...I mean...Wait what garden are they on Larry?!",
	"Glutton breaks newest patch with latest ECON updates. BUY ORANGE STOCK NOW!",
	"SBC: Pulp inflation hits 3-year low. AI analysts blame Juice being too lucrative.",
	"Chef upgrade button mental stability update: touch starvation is making me crack...",
	"SnakeCoin hits all-time low, bagholders say HODL. AI says get out before the subpoena",
	"New patch takes out old meta. Players furious. Developer says, \"bite me\"",
	"Statistics show lucky players are currently online! So watch out, they may out roll you",
	"EsoSoft shifts primary focus to B2B cloud-based solutions. Investors cheer, gamers fear...",
	"Research confirms, easter egg clue one is in the fang fund...you didn't see anything, get your stats up",
	"OMG look at these trash stats Larry! Bahahaha can you believe they're even still alive?!",
	"Snake bites own tail, judge's decision could set a new precedent for autotomy law for decades to come",
	"Study finds upgrades do very little. Developer considering further constriction...",
	"How many apples does it take to feed a snake? Put your guess in the comments below and don't forget to LIKE and SUBSCRIBE!",
	"Snake McDoogle has passed away at 95 weeks of age. He was a good one, but...oh...nvm he's still good. BUY SOMETHING!",
	"Awh man! I ran out of tokens again!",
	"Fourteen women were massacred in Tier 9 last night. Their stories, after a word from our sponsors: Raid Shadow Legends!",
	"You're that lazy? You'd rather be reading this than playing the game?! Yeah I would as well, honestly. I'm wiped.",
	"National Translator goes missing abroad. Bad travel directions seem to have landed him 4000 km off-course. If you have any information on the matter. Don't report it, I owe him $17.",
	"What sports do we even play?",
	"It's as if a gold printer is in your hands! It's right there! Get all of your Juice Boxes graded and the 10s will go for THOUSANDS! Just don't ask about the criteria..."
]
## Pulp Container Stuff
const PULP_TIER_BORDERS: Dictionary = {
	PulpBundleData.Tier.COMMON: Color("#b0b0b0"),
	PulpBundleData.Tier.RARE: Color("#4da6ff"),
	PulpBundleData.Tier.LEGENDARY: Color("#ffd700"),
	PulpBundleData.Tier.CURSE: Color("#ff4d4d"),
}

var juice_spent_this_visit: int = 0


func _ready() -> void:
	await get_tree().process_frame
	description_panel.hide()

func initialize(p_main_game):
	# When the menu first loads, we find and connect everything once.
	self.main_game = p_main_game
	_build_scalar_dictionary()
	_connect_all_signals()

func _process(delta: float) -> void:
	if not visible:
		return
	_scroll_ticker(headline_label_a, headline_label_b, headlines, 50.0, delta)
	_scroll_ticker(stats_label_a, stats_label_b, [], 80.0, delta)

func _build_scalar_dictionary() -> void:
	scalar_nodes.clear()
	var all_keys: Array[String] = []
	all_keys.append_array(GameManager.CORE_SCALARS)
	all_keys.append_array(GameManager.PREMIUM_SCALARS)

	for key in all_keys:
		var node_name := key.replace(" ", "").replace("'", "").replace("-", "").to_pascal_case() + "Node"
		var node := find_child(node_name, true, false)
		if is_instance_valid(node):
			scalar_nodes[key] = node
		else:
			push_warning("UpgradeMenu: Could not find scalar node '%s' for '%s'" % [node_name, key])

func _connect_all_signals() -> void:
	top_tabs.tab_selected.connect(_on_tab_selected)
	next_garden_button.pressed.connect(func(): 
		if juice_spent_this_visit == 0:
			GameManager.consecutive_no_spend_visits += 1
		else:
			GameManager.consecutive_no_spend_visits = 0
		continue_to_next_garden.emit()
	)
	skip_garden_button.pressed.connect(func(): skip_garden_pressed.emit())
	new_game_s_plus_button.pressed.connect(func(): GameManager.start_new_game_s_plus())
	description_delay_timer.timeout.connect(_on_description_delay_timer_timeout)
	run_info_button.pressed.connect(_on_run_info_pressed)
	
	reroll_button.pressed.connect(_on_reroll_button_pressed)
	rotating_item_node.pressed.connect(_on_rotating_item_pressed)
	rotating_item_node.mouse_entered.connect(_on_any_node_mouse_entered.bind("rotating_item"))
	rotating_item_node.mouse_exited.connect(_on_any_node_mouse_exited)

	new_game_s_plus_button.mouse_entered.connect(_on_any_node_mouse_entered.bind("ng_plus"))
	new_game_s_plus_button.mouse_exited.connect(_on_any_node_mouse_exited)

	for key in scalar_nodes:
		var node = scalar_nodes[key]
		node.pressed.connect(_on_scalar_node_pressed.bind(key))
		node.mouse_entered.connect(_on_any_node_mouse_entered.bind(key))
		node.mouse_exited.connect(_on_any_node_mouse_exited)

	snake_coin_wager_slider.value_changed.connect(_on_snake_coin_slider_changed)
	snake_coin_heads_button.pressed.connect(_on_snake_coin_flip_pressed.bind("Heads"))
	snake_coin_tails_button.pressed.connect(_on_snake_coin_flip_pressed.bind("Tails"))
	dice_wager_slider.value_changed.connect(_on_dice_slider_changed)
	dice_roll_button.pressed.connect(_on_roll_dice_button_pressed)
	dice_left_btn.pressed.connect(_on_dice_arrow_pressed.bind(-1))
	dice_right_btn.pressed.connect(_on_dice_arrow_pressed.bind(1))
	GameManager.set_awakened.connect(_on_set_awakened)

# === OPEN / REFRESH ===
func open_shop() -> void:
	current_bundle = null
	stand_state = StandState.HIDDEN
	rolls_this_visit = 0
	claims_remaining_this_visit = GameManager.get_claims_per_visit()
	top_tabs.current_tab = 0
	_last_loot_history_size = -1
	main_game._calculate_passive_gps()
	juice_spent_this_visit = 0
	bets_remaining_this_visit = (DOUBLES_MAX_BETS_PER_VISIT if GameManager.chosen_class == "Doubles" else MAX_BETS_PER_VISIT) + GameManager.bundle_extra_bets_per_visit
	visible = true
	start_tickers()
	update_all_displays()

func update_all_displays() -> void:
	juice_label.text = "%d L" % GameManager.juice

	# Hide Snake Eyes tab if class disables gambling
	for i in range(top_tabs.get_tab_count()):
		var title := top_tabs.get_tab_title(i)
		top_tabs.set_tab_hidden(i, title == "Snake Eyes" and GameManager.gambling_disabled)

	# Hide Core 4 row on Larry, keep 3 Premiums visible for everyone
	if is_instance_valid(core_row):
		core_row.visible = not GameManager.is_larry_class()

	for key in scalar_nodes:
		var node = scalar_nodes[key]
		var lvl := GameManager.get_upgrade_level_from_key(key)
		var max_lvl := GameManager.get_upgrade_max_level(key)
		var is_premium = key in GameManager.PREMIUM_SCALARS
		var main_col := Color("a3d5ff") if is_premium else Color("7ED321")
		var accent_col := Color.GOLD if is_premium else Color("F5A623")
		var style_key := "Frosty" if is_premium else "Default"
		node.update_display(key, lvl, max_lvl, true, main_col, accent_col, style_key)

	update_rotating_item_display()
	update_stats_tab()
	update_snake_eyes_tab()
	skip_garden_button.visible = (GameManager.fast_track_unlocked and GameManager.current_garden < GameManager.CAMPAIGN_LENGTH - 1)
	new_game_s_plus_button.visible = (GameManager.current_garden == 3 and not GameManager.new_game_s_plus_active)

# === STAND ROULETTE ===
func _get_current_reroll_cost() -> int:
	if GameManager.free_next_roll_charges > 0:
		return 0
	var free_rolls := GameManager.get_free_rerolls_per_visit()
	if GameManager.is_set_awakened(PulpBundleData.BundleBranch.WINDOW_SHOPPER):
		free_rolls += 1
	if rolls_this_visit < free_rolls:
		return 0
	var k: int = (rolls_this_visit - free_rolls) + 1 # 1, 2, 3, 4, 5...
	return (k * (k + 1)) / 2                     	# 1, 3, 6, 10, 15, 21...

func update_rotating_item_display() -> void:
	var next_cost := _get_current_reroll_cost()
	var cost_text := "FREE" if next_cost == 0 else "%d L" % next_cost
	var claims_suffix := "\n(%d picks)" % claims_remaining_this_visit if claims_remaining_this_visit > 1 else ""

	match stand_state:
		StandState.HIDDEN:
			rotating_item_node.disabled = true
			rotating_item_node.modulate = Color.WHITE
			rotating_item_node.display_pulp_item(mystery_question_icon, Color("a3d5ff"), Color.WHITE, "Frosty")
			reroll_cost_label.text = "%s%s" % [cost_text, claims_suffix]
			reroll_button.disabled = claims_remaining_this_visit <= 0 or GameManager.juice < next_cost

		StandState.REVEALED:
			var tier_color: Color = TIER_COLORS.get(current_bundle.tier, Color.GRAY)
			rotating_item_node.disabled = false
			rotating_item_node.modulate = Color.WHITE
			rotating_item_node.display_pulp_item(current_bundle.icon, tier_color, tier_color, "Frosty")
			reroll_cost_label.text = "%s%s" % [cost_text, claims_suffix]
			reroll_button.disabled = GameManager.juice < next_cost

		StandState.CURSED:
			var curse_color: Color = TIER_COLORS[PulpBundleData.Tier.CURSE]
			rotating_item_node.disabled = true
			rotating_item_node.modulate = Color.WHITE
			rotating_item_node.display_pulp_item(current_bundle.icon, curse_color, curse_color, "Frosty")
			reroll_cost_label.text = "Rerolls:\nLOCKED!"
			reroll_button.disabled = true

		StandState.CLAIMED:
			rotating_item_node.disabled = true
			rotating_item_node.modulate = Color.GRAY
			if claims_remaining_this_visit <= 0:
				reroll_cost_label.text = "CLAIMED"
				reroll_button.disabled = true
			else:
				reroll_cost_label.text = "%s\n(%d left)" % [cost_text, claims_remaining_this_visit]
				reroll_button.disabled = GameManager.juice < next_cost

func _on_reroll_button_pressed() -> void:
	if stand_state == StandState.CURSED or claims_remaining_this_visit <= 0:
		return
	var cost := _get_current_reroll_cost()
	if cost > 0 and GameManager.juice < cost:
		return
	var exclude_id: StringName = current_bundle.id if current_bundle != null else &""
	_do_roll(exclude_id, cost)

func _on_rotating_item_pressed() -> void:
	if stand_state == StandState.REVEALED and current_bundle != null and claims_remaining_this_visit > 0:
		var claimed := current_bundle
		claims_remaining_this_visit -= 1
		# If you just claimed Options mid-visit, immediately unlock that bonus pick this stop!
		if claimed.extra_claims_per_visit > 0:
			claims_remaining_this_visit += claimed.extra_claims_per_visit
		stand_state = StandState.CLAIMED
		_apply_bundle(claimed)
		update_all_displays()
		if hovered_upgrade_key == "rotating_item":
			_on_description_delay_timer_timeout()

func _do_roll(exclude_id: StringName = &"", cost: int = 0) -> void:
	var rolled = GameManager.stand_pool.roll_bundle(GameManager, exclude_id)
	if rolled == null:
		push_warning("UpgradeMenu: No eligible PulpBundleData found in pool.")
		return

	if GameManager.free_next_roll_charges > 0:
		GameManager.free_next_roll_charges -= 1
	else:
		if cost > 0 and not GameManager.spend_juice(cost):
			return
		rolls_this_visit += 1
		juice_spent_this_visit += cost
	GameManager.total_rerolls_this_run += 1

	current_bundle = rolled

	if current_bundle.tier == PulpBundleData.Tier.CURSE:
		stand_state = StandState.CURSED
		_apply_bundle(current_bundle)
	else:
		stand_state = StandState.REVEALED

	update_all_displays()
	if hovered_upgrade_key == "rotating_item":
		description_delay_timer.stop()
		_on_description_delay_timer_timeout()

func _apply_bundle(bundle: PulpBundleData) -> void:
	if bundle.special_effect == PulpBundleData.SpecialEffect.GO_BACK_GARDEN:
		reroll_button.disabled = true
	GameManager.apply_bundle_immediately(bundle)
	main_game._calculate_passive_gps()

# === SCALAR PURCHASES & TOOLTIPS ===
func _on_scalar_node_pressed(upgrade_key: String) -> void:
	main_game.handle_upgrade_purchase(upgrade_key)

func _on_any_node_mouse_entered(key: String) -> void:
	hovered_upgrade_key = key
	hovered_pulp_bundle = null
	description_delay_timer.start()

func _on_any_node_mouse_exited() -> void:
	description_delay_timer.stop()
	description_panel.visible = false
	hovered_upgrade_key = ""
	hovered_pulp_bundle = null

func _on_pulp_loot_mouse_entered(bundle: PulpBundleData) -> void:
	hovered_upgrade_key = ""
	hovered_pulp_bundle = bundle
	description_delay_timer.start()

func _on_description_delay_timer_timeout() -> void:
	if hovered_pulp_bundle != null:
		var count: int = GameManager.claimed_pulp_bundles.get(hovered_pulp_bundle.id, 1)
		var status := "Owned (x%d)" % count if count > 1 else "Owned"
		description_panel.show_pulp_bundle(hovered_pulp_bundle, status)
	elif hovered_upgrade_key == "rotating_item":
		match stand_state:
			StandState.HIDDEN:
				var c := _get_current_reroll_cost()
				var label := "FREE" if c == 0 else "%d L" % c
				description_panel.show_custom_info("Mystery Bundle", "Roll for a Common, Rare, or Legendary bundle.", label, Color("a3d5ff"), mystery_question_icon)
			StandState.REVEALED:
				description_panel.show_pulp_bundle(current_bundle, "FREE — Click to Claim")
			StandState.CURSED:
				description_panel.show_pulp_bundle(current_bundle, "CURSED — Reroll Locked")
			StandState.CLAIMED:
				if current_bundle != null:
					description_panel.show_pulp_bundle(current_bundle, "CLAIMED")
				else:
					return
	elif hovered_upgrade_key == "ng_plus":
		description_panel.show_info(ng_plus_data, 0, 0, "L")
	elif hovered_upgrade_key != "":
		var rules = GameManager.get_upgrade_rules(hovered_upgrade_key)
		if rules == null:
			rules = GameManager.meta_upgrades.get(hovered_upgrade_key)
		if rules == null:
			return
		var cost := GameManager.calculate_upgrade_cost(hovered_upgrade_key)
		var lvl := GameManager.get_upgrade_level_from_key(hovered_upgrade_key)
		description_panel.show_info(rules, lvl, cost, "L")
	else:
		return

	var viewport_size := get_viewport().get_visible_rect().size
	var mouse_pos := get_viewport().get_mouse_position()
	description_panel.position.x = mouse_pos.x + 32 if mouse_pos.x < viewport_size.x / 2.0 else mouse_pos.x - description_panel.size.x - 32
	description_panel.position.y = mouse_pos.y - 64 if mouse_pos.y < viewport_size.y / 2.0 else mouse_pos.y - description_panel.size.y
	description_panel.visible = true

# === STATS TAB & LOOT GRID ===
func update_stats_tab() -> void:
	if is_instance_valid(stats_panel):
		stats_panel.get_node("ClassLabel").text = "Class: " + GameManager.chosen_class.capitalize()
		stats_panel.get_node("DifficultyLabel").text = "Difficulty: " + GameManager.chosen_difficulty.capitalize()
		stats_panel.get_node("GardenNumberLabel").text = "Garden %d / %d" % [GameManager.current_garden, GameManager.CAMPAIGN_LENGTH]

	if is_instance_valid(side_stats_panel):
		side_stats_panel.get_node("FruitRewardStatsLabel").text = "Growth/fruit: %d" % main_game.get_effective_fruit_reward()
		side_stats_panel.get_node("MaxFruitsStatsLabel").text = "Max Fruits: %d" % main_game.get_effective_max_fruits()
		side_stats_panel.get_node("GridSizeStatsLabel").text = "%d x %d tiles" % [main_game.grid_width, main_game.grid_height]
		side_stats_panel.get_node("TotalFruitsStatsLabel").text = "Fruits eaten: %d" % GameManager.fruits_eaten_this_run
		side_stats_panel.get_node("TotalJuiceStatsLabel").text = "Total Juice: %d L" % GameManager.total_juice_earned_this_run
		var pulp_stat = side_stats_panel.get_node_or_null("TotalPulpStatsLabel")
		if is_instance_valid(pulp_stat):
			pulp_stat.text = "Passive GPS: %.1f" % GameManager.passive_gps
		side_stats_panel.get_node("NextGardenGoalLabel").text = "Next Garden Goal: %d" % GameManager.get_effective_garden_goal(mini(GameManager.current_garden + 1, GameManager.CAMPAIGN_LENGTH))

	_refresh_pulp_loot_grid()



func _refresh_pulp_loot_grid() -> void:
	if not is_instance_valid(pulp_loot_grid):
		return
	if GameManager.pulp_bundle_history.size() == _last_loot_history_size:
		return
	_last_loot_history_size = GameManager.pulp_bundle_history.size()

	for child in pulp_loot_grid.get_children():
		pulp_loot_grid.remove_child(child)
		child.queue_free()

	var seen_ids: Dictionary = {}
	for bundle: PulpBundleData in GameManager.pulp_bundle_history:
		if seen_ids.has(bundle.id):
			continue
		seen_ids[bundle.id] = true
		var count: int = GameManager.claimed_pulp_bundles.get(bundle.id, 1)
		pulp_loot_grid.add_child(_create_pulp_loot_tile(bundle, count))



func _create_pulp_loot_tile(bundle: PulpBundleData, count: int) -> PanelContainer:
	var tile := PanelContainer.new()
	tile.custom_minimum_size = Vector2(56, 56)
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_entered.connect(_on_pulp_loot_mouse_entered.bind(bundle))
	tile.mouse_exited.connect(_on_any_node_mouse_exited)

	var style := StyleBoxFlat.new()
	style.bg_color = Color("#1e1e1e")
	style.border_color = TIER_COLORS.get(bundle.tier, Color.WHITE)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(4)
	tile.add_theme_stylebox_override("panel", style)

	var tex := TextureRect.new()
	tex.texture = bundle.icon
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(tex)

	if count > 1:
		var badge := Label.new()
		badge.text = "x%d" % count
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		badge.add_theme_font_size_override("font_size", 12)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(badge)

	return tile

# === SNAKE EYES ===
func update_snake_eyes_tab() -> void:
	var min_w := _get_min_wager()
	snake_coin_wager_slider.min_value = min_w
	snake_coin_wager_slider.max_value = GameManager.juice
	snake_coin_wager_slider.value = min_w
	dice_wager_slider.min_value = min_w
	dice_wager_slider.max_value = GameManager.juice
	dice_wager_slider.value = min_w

	var no_bets := bets_remaining_this_visit <= 0
	set_gambling_ui_disabled(no_bets)
	var suffix := "(%d left)" % bets_remaining_this_visit if not no_bets else "(No bets left)"
	snake_coin_heads_button.text = "Call Heads\n%s" % suffix
	snake_coin_tails_button.text = "Call Tails\n%s" % suffix
	dice_roll_button.text = "Roll for Glory!\n%s" % suffix

	main_game.update_ability_hotbar()
	juice_label.text = "%d L" % GameManager.juice

func _on_snake_coin_slider_changed(value: float) -> void:
	var wager := floori(value)
	snake_coin_heads_button.text = "Call Heads\n(%d L)" % wager
	snake_coin_tails_button.text = "Call Tails\n(%d L)" % wager

func _on_dice_slider_changed(value: float) -> void:
	dice_roll_button.text = "Roll for Glory!!\n(%d L)" % floori(value)

func _on_dice_arrow_pressed(direction: int) -> void:
	current_dice_guess = wrapi(current_dice_guess + direction, 1, 7)
	dice_guess_label.text = str(current_dice_guess)

func set_gambling_ui_disabled(is_disabled: bool) -> void:
	snake_coin_heads_button.disabled = is_disabled
	snake_coin_tails_button.disabled = is_disabled
	dice_roll_button.disabled = is_disabled

func _on_snake_coin_flip_pressed(player_choice: String) -> void:
	var wager := floori(snake_coin_wager_slider.value)
	if bets_remaining_this_visit <= 0 or wager < _get_min_wager() or wager > GameManager.juice:
		return

	bets_remaining_this_visit -= 1
	set_gambling_ui_disabled(true)
	GameManager.spend_juice(wager)
	juice_label.text = "%d L" % GameManager.juice
	
	juice_spent_this_visit += wager
	GameManager.bets_placed_this_run += 1
	if GameManager.fruit_per_bet_placed_unlocked:
		GameManager.bundle_max_fruits_bonus += 1

	var outcome := "Heads" if randf() < GameManager.get_heads_chance() else "Tails"
	var coin = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/PanelContainer/CoinContainerControl
	var coin_sprite = coin.get_node("CoinSprite")
	var head_tex = preload("res://Assets/PNGs/GambleSprites/snake_poker_chip_heads - Copy.png")
	var tails_tex = preload("res://Assets/PNGs/GambleSprites/snake_poker_chip_tails.png")
	coin.visible = true
	for i in range(10):
		coin_sprite.texture = head_tex if randi() % 2 == 0 else tails_tex
		await get_tree().create_timer(0.02).timeout

	coin_sprite.texture = head_tex if outcome == "Heads" else tails_tex
	var tween := create_tween()
	tween.tween_property(coin, "scale", Vector2(1.5, 0.1), 0.2)
	tween.tween_property(coin, "scale", Vector2.ONE, 0.2)
	await tween.finished

	if player_choice == outcome:
		if GameManager.current_garden == 2 and not GameManager.ascension_steps_completed.has("garden_2"):
			GameManager.ascension_steps_completed["garden_2"] = true
			main_game._apply_easter_egg_boon(2)
		var payout: int = roundi(wager * (2.5 if GameManager.is_set_awakened(PulpBundleData.BundleBranch.HIGH_ROLLER) else 2.0))
		GameManager.add_juice(payout)
		if GameManager.passive_income_unlocked:
			GameManager.fruit_reward += 1
		GameManager.correct_bets_this_run += 1
		if GameManager.natural_talent_unlocked:
			GameManager.add_upgrade_level(GameManager.CORE_SCALARS.pick_random(), 1)
		await play_result_animation(true, "Cash in!\n+%d L" % (payout))
	else:
		await play_result_animation(false, "Better luck next time!\n-%d L" % wager)

	coin.visible = false
	update_all_displays()
	main_game.update_hud()

func _on_roll_dice_button_pressed() -> void:
	var wager := floori(dice_wager_slider.value)
	if bets_remaining_this_visit <= 0 or wager < _get_min_wager() or wager > GameManager.juice:
		return
	bets_remaining_this_visit -= 1
	set_gambling_ui_disabled(true)
	GameManager.spend_juice(wager)
	juice_spent_this_visit += wager
	GameManager.bets_placed_this_run += 1
	if GameManager.fruit_per_bet_placed_unlocked:
		GameManager.bundle_max_fruits_bonus += 1
	juice_label.text = "%d L" % GameManager.juice

	var die_sprite = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/PanelContainer/DieContainerControl/DieSprite
	die_sprite.visible = true
	for i in range(10):
		die_sprite.texture = die_faces.pick_random()
		await get_tree().create_timer(0.05).timeout

	var outcome: int
	if GameManager.is_tier_active(-3):
		outcome = 2
	elif GameManager.loaded_die_unlocked:
		outcome = [2, 4, 6].pick_random()
	else:
		outcome = randi() % 6 + 1
	die_sprite.texture = die_faces[outcome - 1]

	if current_dice_guess == outcome:
		if GameManager.current_garden == 6 and not GameManager.ascension_steps_completed.has("garden_6"):
			GameManager.ascension_steps_completed["garden_6"] = true
			main_game._apply_easter_egg_boon(6)
		GameManager.add_juice(wager * 6)
		if GameManager.passive_income_unlocked:
			GameManager.fruit_reward += 1
		GameManager.correct_bets_this_run += 1
		if GameManager.natural_talent_unlocked:
			GameManager.add_upgrade_level(GameManager.CORE_SCALARS.pick_random(), 1)
		await play_result_animation(true, "YOU CALLED IT!\n+%d L" % (wager * 6))
	else:
		await play_result_animation(false, "Next time, sorry!\n-%d L" % wager)

	die_sprite.visible = false
	update_all_displays()
	main_game.update_hud()

func play_result_animation(is_win: bool, custom_message: String = "") -> void:
	var result_label = $CenterContainer/PanelContainer/VBoxMain/TopTabs/SnakeEyes/MainContent/PanelContainer/ResultControl/ResultLabel
	result_label.modulate = Color.GOLD if is_win else Color.GRAY
	result_label.text = custom_message if custom_message != "" else ("WIN!" if is_win else "The House Wins.")
	result_label.pivot_offset = result_label.size / 2.0
	result_label.scale = Vector2.ZERO
	result_label.visible = true

	var tween := create_tween()
	tween.tween_property(result_label, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(result_label, "modulate:a", 0.0, 0.5).set_delay(0.8)
	await tween.finished
	await get_tree().create_timer(0.25).timeout
	result_label.visible = false

# === TICKERS ===
func start_tickers() -> void:
	_setup_ticker(headline_label_a, headline_label_b, headlines)
	_setup_ticker(stats_label_a, stats_label_b, [])

func _setup_ticker(label_a: Label, label_b: Label, text_pool: Array) -> void:
	label_a.text = _get_new_ticker_text(text_pool)
	label_b.text = _get_new_ticker_text(text_pool)
	label_a.position.x = 0
	label_b.position.x = label_a.get_minimum_size().x

func _scroll_ticker(label_a: Label, label_b: Label, text_pool: Array, speed: float, delta: float) -> void:
	label_a.position.x -= speed * delta
	label_b.position.x -= speed * delta
	if label_a.position.x < -label_a.get_minimum_size().x:
		label_a.text = _get_new_ticker_text(text_pool)
		label_a.position.x = label_b.position.x + label_b.get_minimum_size().x
	if label_b.position.x < -label_b.get_minimum_size().x:
		label_b.text = _get_new_ticker_text(text_pool)
		label_b.position.x = label_a.position.x + label_a.get_minimum_size().x

func _get_new_ticker_text(text_pool: Array) -> String:
	if text_pool.is_empty():
		var stats := [
			"JUICE: %d L" % GameManager.juice,
			"LENGTH: %d" % main_game.get_current_score(),
			"EXTRA LIVES: %d" % GameManager.extra_lives,
			"MAX COMBO: x%d" % main_game.get_max_combo(),
			"PASSIVE GPS: %.1f" % GameManager.passive_gps,
			"GARDEN %d / 12: %s" % [GameManager.current_garden, GameManager.garden_data[GameManager.current_garden]["name"]],
			"FRUIT REWARD: %d" % main_game.get_effective_fruit_reward(),
			"MAX FRUITS: %d" % main_game.get_effective_max_fruits(),
			"NEXT GARDEN ROCKS: %d" % GameManager.garden_data[mini(9, GameManager.current_garden + 1)]["obstacle_count"],
		]
		stats.shuffle()
		return "  •••  ".join(stats)
	return text_pool.pick_random()


func _on_tab_selected(tab_index: int) -> void:
	match top_tabs.get_tab_title(tab_index):
		"Stats":
			update_stats_tab()
		"Snake Eyes":
			update_snake_eyes_tab()


func _get_min_wager() -> int:
	if GameManager.juice <= 0:
		return 0
	if GameManager.min_wager_ratio <= 0.0:
		return 1
	return clampi(ceili(GameManager.juice * GameManager.min_wager_ratio), 1, GameManager.juice)

func _on_set_awakened(_branch: int, title: String, description: String) -> void:
	_show_awakening_banner("%s\n%s" % [title, description])

func _show_awakening_banner(message: String) -> void:
	var banner := get_node_or_null("AwakeningBanner") as Label
	if banner == null:
		banner = Label.new()
		banner.name = "AwakeningBanner"
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		banner.custom_minimum_size = Vector2(720, 140)
		banner.add_theme_font_size_override("font_size", 32)
		banner.add_theme_color_override("font_color", Color.GOLD)
		banner.add_theme_color_override("font_outline_color", Color.BLACK)
		banner.add_theme_constant_override("outline_size", 10)
		add_child(banner)

	banner.text = message
	banner.visible = true
	banner.modulate = Color.WHITE
	await get_tree().process_frame
	banner.pivot_offset = banner.size / 2.0
	banner.scale = Vector2.ZERO

	var tween := create_tween()
	tween.tween_property(banner, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(banner, "modulate:a", 0.0, 0.6).set_delay(1.8)
	await tween.finished
	banner.visible = false

func _on_run_info_pressed():
	main_game.get_node("UI/RunInfoOverlay").open_overlay(main_game)
