class_name HudOverlay
extends CanvasLayer

signal retry_requested()
signal return_to_hub_requested()

const WIN_TITLE: String = "Dawn breaks - Yūgure rests"
const LOSE_TITLE: String = "The light went out"

# Shared night-indigo / shrine-amber / moonlight palette matching ControlsMenu.
const _SURFACE_BG := Color(0.055, 0.078, 0.145, 0.84)
const _SURFACE_BORDER := Color(0.20, 0.27, 0.42, 0.92)
const _TRACK_BG := Color(0.09, 0.12, 0.21, 0.94)
const _SCRIM_BG := Color(0.025, 0.038, 0.075, 0.78)
const _TEXT_PRIMARY := Color(0.95, 0.91, 0.84, 1.0)
const _TEXT_MUTED := Color(0.68, 0.75, 0.88, 1.0)
const _AMBER := Color(0.95, 0.68, 0.30, 1.0)
const _FOCUS_AMBER := Color(0.90, 0.61, 0.31, 1.0)
const _HP_COLOR := Color(0.84, 0.28, 0.27, 1.0)
const _SPIRIT_COLOR := Color(0.48, 0.76, 0.98, 1.0)
const _REFUSE_COLOR := Color(0.95, 0.32, 0.26, 1.0)
const _EMBER_COLOR := Color(0.96, 0.45, 0.16, 1.0)
const _BOSS_MASK_COLOR := Color(0.78, 0.22, 0.28, 1.0)
const _EMPTY_HOUSE_COLOR := Color(0.83, 0.74, 0.35, 1.0)
const _REALM_READY_COLOR := Color(1.0, 0.86, 0.42, 1.0)
const _REALM_CHARGE_COLOR := Color(0.45, 0.56, 0.84, 1.0)
const _SPIRIT_FLASH_DURATION: float = 0.38


class CooldownRing:
	extends Control

	var ratio: float = 0.0
	var accent: Color = Color(0.96, 0.45, 0.16, 1.0)
	var ready_fill: Color = Color(0.08, 0.11, 0.20, 0.90)
	var track_color: Color = Color(0.20, 0.27, 0.42, 0.85)
	var label_top: String = "F1"
	var label_key: String = "LMB"
	var label_cd: String = ""

	func _ready() -> void:
		custom_minimum_size = Vector2(68, 68)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_ring(p_accent: Color, p_top: String, p_ratio: float, p_cd: String) -> void:
		if accent == p_accent and label_top == p_top and label_cd == p_cd and absf(ratio - p_ratio) < 0.002:
			return
		accent = p_accent
		label_top = p_top
		ratio = p_ratio
		label_cd = p_cd
		queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 4.0
		draw_circle(center, r, ready_fill)
		draw_arc(center, r, 0.0, TAU, 36, track_color, 3.0, true)
		var clamped: float = clampf(ratio, 0.0, 1.0)
		if clamped <= 0.001:
			draw_arc(center, r, 0.0, TAU, 36, accent, 3.0, true)
		else:
			var ready_frac: float = 1.0 - clamped
			var start_ang: float = -PI * 0.5
			if ready_frac > 0.001:
				draw_arc(center, r, start_ang, start_ang + TAU * ready_frac, 36, accent, 3.5, true)
		var font: Font = ThemeDB.fallback_font
		var top_col := Color(0.95, 0.91, 0.84, 1.0)
		var sub_col := Color(0.68, 0.75, 0.88, 1.0)
		var main_txt: String = label_cd if not label_cd.is_empty() else label_top
		draw_string(font, Vector2(0.0, center.y + 1.0), main_txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, top_col)
		draw_string(font, Vector2(0.0, center.y + 18.0), label_key, HORIZONTAL_ALIGNMENT_CENTER, size.x, 11, sub_col)


class CrosshairView:
	extends Control

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var col := Color(0.95, 0.91, 0.84, 0.72)
		var gap: float = 5.0
		var arm: float = 6.0
		draw_circle(c, 1.6, col)
		draw_line(c + Vector2(-gap - arm, 0.0), c + Vector2(-gap, 0.0), col, 1.4, true)
		draw_line(c + Vector2(gap, 0.0), c + Vector2(gap + arm, 0.0), col, 1.4, true)
		draw_line(c + Vector2(0.0, -gap - arm), c + Vector2(0.0, -gap), col, 1.4, true)
		draw_line(c + Vector2(0.0, gap), c + Vector2(0.0, gap + arm), col, 1.4, true)


class ClashBarView:
	extends Control

	var cursor: float = 0.0
	var sweet_min: float = Tuning.CLASH_SWEET_MIN
	var sweet_max: float = Tuning.CLASH_SWEET_MAX

	func _ready() -> void:
		custom_minimum_size = Vector2(360, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_cursor(val: float) -> void:
		var clamped: float = clampf(val, 0.0, 1.0)
		if absf(cursor - clamped) < 0.001:
			return
		cursor = clamped
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 2.0 or h <= 2.0:
			return
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.07, 0.09, 0.16, 0.96), true)
		var sx: float = w * sweet_min
		var sw: float = maxf(4.0, w * (sweet_max - sweet_min))
		draw_rect(Rect2(sx, 2.0, sw, h - 4.0), Color(0.95, 0.74, 0.26, 0.85), true)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.32, 0.40, 0.58, 0.95), false, 1.5)
		var mid_x: float = sx + sw * 0.5
		draw_line(Vector2(mid_x, 2.0), Vector2(mid_x, h - 2.0), Color(1.0, 0.96, 0.80, 0.65), 1.2)
		var nx: float = clampf(cursor, 0.0, 1.0) * w
		draw_rect(Rect2(nx - 3.0, -2.0, 6.0, h + 4.0), Color(0.98, 0.97, 0.94, 1.0), true)


var _hud_root: Control
var _clock_label: Label
var _phase_label: Label
var _blight_label: Label
var _dawn_label: Label
var _embers_label: Label
var _blood_moon_label: Label
var _sandbox_badge: PanelContainer
var _boss_panel: PanelContainer
var _boss_phase_label: Label
var _boss_bar_fill: ColorRect
var _boss_hp_text: Label
var _mask_pips: Array[Panel] = []
var _lantern_row: HBoxContainer
var _lantern_pips: Array[Panel] = []

var _hp_bar_fill: ColorRect
var _hp_value_label: Label
var _spirit_track: PanelContainer
var _spirit_bar_fill: ColorRect
var _spirit_value_label: Label
var _flare_pips: Array[Panel] = []
var _flare_key_label: Label
var _flare_count_label: Label
var _oil_bar_fill: ColorRect
var _oil_value_label: Label
var _interact_panel: PanelContainer
var _interact_label: Label
var _interact_key_short: String = "F"

var _slot0_pill: PanelContainer
var _slot0_pill_label: Label
var _slot1_pill: PanelContainer
var _slot1_pill_label: Label
var _switch_key_label: Label
var _form_rings: Array[CooldownRing] = []
var _realm_bar_fill: ColorRect
var _realm_label: Label
var _realm_key_label: Label
var _realm_key_short: String = "X"

