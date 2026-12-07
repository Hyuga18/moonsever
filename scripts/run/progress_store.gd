class_name ProgressStore
extends RefCounted

const CONFIG_PATH: String = "user://progress.cfg"
const _MAX_PROGRESS_BYTES: int = 16384
const MAX_UPGRADE_RANK: int = 5
const COOK_MEAL_COST: int = 15
const COOK_MEAL_HP_BONUS: float = 25.0
const STYLE_UNLOCK_COST: int = 35
const CHARM_UNLOCK_COST: int = 40

const UPGRADE_CATALOG: Dictionary = {
	&"hp": {
		"title": "Hearth Vitality",
		"summary": "+15 permanent max HP per rank.",
		"base_cost": 25,
		"required_survivor": &"",
	},
	&"spirit": {
		"title": "Moon Well",
		"summary": "+15 permanent max Spirit per rank.",
		"base_cost": 25,
		"required_survivor": &"",
	},
	&"blade": {
		"title": "Tsukikage Temper",
		"summary": "+8% permanent blade and Form damage per rank.",
		"base_cost": 35,
		"required_survivor": &"blacksmith",
	},
	&"oil": {
		"title": "Cedar Oil Flask",
		"summary": "+20 max lantern oil and 8% slower burn per rank.",
		"base_cost": 30,
		"required_survivor": &"herbalist",
	},
	&"realm": {
		"title": "Lightkeeper Seal",
		"summary": "+12% permanent Realm meter gain per rank.",
		"base_cost": 40,
		"required_survivor": &"old_lightkeeper",
	},
}

const UNLOCKABLE_STYLES: Array[Dictionary] = [
	{"id": &"storm", "title": "Storm Style", "summary": "Adds Storm (interrupt & tornado) to the Style drop pool."},
	{"id": &"frost", "title": "Frost Style", "summary": "Adds Frost (slow & ice wall) to the Style drop pool."},
	{"id": &"stone", "title": "Stone Style", "summary": "Adds Stone (boulder & quake) to the Style drop pool."},
]

const CHARM_CATALOG: Array[Dictionary] = [
	{"id": &"ember_charm", "title": "Watch-Fire Charm", "summary": "+15% Embers earned from every night."},
	{"id": &"dawn_charm", "title": "Morning Shard Charm", "summary": "+10% bonus Dawn power toward Last Light."},
]

const SURVIVORS: Array[Dictionary] = [
	{
		"id": &"blacksmith",
		"name": "Goro the Blacksmith",
		"role": "Blacksmith",
		"dialogue": "Still breathing. Lead me back to Hinomori and I will keep Tsukikage sharp enough to split the red moon.",
		"unlock": "Unlocks blade upgrades and Form mutations at Hinomori.",
	},
	{
		"id": &"monk",
		"name": "Ren the Shrine Monk",
		"role": "Monk",
		"dialogue": "The village flames failed all at once, yet your lantern holds. I will teach the old Styles back at the shrine.",
		"unlock": "Unlocks elemental Style training at Hinomori.",
	},
	{
		"id": &"herbalist",
		"name": "Sana the Herbalist",
		"role": "Herbalist",
		"dialogue": "My cedar oil jars barely kept the Wailers off the road. Back in Hinomori I can brew clean lantern oil for every night.",
		"unlock": "Unlocks lantern oil and salves at Hinomori.",
	},
	{
		"id": &"scholar",
		"name": "Kenji the Scholar",
		"role": "Scholar",
		"dialogue": "Your teacher passed through Yūgure before the red moon peaked. Bring me any pages he left behind.",
		"unlock": "Unlocks teacher lore translation and map hints at Hinomori.",
	},
	{
		"id": &"cook",
		"name": "Mina the Cook",
		"role": "Cook",
		"dialogue": "A Lightkeeper cannot outlast a night on cold rice. Get me to Hinomori and you leave with a warm hearth meal.",
		"unlock": "Unlocks pre-run hearth buffs at Hinomori.",
	},
	{
		"id": &"old_lightkeeper",
		"name": "Elder Haru",
		"role": "Old Lightkeeper",
		"dialogue": "You already carry the shard blade well, boy. At Hinomori I will show you how to break a Blight's Realm cleanly.",
		"unlock": "Unlocks Realm clash mastery at Hinomori.",
	},
]

