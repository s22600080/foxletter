extends CanvasLayer
class_name MvBook
## Torn fairytale clue notebook toggled via B or the HUD Book button.
## Purely a memory aid (illustrations, symbols, and 2-line rhymes — never keybind explanations,
## and never gates any door or rule).

const STYLE := preload("res://scripts/menu_style.gd")
const ART_W := 640.0
const ART_H := 210.0
## 여섯 쪽 다음 자리는 유령에게 들은 말이다.
var words_index: int = Progress.PAGE_ORDER.size()
## 말 다음 자리는 힌트다. 누를 때마다 한 단계씩 더 알려 준다. 고르는 사람만 본다.
var hint_index: int = words_index + 1
var hint_shown := 1
var _hint_stage := ""
var _more_btn: Button

var is_open := false
var current_index := 0
var _prior_pause := false

var _overlay: ColorRect
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _vbox: VBoxContainer
var _card: PanelContainer
var _card_sb: StyleBoxFlat
var _card_vbox: VBoxContainer
var _title_lbl: Label
var _sub_lbl: Label
var _page_title_lbl: Label
var _rhyme_lbl: Label
var _art: Control
var _tabs_box: HBoxContainer
var _lrow: BoxContainer
var _ltitle: Label
var _letters_box: HBoxContainer
var _nav_box: HBoxContainer
var _prev_btn: Button
var _close_btn: Button
var _next_btn: Button
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 36
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	ViewportPolicy.safe_area_changed.connect(_layout)
	_layout()


