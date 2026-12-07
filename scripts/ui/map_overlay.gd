class_name MapOverlay
extends CanvasLayer

signal closed()

const _BG_DIM := Color(0.025, 0.038, 0.075, 0.82)
const _PANEL_BG := Color(0.055, 0.078, 0.145, 0.96)
const _PANEL_BORDER := Color(0.20, 0.27, 0.42, 1.0)
const _BTN_BG := Color(0.10, 0.14, 0.24, 1.0)
const _BTN_HOVER := Color(0.14, 0.20, 0.33, 1.0)
const _BTN_PRESS := Color(0.08, 0.11, 0.20, 1.0)
const _FOCUS_AMBER := Color(0.90, 0.61, 0.31, 1.0)
const _AMBER := Color(0.95, 0.68, 0.30, 1.0)
const _MOON := Color(0.58, 0.78, 1.0, 1.0)
const _CRIMSON := Color(0.86, 0.30, 0.28, 1.0)
const _EMERALD := Color(0.46, 0.88, 0.66, 1.0)
const _CREAM := Color(0.95, 0.91, 0.84, 1.0)
const _SLATE := Color(0.56, 0.65, 0.80, 1.0)
const _TEXT_PRIMARY := Color(0.95, 0.91, 0.84, 1.0)
const _TEXT_MUTED := Color(0.68, 0.75, 0.88, 1.0)


class LegendSwatch:
	extends Control

	var shape: StringName = &"circle"
	var color: Color = Color.WHITE
	var filled: bool = true

	func _init(p_shape: StringName = &"circle", p_color: Color = Color.WHITE, p_filled: bool = true) -> void:
		shape = p_shape
		color = p_color
		filled = p_filled
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		match shape:
			&"diamond":
				var pts := PackedVector2Array([
					c + Vector2(0.0, -5.5),
					c + Vector2(5.5, 0.0),
					c + Vector2(0.0, 5.5),
					c + Vector2(-5.5, 0.0),
				])
				if filled:
					draw_colored_polygon(pts, color)
				else:
					draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), color, 1.8, true)
			&"ring":
				draw_arc(c, 5.0, 0.0, TAU, 20, color, 1.8, true)
			&"square":
				draw_rect(Rect2(c - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), color, filled, 1.5)
			&"arrow":
				var pts := PackedVector2Array([
					c + Vector2(0.0, -6.0),
					c + Vector2(4.8, 5.0),
					c + Vector2(0.0, 2.2),
					c + Vector2(-4.8, 5.0),
				])
				draw_colored_polygon(pts, color)
			_:
				if filled:
					draw_circle(c, 4.5, color)
				else:
					draw_arc(c, 4.5, 0.0, TAU, 18, color, 1.8, true)