const TEACHER_NOTES: Array[Dictionary] = [
	{
		"id": &"note_01",
		"title": "Ash Margin I — Yūgure's Last Bell",
		"body": "The three ward shrines went dark within the same hour. Whatever woke in the square did not tear the houses down; it swallowed the lanterns first.",
	},
	{
		"id": &"note_02",
		"title": "Ash Margin II — Oil and Shadow",
		"body": "When my flame thinned below a quarter wick, the Husks stopped hesitating. Keep oil high or kindle a shrine before the red moon climbs.",
	},
	{
		"id": &"note_03",
		"title": "Ash Margin III — The Hundred-Mask Matron",
		"body": "Her ribs are roof rafters from the northern farmsteads. Every mask carries a family's fear of an empty doorway; break four and the hearth inside opens.",
	},
	{
		"id": &"note_04",
		"title": "Ash Margin IV — Tsukikage at Dawn",
		"body": "The moon shard remembers morning even under red fog. Hold out into the final minutes and the edge answers with Last Light.",
	},
	{
		"id": &"note_05",
		"title": "Ash Margin V — Crossing the Riverbed",
		"body": "I left my spare seal at Hinomori for Tōya. If you find this page, do not follow my trail past Yūgure until the town square stands clear at dawn.",
	},
	{
		"id": &"note_06",
		"title": "Ash Margin VI — Crimson Warning",
		"body": "There is a technique that feeds on blood instead of Spirit, and the Blight moon rises faster whenever it is drawn. I am walking north to seal it.",
	},
]

var path: String = CONFIG_PATH
var rescued_survivors: Array[StringName] = []
var collected_notes: Array[StringName] = []
var embers: int = 0
var upgrades: Dictionary = {}
var unlocked_styles: Array[StringName] = []
var unlocked_charms: Array[StringName] = []
var cook_meal_active: bool = false
var matron_clears: int = 0
var blood_moon_max_unlocked: int = 0
var blood_moon_selected: int = 0


func _init(p_path: String = CONFIG_PATH) -> void:
	path = p_path
	_reset_progress_fields()


func _reset_progress_fields() -> void:
	rescued_survivors.clear()
	collected_notes.clear()
	embers = 0
	upgrades.clear()
	for k: StringName in UPGRADE_CATALOG:
		upgrades[k] = 0
	unlocked_styles.clear()
	unlocked_charms.clear()
	cook_meal_active = false
	matron_clears = 0
	blood_moon_max_unlocked = 0
	blood_moon_selected = 0


static func is_valid_style_id(id: StringName) -> bool:
	for entry: Dictionary in UNLOCKABLE_STYLES:
		if (entry["id"] as StringName) == id:
			return true
	return false


static func is_style_teachable(id: StringName) -> bool:
	return is_valid_style_id(id) and Arsenal.is_implemented(id)


static func is_valid_charm_id(id: StringName) -> bool:
	for entry: Dictionary in CHARM_CATALOG:
		if (entry["id"] as StringName) == id:
			return true
	return false


static func is_valid_survivor_id(id: StringName) -> bool:
	for entry: Dictionary in SURVIVORS:
		if (entry["id"] as StringName) == id:
			return true
	return false


static func is_valid_note_id(id: StringName) -> bool:
	for entry: Dictionary in TEACHER_NOTES:
		if (entry["id"] as StringName) == id:
			return true
	return false


func has_survivor(id: StringName) -> bool:
	return rescued_survivors.has(id)


func has_note(id: StringName) -> bool:
	return collected_notes.has(id)


func record_survivor(id: StringName) -> bool:
	if not is_valid_survivor_id(id) or rescued_survivors.has(id):
		return false
	rescued_survivors.append(id)
	return true


func record_note(id: StringName) -> bool:
	if not is_valid_note_id(id) or collected_notes.has(id):
		return false
	collected_notes.append(id)
	return true


