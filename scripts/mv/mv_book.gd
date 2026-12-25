extends CanvasLayer
class_name MvBook
## Torn fairytale clue notebook toggled via B or the HUD Book button.
## Purely a memory aid (illustrations, symbols, and 2-line rhymes — never keybind explanations,
## and never gates any door or rule).

const STYLE := preload("res://scripts/menu_style.gd")

var is_open := false
var current_index := 0
var _prior_pause := false

var _overlay: ColorRect
var _title_lbl: Label
var _sub_lbl: Label
var _page_title_lbl: Label
var _rhyme_lbl: Label
var _art: Control
var _tabs_box: HBoxContainer
var _letters_box: HBoxContainer
var _prev_btn: Button
var _next_btn: Button
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 36
	_build_ui()


func _build_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.05, 0.03, 0.08, 0.86)
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.10, 0.18, 0.97)
	sb.border_color = Color("#cfa87e")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_title_lbl = _lbl(I18n.t("book.title"), 26, Color("#ffe8c2"), true)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title_lbl)

	_sub_lbl = _lbl("", 14, Color("#c9b5cc"), false)
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_sub_lbl)

	# 6 page tabs
	_tabs_box = HBoxContainer.new()
	_tabs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_tabs_box)

	# Parchment page card
	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#f4e8cd")
	csb.border_color = Color("#8f6c4e")
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(12)
	csb.content_margin_left = 24
	csb.content_margin_right = 24
	csb.content_margin_top = 16
	csb.content_margin_bottom = 16
	card.add_theme_stylebox_override("panel", csb)
	vbox.add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 10)
	card.add_child(cv)

	_page_title_lbl = _lbl("", 21, Color("#2c1b20"), true)
	_page_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(_page_title_lbl)

	_art = Control.new()
	_art.custom_minimum_size = Vector2(640, 210)
	_art.draw.connect(_draw_art)
	cv.add_child(_art)

	_rhyme_lbl = _lbl("", 18, Color("#3a242a"), false)
	_rhyme_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rhyme_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rhyme_lbl.custom_minimum_size = Vector2(620, 56)
	cv.add_child(_rhyme_lbl)

	# Bottom heard letters & moons summary strip
	var lrow := HBoxContainer.new()
	lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	lrow.add_theme_constant_override("separation", 12)
	vbox.add_child(lrow)

	var ltitle := _lbl(I18n.t("book.letters_title") + ":", 15, Color("#e4d2be"), false)
	lrow.add_child(ltitle)

	_letters_box = HBoxContainer.new()
	_letters_box.add_theme_constant_override("separation", 6)
	lrow.add_child(_letters_box)

	# Navigation buttons
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 14)
	vbox.add_child(nav)

	_prev_btn = _btn(I18n.t("book.prev"))
	_prev_btn.pressed.connect(func(): _step_page(-1))
	nav.add_child(_prev_btn)

	var close_btn := _btn(I18n.t("menu.close"))
	close_btn.pressed.connect(close_book)
	nav.add_child(close_btn)

	_next_btn = _btn(I18n.t("book.next"))
	_next_btn.pressed.connect(func(): _step_page(1))
	nav.add_child(_next_btn)

	_overlay.hide()


func toggle_book() -> void:
	if is_open:
		close_book()
	else:
		open_book()


func open_book(page_id: String = "") -> void:
	if not page_id.is_empty():
		var idx := Progress.PAGE_ORDER.find(page_id)
		if idx >= 0:
			current_index = idx
	elif not Progress.pages.is_empty() and not Progress.has_page(Progress.PAGE_ORDER[current_index]):
		var first_idx := Progress.PAGE_ORDER.find(Progress.pages[0])
		if first_idx >= 0:
			current_index = first_idx

	if not is_open:
		is_open = true
		_prior_pause = get_tree().paused
		get_tree().paused = true
	_refresh()
	_overlay.show()