func _build_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.05, 0.03, 0.08, 0.86)
	add_child(_overlay)

	_panel = PanelContainer.new()
	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.10, 0.07, 0.15, 0.97)
	_panel_sb.border_color = Color("#ddb67e")
	_panel_sb.set_border_width_all(2)
	_panel_sb.border_width_bottom = 4
	_panel_sb.set_corner_radius_all(20)
	_panel_sb.content_margin_left = 26
	_panel_sb.content_margin_right = 26
	_panel_sb.content_margin_top = 18
	_panel_sb.content_margin_bottom = 18
	_panel_sb.shadow_color = Color(0.02, 0.01, 0.05, 0.58)
	_panel_sb.shadow_size = 24
	_panel_sb.shadow_offset = Vector2(0, 10)
	_panel.add_theme_stylebox_override("panel", _panel_sb)
	_overlay.add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(_vbox)

	_title_lbl = _lbl(I18n.t("book.title"), 26, Color("#ffe8c2"), true)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(_title_lbl)

	_sub_lbl = _lbl("", 14, Color("#c9b5cc"), false)
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(_sub_lbl)

	# 6 page tabs
	_tabs_box = HBoxContainer.new()
	_tabs_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs_box.add_theme_constant_override("separation", 8)
	_vbox.add_child(_tabs_box)

	# Parchment page card
	_card = PanelContainer.new()
	_card_sb = StyleBoxFlat.new()
	_card_sb.bg_color = Color("#f6ebd4")
	_card_sb.border_color = Color("#9e7a52")
	_card_sb.set_border_width_all(2)
	_card_sb.border_width_bottom = 3
	_card_sb.set_corner_radius_all(12)
	_card_sb.content_margin_left = 22
	_card_sb.content_margin_right = 22
	_card_sb.content_margin_top = 14
	_card_sb.content_margin_bottom = 14
	_card_sb.shadow_color = Color(0.03, 0.01, 0.06, 0.34)
	_card_sb.shadow_size = 10
	_card_sb.shadow_offset = Vector2(0, 4)
	_card.add_theme_stylebox_override("panel", _card_sb)
	_vbox.add_child(_card)

	_card_vbox = VBoxContainer.new()
	_card_vbox.add_theme_constant_override("separation", 10)
	_card.add_child(_card_vbox)

	_page_title_lbl = _lbl("", 21, Color("#2c1b20"), true)
	_page_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_vbox.add_child(_page_title_lbl)

	_art = Control.new()
	_art.custom_minimum_size = Vector2(ART_W, ART_H)
	_art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_art.draw.connect(_draw_art)
	_card_vbox.add_child(_art)

	_rhyme_lbl = _lbl("", 18, Color("#3a242a"), false)
	_rhyme_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rhyme_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_vbox.add_child(_rhyme_lbl)

	_more_btn = _btn(I18n.t("hint.more"))
	_more_btn.name = "MoreHintButton"
	_more_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_more_btn.pressed.connect(func():
		hint_shown += 1
		_refresh())
	_card_vbox.add_child(_more_btn)

	# Bottom heard letters & moons summary strip
	_lrow = BoxContainer.new()
	_lrow.alignment = BoxContainer.ALIGNMENT_CENTER
	_lrow.add_theme_constant_override("separation", 10)
	_vbox.add_child(_lrow)

	_ltitle = _lbl(I18n.t("book.letters_title") + ":", 15, Color("#e4d2be"), false)
	_ltitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lrow.add_child(_ltitle)

	_letters_box = HBoxContainer.new()
	_letters_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_letters_box.add_theme_constant_override("separation", 6)
	_lrow.add_child(_letters_box)

	# Navigation buttons
	_nav_box = HBoxContainer.new()
	_nav_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_nav_box.add_theme_constant_override("separation", 14)
	_vbox.add_child(_nav_box)

	_prev_btn = _btn(I18n.t("book.prev"))
	_prev_btn.pressed.connect(func(): _step_page(-1))
	_nav_box.add_child(_prev_btn)

	_close_btn = _btn(I18n.t("menu.close"))
	_close_btn.pressed.connect(close_book)
	_nav_box.add_child(_close_btn)

	_next_btn = _btn(I18n.t("book.next"))
	_next_btn.pressed.connect(func(): _step_page(1))
	_nav_box.add_child(_next_btn)

	_overlay.hide()


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var s := ViewportPolicy.safe_insets
	var margin_x := clampf(vp.x * 0.035, 10.0, 28.0)
	var margin_y := clampf(vp.y * 0.03, 10.0, 22.0)
	var safe_pos := Vector2(s.x + margin_x, s.y + margin_y)
	var max_w := maxf(240.0, vp.x - s.x - s.z - margin_x * 2.0)
	var max_h := maxf(200.0, vp.y - s.y - s.w - margin_y * 2.0)

	var narrow := max_w < 520.0
	var compact := max_h < 540.0
	var pad_x := 14.0 if narrow else (20.0 if compact else 26.0)
	var pad_y := 12.0 if compact or narrow else 18.0
	_panel_sb.content_margin_left = pad_x
	_panel_sb.content_margin_right = pad_x
	_panel_sb.content_margin_top = pad_y
	_panel_sb.content_margin_bottom = pad_y
	_panel_sb.set_corner_radius_all(14 if narrow else 20)

	var cpad_x := 12.0 if narrow else (16.0 if compact else 22.0)
	var cpad_y := 10.0 if compact or narrow else 14.0
	_card_sb.content_margin_left = cpad_x
	_card_sb.content_margin_right = cpad_x
	_card_sb.content_margin_top = cpad_y
	_card_sb.content_margin_bottom = cpad_y

	var sep := 6 if compact or narrow else 10
	_vbox.add_theme_constant_override("separation", sep)
	_card_vbox.add_theme_constant_override("separation", 6 if compact or narrow else 10)

	var title_sz := 20 if narrow else (22 if compact else 26)
	var sub_sz := 12 if narrow or compact else 14
	var page_title_sz := 17 if narrow else (18 if compact else 21)
	var rhyme_sz := 14 if narrow else (15 if compact else 18)
	var ltitle_sz := 13 if narrow or compact else 15
	_title_lbl.add_theme_font_size_override("font_size", title_sz)
	_sub_lbl.add_theme_font_size_override("font_size", sub_sz)
	_page_title_lbl.add_theme_font_size_override("font_size", page_title_sz)
	_rhyme_lbl.add_theme_font_size_override("font_size", rhyme_sz)
	_ltitle.add_theme_font_size_override("font_size", ltitle_sz)

	var target_panel_w := minf(740.0, max_w)
	var inner_w := maxf(210.0, target_panel_w - pad_x * 2.0)
	var card_inner_w := maxf(186.0, inner_w - cpad_x * 2.0 - 4.0)

	_sub_lbl.custom_minimum_size = Vector2(inner_w, 0.0)
	_page_title_lbl.custom_minimum_size = Vector2(card_inner_w, 0.0)
	_rhyme_lbl.custom_minimum_size = Vector2(card_inner_w, 0.0)

	# Page tabs sizing so all 6 tabs fit on one row even at 375px portrait width.
	var tab_sep := 5 if narrow else 8
	_tabs_box.add_theme_constant_override("separation", tab_sep)
	var tab_w := clampf((inner_w - float(tab_sep) * 7.0) / 8.0, 32.0, 44.0)
	var tab_h := 28.0 if compact or narrow else 32.0
	for child in _tabs_box.get_children():
		if child is Button:
			var tb := child as Button
			tb.custom_minimum_size = Vector2(tab_w, tab_h)
			tb.add_theme_font_size_override("font_size", 13 if compact or narrow else 15)

	# Stack letters summary vertically on narrow portrait screens so slots never clip.
	_lrow.vertical = inner_w < 430.0
	_lrow.add_theme_constant_override("separation", 5 if _lrow.vertical else 10)
	_letters_box.add_theme_constant_override("separation", 4 if narrow else 6)

	# Navigation buttons sizing so 3 buttons fit comfortably within inner_w.
	var nav_sep := 8 if narrow else 14
	_nav_box.add_theme_constant_override("separation", nav_sep)
	var btn_w := clampf((inner_w - float(nav_sep) * 2.0) / 3.0, 76.0, 128.0)
	var btn_h := 32.0 if compact or narrow else 38.0
	var btn_fs := 13 if narrow else (14 if compact else 15)
	for b: Button in [_prev_btn, _close_btn, _next_btn]:
		b.custom_minimum_size = Vector2(btn_w, btn_h)
		b.add_theme_font_size_override("font_size", btn_fs)

	# Size parchment art canvas cleanly inside remaining height.
	var chrome_est := pad_y * 2.0 + cpad_y * 2.0 + float(title_sz) * 1.45 + float(sub_sz) * (2.6 if narrow else 1.5) + tab_h + float(page_title_sz) * 1.55 + float(rhyme_sz) * (3.8 if narrow else 2.8) + (56.0 if _lrow.vertical else 34.0) + btn_h + float(sep) * 7.0 + 20.0
	var art_w := clampf(card_inner_w, 186.0, ART_W)
	var aspect_h := art_w * (ART_H / ART_W)
	var avail_art_h := maxf(88.0, max_h - chrome_est)
	var art_h := clampf(minf(aspect_h, avail_art_h), 88.0, ART_H)
	_art.custom_minimum_size = Vector2(art_w, art_h)

	_panel.scale = Vector2.ONE
	_panel.custom_minimum_size = Vector2(target_panel_w, 0.0)
	_panel.size = Vector2(target_panel_w, 0.0)
	_panel.reset_size()
	var p_sz := _panel.get_combined_minimum_size()
	p_sz.x = maxf(p_sz.x, target_panel_w)
	_panel.size = p_sz

	var sc := 1.0
	if p_sz.x > max_w or p_sz.y > max_h:
		sc = minf(1.0, minf(max_w / maxf(p_sz.x, 1.0), max_h / maxf(p_sz.y, 1.0)))
		_panel.scale = Vector2(sc, sc)
	_panel.position = safe_pos + (Vector2(max_w, max_h) - p_sz * sc) * 0.5
	_art.queue_redraw()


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
	elif Progress.pages.is_empty():
		if not Progress.words.is_empty():
			current_index = words_index
	elif current_index < words_index and not Progress.has_page(Progress.PAGE_ORDER[current_index]):
		var first_idx := Progress.PAGE_ORDER.find(Progress.pages[0])
		if first_idx >= 0:
			current_index = first_idx

	if not is_open:
		is_open = true
		_prior_pause = get_tree().paused
		get_tree().paused = true
	_refresh()
	_overlay.show()
	_layout()
	_layout.call_deferred()