func add_embers(amount: int) -> void:
	if amount <= 0:
		return
	embers = mini(999999, embers + mini(amount, 999999))


func spend_embers(cost: int) -> bool:
	if cost < 0 or embers < cost:
		return false
	embers -= cost
	return true


func upgrade_rank(key: StringName) -> int:
	if not UPGRADE_CATALOG.has(key):
		return 0
	return clampi(int(upgrades.get(key, 0)), 0, MAX_UPGRADE_RANK)


func upgrade_cost(key: StringName) -> int:
	if not UPGRADE_CATALOG.has(key):
		return 0
	var meta: Dictionary = UPGRADE_CATALOG[key] as Dictionary
	var rank: int = upgrade_rank(key)
	return int(meta["base_cost"]) * (rank + 1)


func can_buy_upgrade(key: StringName) -> bool:
	if not UPGRADE_CATALOG.has(key):
		return false
	var rank: int = upgrade_rank(key)
	if rank >= MAX_UPGRADE_RANK:
		return false
	var meta: Dictionary = UPGRADE_CATALOG[key] as Dictionary
	var req: StringName = meta["required_survivor"] as StringName
	if req != &"" and not has_survivor(req):
		return false
	return embers >= upgrade_cost(key)


func buy_upgrade(key: StringName) -> bool:
	if not can_buy_upgrade(key):
		return false
	var cost: int = upgrade_cost(key)
	if not spend_embers(cost):
		return false
	upgrades[key] = upgrade_rank(key) + 1
	return true


func has_style(id: StringName) -> bool:
	return unlocked_styles.has(id)


func unlock_style(id: StringName) -> bool:
	if not is_style_teachable(id) or has_style(id) or not has_survivor(&"monk"):
		return false
	if not spend_embers(STYLE_UNLOCK_COST):
		return false
	unlocked_styles.append(id)
	return true


func has_charm(id: StringName) -> bool:
	return unlocked_charms.has(id)


func unlock_charm(id: StringName) -> bool:
	if not is_valid_charm_id(id) or has_charm(id):
		return false
	if not spend_embers(CHARM_UNLOCK_COST):
		return false
	unlocked_charms.append(id)
	return true


func buy_cook_meal() -> bool:
	if not has_survivor(&"cook") or cook_meal_active:
		return false
	if not spend_embers(COOK_MEAL_COST):
		return false
	cook_meal_active = true
	return true


func consume_cook_meal() -> bool:
	if not cook_meal_active:
		return false
	cook_meal_active = false
	return true


func record_matron_clear(cleared_bm_level: int) -> void:
	matron_clears = mini(999999, matron_clears + 1)
	blood_moon_max_unlocked = BloodMoonRules.next_unlock_level(blood_moon_max_unlocked, cleared_bm_level)


func set_blood_moon_selected(level: int) -> bool:
	if level < 0 or level > blood_moon_max_unlocked or level > BloodMoonRules.MAX_LEVEL:
		return false
	blood_moon_selected = level
	return true


func bonus_max_hp() -> float:
	return float(upgrade_rank(&"hp")) * 15.0


func bonus_max_spirit() -> float:
	return float(upgrade_rank(&"spirit")) * 15.0


func blade_damage_mult() -> float:
	return 1.0 + float(upgrade_rank(&"blade")) * 0.08


func bonus_oil_max() -> float:
	return float(upgrade_rank(&"oil")) * 20.0


func oil_burn_mult() -> float:
	return maxf(0.50, 1.0 - float(upgrade_rank(&"oil")) * 0.08)


func realm_gain_mult() -> float:
	return 1.0 + float(upgrade_rank(&"realm")) * 0.12


func ember_gain_mult() -> float:
	return 1.15 if has_charm(&"ember_charm") else 1.0


func dawn_bonus_mult() -> float:
	return 1.10 if has_charm(&"dawn_charm") else 1.0