class MapCanvas:
	extends Control

	const _ARCHETYPE_LABELS: Dictionary = {
		&"farmhouse_cluster": "Farmhouse",
		&"graveyard": "Graveyard",
		&"pond_shrine": "Pond Shrine",
		&"bamboo_grove": "Bamboo",
	}

	var snapshot: Dictionary = {}

	func _ready() -> void:
		custom_minimum_size = Vector2(460, 460)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_snapshot(next: Dictionary) -> void:
		snapshot = next
		queue_redraw()

	func _world_to_canvas(pos_xz: Vector2, rect: Rect2) -> Vector2:
		var nx: float = (pos_xz.x + YugureLayout.FIELD_HALF) / YugureLayout.FIELD_SIZE
		var nz: float = (pos_xz.y + YugureLayout.FIELD_HALF) / YugureLayout.FIELD_SIZE
		return Vector2(rect.position.x + nx * rect.size.x, rect.position.y + nz * rect.size.y)

	func _draw_diamond(center: Vector2, r: float, col: Color, filled: bool = true, width: float = 2.0) -> void:
		var pts := PackedVector2Array([
			center + Vector2(0.0, -r),
			center + Vector2(r, 0.0),
			center + Vector2(0.0, r),
			center + Vector2(-r, 0.0),
		])
		if filled:
			draw_colored_polygon(pts, col)
		else:
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), col, width, true)

	static func ruin_label_for(isl: Dictionary) -> String:
		var arch: StringName = isl.get("type", &"") as StringName
		return String(_ARCHETYPE_LABELS.get(arch, "Ruins"))

	static func water_zone_shape(wz: Dictionary) -> StringName:
		if wz.has("radius"):
			return &"circle"
		if wz.has("half_size"):
			return &"rect"
		return &""

	func _draw() -> void:
		var side: float = minf(size.x, size.y) - 16.0
		if side <= 20.0:
			return
		var rect := Rect2((size.x - side) * 0.5, (size.y - side) * 0.5, side, side)
		var px_per_m: float = side / YugureLayout.FIELD_SIZE
		var font: Font = ThemeDB.fallback_font

		# Base valley ground
		draw_rect(rect, Color(0.04, 0.06, 0.115, 1.0), true)

		# Western stepped rice terrace contour bands (matching YugureLayout.terrace_blend Z span)
		var t_bands: Array[Array] = [
			[-148.0, -104.0, Color(0.075, 0.105, 0.175, 0.65)],
			[-104.0, -68.0, Color(0.065, 0.092, 0.16, 0.50)],
			[-68.0, -28.0, Color(0.055, 0.08, 0.14, 0.35)],
		]
		for band: Array in t_bands:
			var p0: Vector2 = _world_to_canvas(Vector2(float(band[0]), -78.0), rect)
			var p1: Vector2 = _world_to_canvas(Vector2(float(band[1]), 26.0), rect)
			draw_rect(Rect2(p0, p1 - p0), band[2] as Color, true)

		# Eastern dry riverbed path (canonical YugureLayout curve)
		var river_pts := PackedVector2Array()
		for step: int in range(26):
			var z: float = lerpf(-152.0, 152.0, float(step) / 25.0)
			river_pts.append(_world_to_canvas(Vector2(YugureLayout.river_center_x(z), z), rect))
		draw_polyline(river_pts, Color(0.18, 0.21, 0.28, 0.72), maxf(4.0, 10.0 * px_per_m), true)

		# Shallow water zones (matching YugureLayout.generate() schema)
		for wz_v: Variant in snapshot.get("water_zones", []) as Array:
			var wz: Dictionary = wz_v as Dictionary
			var shape: StringName = water_zone_shape(wz)
			var wc: Vector2 = wz.get("center", Vector2.ZERO) as Vector2
			if shape == &"circle":
				var r_px: float = float(wz.get("radius", 6.0)) * px_per_m
				var cp: Vector2 = _world_to_canvas(wc, rect)
				draw_circle(cp, r_px, Color(0.14, 0.36, 0.52, 0.72))
				draw_arc(cp, r_px, 0.0, TAU, 24, Color(0.42, 0.70, 0.88, 0.80), 1.4, true)
			elif shape == &"rect":
				var half: Vector2 = wz.get("half_size", Vector2(10.0, 10.0)) as Vector2
				var tl: Vector2 = _world_to_canvas(wc - half, rect)
				var br: Vector2 = _world_to_canvas(wc + half, rect)
				var wr := Rect2(tl, br - tl)
				draw_rect(wr, Color(0.14, 0.36, 0.52, 0.65), true)
				draw_rect(wr, Color(0.42, 0.70, 0.88, 0.72), false, 1.2)

		# 4x4 chunk grid hairlines
		var grid_col := Color(0.17, 0.23, 0.36, 0.55)
		for i: int in range(1, YugureLayout.CHUNK_GRID):
			var frac: float = float(i) / float(YugureLayout.CHUNK_GRID)
			draw_line(
				Vector2(rect.position.x + rect.size.x * frac, rect.position.y),
				Vector2(rect.position.x + rect.size.x * frac, rect.end.y),
				grid_col,
				1.0,
			)
			draw_line(
				Vector2(rect.position.x, rect.position.y + rect.size.y * frac),
				Vector2(rect.end.x, rect.position.y + rect.size.y * frac),
				grid_col,
				1.0,
			)

		# Central Town Square (Boss Arena)
		var boss_c: Vector2 = _world_to_canvas(YugureLayout.BOSS_SQUARE_CENTER, rect)
		var boss_r: float = maxf(14.0, YugureLayout.BOSS_SQUARE_RADIUS * px_per_m)
		draw_circle(boss_c, boss_r, Color(0.90, 0.56, 0.24, 0.14))
		draw_arc(boss_c, boss_r, 0.0, TAU, 36, Color(0.95, 0.68, 0.30, 0.88), 1.8, true)
		draw_string(font, boss_c + Vector2(-36.0, boss_r + 13.0), "Town Square", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 11, Color(0.95, 0.82, 0.60, 0.92))

		# Discovered ruin landmarks
		for isl_v: Variant in snapshot.get("ruins", []) as Array:
			var isl: Dictionary = isl_v as Dictionary
			if not bool(isl.get("discovered", false)):
				continue
			var rp: Vector2 = _world_to_canvas(isl["center"] as Vector2, rect)
			_draw_diamond(rp, 5.5, Color(0.58, 0.68, 0.84, 0.92), true)
			var lbl: String = ruin_label_for(isl)
			draw_string(font, rp + Vector2(-42.0, 16.0), lbl, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 10, Color(0.76, 0.82, 0.92, 0.88))

		# Blight nests (crimson circles; cleared nests muted with slash)
		for nest_v: Variant in snapshot.get("nests", []) as Array:
			var nest: Dictionary = nest_v as Dictionary
			var np: Vector2 = _world_to_canvas(nest["center"] as Vector2, rect)
			if bool(nest.get("cleared", false)):
				draw_arc(np, 5.0, 0.0, TAU, 16, Color(0.48, 0.54, 0.66, 0.70), 1.5, true)
				draw_line(np + Vector2(-4.0, -4.0), np + Vector2(4.0, 4.0), Color(0.48, 0.54, 0.66, 0.70), 1.5, true)
			else:
				draw_circle(np, 5.0, Color(0.86, 0.28, 0.28, 0.90))
				draw_arc(np, 7.2, 0.0, TAU, 16, Color(0.96, 0.44, 0.36, 0.55), 1.2, true)

		# Discovered or kindled dead shrines
		for sh_v: Variant in snapshot.get("shrines", []) as Array:
			var sh: Dictionary = sh_v as Dictionary
			var kindled: bool = bool(sh.get("kindled", false))
			if not kindled and not bool(sh.get("discovered", false)):
				continue
			var sp: Vector2 = _world_to_canvas(sh["center"] as Vector2, rect)
			if kindled:
				var safe_r: float = float(sh.get("safe_radius", Tuning.SHRINE_SAFE_RADIUS)) * px_per_m
				draw_circle(sp, safe_r, Color(0.96, 0.68, 0.28, 0.16))
				draw_arc(sp, safe_r, 0.0, TAU, 24, Color(0.96, 0.68, 0.28, 0.72), 1.4, true)
				_draw_diamond(sp, 6.5, Color(0.98, 0.74, 0.30, 1.0), true)
			else:
				_draw_diamond(sp, 6.0, Color(0.58, 0.78, 1.0, 0.95), false, 2.0)

		# Discovered survivor
		var surv: Dictionary = snapshot.get("survivor", {}) as Dictionary
		if not surv.is_empty() and bool(surv.get("discovered", false)) and not bool(surv.get("rescued", false)):
			var svp: Vector2 = _world_to_canvas(surv["center"] as Vector2, rect)
			_draw_diamond(svp, 6.0, Color(0.46, 0.88, 0.66, 1.0), true)
			draw_string(font, svp + Vector2(-36.0, -9.0), "Survivor", HORIZONTAL_ALIGNMENT_CENTER, 72.0, 10, Color(0.62, 0.95, 0.78, 0.95))

		# Discovered teacher note
		var note: Dictionary = snapshot.get("teacher_note", {}) as Dictionary
		if not note.is_empty() and bool(note.get("discovered", false)):
			var np: Vector2 = _world_to_canvas(note["center"] as Vector2, rect)
			var col: Color = Color(0.66, 0.64, 0.56, 0.75) if bool(note.get("collected", false)) else Color(0.96, 0.91, 0.76, 1.0)
			draw_rect(Rect2(np - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), col, true)

		# Wandering Masked Elites (violet-gold ringed diamond)
		for elite_v: Variant in snapshot.get("elites", []) as Array:
			var elite: Dictionary = elite_v as Dictionary
			var ep: Vector2 = _world_to_canvas(elite["center"] as Vector2, rect)
			draw_arc(ep, 7.5, 0.0, TAU, 18, Color(0.95, 0.80, 0.36, 0.90), 1.6, true)
			_draw_diamond(ep, 5.5, Color(0.76, 0.44, 0.98, 1.0), true)

		# Live player arrow
		var p_pos: Vector2 = snapshot.get("player_pos", Vector2.ZERO) as Vector2
		var p_fwd: Vector2 = snapshot.get("player_facing", Vector2(0.0, -1.0)) as Vector2
		if p_fwd.length_squared() < 0.001:
			p_fwd = Vector2(0.0, -1.0)
		p_fwd = p_fwd.normalized()
		var p_right := Vector2(-p_fwd.y, p_fwd.x)
		var pp: Vector2 = _world_to_canvas(p_pos, rect)
		var arrow := PackedVector2Array([
			pp + p_fwd * 8.5,
			pp - p_fwd * 5.5 + p_right * 5.5,
			pp - p_fwd * 2.4,
			pp - p_fwd * 5.5 - p_right * 5.5,
		])
		draw_colored_polygon(arrow, Color(0.98, 0.95, 0.88, 1.0))
		draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color(0.06, 0.08, 0.14, 0.95), 1.4, true)

		# Compass N and outer map border
		draw_string(font, Vector2(rect.position.x, rect.position.y + 15.0), "N", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color(0.72, 0.79, 0.92, 0.85))
		draw_rect(rect, Color(0.26, 0.34, 0.50, 0.95), false, 1.5)


