class_name MatronBrain
extends RefCounted

const PHASE_ASLEEP: StringName = &"asleep"
const PHASE_MASKS: StringName = &"masks"
const PHASE_HEARTH: StringName = &"hearth"
const PHASE_EMPTY_HOUSE: StringName = &"empty_house"
const PHASE_DEFEATED: StringName = &"defeated"

const ATK_SWIPE: StringName = &"swipe"
const ATK_CRY: StringName = &"cry"
const ATK_PULL: StringName = &"pull"
const ATK_SUMMON: StringName = &"summon"
const ATK_DOOR_LUNGE: StringName = &"door_lunge"
const ATK_COPY_FORM: StringName = &"copy_form"

var phase: StringName = PHASE_ASLEEP
var masks: Array[float] = []
var hearth_hp: float = Tuning.MATRON_HEARTH_HP
var empty_house_hp: float = Tuning.MATRON_EMPTY_HOUSE_HP
var clash_dmg_mult: float = 1.0
var clash_won: bool = false
var copied_style: StringName = Arsenal.STYLE_EMBER
var copied_form: int = 2
var lit_lanterns: int = 0
var summon_cd: float = 0.0
var _phase3_next_copy: bool = false


func _init() -> void:
	reset()


func reset() -> void:
	phase = PHASE_ASLEEP
	masks.clear()
	for _i: int in range(Tuning.MATRON_MASKS):
		masks.append(Tuning.MATRON_MASK_HP)
	hearth_hp = Tuning.MATRON_HEARTH_HP
	empty_house_hp = Tuning.MATRON_EMPTY_HOUSE_HP
	clash_dmg_mult = 1.0
	clash_won = false
	copied_style = Arsenal.STYLE_EMBER
	copied_form = 2
	lit_lanterns = 0
	summon_cd = 0.0
	_phase3_next_copy = false


static func mask_type(index: int) -> StringName:
	if index == 0 or index == 1:
		return ATK_CRY
	if index == 2 or index == 3:
		return ATK_PULL
	if index == 4 or index == 5:
		return ATK_SUMMON
	return ATK_SWIPE


func wake() -> void:
	if phase == PHASE_ASLEEP:
		phase = PHASE_MASKS


func broken_mask_count() -> int:
	var count: int = 0
	for hp: float in masks:
		if hp <= 0.0:
			count += 1
	return count


func hit_mask(index: int, dmg: float) -> bool:
	if phase != PHASE_MASKS and phase != PHASE_HEARTH:
		return false
	if index < 0 or index >= masks.size() or not is_finite(dmg) or dmg <= 0.0:
		return false
	if masks[index] <= 0.0:
		return false
	masks[index] = maxf(0.0, masks[index] - dmg)
	if phase == PHASE_MASKS and broken_mask_count() >= Tuning.MATRON_OPEN_AT:
		phase = PHASE_HEARTH
	return true


func hit_hearth(dmg: float) -> bool:
	if phase != PHASE_HEARTH or not is_finite(dmg) or dmg <= 0.0:
		return false
	hearth_hp = maxf(0.0, hearth_hp - dmg)
	if hearth_hp <= 0.0:
		phase = PHASE_EMPTY_HOUSE
		empty_house_hp = Tuning.MATRON_EMPTY_HOUSE_HP
		clash_dmg_mult = 1.0
		clash_won = false
		_phase3_next_copy = false
	return true


func apply_clash_result(won: bool) -> void:
	clash_won = won
	clash_dmg_mult = Tuning.CLASH_WIN_DMG_MULT if won else 1.0


func hit_empty_house(dmg: float) -> bool:
	if phase != PHASE_EMPTY_HOUSE or not is_finite(dmg) or dmg <= 0.0:
		return false
	empty_house_hp = maxf(0.0, empty_house_hp - dmg * clash_dmg_mult)
	if empty_house_hp <= 0.0:
		phase = PHASE_DEFEATED
	return true


func record_player_form(style: StringName, form: int) -> void:
	if style != Arsenal.STYLE_EMBER and style != Arsenal.STYLE_MOON:
		return
	if form < 1 or form > 3:
		return
	copied_style = style
	copied_form = form


func light_lantern() -> bool:
	if phase != PHASE_HEARTH:
		return false
	if lit_lanterns >= Tuning.MATRON_LANTERNS:
		return false
	lit_lanterns += 1
	return true


func tick(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	if summon_cd > 0.0:
		summon_cd = maxf(0.0, summon_cd - dt)
	if phase == PHASE_HEARTH and lit_lanterns > 0:
		hit_hearth(float(lit_lanterns) * Tuning.MATRON_LANTERN_DPS * dt)


func available_attacks(allow_summon: bool = true) -> Array[StringName]:
	if phase == PHASE_EMPTY_HOUSE:
		return [ATK_DOOR_LUNGE, ATK_COPY_FORM]
	var pool: Array[StringName] = [ATK_SWIPE]
	if _has_live_mask_of(ATK_CRY):
		pool.append(ATK_CRY)
	if _has_live_mask_of(ATK_PULL):
		pool.append(ATK_PULL)
	if allow_summon and _has_live_mask_of(ATK_SUMMON) and summon_cd <= 0.0:
		pool.append(ATK_SUMMON)
	return pool


func next_attack(rand_fn: Callable, allow_summon: bool = true) -> StringName:
	if phase == PHASE_EMPTY_HOUSE:
		var chosen: StringName = ATK_COPY_FORM if _phase3_next_copy else ATK_DOOR_LUNGE
		_phase3_next_copy = not _phase3_next_copy
		return chosen
	var pool: Array[StringName] = available_attacks(allow_summon)
	var r: float = float(rand_fn.call()) if rand_fn.is_valid() else 0.0
	if not is_finite(r):
		r = 0.0
	r = clampf(r, 0.0, 0.999999)
	var picked: StringName = pool[int(floorf(r * float(pool.size())))]
	if picked == ATK_SUMMON:
		summon_cd = Tuning.MATRON_SUMMON_CD
	return picked


func _has_live_mask_of(kind: StringName) -> bool:
	for i: int in range(masks.size()):
		if mask_type(i) == kind and masks[i] > 0.0:
			return true
	return false