var _clash_panel: PanelContainer
var _clash_title: Label
var _clash_sub: Label
var _clash_bar_view: ClashBarView
var _clash_prompt_track: PanelContainer
var _clash_prompt_fill: ColorRect

var _end_overlay: Control
var _end_panel: PanelContainer
var _end_title: Label
var _end_summary: Label
var _retry_btn: Button
var _hub_btn: Button
var _end_tween: Tween = null

var _spirit_flash_left: float = 0.0
var _disp_hp: float = 1.0
var _disp_spirit: float = 0.5
var _disp_oil: float = 1.0
var _disp_boss: float = 1.0
var _last_flare_charges: int = -1
var _last_style_key: String = ""
var _last_sandbox_active: bool = false
var _last_oil_key: String = ""
var _last_blight_key: String = ""
var _last_dawn_key: String = ""
var _last_interact_key: String = ""
var _last_embers_key: String = ""
var _last_bm_key: String = ""


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	update_bindings(InputActions.default_bindings())
	hide_outcome()


func update_bindings(bindings: Dictionary) -> void:
	if _flare_key_label != null:
		_flare_key_label.text = _short_key(BindingsStore.action_label(bindings, InputActions.FLARE))
	if _switch_key_label != null:
		_switch_key_label.text = "Switch [%s]" % _short_key(BindingsStore.action_label(bindings, InputActions.SWITCH_STYLE))
	_realm_key_short = _short_key(BindingsStore.action_label(bindings, InputActions.REALM))
	if _realm_key_label != null:
		_realm_key_label.text = "[%s]" % _realm_key_short
	_interact_key_short = _short_key(BindingsStore.action_label(bindings, InputActions.INTERACT))
	_last_interact_key = ""
	var form_actions: Array[StringName] = [InputActions.FORM1, InputActions.FORM2, InputActions.FORM3]
	for i: int in range(mini(_form_rings.size(), form_actions.size())):
		var next_key: String = _short_key(BindingsStore.action_label(bindings, form_actions[i]))
		if _form_rings[i].label_key != next_key:
			_form_rings[i].label_key = next_key
			_form_rings[i].queue_redraw()


func get_form_key_text(index: int) -> String:
	if index < 0 or index >= _form_rings.size():
		return ""
	return _form_rings[index].label_key


func flash_spirit_refused() -> void:
	_spirit_flash_left = _SPIRIT_FLASH_DURATION
	_apply_spirit_flash_visual()


func is_spirit_flashing() -> bool:
	return _spirit_flash_left > 0.0


func get_flare_key_text() -> String:
	return _flare_key_label.text if _flare_key_label != null else ""


func get_realm_key_text() -> String:
	return _realm_key_short


func get_realm_label_text() -> String:
	return _realm_label.text if _realm_label != null else ""


func is_clash_overlay_visible() -> bool:
	return _clash_panel != null and _clash_panel.is_visible_in_tree()


func get_clash_title_text() -> String:
	return _clash_title.text if _clash_title != null else ""


func get_boss_phase_text() -> String:
	return _boss_phase_label.text if _boss_phase_label != null else ""


func is_end_screen_visible() -> bool:
	return _end_overlay != null and _end_overlay.visible


func is_sandbox_badge_visible() -> bool:
	return _sandbox_badge != null and _sandbox_badge.visible


func get_phase_text() -> String:
	return _phase_label.text if _phase_label != null else ""


func is_interact_prompt_visible() -> bool:
	return _interact_panel != null and _interact_panel.is_visible_in_tree()


func get_interact_prompt_text() -> String:
	return _interact_label.text if _interact_label != null else ""


func get_oil_text() -> String:
	return _oil_value_label.text if _oil_value_label != null else ""


func get_blight_stage_text() -> String:
	return _blight_label.text if _blight_label != null else ""


func get_dawn_status_text() -> String:
	return _dawn_label.text if _dawn_label != null else ""


func get_blood_moon_text() -> String:
	return _blood_moon_label.text if (_blood_moon_label != null and _blood_moon_label.visible) else ""


func trigger_return_to_hub() -> void:
	return_to_hub_requested.emit()


func get_outcome_title() -> String:
	return _end_title.text if _end_title != null else ""


func trigger_retry() -> void:
	retry_requested.emit()