var _map_key_short: String = "M"
var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _tween: Tween = null

var _panel: PanelContainer
var _canvas: MapCanvas
var _subtitle_label: Label
var _stats_label: Label
var _toggle_hint_label: Label
var _close_btn: Button


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	update_bindings(InputActions.default_bindings())
	visible = false


func _exit_tree() -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = null


func is_open() -> bool:
	return visible


func update_bindings(bindings: Dictionary) -> void:
	_map_key_short = BindingsStore.short_key(BindingsStore.action_label(bindings, InputActions.MAP))
	if _toggle_hint_label != null:
		_toggle_hint_label.text = "[%s] Close Map · [Esc] Close" % _map_key_short


func get_toggle_hint_text() -> String:
	return _toggle_hint_label.text if _toggle_hint_label != null else ""


func open_map(snapshot: Dictionary) -> void:
	if _canvas != null:
		_canvas.set_snapshot(snapshot)
	_refresh_summary(snapshot)

	var was_open: bool = visible
	if not was_open:
		_previous_mouse_mode = Input.mouse_mode
		visible = true
	get_tree().paused = true
	BindingsStore.release_all_actions()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not was_open and _panel != null:
		if _tween != null and _tween.is_running():
			_tween.kill()
		_panel.modulate.a = 0.0
		_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tween.tween_property(_panel, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if _close_btn != null:
		_close_btn.grab_focus()


func close_map() -> void:
	if not visible:
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	visible = false
	BindingsStore.release_all_actions()
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = _previous_mouse_mode
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index != MOUSE_BUTTON_LEFT and event.is_action_pressed(InputActions.MAP):
			get_viewport().set_input_as_handled()
			close_map()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(InputActions.MAP):
		get_viewport().set_input_as_handled()
		close_map()
		return
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and (k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			close_map()


func _refresh_summary(snapshot: Dictionary) -> void:
	var run_seed: int = int(snapshot.get("seed", 0))
	var blight_name: String = String(snapshot.get("blight_stage_name", "Dusk"))
	if _subtitle_label != null:
		_subtitle_label.text = "Seed %d · Blight: %s" % [run_seed, blight_name]

	var shrines: Array = snapshot.get("shrines", []) as Array
	var shrines_lit: int = 0
	for sh_v: Variant in shrines:
		if bool((sh_v as Dictionary).get("kindled", false)):
			shrines_lit += 1

	var nests: Array = snapshot.get("nests", []) as Array
	var nests_cleared: int = 0
	for n_v: Variant in nests:
		if bool((n_v as Dictionary).get("cleared", false)):
			nests_cleared += 1

	var ruins: Array = snapshot.get("ruins", []) as Array
	var ruins_found: int = 0
	for r_v: Variant in ruins:
		if bool((r_v as Dictionary).get("discovered", false)):
			ruins_found += 1

	var total_surv: int = int(snapshot.get("rescued_total", 0))
	var max_surv: int = int(snapshot.get("survivors_max", ProgressStore.SURVIVORS.size()))
	var total_notes: int = int(snapshot.get("notes_total", 0))
	var max_notes: int = int(snapshot.get("notes_max", ProgressStore.TEACHER_NOTES.size()))

	if _stats_label != null:
		_stats_label.text = "Shrines kindled:  %d / %d\nNests cleared:  %d / %d\nLandmarks found:  %d / %d\nHinomori survivors:  %d / %d\nTeacher notes:  %d / %d" % [
			shrines_lit,
			shrines.size(),
			nests_cleared,
			nests.size(),
			ruins_found,
			ruins.size(),
			total_surv,
			max_surv,
			total_notes,
			max_notes,
		]


func _make_box(bg: Color, border: Color, border_w: int = 1, radius: int = 10) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(border_w)
	b.set_corner_radius_all(radius)
	return b


func _add_legend_row(parent: VBoxContainer, shape: StringName, col: Color, filled: bool, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(row)
	row.add_child(LegendSwatch.new(shape, col, filled))
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", _TEXT_MUTED)
	row.add_child(lbl)


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = _BG_DIM
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	var p_style: StyleBoxFlat = _make_box(_PANEL_BG, _PANEL_BORDER, 1, 14)
	p_style.content_margin_left = 24
	p_style.content_margin_right = 24
	p_style.content_margin_top = 22
	p_style.content_margin_bottom = 22
	_panel.add_theme_stylebox_override("panel", p_style)
	center.add_child(_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	_panel.add_child(hbox)

	_canvas = MapCanvas.new()
	hbox.add_child(_canvas)

	var rail := VBoxContainer.new()
	rail.custom_minimum_size = Vector2(246, 0)
	rail.add_theme_constant_override("separation", 12)
	hbox.add_child(rail)

	var title := Label.new()
	title.text = "Yūgure Village"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", _TEXT_PRIMARY)
	rail.add_child(title)

	_subtitle_label = Label.new()
	_subtitle_label.text = "Seed 0 · Blight: Dusk"
	_subtitle_label.add_theme_font_size_override("font_size", 12)
	_subtitle_label.add_theme_color_override("font_color", _AMBER)
	rail.add_child(_subtitle_label)

	var d1 := ColorRect.new()
	d1.custom_minimum_size = Vector2(0, 1)
	d1.color = Color(0.20, 0.27, 0.42, 0.72)
	rail.add_child(d1)

	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 13)
	_stats_label.add_theme_color_override("font_color", _TEXT_PRIMARY)
	rail.add_child(_stats_label)

	var d2 := ColorRect.new()
	d2.custom_minimum_size = Vector2(0, 1)
	d2.color = Color(0.20, 0.27, 0.42, 0.72)
	rail.add_child(d2)

	var legend_box := VBoxContainer.new()
	legend_box.add_theme_constant_override("separation", 6)
	rail.add_child(legend_box)
	_add_legend_row(legend_box, &"arrow", _CREAM, true, "Tōya (your heading)")
	_add_legend_row(legend_box, &"ring", _AMBER, false, "Town Square (Matron)")
	_add_legend_row(legend_box, &"diamond", _AMBER, true, "Kindled Shrine (safe zone)")
	_add_legend_row(legend_box, &"diamond", _MOON, false, "Dead Shrine (discovered)")
	_add_legend_row(legend_box, &"circle", _CRIMSON, true, "Blight Nest")
	_add_legend_row(legend_box, &"diamond", Color(0.76, 0.44, 0.98, 1.0), true, "Masked Elite")
	_add_legend_row(legend_box, &"diamond", _SLATE, true, "Ruin Landmark")
	_add_legend_row(legend_box, &"diamond", _EMERALD, true, "Survivor")
	_add_legend_row(legend_box, &"square", _CREAM, true, "Teacher's Note")

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(spacer)

	_toggle_hint_label = Label.new()
	_toggle_hint_label.add_theme_font_size_override("font_size", 12)
	_toggle_hint_label.add_theme_color_override("font_color", _TEXT_MUTED)
	rail.add_child(_toggle_hint_label)

	_close_btn = Button.new()
	_close_btn.text = "Close Map"
	_close_btn.custom_minimum_size = Vector2(0, 40)
	_close_btn.add_theme_font_size_override("font_size", 14)
	_close_btn.add_theme_color_override("font_color", _TEXT_PRIMARY)
	_close_btn.add_theme_color_override("font_hover_color", _TEXT_PRIMARY)
	_close_btn.add_theme_color_override("font_focus_color", _TEXT_PRIMARY)
	var norm: StyleBoxFlat = _make_box(_BTN_BG, _FOCUS_AMBER, 1, 8)
	var hov: StyleBoxFlat = _make_box(_BTN_HOVER, _FOCUS_AMBER, 2, 8)
	var prs: StyleBoxFlat = _make_box(_BTN_PRESS, _FOCUS_AMBER, 2, 8)
	_close_btn.add_theme_stylebox_override("normal", norm)
	_close_btn.add_theme_stylebox_override("hover", hov)
	_close_btn.add_theme_stylebox_override("pressed", prs)
	_close_btn.add_theme_stylebox_override("focus", hov)
	_close_btn.pressed.connect(close_map)
	rail.add_child(_close_btn)
