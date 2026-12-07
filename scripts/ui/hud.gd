class_name HudOverlay
extends CanvasLayer

signal retry_requested()

const WIN_TITLE: String = "Dawn breaks - to be continued (Phase 3)"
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
const _MOON_COLOR := Color(0.58, 0.78, 1.0, 1.0)
const _BOSS_MASK_COLOR := Color(0.78, 0.22, 0.28, 1.0)
const _SPIRIT_FLASH_DURATION: float = 0.38
const _EMBER_FORM_NAMES: Array[String] = ["Slash", "Orb", "Dash"]
const _MOON_FORM_NAMES: Array[String] = ["Cut", "Guard", "Blink"]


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


var _hud_root: Control
var _clock_label: Label
var _phase_label: Label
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

var _ember_pill: PanelContainer
var _ember_pill_label: Label
var _moon_pill: PanelContainer
var _moon_pill_label: Label
var _switch_key_label: Label
var _form_rings: Array[CooldownRing] = []

var _end_overlay: Control
var _end_panel: PanelContainer
var _end_title: Label
var _end_summary: Label
var _retry_btn: Button
var _end_tween: Tween = null

var _spirit_flash_left: float = 0.0
var _disp_hp: float = 1.0
var _disp_spirit: float = 0.5
var _disp_boss: float = 1.0
var _last_flare_charges: int = -1
var _last_active_style: StringName = &""
var _last_sandbox_active: bool = false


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


func is_end_screen_visible() -> bool:
	return _end_overlay != null and _end_overlay.visible


func is_sandbox_badge_visible() -> bool:
	return _sandbox_badge != null and _sandbox_badge.visible


func get_phase_text() -> String:
	return _phase_label.text if _phase_label != null else ""


func get_outcome_title() -> String:
	return _end_title.text if _end_title != null else ""


func trigger_retry() -> void:
	retry_requested.emit()