func close_book() -> void:
	if not is_open:
		return
	is_open = false
	_overlay.hide()
	get_tree().paused = _prior_pause


func _step_page(dir: int) -> void:
	current_index = posmod(current_index + dir, Progress.PAGE_ORDER.size())
	GameAudio.play(&"ui_hover")
	_refresh()


func _refresh() -> void:
	_sub_lbl.text = I18n.t("book.subtitle", {
		"pages": Progress.page_count(),
		"letters": Progress.letter_count(),
	})

	for c in _tabs_box.get_children():
		_tabs_box.remove_child(c)
		c.queue_free()
	for i in Progress.PAGE_ORDER.size():
		var pid: String = Progress.PAGE_ORDER[i]
		var found := Progress.has_page(pid)
		var sel := (i == current_index)
		var b := Button.new()
		b.text = ("%d" % (i + 1)) if found else "·"
		b.custom_minimum_size = Vector2(44, 32)
		b.add_theme_font_override("font", STYLE.BOLD if sel else STYLE.MEDIUM)
		b.add_theme_font_size_override("font_size", 15)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#d8b074") if sel else (Color(0.28, 0.21, 0.34, 0.92) if found else Color(0.16, 0.12, 0.21, 0.72))
		sb.border_color = Color("#fff2d2") if sel else Color(0.62, 0.50, 0.68, 0.55)
		sb.set_border_width_all(2 if sel else 1)
		sb.set_corner_radius_all(8)
		for st: String in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		var fc := Color("#23151d") if sel else (Color("#f6e7d4") if found else Color(0.60, 0.52, 0.66, 0.6))
		for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(ck, fc)
		var idx := i
		b.pressed.connect(func():
			current_index = idx
			_refresh())
		_tabs_box.add_child(b)

	var pid: String = str(Progress.PAGE_ORDER[current_index])
	if Progress.has_page(pid):
		_page_title_lbl.text = I18n.t("book.page." + pid + ".title")
		_rhyme_lbl.text = I18n.t("book.page." + pid + ".rhyme")
	else:
		_page_title_lbl.text = "%d. %s" % [current_index + 1, I18n.t("book.empty_title")]
		_rhyme_lbl.text = I18n.t("book.empty_body")

	for c in _letters_box.get_children():
		_letters_box.remove_child(c)
		c.queue_free()
	for i in Progress.LETTER_ORDER.size():
		var got: bool = i < Progress.heard.size()
		var lid: String = Progress.heard[i] if got else ""
		var slot := PanelContainer.new()
		var lsb := StyleBoxFlat.new()
		lsb.bg_color = Color(0.24, 0.17, 0.29, 0.92) if got else Color(0.11, 0.08, 0.15, 0.72)
		lsb.border_color = Color("#e8c37c") if got else Color(0.42, 0.34, 0.48, 0.5)
		lsb.set_border_width_all(1)
		lsb.set_corner_radius_all(6)
		lsb.set_content_margin_all(5)
		slot.add_theme_stylebox_override("panel", lsb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		var gl := _lbl(Progress.glyph_for(lid) if got else "?", 15, Color("#fff0c4") if got else Color(0.55, 0.48, 0.62, 0.65), true)
		h.add_child(gl)
		if got:
			var m := Control.new()
			m.custom_minimum_size = Vector2(18, 18)
			var ph := Progress.letter_phase(lid)
			m.draw.connect(func(): MvMoon.draw(m, Vector2(9, 9), 7.5, ph, Color("#fff0c4")))
			h.add_child(m)
		slot.add_child(h)
		_letters_box.add_child(slot)

	_art.queue_redraw()


func _process(delta: float) -> void:
	if is_open:
		_pulse += delta * 2.6
		_art.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("book") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close_book()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		_step_page(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		_step_page(1)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- hand-inked diagrams

func _draw_art() -> void:
	var ci := _art
	var sz := ci.size
	var pid: String = str(Progress.PAGE_ORDER[current_index])
	var ink := Color("#2a1a22")
	var moon_col := Color("#3d6a9c")
	var gold := Color("#c68634")

	# Delicate parchment frame border
	ci.draw_rect(Rect2(Vector2(6, 4), sz - Vector2(12, 8)), Color("#ead9b8"))
	ci.draw_rect(Rect2(Vector2(6, 4), sz - Vector2(12, 8)), Color("#b79772"), false, 2.0)

	if not Progress.has_page(pid):
		# Torn empty silhouette
		var cx := sz.x * 0.5
		var cy := sz.y * 0.5
		ci.draw_dashed_line(Vector2(cx - 110, cy - 48), Vector2(cx + 110, cy - 48), Color("#9d8366"), 2.0, 8.0)
		ci.draw_dashed_line(Vector2(cx - 110, cy + 48), Vector2(cx + 110, cy + 48), Color("#9d8366"), 2.0, 8.0)
		MvMoon.draw(ci, Vector2(cx, cy), 22.0, current_index % 5, Color(0.55, 0.45, 0.36, 0.45))
		return

	match pid:
		"p1":
			# Extinguished candle -> floating silver steps -> arch door in the dark
			_draw_candle_off(ci, Vector2(115, 118), ink)
			_draw_arrow(ci, Vector2(168, 114), Vector2(228, 114), ink)
			# Floating moonlight steps
			for i in 3:
				var r := Rect2(265.0 + i * 64.0, 154.0 - i * 34.0, 56.0, 12.0)
				ci.draw_rect(r, Color("#5686b8"))
				ci.draw_rect(r, ink, false, 2.2)
			# Little fox hopping up
			MvInk.fox(ci, Transform2D.IDENTITY, 355.0, 96.0, 0.9, Color("#b95432"))
			# Hidden arch door at top right
			var dc := Vector2(510, 92)
			ci.draw_arc(dc + Vector2(0, -10), 26.0, PI, TAU, 20, moon_col, 3.5, true)
			ci.draw_line(dc + Vector2(-26, -10), dc + Vector2(-26, 46), moon_col, 3.5)
			ci.draw_line(dc + Vector2(26, -10), dc + Vector2(26, 46), moon_col, 3.5)
			MvMoon.draw(ci, dc + Vector2(0, 6), 12.0, 1, moon_col)

		"p2":
			# Hide-and-Seek mirror: candle off + still fox inside calm ring -> mirror eye closes
			_draw_candle_off(ci, Vector2(105, 118), ink)
			# Still fox inside concentric moonlight rings
			var fc := Vector2(255, 112)
			ci.draw_arc(fc, 44.0 + sin(_pulse) * 2.0, 0.0, TAU, 28, moon_col, 2.2, true)
			ci.draw_arc(fc, 34.0, 0.0, TAU, 24, Color(0.24, 0.42, 0.62, 0.45), 1.6, true)
			MvInk.fox(ci, Transform2D.IDENTITY, fc.x, fc.y + 4.0, 1.05, Color("#b95432"))
			_draw_arrow(ci, Vector2(325, 112), Vector2(385, 112), ink)
			# Mirror before & after (open eye -> closed sleeping lid)
			var m1 := Rect2(414, 52, 66, 114)
			ci.draw_rect(m1, Color("#d4c5b2"))
			ci.draw_rect(m1, ink, false, 3.0)
			MvInk.oval(ci, 447, 94, 18, 9, Color("#fff7e2"), 2.0)
			ci.draw_circle(Vector2(447, 94), 5.0, gold)
			_draw_arrow(ci, Vector2(492, 112), Vector2(522, 112), ink)
			var m2 := Rect2(534, 52, 66, 114)
			ci.draw_rect(m2, Color("#6e9bc8"))
			ci.draw_rect(m2, ink, false, 3.0)
			ci.draw_arc(Vector2(567, 90), 16.0, 0.2, PI - 0.2, 16, Color("#fff9ea"), 3.2, true)

		"p3":
			# Teacup Lady rules: deflecting teacup back + striking cracked upside-down teapot in dark
			# Left half: flying teacup deflected back
			MvInk.box(ci, 84, 96, 36, 30, Color("#f7ecd2"))
			ci.draw_arc(Vector2(180, 112), 46.0, -PI * 0.72, PI * 0.25, 22, gold, 3.4, true)
			ci.draw_polyline(PackedVector2Array([Vector2(142, 74), Vector2(146, 90), Vector2(162, 86)]), gold, 3.4)
			MvInk.fox(ci, Transform2D.IDENTITY, 244, 130, 1.0, Color("#b95432"))
			# Divider
			ci.draw_dashed_line(Vector2(330, 26), Vector2(330, 184), Color("#b79772"), 2.0, 6.0)
			# Right half: candle off + ceiling upside-down teapot with glowing crack
			_draw_candle_off(ci, Vector2(396, 122), ink)
			var tp := Vector2(516, 110)
			ci.draw_line(Vector2(tp.x, 16), tp + Vector2(0, -24), ink, 3.0)
			ci.draw_polyline(PackedVector2Array([tp + Vector2(-10, -48), tp + Vector2(6, -36), tp + Vector2(-6, -24)]), gold, 3.5)
			var poly := PackedVector2Array([tp + Vector2(-28, -22), tp + Vector2(28, -22), tp + Vector2(22, 18), tp + Vector2(-22, 18)])
			ci.draw_colored_polygon(poly, Color("#d4a456"))
			poly.append(poly[0])
			ci.draw_polyline(poly, ink, 2.5, true)
			ci.draw_line(tp + Vector2(-26, 0), tp + Vector2(-42, -14), ink, 3.5)

		"p4":
			# Pendulum Knight rule: pillar + lingering golden flame + charging knight crashing into it
			var pil := Rect2(118, 42, 46, 132)
			ci.draw_rect(pil, Color("#6b7482"))
			ci.draw_rect(pil, ink, false, 3.0)
			ci.draw_polyline(PackedVector2Array([Vector2(126, 62), Vector2(148, 96), Vector2(132, 126), Vector2(154, 158)]), Color("#fff3b8"), 3.0)
			# Last warm light left near the pillar
			ci.draw_circle(Vector2(196, 126), 16.0, Color(0.95, 0.72, 0.28, 0.35))
			ci.draw_circle(Vector2(196, 126), 8.0, gold)
			# Charging arrow from right knight silhouette toward the flame & pillar
			_draw_arrow(ci, Vector2(368, 126), Vector2(222, 126), ink)
			# Pendulum silhouette
			ci.draw_circle(Vector2(416, 84), 22.0, Color("#4b5868"))
			ci.draw_rect(Rect2(396, 104, 40, 66), Color("#4b5868"))
			ci.draw_rect(Rect2(396, 104, 40, 66), ink, false, 2.5)
			# Hidden unlit fox safely behind
			_draw_candle_off(ci, Vector2(534, 126), ink)
			MvInk.fox(ci, Transform2D.IDENTITY, 578, 136, 0.85, Color("#647c96"))

		"p5":
			# Attic two-moon chime in the dark: candle off + Half Moon (2) -> Full Moon (4) -> arch
			_draw_candle_off(ci, Vector2(108, 118), ink)
			# Two little attic bells with moon phases 2 and 4
			_draw_small_bell(ci, Vector2(246, 108), 2, ink, moon_col)
			_draw_arrow(ci, Vector2(292, 114), Vector2(342, 114), ink)
			_draw_small_bell(ci, Vector2(388, 108), 4, ink, moon_col)
			_draw_arrow(ci, Vector2(434, 114), Vector2(484, 114), ink)
			# Open roof arch
			var ac := Vector2(544, 108)
			ci.draw_arc(ac + Vector2(0, -12), 28.0, PI, TAU, 20, moon_col, 3.5, true)
			ci.draw_line(ac + Vector2(-28, -12), ac + Vector2(-28, 46), moon_col, 3.5)
			ci.draw_line(ac + Vector2(28, -12), ac + Vector2(28, 46), moon_col, 3.5)
			ci.draw_circle(ac + Vector2(0, 8), 16.0, Color(0.45, 0.72, 0.96, 0.45))

		"p6":
			# Five forest bells in the dark + sleeping moonlit witch / open moon gate
			_draw_candle_off(ci, Vector2(96, 118), ink)
			ci.draw_line(Vector2(162, 52), Vector2(422, 52), ink, 4.0)
			for i in 5:
				var bx := 188.0 + i * 52.0
				ci.draw_line(Vector2(bx, 52), Vector2(bx, 82), ink, 2.2)
				var pts := PackedVector2Array([Vector2(bx - 10, 82), Vector2(bx + 10, 82), Vector2(bx + 17, 126), Vector2(bx - 17, 126)])
				ci.draw_colored_polygon(pts, Color("#607fa8"))
				pts.append(pts[0])
				ci.draw_polyline(pts, ink, 2.0, true)
				MvMoon.draw(ci, Vector2(bx, 106), 8.5, i, Color("#fff7de"))
			# Open moon portal circle on right
			var gc := Vector2(534, 106)
			ci.draw_circle(gc, 36.0, Color(0.55, 0.78, 0.96, 0.35))
			ci.draw_arc(gc, 36.0, 0.0, TAU, 32, moon_col, 4.0, true)
			MvMoon.draw(ci, gc, 16.0, 1, Color("#304d7a"))


func _draw_candle_off(ci: CanvasItem, c: Vector2, ink: Color) -> void:
	ci.draw_rect(Rect2(c + Vector2(-10, -14), Vector2(20, 40)), Color("#f8f0dc"))
	ci.draw_rect(Rect2(c + Vector2(-10, -14), Vector2(20, 40)), ink, false, 2.4)
	ci.draw_line(c + Vector2(0, -24), c + Vector2(0, -14), ink, 2.4)
	# Cross-out slash showing extinguished candle (no text needed)
	ci.draw_line(c + Vector2(-18, -32), c + Vector2(18, -10), Color("#a83c48"), 3.2)


func _draw_arrow(ci: CanvasItem, a: Vector2, b: Vector2, col: Color) -> void:
	ci.draw_line(a, b, col, 2.8)
	var dir := (b - a).normalized()
	var n := Vector2(-dir.y, dir.x)
	ci.draw_polyline(PackedVector2Array([b - dir * 10.0 + n * 7.0, b, b - dir * 10.0 - n * 7.0]), col, 2.8, true)


func _draw_small_bell(ci: CanvasItem, c: Vector2, phase: int, ink: Color, moon_col: Color) -> void:
	ci.draw_line(c + Vector2(0, -44), c + Vector2(0, -20), ink, 2.5)
	var pts := PackedVector2Array([c + Vector2(-12, -20), c + Vector2(12, -20), c + Vector2(24, 28), c + Vector2(-24, 28)])
	ci.draw_colored_polygon(pts, Color("#607fa8"))
	pts.append(pts[0])
	ci.draw_polyline(pts, ink, 2.2, true)
	MvMoon.draw(ci, c + Vector2(0, 6), 12.0, phase, Color("#fff7de"))
	MvMoon.draw(ci, c + Vector2(0, -56), 11.0, phase, moon_col)


func _btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(128, 38)
	b.add_theme_font_override("font", STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 15)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.24, 0.17, 0.30, 0.92) if st != "hover" else Color(0.34, 0.24, 0.42, 0.96)
		sb.border_color = Color("#cfa87e")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override(st, sb)
	for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(ck, Color("#f6e7d4"))
	return b


func _lbl(text: String, sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.BOLD if bold else STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l
