class_name BloodMoonRules
extends RefCounted

const MAX_LEVEL: int = 3


static func modifiers(level: int) -> Dictionary:
	var lv: int = clampi(level, 0, MAX_LEVEL)
	match lv:
		1:
			return {
				"level": 1,
				"title": "Blood Moon I",
				"summary": "+20% Blight HP and damage, +1 Masked elite · +35% Embers",
				"enemy_hp_mult": 1.20,
				"enemy_dmg_mult": 1.20,
				"extra_elites": 1,
				"moon_speed_mult": 1.0,
				"oil_burn_mult": 1.0,
				"shrine_penalty": 0,
				"matron_speed_mult": 1.0,
				"ember_mult": 1.35,
			}
		2:
			return {
				"level": 2,
				"title": "Blood Moon II",
				"summary": "+25% Blight HP/dmg, +1 elite, faster Blight moon, +25% oil burn · +70% Embers",
				"enemy_hp_mult": 1.25,
				"enemy_dmg_mult": 1.25,
				"extra_elites": 1,
				"moon_speed_mult": 1.25,
				"oil_burn_mult": 1.25,
				"shrine_penalty": 0,
				"matron_speed_mult": 1.0,
				"ember_mult": 1.70,
			}
		3:
			return {
				"level": 3,
				"title": "Blood Moon III",
				"summary": "+30% Blight HP/dmg, -1 dead shrine, +15% Matron cadence · +110% Embers",
				"enemy_hp_mult": 1.30,
				"enemy_dmg_mult": 1.30,
				"extra_elites": 1,
				"moon_speed_mult": 1.30,
				"oil_burn_mult": 1.25,
				"shrine_penalty": 1,
				"matron_speed_mult": 1.15,
				"ember_mult": 2.10,
			}
		_:
			return {
				"level": 0,
				"title": "Standard Night",
				"summary": "Normal Yūgure Village night.",
				"enemy_hp_mult": 1.0,
				"enemy_dmg_mult": 1.0,
				"extra_elites": 0,
				"moon_speed_mult": 1.0,
				"oil_burn_mult": 1.0,
				"shrine_penalty": 0,
				"matron_speed_mult": 1.0,
				"ember_mult": 1.0,
			}


static func next_unlock_level(current_max: int, cleared_level: int) -> int:
	var cur: int = clampi(current_max, 0, MAX_LEVEL)
	var clr: int = clampi(cleared_level, 0, MAX_LEVEL)
	return clampi(maxi(cur, clr + 1), 0, MAX_LEVEL)


static func level_label(level: int) -> String:
	return String(modifiers(level)["title"])