func show_outcome(
	outcome: StringName,
	survived_seconds: float,
	broken_masks: int,
	embers_earned: int = 0,
	total_embers: int = 0,
	bm_unlocked_msg: String = "",
) -> void:
	if _end_overlay == null:
		return
	var won: bool = (outcome == NightState.OUTCOME_WON)
	_end_title.text = WIN_TITLE if won else LOSE_TITLE
	_end_title.add_theme_color_override("font_color", _AMBER if won else _TEXT_PRIMARY)
	var summary: String = "Night time %s  |  Masks broken %d / %d" % [
		NightState.format_seconds(survived_seconds),
		broken_masks,
		Tuning.MATRON_MASKS,
	]
	if embers_earned > 0 or total_embers > 0:
		summary += "\nEmbers earned +%d  |  Total Embers %d" % [embers_earned, total_embers]
	if not bm_unlocked_msg.is_empty():
		summary += "\n%s" % bm_unlocked_msg
	_end_summary.text = summary
	_end_overlay.visible = true
	if _clash_panel != null:
		_clash_panel.visible = false
	if _interact_panel != null:
		_interact_panel.visible = false
	_last_interact_key = ""
	if _hud_root != null:
		_hud_root.visible = false
	if _end_tween != null and _end_tween.is_running():
		_end_tween.kill()
	_end_panel.modulate.a = 0.0
	_end_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_end_tween.tween_property(_end_panel, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_retry_btn.grab_focus()


func hide_outcome() -> void:
	if _end_tween != null and _end_tween.is_running():
		_end_tween.kill()
	_disp_boss = 1.0
	_spirit_flash_left = 0.0
	_apply_spirit_flash_visual()
	if _end_overlay != null:
		_end_overlay.visible = false
	if _clash_panel != null:
		_clash_panel.visible = false
	if _interact_panel != null:
		_interact_panel.visible = false
	_last_interact_key = ""
	if _hud_root != null:
		_hud_root.visible = true


func update_state(state: Dictionary, delta: float = 0.016) -> void:
	var dt: float = maxf(0.0, delta) if is_finite(delta) else 0.0
	var smooth: float = 1.0 - exp(-14.0 * dt) if dt > 0.0 else 1.0

	var max_hp: float = maxf(1.0, float(state.get("max_hp", Tuning.PLAYER_HP)))
	var hp: float = clampf(float(state.get("hp", max_hp)), 0.0, max_hp)
	_disp_hp = lerpf(_disp_hp, hp / max_hp, smooth)
	_hp_bar_fill.anchor_right = _disp_hp
	_hp_value_label.text = "%d / %d" % [int(ceilf(hp)), int(roundf(max_hp))]

	var max_sp: float = maxf(1.0, float(state.get("max_spirit", Tuning.SPIRIT_MAX)))
	var sp: float = clampf(float(state.get("spirit", 0.0)), 0.0, max_sp)
	_disp_spirit = lerpf(_disp_spirit, sp / max_sp, smooth)
	_spirit_bar_fill.anchor_right = _disp_spirit
	_spirit_value_label.text = "%d / %d" % [int(floorf(sp)), int(roundf(max_sp))]

	if _spirit_flash_left > 0.0:
		_spirit_flash_left = maxf(0.0, _spirit_flash_left - dt)
		_apply_spirit_flash_visual()

	var flare_charges: int = int(state.get("flare_charges", 0))
	var flare_max: int = int(state.get("flare_max", Tuning.LANTERN_FLARE_CHARGES))
	if flare_charges != _last_flare_charges:
		_last_flare_charges = flare_charges
		_flare_count_label.text = "%d / %d" % [flare_charges, flare_max]
		for i: int in range(_flare_pips.size()):
			var filled: bool = i < flare_charges
			var st: StyleBoxFlat = _flare_pips[i].get_theme_stylebox("panel") as StyleBoxFlat
			st.bg_color = _AMBER if filled else Color(0.08, 0.10, 0.16, 0.9)
			st.border_color = _AMBER if filled else _SURFACE_BORDER

	if _oil_bar_fill != null and _oil_value_label != null:
		var oil_max: float = maxf(1.0, float(state.get("oil_max", Tuning.LANTERN_OIL_MAX)))
		var oil: float = clampf(float(state.get("oil", oil_max)), 0.0, oil_max)
		var oil_state: StringName = state.get("oil_state", NightPressure.OIL_STEADY) as StringName
		_disp_oil = lerpf(_disp_oil, oil / oil_max, smooth)
		_oil_bar_fill.anchor_right = _disp_oil
		var oil_pct: int = int(roundf((oil / oil_max) * 100.0))
		var oil_key: String = "%s:%d" % [String(oil_state), oil_pct]
		if oil_key != _last_oil_key:
			_last_oil_key = oil_key
			if oil_state == NightPressure.OIL_EMPTY:
				_oil_bar_fill.color = _REFUSE_COLOR
				_oil_value_label.text = "OIL OUT · Blights +35%"
				_oil_value_label.add_theme_color_override("font_color", _REFUSE_COLOR)
			elif oil_state == NightPressure.OIL_LOW:
				_oil_bar_fill.color = _EMBER_COLOR
				_oil_value_label.text = "%d%% · LOW" % oil_pct
				_oil_value_label.add_theme_color_override("font_color", _EMBER_COLOR)
			else:
				_oil_bar_fill.color = _AMBER
				_oil_value_label.text = "%d%%" % oil_pct
				_oil_value_label.add_theme_color_override("font_color", _TEXT_PRIMARY)

	var active_style: StringName = state.get("active_style", Arsenal.STYLE_EMBER) as StringName
	var carried_raw: Array = state.get("carried_styles", [Arsenal.STYLE_EMBER, Arsenal.STYLE_MOON]) as Array
	var slot0: StringName = carried_raw[0] as StringName if carried_raw.size() >= 1 else Arsenal.STYLE_EMBER
	var slot1: StringName = carried_raw[1] as StringName if carried_raw.size() >= 2 else Arsenal.STYLE_MOON
	var style_key: String = "%s|%s|%s" % [String(active_style), String(slot0), String(slot1)]
	if style_key != _last_style_key:
		_last_style_key = style_key
		var s0_active: bool = (active_style == slot0)
		var s0_col: Color = Arsenal.style_color(slot0)
		var s1_col: Color = Arsenal.style_color(slot1)
		_slot0_pill_label.text = Arsenal.display_name(slot0)
		_slot1_pill_label.text = Arsenal.display_name(slot1)
		var ep: StyleBoxFlat = _slot0_pill.get_theme_stylebox("panel") as StyleBoxFlat
		ep.bg_color = Color(s0_col.r * 0.28, s0_col.g * 0.28, s0_col.b * 0.28, 0.94) if s0_active else _TRACK_BG
		ep.border_color = Color(s0_col.r, s0_col.g, s0_col.b, 1.0) if s0_active else _SURFACE_BORDER
		ep.set_border_width_all(2 if s0_active else 1)
		_slot0_pill_label.add_theme_color_override("font_color", _TEXT_PRIMARY if s0_active else _TEXT_MUTED)
		var mp: StyleBoxFlat = _slot1_pill.get_theme_stylebox("panel") as StyleBoxFlat
		mp.bg_color = Color(s1_col.r * 0.28, s1_col.g * 0.28, s1_col.b * 0.28, 0.94) if not s0_active else _TRACK_BG
		mp.border_color = Color(s1_col.r, s1_col.g, s1_col.b, 1.0) if not s0_active else _SURFACE_BORDER
		mp.set_border_width_all(2 if not s0_active else 1)
		_slot1_pill_label.add_theme_color_override("font_color", _TEXT_PRIMARY if not s0_active else _TEXT_MUTED)

	var cds: Array = state.get("cd", [0.0, 0.0, 0.0]) as Array
	var cd_maxs: Array = state.get("cd_max", [0.35, 2.0, 1.5]) as Array
	var names: Array[String] = Arsenal.form_names(active_style)
	var style_c: Color = Arsenal.style_color(active_style)
	var accent := Color(style_c.r, style_c.g, style_c.b, 1.0)
	for i: int in range(3):
		var left: float = float(cds[i]) if i < cds.size() else 0.0
		var dur: float = maxf(0.01, float(cd_maxs[i]) if i < cd_maxs.size() else 1.0)
		var next_ratio: float = clampf(left / dur, 0.0, 1.0) if left > 0.01 else 0.0
		var next_cd: String = "%.1f" % left if left > 0.05 else ""
		_form_rings[i].set_ring(accent, names[i], next_ratio, next_cd)

	var realm_meter: float = clampf(float(state.get("realm_meter", 0.0)), 0.0, Tuning.REALM_METER_MAX)
	var realm_active: StringName = state.get("realm_active_style", &"") as StringName
	var realm_left: float = maxf(0.0, float(state.get("realm_active_left", 0.0)))
	if _realm_bar_fill != null and _realm_label != null:
		if realm_active != &"" and realm_left > 0.0:
			var rc: Color = Arsenal.style_color(realm_active)
			_realm_bar_fill.anchor_right = clampf(realm_left / Tuning.REALM_DURATION, 0.0, 1.0)
			_realm_bar_fill.color = Color(rc.r, rc.g, rc.b, 1.0)
			_realm_label.text = "%s Realm · %.1fs" % [Arsenal.display_name(realm_active), realm_left]
			_realm_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
		elif realm_meter >= Tuning.REALM_METER_MAX:
			_realm_bar_fill.anchor_right = 1.0
			_realm_bar_fill.color = _REALM_READY_COLOR
			_realm_label.text = "Realm READY"
			_realm_label.add_theme_color_override("font_color", _AMBER)
		else:
			_realm_bar_fill.anchor_right = clampf(realm_meter / Tuning.REALM_METER_MAX, 0.0, 1.0)
			_realm_bar_fill.color = _REALM_CHARGE_COLOR
			_realm_label.text = "Realm %d%%" % int(floorf(realm_meter))
			_realm_label.add_theme_color_override("font_color", _TEXT_MUTED)

	_update_clash_overlay(state)

	if _interact_panel != null and _interact_label != null:
		var prompt_text: String = String(state.get("interact_prompt", ""))
		var clash_shown: bool = _clash_panel != null and _clash_panel.visible
		var next_interact: String = "" if (prompt_text.is_empty() or clash_shown) else "[%s] %s" % [_interact_key_short, prompt_text]
		if next_interact != _last_interact_key:
			_last_interact_key = next_interact
			_interact_panel.visible = not next_interact.is_empty()
			if _interact_panel.visible:
				_interact_label.text = next_interact

	var sandbox_active: bool = bool(state.get("sandbox_active", false))
	if sandbox_active != _last_sandbox_active:
		_last_sandbox_active = sandbox_active
		if _sandbox_badge != null:
			_sandbox_badge.visible = sandbox_active

	var night_t: float = float(state.get("night_t", 0.0))
	var boss_awake: bool = bool(state.get("boss_awake", false))
	var clock_frozen: bool = bool(state.get("clock_frozen", false))
	var boss_phase: StringName = state.get("boss_phase", MatronBrain.PHASE_ASLEEP) as StringName
	_clock_label.text = "%s / %s" % [NightState.format_seconds(night_t), NightState.format_seconds(Tuning.NIGHT_LENGTH)]
	if boss_awake and boss_phase != MatronBrain.PHASE_DEFEATED:
		_phase_label.text = "Boss awake · clock frozen"
		_phase_label.add_theme_color_override("font_color", _AMBER)
	elif clock_frozen:
		_phase_label.text = "Clock frozen"
		_phase_label.add_theme_color_override("font_color", _AMBER)
	elif night_t < Tuning.NIGHT_LENGTH * 0.25:
		_phase_label.text = "Dusk"
		_phase_label.add_theme_color_override("font_color", _TEXT_MUTED)
	elif night_t < Tuning.NIGHT_BOSS_WAKE_AT:
		var until_boss: float = maxf(0.0, Tuning.NIGHT_BOSS_WAKE_AT - night_t)
		_phase_label.text = "Night · Matron in %s" % NightState.format_seconds(until_boss)
		_phase_label.add_theme_color_override("font_color", _TEXT_MUTED)
	else:
		_phase_label.text = "Dawn"
		_phase_label.add_theme_color_override("font_color", _AMBER)

	if _blight_label != null:
		var blight_stage: int = int(state.get("blight_stage", 0))
		var blight_name: String = String(state.get("blight_stage_name", "Dusk"))
		var shrines_lit: int = int(state.get("shrines_kindled", 0))
		var shrines_total: int = int(state.get("shrines_total", 0))
		var blight_key: String = "%d:%s:%d:%d" % [blight_stage, blight_name, shrines_lit, shrines_total]
		if blight_key != _last_blight_key:
			_last_blight_key = blight_key
			if shrines_total > 0:
				_blight_label.text = "Blight: %s · Shrines %d/%d" % [blight_name, shrines_lit, shrines_total]
			else:
				_blight_label.text = "Blight: %s" % blight_name
			var b_col: Color = _TEXT_MUTED
			if blight_stage >= 3:
				b_col = _REFUSE_COLOR
			elif blight_stage == 2:
				b_col = _EMBER_COLOR
			elif blight_stage == 1:
				b_col = _AMBER
			_blight_label.add_theme_color_override("font_color", b_col)

	if _dawn_label != null:
		var last_light: bool = bool(state.get("last_light", false))
		var dawn_mult: float = float(state.get("dawn_mult", 1.0))
		var dawn_pct: int = maxi(0, int(roundf((dawn_mult - 1.0) * 100.0)))
		var dawn_key: String = "%s:%d" % ["1" if last_light else "0", dawn_pct]
		if dawn_key != _last_dawn_key:
			_last_dawn_key = dawn_key
			if last_light:
				_dawn_label.text = "Last Light · +%d%% dmg · Forms upgraded" % dawn_pct
				_dawn_label.add_theme_color_override("font_color", _REALM_READY_COLOR)
			else:
				_dawn_label.text = "Dawn +%d%%" % dawn_pct
				_dawn_label.add_theme_color_override("font_color", _AMBER if dawn_pct >= 15 else _TEXT_MUTED)

	if _embers_label != null:
		var r_emb: int = int(state.get("run_embers", 0))
		var t_emb: int = int(state.get("total_embers", 0))
		var e_key: String = "%d:%d" % [r_emb, t_emb]
		if e_key != _last_embers_key:
			_last_embers_key = e_key
			_embers_label.text = "Embers +%d (%d)" % [r_emb, t_emb]

	if _blood_moon_label != null:
		var bm_lv: int = int(state.get("blood_moon_level", 0))
		var bm_key: String = str(bm_lv)
		if bm_key != _last_bm_key:
			_last_bm_key = bm_key
			_blood_moon_label.visible = bm_lv > 0
			if bm_lv > 0:
				_blood_moon_label.text = BloodMoonRules.level_label(bm_lv)

	var show_boss: bool = boss_awake and boss_phase != MatronBrain.PHASE_DEFEATED and boss_phase != MatronBrain.PHASE_ASLEEP
	_boss_panel.visible = show_boss
	if show_boss:
		var is_hearth: bool = (boss_phase == MatronBrain.PHASE_HEARTH)
		var is_empty_house: bool = (boss_phase == MatronBrain.PHASE_EMPTY_HOUSE)
		var masks: Array = state.get("boss_masks", []) as Array
		var mask_hp_sum: float = 0.0
		var broken: int = 0
		for i: int in range(_mask_pips.size()):
			var m_hp: float = float(masks[i]) if i < masks.size() else 0.0
			mask_hp_sum += maxf(0.0, m_hp)
			var intact: bool = m_hp > 0.0 and not is_empty_house
			if m_hp <= 0.0:
				broken += 1
			var pip_border: Color = _mask_pip_border(i)
			var m_st: StyleBoxFlat = _mask_pips[i].get_theme_stylebox("panel") as StyleBoxFlat
			m_st.bg_color = Color(0.92, 0.90, 0.86, 1.0) if intact else Color(0.09, 0.11, 0.17, 0.9)
			m_st.border_color = pip_border if intact else _SURFACE_BORDER
			m_st.set_border_width_all(2 if intact else 1)
		_lantern_row.visible = is_hearth
		if is_empty_house:
			var eh_hp: float = clampf(float(state.get("boss_empty_house_hp", Tuning.MATRON_EMPTY_HOUSE_HP)), 0.0, Tuning.MATRON_EMPTY_HOUSE_HP)
			_disp_boss = lerpf(_disp_boss, eh_hp / Tuning.MATRON_EMPTY_HOUSE_HP, smooth)
			_boss_bar_fill.color = _EMPTY_HOUSE_COLOR
			var won_clash: bool = bool(state.get("boss_clash_won", false))
			_boss_phase_label.text = "Empty House · clash +25% dmg" if won_clash else "Empty House · form copy"
			_boss_hp_text.text = "%d / %d" % [int(ceilf(eh_hp)), int(roundf(Tuning.MATRON_EMPTY_HOUSE_HP))]
		elif is_hearth:
			var hearth_hp: float = clampf(float(state.get("boss_hearth_hp", 0.0)), 0.0, Tuning.MATRON_HEARTH_HP)
			_disp_boss = lerpf(_disp_boss, hearth_hp / Tuning.MATRON_HEARTH_HP, smooth)
			_boss_bar_fill.color = _EMBER_COLOR
			_boss_phase_label.text = "Hearth exposed"
			_boss_hp_text.text = "%d / %d" % [int(ceilf(hearth_hp)), int(roundf(Tuning.MATRON_HEARTH_HP))]
			var lit: int = int(state.get("boss_lit_lanterns", 0))
			for j: int in range(_lantern_pips.size()):
				var on: bool = j < lit
				var l_st: StyleBoxFlat = _lantern_pips[j].get_theme_stylebox("panel") as StyleBoxFlat
				l_st.bg_color = _EMBER_COLOR if on else _TRACK_BG
				l_st.border_color = _AMBER if on else _SURFACE_BORDER
		else:
			var max_mask_pool: float = float(Tuning.MATRON_MASKS) * Tuning.MATRON_MASK_HP
			_disp_boss = lerpf(_disp_boss, mask_hp_sum / maxf(1.0, max_mask_pool), smooth)
			_boss_bar_fill.color = _BOSS_MASK_COLOR
			_boss_phase_label.text = "Masks · break %d more to open ribs" % maxi(0, Tuning.MATRON_OPEN_AT - broken)
			_boss_hp_text.text = "%d / %d" % [int(ceilf(mask_hp_sum)), int(roundf(max_mask_pool))]
		_boss_bar_fill.anchor_right = clampf(_disp_boss, 0.0, 1.0)


func _update_clash_overlay(state: Dictionary) -> void:
	if _clash_panel == null:
		return
	var c_state: StringName = state.get("clash_state", RealmState.CLASH_IDLE) as StringName
	var c_timer: float = maxf(0.0, float(state.get("clash_timer", 0.0)))
	var c_cursor: float = float(state.get("clash_cursor", 0.0))
	var c_fb_left: float = maxf(0.0, float(state.get("clash_feedback_left", 0.0)))
	var c_last: StringName = state.get("clash_last_result", &"") as StringName

	if c_state == RealmState.CLASH_PROMPT:
		_clash_panel.visible = true
		_clash_title.text = "Press [%s] to Clash!" % _realm_key_short
		_clash_title.add_theme_color_override("font_color", _REALM_READY_COLOR)
		_clash_sub.text = "Empty House opening · %.1fs" % c_timer
		_clash_prompt_track.visible = true
		_clash_prompt_fill.anchor_right = clampf(c_timer / Tuning.CLASH_PROMPT_TIME, 0.0, 1.0)
		_clash_bar_view.visible = false
	elif c_state == RealmState.CLASH_BAR:
		_clash_panel.visible = true
		_clash_title.text = "REALM CLASH · Press [%s] in gold!" % _realm_key_short
		_clash_title.add_theme_color_override("font_color", _REALM_READY_COLOR)
		_clash_sub.text = "Win: 4s stun + 25% Phase 3 damage · %.1fs" % c_timer
		_clash_prompt_track.visible = false
		_clash_bar_view.visible = true
		_clash_bar_view.set_cursor(c_cursor)
	elif c_fb_left > 0.0 and c_last != &"":
		_clash_panel.visible = true
		_clash_prompt_track.visible = false
		_clash_bar_view.visible = false
		if c_last == RealmState.CLASH_WON:
			_clash_title.text = "CLASH WON"
			_clash_title.add_theme_color_override("font_color", _REALM_READY_COLOR)
			_clash_sub.text = "Matron stunned 4.0s · +25% Phase 3 damage"
		else:
			_clash_title.text = "EMPTY HOUSE OPENED"
			_clash_title.add_theme_color_override("font_color", _EMPTY_HOUSE_COLOR)
			_clash_sub.text = "Watch the sliding doors and copied Forms"
	else:
		_clash_panel.visible = false


func _apply_spirit_flash_visual() -> void:
	if _spirit_bar_fill == null or _spirit_track == null:
		return
	var t: float = clampf(_spirit_flash_left / _SPIRIT_FLASH_DURATION, 0.0, 1.0)
	_spirit_bar_fill.color = _SPIRIT_COLOR.lerp(_REFUSE_COLOR, t)
	var border_col: Color = _SURFACE_BORDER.lerp(_REFUSE_COLOR, t)
	var sp_st: StyleBoxFlat = _spirit_track.get_theme_stylebox("panel") as StyleBoxFlat
	sp_st.border_color = border_col
	sp_st.set_border_width_all(2 if t > 0.05 else 1)


func _mask_pip_border(index: int) -> Color:
	var kind: StringName = MatronBrain.mask_type(index)
	if kind == MatronBrain.ATK_CRY:
		return Color(0.42, 0.78, 0.95, 1.0)
	if kind == MatronBrain.ATK_PULL:
		return _AMBER
	return Color(0.86, 0.32, 0.34, 1.0)


func _short_key(label: String) -> String:
	return BindingsStore.short_key(label)


func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 8) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(radius)
	return b