func serialize() -> String:
	var s_list: Array[String] = []
	for s: StringName in rescued_survivors:
		s_list.append(String(s))
	var n_list: Array[String] = []
	for n: StringName in collected_notes:
		n_list.append(String(n))
	var st_list: Array[String] = []
	for st: StringName in unlocked_styles:
		st_list.append(String(st))
	var ch_list: Array[String] = []
	for ch: StringName in unlocked_charms:
		ch_list.append(String(ch))
	var up_dict: Dictionary = {}
	for k: StringName in UPGRADE_CATALOG:
		up_dict[String(k)] = upgrade_rank(k)
	var lines: PackedStringArray = PackedStringArray([
		"[progress]",
		"survivors=%s" % JSON.stringify(s_list),
		"notes=%s" % JSON.stringify(n_list),
		"embers=%d" % embers,
		"upgrades=%s" % JSON.stringify(up_dict),
		"styles=%s" % JSON.stringify(st_list),
		"charms=%s" % JSON.stringify(ch_list),
		"cook_meal=%s" % ("true" if cook_meal_active else "false"),
		"matron_clears=%d" % matron_clears,
		"blood_moon_max=%d" % blood_moon_max_unlocked,
		"blood_moon_selected=%d" % blood_moon_selected,
	])
	return "\n".join(lines) + "\n"


func deserialize(text: String) -> void:
	_reset_progress_fields()
	if text.is_empty() or text.length() > _MAX_PROGRESS_BYTES:
		return
	var clean: String = text.substr(1) if text.begins_with("\uFEFF") else text
	var in_section: bool = false
	var raw_bm_sel: int = 0
	for raw_line: String in clean.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with(";"):
			continue
		if line.begins_with("[") and line.ends_with("]"):
			in_section = (line == "[progress]")
			continue
		if not in_section:
			continue
		var eq: int = line.find("=")
		if eq <= 0:
			continue
		var key: String = line.substr(0, eq).strip_edges()
		var val: String = line.substr(eq + 1).strip_edges()
		match key:
			"survivors", "notes", "styles", "charms":
				var parser := JSON.new()
				if parser.parse(val) != OK or not (parser.data is Array):
					continue
				for item: Variant in parser.data as Array:
					if item is String:
						var raw_id: String = item as String
						if raw_id.length() > 32:
							continue
						var id := StringName(raw_id)
						if key == "survivors":
							record_survivor(id)
						elif key == "notes":
							record_note(id)
						elif key == "styles" and is_valid_style_id(id) and not unlocked_styles.has(id):
							unlocked_styles.append(id)
						elif key == "charms" and is_valid_charm_id(id) and not unlocked_charms.has(id):
							unlocked_charms.append(id)
			"upgrades":
				var parser := JSON.new()
				if parser.parse(val) != OK or not (parser.data is Dictionary):
					continue
				var d: Dictionary = parser.data as Dictionary
				for uk: StringName in UPGRADE_CATALOG:
					var sk: String = String(uk)
					if d.has(sk) and (d[sk] is int or d[sk] is float):
						var clamped_rank: float = clampf(float(d[sk]), 0.0, float(MAX_UPGRADE_RANK))
						upgrades[uk] = clampi(int(clamped_rank), 0, MAX_UPGRADE_RANK)
			"embers":
				if val.is_valid_int():
					embers = clampi(val.to_int(), 0, 999999)
			"cook_meal":
				cook_meal_active = (val == "true")
			"matron_clears":
				if val.is_valid_int():
					matron_clears = clampi(val.to_int(), 0, 999999)
			"blood_moon_max":
				if val.is_valid_int():
					blood_moon_max_unlocked = clampi(val.to_int(), 0, BloodMoonRules.MAX_LEVEL)
			"blood_moon_selected":
				if val.is_valid_int():
					raw_bm_sel = val.to_int()
	blood_moon_selected = clampi(raw_bm_sel, 0, blood_moon_max_unlocked)


func save_to_disk() -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(serialize())
	file.close()
	return OK


func load_from_disk() -> void:
	_reset_progress_fields()
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var length: int = file.get_length()
	if length <= 0 or length > _MAX_PROGRESS_BYTES:
		file.close()
		return
	var text: String = file.get_as_text()
	file.close()
	deserialize(text)