func show_outcome(outcome: StringName, survived_seconds: float, broken_masks: int) -> void:
	if _end_overlay == null:
		return
	var won: bool = (outcome == NightState.OUTCOME_WON)
	_end_title.text = WIN_TITLE if won else LOSE_TITLE
	_end_title.add_theme_color_override("font_color", _AMBER if won else _TEXT_PRIMARY)
	_end_summary.text = "Night time %s  |  Masks broken %d / %d" % [
		NightState.format_seconds(survived_seconds),
		broken_masks,
		Tuning.MATRON_MASKS,
	]
	_end_overlay.visible = true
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

	var active_style: StringName = state.get("active_style", Arsenal.STYLE_EMBER) as StringName
	var is_ember: bool = (active_style == Arsenal.STYLE_EMBER)
	if active_style != _last_active_style:
		_last_active_style = active_style
		var ep: StyleBoxFlat = _ember_pill.get_theme_stylebox("panel") as StyleBoxFlat
		ep.bg_color = Color(0.28, 0.13, 0.07, 0.94) if is_ember else _TRACK_BG
		ep.border_color = _EMBER_COLOR if is_ember else _SURFACE_BORDER
		ep.set_border_width_all(2 if is_ember else 1)
		_ember_pill_label.add_theme_color_override("font_color", _TEXT_PRIMARY if is_ember else _TEXT_MUTED)
		var mp: StyleBoxFlat = _moon_pill.get_theme_stylebox("panel") as StyleBoxFlat
		mp.bg_color = Color(0.11, 0.18, 0.30, 0.94) if not is_ember else _TRACK_BG
		mp.border_color = _MOON_COLOR if not is_ember else _SURFACE_BORDER
		mp.set_border_width_all(2 if not is_ember else 1)
		_moon_pill_label.add_theme_color_override("font_color", _TEXT_PRIMARY if not is_ember else _TEXT_MUTED)

	var cds: Array = state.get("cd", [0.0, 0.0, 0.0]) as Array
	var cd_maxs: Array = state.get("cd_max", [0.35, 2.0, 1.5]) as Array
	var names: Array[String] = _EMBER_FORM_NAMES if is_ember else _MOON_FORM_NAMES
	var accent: Color = _EMBER_COLOR if is_ember else _MOON_COLOR
	for i: int in range(3):
		var left: float = float(cds[i]) if i < cds.size() else 0.0
		var dur: float = maxf(0.01, float(cd_maxs[i]) if i < cd_maxs.size() else 1.0)
		var next_ratio: float = clampf(left / dur, 0.0, 1.0) if left > 0.01 else 0.0
		var next_cd: String = "%.1f" % left if left > 0.05 else ""
		_form_rings[i].set_ring(accent, names[i], next_ratio, next_cd)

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

	var show_boss: bool = boss_awake and boss_phase != MatronBrain.PHASE_DEFEATED and boss_phase != MatronBrain.PHASE_ASLEEP
	_boss_panel.visible = show_boss
	if show_boss:
		var masks: Array = state.get("boss_masks", []) as Array
		var mask_hp_sum: float = 0.0
		var broken: int = 0
		for i: int in range(_mask_pips.size()):
			var m_hp: float = float(masks[i]) if i < masks.size() else 0.0
			mask_hp_sum += maxf(0.0, m_hp)
			var intact: bool = m_hp > 0.0
			if not intact:
				broken += 1
			var pip_border: Color = _mask_pip_border(i)
			var m_st: StyleBoxFlat = _mask_pips[i].get_theme_stylebox("panel") as StyleBoxFlat
			m_st.bg_color = Color(0.92, 0.90, 0.86, 1.0) if intact else Color(0.09, 0.11, 0.17, 0.9)
			m_st.border_color = pip_border if intact else _SURFACE_BORDER
			m_st.set_border_width_all(2 if intact else 1)
		var is_hearth: bool = (boss_phase == MatronBrain.PHASE_HEARTH)
		_lantern_row.visible = is_hearth
		if is_hearth:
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
	var primary: String = label.split(" / ")[0].strip_edges()
	match primary.to_lower():
		"left click":
			return "LMB"
		"right click":
			return "RMB"
		"middle click":
			return "MMB"
		"mouse 4":
			return "M4"
		"mouse 5":
			return "M5"
		"left shift":
			return "Shift"
		"right shift":
			return "RShift"
		"left ctrl":
			return "LCtrl"
		"right ctrl":
			return "RCtrl"
		"left alt":
			return "LAlt"
		"right alt":
			return "RAlt"
		_:
			return primary.substr(0, 6) if primary.length() > 6 else primary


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
	top_box.offset_left = -250.0
	top_box.offset_right = 250.0
	top_box.offset_top = 18.0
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

	var clock_row := HBoxContainer.new()
	clock_row.add_theme_constant_override("separation", 12)
	clock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	clock_panel.add_child(clock_row)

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

	_boss_panel = PanelContainer.new()
	_boss_panel.visible = false
	var bp_style: StyleBoxFlat = _make_box(_SURFACE_BG, _SURFACE_BORDER, 1, 12)
	bp_style.content_margin_left = 18
	bp_style.content_margin_right = 18
	bp_style.content_margin_top = 12
	bp_style.content_margin_bottom = 12
	_boss_panel.add_theme_stylebox_override("panel", bp_style)
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_box.add_child(_boss_panel)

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
	bl_panel.offset_top = -156.0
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

	# Bottom-right: Active + carried Styles and 3 radial Form cooldown rings
	var br_panel := PanelContainer.new()
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -284.0
	br_panel.offset_right = -24.0
	br_panel.offset_top = -156.0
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

	_ember_pill = PanelContainer.new()
	var ep_style: StyleBoxFlat = _make_box(_TRACK_BG, _EMBER_COLOR, 1, 8)
	ep_style.content_margin_left = 10
	ep_style.content_margin_right = 10
	ep_style.content_margin_top = 3
	ep_style.content_margin_bottom = 3
	_ember_pill.add_theme_stylebox_override("panel", ep_style)
	_ember_pill_label = Label.new()
	_ember_pill_label.text = "Ember"
	_ember_pill_label.add_theme_font_size_override("font_size", 12)
	_ember_pill.add_child(_ember_pill_label)
	style_row.add_child(_ember_pill)

	_moon_pill = PanelContainer.new()
	var mp_style: StyleBoxFlat = _make_box(_TRACK_BG, _SURFACE_BORDER, 1, 8)
	mp_style.content_margin_left = 10
	mp_style.content_margin_right = 10
	mp_style.content_margin_top = 3
	mp_style.content_margin_bottom = 3
	_moon_pill.add_theme_stylebox_override("panel", mp_style)
	_moon_pill_label = Label.new()
	_moon_pill_label.text = "Moonlight"
	_moon_pill_label.add_theme_font_size_override("font_size", 12)
	_moon_pill.add_child(_moon_pill_label)
	style_row.add_child(_moon_pill)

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

	var btn_wrap := CenterContainer.new()
	end_col.add_child(btn_wrap)

	_retry_btn = Button.new()
	_retry_btn.text = "Try again"
	_retry_btn.custom_minimum_size = Vector2(180, 44)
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