func close_book() -> void:
	if not is_open:
		return
	is_open = false
	_overlay.hide()
	get_tree().paused = _prior_pause


func _step_page(dir: int) -> void:
	current_index = posmod(current_index + dir, hint_index + 1)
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
	for i in hint_index + 1:
		var found := Progress.has_page(Progress.PAGE_ORDER[i]) if i < words_index else (i == hint_index or not Progress.words.is_empty())
		var sel := (i == current_index)
		var b := Button.new()
		b.text = I18n.t("hint.tab") if i == hint_index else (I18n.t("book.words_tab") if i == words_index else (("%d" % (i + 1)) if found else "·"))
		b.accessibility_name = I18n.t("hint.title") if i == hint_index else (I18n.t("book.words_title") if i == words_index else b.text)
		b.custom_minimum_size = Vector2(44, 32)
		b.add_theme_font_override("font", STYLE.BOLD if sel else STYLE.MEDIUM)
		b.add_theme_font_size_override("font_size", 15)
		for st: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			var bg := Color("#e2ba7a") if sel else (Color(0.22, 0.16, 0.31, 0.94) if found else Color(0.13, 0.09, 0.19, 0.76))
			if not sel and (st == "hover" or st == "focus"):
				bg = bg.lightened(0.12)
			sb.bg_color = bg
			sb.border_color = Color("#fff5db") if sel else (Color("#e8c37c") if (st == "hover" or st == "focus") else Color(0.68, 0.56, 0.50, 0.52))
			sb.set_border_width_all(2 if sel else 1)
			sb.set_corner_radius_all(8)
			b.add_theme_stylebox_override(st, sb)
		var fc := Color("#23151d") if sel else (Color("#f6e7d4") if found else Color(0.60, 0.52, 0.66, 0.6))
		for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(ck, fc)
		var idx := i
		b.pressed.connect(func():
			current_index = idx
			_refresh())
		_tabs_box.add_child(b)

	_art.visible = current_index < words_index
	var pid: String = str(Progress.PAGE_ORDER[current_index]) if current_index < words_index else ""
	_more_btn.visible = false
	if current_index == hint_index:
		_refresh_hint()
	elif current_index == words_index:
		_page_title_lbl.text = I18n.t("book.words_title")
		var said: Array[String] = []
		for key: String in Progress.words:
			said.append(I18n.t(key).replace("\n", " "))
		_rhyme_lbl.text = "\n\n".join(said) if not said.is_empty() else I18n.t("book.words_empty")
	elif Progress.has_page(pid):
		_page_title_lbl.text = I18n.t("book.page." + pid + ".title")
		_rhyme_lbl.text = I18n.t("book.page." + pid + ".rhyme")
	else:
		_page_title_lbl.text = "%d. %s" % [current_index + 1, I18n.t("book.empty_title")]
		_rhyme_lbl.text = I18n.t("book.empty_body")

	for c in _letters_box.get_children():
		_letters_box.remove_child(c)
		c.queue_free()
	var vp_w := get_viewport().get_visible_rect().size.x if is_inside_tree() else 1280.0
	var compact_slot := vp_w < 540.0
	for i in Progress.LETTER_ORDER.size():
		var got: bool = i < Progress.heard.size()
		var lid: String = Progress.heard[i] if got else ""
		var slot := PanelContainer.new()
		var lsb := StyleBoxFlat.new()
		lsb.bg_color = Color(0.24, 0.17, 0.29, 0.92) if got else Color(0.11, 0.08, 0.15, 0.72)
		lsb.border_color = Color("#e8c37c") if got else Color(0.42, 0.34, 0.48, 0.5)
		lsb.set_border_width_all(1)
		lsb.set_corner_radius_all(6)
		lsb.set_content_margin_all(4 if compact_slot else 5)
		slot.add_theme_stylebox_override("panel", lsb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 3 if compact_slot else 5)
		var gl := _lbl(Progress.glyph_for(lid) if got else "?", 13 if compact_slot else 15, Color("#fff0c4") if got else Color(0.55, 0.48, 0.62, 0.65), true)
		h.add_child(gl)
		if got:
			var m := Control.new()
			var msz := 15.0 if compact_slot else 18.0
			m.custom_minimum_size = Vector2(msz, msz)
			var ph := Progress.letter_phase(lid)
			var rad := 6.2 if compact_slot else 7.5
			m.draw.connect(func(): MvMoon.draw(m, Vector2(msz * 0.5, msz * 0.5), rad, ph, Color("#fff0c4")))
			h.add_child(m)
		slot.add_child(h)
		_letters_box.add_child(slot)

	_layout()
	_art.queue_redraw()


