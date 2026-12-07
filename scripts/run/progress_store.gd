class_name ProgressStore
extends RefCounted

const CONFIG_PATH: String = "user://progress.cfg"
const _MAX_PROGRESS_BYTES: int = 16384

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


func _init(p_path: String = CONFIG_PATH) -> void:
	path = p_path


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


func serialize() -> String:
	var s_list: Array[String] = []
	for s: StringName in rescued_survivors:
		s_list.append(String(s))
	var n_list: Array[String] = []
	for n: StringName in collected_notes:
		n_list.append(String(n))
	return "[progress]\nsurvivors=%s\nnotes=%s\n" % [JSON.stringify(s_list), JSON.stringify(n_list)]


func deserialize(text: String) -> void:
	rescued_survivors.clear()
	collected_notes.clear()
	if text.is_empty() or text.length() > _MAX_PROGRESS_BYTES:
		return
	var clean: String = text.substr(1) if text.begins_with("\uFEFF") else text
	var in_section: bool = false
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
		if key != "survivors" and key != "notes":
			continue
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
				else:
					record_note(id)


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
	rescued_survivors.clear()
	collected_notes.clear()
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