func _make_bar_track(height: float, fill_col: Color) -> Dictionary:
	var track := PanelContainer.new()
	track.custom_minimum_size = Vector2(240, height)
	track.add_theme_stylebox_override("panel", _make_box(_TRACK_BG, _SURFACE_BORDER, 1, 5))
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(holder)
	var fill := ColorRect.new()
	fill.color = fill_col
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_right = 1.0
	fill.anchor_bottom = 1.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fill)
	return {"track": track, "fill": fill}


func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)

	_hud_root.add_child(CrosshairView.new())

	# Top-center: Night clock + Matron boss bar
	var top_box := VBoxContainer.new()
	top_box.anchor_left = 0.5
	top_box.anchor_right = 0.5
	top_box.anchor_top = 0.0
	top_box.offset_left = -260.0
	top_box.offset_right = 260.0
	top_box.offset_top = 18.0
	top_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top_box.add_theme_constant_override("separation", 10)
	top_box.alignment = BoxContainer.ALIGNMENT_CENTER
	top_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(top_box)

	var clock_wrap := CenterContainer.new()
	clock_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_child(clock_wrap)

	var clock_panel := PanelContainer.new()
	var cp_style: StyleBoxFlat = _make_box(_SURFACE_BG, _SURFACE_BORDER, 1, 10)
	cp_style.content_margin_left = 18
	cp_style.content_margin_right = 18
	cp_style.content_margin_top = 8
	cp_style.content_margin_bottom = 8
	clock_panel.add_theme_stylebox_override("panel", cp_style)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_wrap.add_child(clock_panel)

	var clock_col := VBoxContainer.new()
	clock_col.add_theme_constant_override("separation", 4)
	clock_col.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_panel.add_child(clock_col)

	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 12)
	clock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_col.add_child(clock_row)

	_clock_label = Label.new()
	_clock_label.text = "00:00 / 10:00"
	_clock_label.add_theme_font_size_override("font_size", 16)
	_clock_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	clock_row.add_child(_clock_label)

	_phase_label = Label.new()
	_phase_label.text = "Dusk"
	_phase_label.add_theme_font_size_override("font_size", 13)
	_phase_label.add_theme_color_override("font_color", _TEXT_MUTED)
	clock_row.add_child(_phase_label)

	_sandbox_badge = PanelContainer.new()
	_sandbox_badge.visible = false
	_sandbox_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_style: StyleBoxFlat = _make_box(Color(0.26, 0.17, 0.06, 0.92), _AMBER, 1, 5)
	sb_style.content_margin_left = 8
	sb_style.content_margin_right = 8
	sb_style.content_margin_top = 2
	sb_style.content_margin_bottom = 2
	_sandbox_badge.add_theme_stylebox_override("panel", sb_style)
	clock_row.add_child(_sandbox_badge)

	var sb_lbl := Label.new()
	sb_lbl.text = "SANDBOX"
	sb_lbl.add_theme_font_size_override("font_size", 11)
	sb_lbl.add_theme_color_override("font_color", _AMBER)
	_sandbox_badge.add_child(sb_lbl)

	_blood_moon_label = Label.new()
	_blood_moon_label.visible = false
	_blood_moon_label.add_theme_font_size_override("font_size", 12)
	_blood_moon_label.add_theme_color_override("font_color", _REFUSE_COLOR)
	clock_row.add_child(_blood_moon_label)

	_embers_label = Label.new()
	_embers_label.text = "Embers +0 (0)"
	_embers_label.add_theme_font_size_override("font_size", 12)
	_embers_label.add_theme_color_override("font_color", _AMBER)
	clock_row.add_child(_embers_label)

	var pressure_row := HBoxContainer.new()
	pressure_row.add_theme_constant_override("separation", 14)
	pressure_row.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_col.add_child(pressure_row)

	_blight_label = Label.new()
	_blight_label.text = "Blight: Dusk"
	_blight_label.add_theme_font_size_override("font_size", 12)
	_blight_label.add_theme_color_override("font_color", _TEXT_MUTED)
	pressure_row.add_child(_blight_label)

	_dawn_label = Label.new()
	_dawn_label.text = "Dawn +0%"
	_dawn_label.add_theme_font_size_override("font_size", 12)
	_dawn_label.add_theme_color_override("font_color", _TEXT_MUTED)
	pressure_row.add_child(_dawn_label)

	var boss_wrap := CenterContainer.new()
	boss_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_child(boss_wrap)

	_boss_panel = PanelContainer.new()
	_boss_panel.custom_minimum_size = Vector2(500, 0)
	_boss_panel.visible = false
	var bp_style: StyleBoxFlat = _make_box(_SURFACE_BG, _SURFACE_BORDER, 1, 12)
	bp_style.content_margin_left = 18
	bp_style.content_margin_right = 18
	bp_style.content_margin_top = 12
	bp_style.content_margin_bottom = 12
	_boss_panel.add_theme_stylebox_override("panel", bp_style)
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_wrap.add_child(_boss_panel)

	var boss_col := VBoxContainer.new()
	boss_col.add_theme_constant_override("separation", 7)
	_boss_panel.add_child(boss_col)

	var boss_head := HBoxContainer.new()
	boss_col.add_child(boss_head)

	var boss_name := Label.new()
	boss_name.text = "Hundred-Mask Matron"
	boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss_name.add_theme_font_size_override("font_size", 15)
	boss_name.add_theme_color_override("font_color", _TEXT_PRIMARY)
	boss_head.add_child(boss_name)

	_boss_hp_text = Label.new()
	_boss_hp_text.text = "240 / 240"
	_boss_hp_text.add_theme_font_size_override("font_size", 13)
	_boss_hp_text.add_theme_color_override("font_color", _TEXT_MUTED)
	boss_head.add_child(_boss_hp_text)

	var boss_bar: Dictionary = _make_bar_track(12.0, _BOSS_MASK_COLOR)
	var boss_track: PanelContainer = boss_bar["track"] as PanelContainer
	boss_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_bar_fill = boss_bar["fill"] as ColorRect
	boss_col.add_child(boss_track)

	var pips_row := HBoxContainer.new()
	pips_row.add_theme_constant_override("separation", 10)
	boss_col.add_child(pips_row)

	var mask_strip := HBoxContainer.new()
	mask_strip.add_theme_constant_override("separation", 5)
	pips_row.add_child(mask_strip)
	for _i: int in range(Tuning.MATRON_MASKS):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(18, 12)
		pip.add_theme_stylebox_override("panel", _make_box(Color(0.92, 0.90, 0.86, 1.0), _SURFACE_BORDER, 2, 3))
		mask_strip.add_child(pip)
		_mask_pips.append(pip)

	_boss_phase_label = Label.new()
	_boss_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_phase_label.add_theme_font_size_override("font_size", 12)
	_boss_phase_label.add_theme_color_override("font_color", _TEXT_MUTED)
	pips_row.add_child(_boss_phase_label)

	_lantern_row = HBoxContainer.new()
	_lantern_row.visible = false
	_lantern_row.add_theme_constant_override("separation", 4)
	pips_row.add_child(_lantern_row)
	for _j: int in range(Tuning.MATRON_LANTERNS):
		var l_pip := Panel.new()
		l_pip.custom_minimum_size = Vector2(12, 12)
		l_pip.add_theme_stylebox_override("panel", _make_box(_TRACK_BG, _SURFACE_BORDER, 1, 4))
		_lantern_row.add_child(l_pip)
		_lantern_pips.append(l_pip)

	# Bottom-left: HP, Spirit, and Lantern Flare charges
	var bl_panel := PanelContainer.new()
	bl_panel.anchor_left = 0.0
	bl_panel.anchor_top = 1.0
	bl_panel.anchor_bottom = 1.0
	bl_panel.offset_left = 24.0
	bl_panel.offset_top = -196.0
	bl_panel.offset_right = 316.0
	bl_panel.offset_bottom = -22.0
	bl_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var bl_style: StyleBoxFlat = _make_box(_SURFACE_BG, _SURFACE_BORDER, 1, 12)
	bl_style.content_margin_left = 16
	bl_style.content_margin_right = 16
	bl_style.content_margin_top = 12
	bl_style.content_margin_bottom = 12
	bl_panel.add_theme_stylebox_override("panel", bl_style)
	bl_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(bl_panel)

	var bl_col := VBoxContainer.new()
	bl_col.add_theme_constant_override("separation", 8)
	bl_panel.add_child(bl_col)

	var hp_row := HBoxContainer.new()
	bl_col.add_child(hp_row)
	var hp_lbl := Label.new()
	hp_lbl.text = "HP"
	hp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_lbl.add_theme_font_size_override("font_size", 12)
	hp_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	hp_row.add_child(hp_lbl)
	_hp_value_label = Label.new()
	_hp_value_label.text = "100 / 100"
	_hp_value_label.add_theme_font_size_override("font_size", 12)
	_hp_value_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	hp_row.add_child(_hp_value_label)

	var hp_bar: Dictionary = _make_bar_track(12.0, _HP_COLOR)
	_hp_bar_fill = hp_bar["fill"] as ColorRect
	bl_col.add_child(hp_bar["track"] as PanelContainer)

	var sp_row := HBoxContainer.new()
	bl_col.add_child(sp_row)
	var sp_lbl := Label.new()
	sp_lbl.text = "Spirit"
	sp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_lbl.add_theme_font_size_override("font_size", 12)
	sp_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	sp_row.add_child(sp_lbl)
	_spirit_value_label = Label.new()
	_spirit_value_label.text = "50 / 100"
	_spirit_value_label.add_theme_font_size_override("font_size", 12)
	_spirit_value_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	sp_row.add_child(_spirit_value_label)

	var sp_bar: Dictionary = _make_bar_track(10.0, _SPIRIT_COLOR)
	_spirit_track = sp_bar["track"] as PanelContainer
	_spirit_bar_fill = sp_bar["fill"] as ColorRect
	bl_col.add_child(_spirit_track)

	var flare_row := HBoxContainer.new()
	flare_row.add_theme_constant_override("separation", 8)
	bl_col.add_child(flare_row)
	var flare_title := Label.new()
	flare_title.text = "Flare"
	flare_title.add_theme_font_size_override("font_size", 12)
	flare_title.add_theme_color_override("font_color", _TEXT_MUTED)
	flare_row.add_child(flare_title)
	for _k: int in range(Tuning.LANTERN_FLARE_CHARGES):
		var fp := Panel.new()
		fp.custom_minimum_size = Vector2(14, 14)
		fp.add_theme_stylebox_override("panel", _make_box(_AMBER, _AMBER, 1, 4))
		flare_row.add_child(fp)
		_flare_pips.append(fp)
	_flare_count_label = Label.new()
	_flare_count_label.text = "3 / 3"
	_flare_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flare_count_label.add_theme_font_size_override("font_size", 12)
	_flare_count_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	flare_row.add_child(_flare_count_label)
	_flare_key_label = Label.new()
	_flare_key_label.text = "R"
	_flare_key_label.add_theme_font_size_override("font_size", 12)
	_flare_key_label.add_theme_color_override("font_color", _AMBER)
	flare_row.add_child(_flare_key_label)

	var oil_row := HBoxContainer.new()
	bl_col.add_child(oil_row)
	var oil_lbl := Label.new()
	oil_lbl.text = "Lantern Oil"
	oil_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	oil_lbl.add_theme_font_size_override("font_size", 12)
	oil_lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	oil_row.add_child(oil_lbl)
	_oil_value_label = Label.new()
	_oil_value_label.text = "100%"
	_oil_value_label.add_theme_font_size_override("font_size", 12)
	_oil_value_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	oil_row.add_child(_oil_value_label)

	var oil_bar: Dictionary = _make_bar_track(8.0, _AMBER)
	_oil_bar_fill = oil_bar["fill"] as ColorRect
	bl_col.add_child(oil_bar["track"] as PanelContainer)

	# Bottom-right: Active + carried Styles and 3 radial Form cooldown rings
	var br_panel := PanelContainer.new()
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -284.0
	br_panel.offset_right = -24.0
	br_panel.offset_top = -196.0
	br_panel.offset_bottom = -22.0
	br_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	br_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var br_style: StyleBoxFlat = _make_box(_SURFACE_BG, _SURFACE_BORDER, 1, 12)
	br_style.content_margin_left = 16
	br_style.content_margin_right = 16
	br_style.content_margin_top = 12
	br_style.content_margin_bottom = 12
	br_panel.add_theme_stylebox_override("panel", br_style)
	br_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(br_panel)

	var br_col := VBoxContainer.new()
	br_col.add_theme_constant_override("separation", 10)
	br_panel.add_child(br_col)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 8)
	br_col.add_child(style_row)

	_slot0_pill = PanelContainer.new()
	var ep_style: StyleBoxFlat = _make_box(_TRACK_BG, _EMBER_COLOR, 1, 8)
	ep_style.content_margin_left = 10
	ep_style.content_margin_right = 10
	ep_style.content_margin_top = 3
	ep_style.content_margin_bottom = 3
	_slot0_pill.add_theme_stylebox_override("panel", ep_style)
	_slot0_pill_label = Label.new()
	_slot0_pill_label.text = "Ember"
	_slot0_pill_label.add_theme_font_size_override("font_size", 12)
	_slot0_pill.add_child(_slot0_pill_label)
	style_row.add_child(_slot0_pill)

	_slot1_pill = PanelContainer.new()
	var mp_style: StyleBoxFlat = _make_box(_TRACK_BG, _SURFACE_BORDER, 1, 8)
	mp_style.content_margin_left = 10
	mp_style.content_margin_right = 10
	mp_style.content_margin_top = 3
	mp_style.content_margin_bottom = 3
	_slot1_pill.add_theme_stylebox_override("panel", mp_style)
	_slot1_pill_label = Label.new()
	_slot1_pill_label.text = "Moonlight"
	_slot1_pill_label.add_theme_font_size_override("font_size", 12)
	_slot1_pill.add_child(_slot1_pill_label)
	style_row.add_child(_slot1_pill)

	_switch_key_label = Label.new()
	_switch_key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_switch_key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_switch_key_label.add_theme_font_size_override("font_size", 11)
	_switch_key_label.add_theme_color_override("font_color", _TEXT_MUTED)
	style_row.add_child(_switch_key_label)

	var ring_row := HBoxContainer.new()
	ring_row.add_theme_constant_override("separation", 12)
	ring_row.alignment = BoxContainer.ALIGNMENT_CENTER
	br_col.add_child(ring_row)
	for _r: int in range(3):
		var ring := CooldownRing.new()
		ring_row.add_child(ring)
		_form_rings.append(ring)

	var realm_head := HBoxContainer.new()
	br_col.add_child(realm_head)
	_realm_label = Label.new()
	_realm_label.text = "Realm 0%"
	_realm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_realm_label.add_theme_font_size_override("font_size", 11)
	_realm_label.add_theme_color_override("font_color", _TEXT_MUTED)
	realm_head.add_child(_realm_label)
	_realm_key_label = Label.new()
	_realm_key_label.text = "[X]"
	_realm_key_label.add_theme_font_size_override("font_size", 11)
	_realm_key_label.add_theme_color_override("font_color", _AMBER)
	realm_head.add_child(_realm_key_label)

	var realm_bar: Dictionary = _make_bar_track(8.0, _REALM_CHARGE_COLOR)
	var r_track: PanelContainer = realm_bar["track"] as PanelContainer
	r_track.custom_minimum_size = Vector2(220, 8.0)
	_realm_bar_fill = realm_bar["fill"] as ColorRect
	_realm_bar_fill.anchor_right = 0.0
	br_col.add_child(r_track)

	# Center-lower Realm Clash prompt & moving timing-bar overlay
	_clash_panel = PanelContainer.new()
	_clash_panel.visible = false
	_clash_panel.anchor_left = 0.5
	_clash_panel.anchor_right = 0.5
	_clash_panel.anchor_top = 0.68
	_clash_panel.offset_left = -210.0
	_clash_panel.offset_right = 210.0
	_clash_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cl_style: StyleBoxFlat = _make_box(Color(0.05, 0.07, 0.13, 0.94), _AMBER, 2, 12)
	cl_style.content_margin_left = 20
	cl_style.content_margin_right = 20
	cl_style.content_margin_top = 12
	cl_style.content_margin_bottom = 14
	_clash_panel.add_theme_stylebox_override("panel", cl_style)
	_hud_root.add_child(_clash_panel)

	var cl_col := VBoxContainer.new()
	cl_col.add_theme_constant_override("separation", 8)
	cl_col.alignment = BoxContainer.ALIGNMENT_CENTER
	cl_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clash_panel.add_child(cl_col)

	_clash_title = Label.new()
	_clash_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clash_title.add_theme_font_size_override("font_size", 17)
	_clash_title.add_theme_color_override("font_color", _REALM_READY_COLOR)
	cl_col.add_child(_clash_title)

	_clash_bar_view = ClashBarView.new()
	_clash_bar_view.visible = false
	cl_col.add_child(_clash_bar_view)

	var cp_bar: Dictionary = _make_bar_track(8.0, _REALM_READY_COLOR)
	_clash_prompt_track = cp_bar["track"] as PanelContainer
	_clash_prompt_track.custom_minimum_size = Vector2(360, 8.0)
	_clash_prompt_track.visible = false
	_clash_prompt_fill = cp_bar["fill"] as ColorRect
	cl_col.add_child(_clash_prompt_track)

	_clash_sub = Label.new()
	_clash_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clash_sub.add_theme_font_size_override("font_size", 12)
	_clash_sub.add_theme_color_override("font_color", _TEXT_MUTED)
	cl_col.add_child(_clash_sub)

	# Lower-center world interact prompt pill
	_interact_panel = PanelContainer.new()
	_interact_panel.visible = false
	_interact_panel.anchor_left = 0.5
	_interact_panel.anchor_right = 0.5
	_interact_panel.anchor_top = 0.78
	_interact_panel.offset_left = -220.0
	_interact_panel.offset_right = 220.0
	_interact_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ip_style: StyleBoxFlat = _make_box(Color(0.055, 0.078, 0.145, 0.92), _FOCUS_AMBER, 1, 10)
	ip_style.content_margin_left = 18
	ip_style.content_margin_right = 18
	ip_style.content_margin_top = 8
	ip_style.content_margin_bottom = 8
	_interact_panel.add_theme_stylebox_override("panel", ip_style)
	_hud_root.add_child(_interact_panel)

	_interact_label = Label.new()
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_label.add_theme_font_size_override("font_size", 14)
	_interact_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_interact_panel.add_child(_interact_label)

	# Win / lose overlay
	_end_overlay = Control.new()
	_end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.visible = false
	add_child(_end_overlay)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = _SCRIM_BG
	_end_overlay.add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_overlay.add_child(center)

	_end_panel = PanelContainer.new()
	_end_panel.custom_minimum_size = Vector2(460, 0)
	var end_style: StyleBoxFlat = _make_box(Color(0.055, 0.078, 0.145, 0.96), _SURFACE_BORDER, 1, 14)
	end_style.content_margin_left = 32
	end_style.content_margin_right = 32
	end_style.content_margin_top = 28
	end_style.content_margin_bottom = 28
	_end_panel.add_theme_stylebox_override("panel", end_style)
	center.add_child(_end_panel)

	var end_col := VBoxContainer.new()
	end_col.add_theme_constant_override("separation", 16)
	end_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_panel.add_child(end_col)

	_end_title = Label.new()
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_title.add_theme_font_size_override("font_size", 24)
	_end_title.add_theme_color_override("font_color", _TEXT_PRIMARY)
	end_col.add_child(_end_title)

	_end_summary = Label.new()
	_end_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_end_summary.add_theme_font_size_override("font_size", 14)
	_end_summary.add_theme_color_override("font_color", _TEXT_MUTED)
	end_col.add_child(_end_summary)

	var btn_wrap := HBoxContainer.new()
	btn_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_wrap.add_theme_constant_override("separation", 12)
	end_col.add_child(btn_wrap)

	_retry_btn = Button.new()
	_retry_btn.text = "Try again"
	_retry_btn.custom_minimum_size = Vector2(160, 44)
	_retry_btn.add_theme_font_size_override("font_size", 15)
	_retry_btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_retry_btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	_retry_btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)
	var btn_norm: StyleBoxFlat = _make_box(Color(0.10, 0.14, 0.24, 1.0), _FOCUS_AMBER, 1, 8)
	var btn_hov: StyleBoxFlat = _make_box(Color(0.14, 0.20, 0.33, 1.0), _FOCUS_AMBER, 2, 8)
	var btn_prs: StyleBoxFlat = _make_box(Color(0.08, 0.11, 0.20, 1.0), _FOCUS_AMBER, 2, 8)
	_retry_btn.add_theme_stylebox_override("normal", btn_norm)
	_retry_btn.add_theme_stylebox_override("hover", btn_hov)
	_retry_btn.add_theme_stylebox_override("pressed", btn_prs)
	_retry_btn.add_theme_stylebox_override("focus", btn_hov)
	_retry_btn.pressed.connect(trigger_retry)
	btn_wrap.add_child(_retry_btn)

	_hub_btn = Button.new()
	_hub_btn.text = "Return to Hinomori"
	_hub_btn.custom_minimum_size = Vector2(180, 44)
	_hub_btn.add_theme_font_size_override("font_size", 15)
	_hub_btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_hub_btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	_hub_btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)
	var h_norm: StyleBoxFlat = _make_box(Color(0.10, 0.14, 0.24, 1.0), _SURFACE_BORDER, 1, 8)
	_hub_btn.add_theme_stylebox_override("normal", h_norm)
	_hub_btn.add_theme_stylebox_override("hover", btn_hov)
	_hub_btn.add_theme_stylebox_override("pressed", btn_prs)
	_hub_btn.add_theme_stylebox_override("focus", btn_hov)
	_hub_btn.pressed.connect(trigger_return_to_hub)
	btn_wrap.add_child(_hub_btn)