## 지금 막힌 곳: 아직 못 들은 첫 글자, 다 들었으면 노래.
func hint_stage() -> String:
	if Progress.true_ending:
		return "done"
	for id: String in Progress.LETTER_ORDER:
		if not Progress.has_letter(id):
			return id
	return "song"


func _refresh_hint() -> void:
	var stage := hint_stage()
	if stage != _hint_stage:
		_hint_stage = stage
		hint_shown = 1
	var total := 1 if stage == "done" else 3
	var lines: Array[String] = []
	for n in mini(hint_shown, total):
		lines.append(I18n.t("hint.%s.%d" % [stage, n + 1]))
	_page_title_lbl.text = I18n.t("hint.title")
	_rhyme_lbl.text = "\n\n".join(lines)
	_more_btn.visible = hint_shown < total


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
	if sz.x <= 1.0 or sz.y <= 1.0 or current_index >= words_index:
		return
	var k := minf(sz.x / ART_W, sz.y / ART_H)
	var off := (sz - Vector2(ART_W, ART_H) * k) * 0.5
	var base := Transform2D(0.0, Vector2(k, k), 0.0, off)
	ci.draw_set_transform_matrix(base)

	var pid: String = str(Progress.PAGE_ORDER[current_index])
	var ink := Color("#2a1a22")
	var moon_col := Color("#3d6a9c")
	var gold := Color("#c68634")

	# Delicate parchment frame border (in authored 640x210 space)
	ci.draw_rect(Rect2(Vector2(6, 4), Vector2(ART_W - 12.0, ART_H - 8.0)), Color("#ead9b8"))
	ci.draw_rect(Rect2(Vector2(6, 4), Vector2(ART_W - 12.0, ART_H - 8.0)), Color("#b79772"), false, 2.0)

	if not Progress.has_page(pid):
		var cx := ART_W * 0.5
		var cy := ART_H * 0.5
		ci.draw_dashed_line(Vector2(cx - 110, cy - 48), Vector2(cx + 110, cy - 48), Color("#9d8366"), 2.0, 8.0)
		ci.draw_dashed_line(Vector2(cx - 110, cy + 48), Vector2(cx + 110, cy + 48), Color("#9d8366"), 2.0, 8.0)
		MvMoon.draw(ci, Vector2(cx, cy), 22.0, current_index % 5, Color(0.55, 0.45, 0.36, 0.45))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		return

	match pid:
		"p1":
			_draw_candle_off(ci, Vector2(115, 118), ink)
			_draw_arrow(ci, Vector2(168, 114), Vector2(228, 114), ink)
			for i in 3:
				var r := Rect2(265.0 + i * 64.0, 154.0 - i * 34.0, 56.0, 12.0)
				ci.draw_rect(r, Color("#5686b8"))
				ci.draw_rect(r, ink, false, 2.2)
			MvInk.fox(ci, base, 355.0, 96.0, 0.9, Color("#b95432"))
			var dc := Vector2(510, 92)
			ci.draw_arc(dc + Vector2(0, -10), 26.0, PI, TAU, 20, moon_col, 3.5, true)
			ci.draw_line(dc + Vector2(-26, -10), dc + Vector2(-26, 46), moon_col, 3.5)
			ci.draw_line(dc + Vector2(26, -10), dc + Vector2(26, 46), moon_col, 3.5)
			MvMoon.draw(ci, dc + Vector2(0, 6), 12.0, 1, moon_col)

		"p2":
			_draw_candle_off(ci, Vector2(105, 118), ink)
			var fc := Vector2(255, 112)
			ci.draw_arc(fc, 44.0 + sin(_pulse) * 2.0, 0.0, TAU, 28, moon_col, 2.2, true)
			ci.draw_arc(fc, 34.0, 0.0, TAU, 24, Color(0.24, 0.42, 0.62, 0.45), 1.6, true)
			MvInk.fox(ci, base, fc.x, fc.y + 4.0, 1.05, Color("#b95432"))
			_draw_arrow(ci, Vector2(325, 112), Vector2(385, 112), ink)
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
			MvInk.box(ci, 84, 96, 36, 30, Color("#f7ecd2"))
			ci.draw_arc(Vector2(180, 112), 46.0, -PI * 0.72, PI * 0.25, 22, gold, 3.4, true)
			ci.draw_polyline(PackedVector2Array([Vector2(142, 74), Vector2(146, 90), Vector2(162, 86)]), gold, 3.4)
			MvInk.fox(ci, base, 244, 130, 1.0, Color("#b95432"))
			ci.draw_dashed_line(Vector2(330, 26), Vector2(330, 184), Color("#b79772"), 2.0, 6.0)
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
			var pil := Rect2(118, 42, 46, 132)
			ci.draw_rect(pil, Color("#6b7482"))
			ci.draw_rect(pil, ink, false, 3.0)
			ci.draw_polyline(PackedVector2Array([Vector2(126, 62), Vector2(148, 96), Vector2(132, 126), Vector2(154, 158)]), Color("#fff3b8"), 3.0)
			ci.draw_circle(Vector2(196, 126), 16.0, Color(0.95, 0.72, 0.28, 0.35))
			ci.draw_circle(Vector2(196, 126), 8.0, gold)
			_draw_arrow(ci, Vector2(368, 126), Vector2(222, 126), ink)
			ci.draw_circle(Vector2(416, 84), 22.0, Color("#4b5868"))
			ci.draw_rect(Rect2(396, 104, 40, 66), Color("#4b5868"))
			ci.draw_rect(Rect2(396, 104, 40, 66), ink, false, 2.5)
			_draw_candle_off(ci, Vector2(534, 126), ink)
			MvInk.fox(ci, base, 578, 136, 0.85, Color("#647c96"))

		"p5":
			_draw_candle_off(ci, Vector2(108, 118), ink)
			_draw_small_bell(ci, Vector2(246, 108), 2, ink, moon_col)
			_draw_arrow(ci, Vector2(292, 114), Vector2(342, 114), ink)
			_draw_small_bell(ci, Vector2(388, 108), 4, ink, moon_col)
			_draw_arrow(ci, Vector2(434, 114), Vector2(484, 114), ink)
			var ac := Vector2(544, 108)
			ci.draw_arc(ac + Vector2(0, -12), 28.0, PI, TAU, 20, moon_col, 3.5, true)
			ci.draw_line(ac + Vector2(-28, -12), ac + Vector2(-28, 46), moon_col, 3.5)
			ci.draw_line(ac + Vector2(28, -12), ac + Vector2(28, 46), moon_col, 3.5)
			ci.draw_circle(ac + Vector2(0, 8), 16.0, Color(0.45, 0.72, 0.96, 0.45))

		"p6":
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
			var gc := Vector2(534, 106)
			ci.draw_circle(gc, 36.0, Color(0.55, 0.78, 0.96, 0.35))
			ci.draw_arc(gc, 36.0, 0.0, TAU, 32, moon_col, 4.0, true)
			MvMoon.draw(ci, gc, 16.0, 1, Color("#304d7a"))

	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_candle_off(ci: CanvasItem, c: Vector2, ink: Color) -> void:
	ci.draw_rect(Rect2(c + Vector2(-10, -14), Vector2(20, 40)), Color("#f8f0dc"))
	ci.draw_rect(Rect2(c + Vector2(-10, -14), Vector2(20, 40)), ink, false, 2.4)
	ci.draw_line(c + Vector2(0, -24), c + Vector2(0, -14), ink, 2.4)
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
		if st == "hover" or st == "focus":
			sb.bg_color = Color(0.26, 0.18, 0.36, 0.96)
			sb.border_color = Color("#f3ce86")
		elif st == "pressed":
			sb.bg_color = Color(0.12, 0.08, 0.18, 0.96)
			sb.border_color = Color("#c89f68")
		else:
			sb.bg_color = Color(0.17, 0.12, 0.25, 0.94)
			sb.border_color = Color("#cfa87e")
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2 if st != "pressed" else 1
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override(st, sb)
	for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(ck, Color("#fbf0dc"))
	return b


func _lbl(text: String, sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.BOLD if bold else STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l
