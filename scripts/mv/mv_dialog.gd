extends CanvasLayer
class_name MvDialog
## Storybook dialogue box, ability unlock card, and normal/true ending overlay ("찾았다, 언니.").

signal dialog_closed
signal keep_exploring_requested
signal return_title_requested

const STYLE := preload("res://scripts/menu_style.gd")
const TEX_HERO := preload("res://assets/fox/hero/idle_0.png")
const TEX_SISTER := preload("res://assets/fox/story/sister.png")

var is_open := false
var _mode := ""  # "lines" | "ability" | "ending"
var _prior_pause := false
var _lines: Array[String] = []
var _line_idx := 0
var _on_done: Callable = Callable()
var _cooldown := 0.0

var _backdrop: ColorRect
var _line_wrap: Control
var _speaker_lbl: Label
var _body_lbl: Label
var _page_lbl: Label
var _hint_lbl: Label

var _ability_center: CenterContainer
var _ability_icon: TextureRect
var _ability_title: Label
var _ability_desc: Label
var _ability_btn: Button

var _ending_center: CenterContainer
var _ending_badge: Label
var _ending_quote: Label
var _ending_body: Label
var _ending_stats: Label
var _ending_keep_btn: Button
var _ending_title_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 38
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.05, 0.03, 0.08, 0.56)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(_backdrop)

	# --- 1. Bottom Storybook Dialogue Card ---
	_line_wrap = Control.new()
	_line_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	_backdrop.add_child(_line_wrap)

	var line_panel := PanelContainer.new()
	line_panel.name = "DialogCard"
	line_panel.anchor_left = 0.5
	line_panel.anchor_right = 0.5
	line_panel.anchor_top = 1.0
	line_panel.anchor_bottom = 1.0
	line_panel.offset_left = -460.0
	line_panel.offset_right = 460.0
	line_panel.offset_top = -214.0
	line_panel.offset_bottom = -28.0
	line_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	line_panel.add_theme_stylebox_override("panel", _story_card(Color(0.11, 0.08, 0.16, 0.96), Color("#cfa77a")))
	_line_wrap.add_child(line_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_panel.add_child(lv)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(top_row)

	_speaker_lbl = _lbl("", 18, Color("#f7d494"), true)
	_speaker_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_speaker_lbl)

	_page_lbl = _lbl("", 14, Color("#a793b4"), false)
	top_row.add_child(_page_lbl)

	_body_lbl = _lbl("", 21, Color("#f6ecdc"), false)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(_body_lbl)

	_hint_lbl = _lbl(I18n.t("story.continue_hint"), 14, Color("#b9a5c7"), false)
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lv.add_child(_hint_lbl)

	# --- 2. Ability Unlock Modal ---
	_ability_center = CenterContainer.new()
	_ability_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(_ability_center)

	var ab_panel := PanelContainer.new()
	ab_panel.custom_minimum_size = Vector2(540, 0)
	ab_panel.add_theme_stylebox_override("panel", _story_card(Color(0.13, 0.09, 0.19, 0.97), Color("#ebd089")))
	_ability_center.add_child(ab_panel)

	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 14)
	ab_panel.add_child(av)

	_ability_icon = TextureRect.new()
	_ability_icon.custom_minimum_size = Vector2(96, 96)
	_ability_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ability_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ability_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	av.add_child(_ability_icon)

	_ability_title = _lbl("", 26, Color("#ffe9b8"), true)
	_ability_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ability_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	av.add_child(_ability_title)

	_ability_desc = _lbl("", 18, Color("#ebdccc"), false)
	_ability_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ability_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	av.add_child(_ability_desc)

	_ability_btn = _btn(I18n.t("menu.confirm"), true)
	_ability_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_ability_btn.custom_minimum_size = Vector2(180, 44)
	_ability_btn.pressed.connect(close_dialog)
	av.add_child(_ability_btn)

	# --- 3. Ending Overlay ("찾았다, 언니.") ---
	_ending_center = CenterContainer.new()
	_ending_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(_ending_center)

	var end_panel := PanelContainer.new()
	end_panel.custom_minimum_size = Vector2(720, 0)
	end_panel.add_theme_stylebox_override("panel", _story_card(Color(0.10, 0.07, 0.16, 0.97), Color("#e6c68b")))
	_ending_center.add_child(end_panel)

	var ev := VBoxContainer.new()
	ev.add_theme_constant_override("separation", 14)
	end_panel.add_child(ev)

	_ending_badge = _lbl("", 15, Color("#f4cf8e"), true)
	_ending_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_ending_badge)

	# Reunion portrait row (heroine + sister side by side)
	var portraits := HBoxContainer.new()
	portraits.alignment = BoxContainer.ALIGNMENT_CENTER
	portraits.add_theme_constant_override("separation", 18)
	ev.add_child(portraits)

	var hero_img := TextureRect.new()
	hero_img.texture = TEX_HERO
	hero_img.custom_minimum_size = Vector2(132, 132)
	hero_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portraits.add_child(hero_img)

	var sis_img := TextureRect.new()
	sis_img.texture = TEX_SISTER
	sis_img.custom_minimum_size = Vector2(142, 142)
	sis_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sis_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portraits.add_child(sis_img)

	_ending_quote = _lbl(I18n.t("ending.sister_line"), 34, Color("#fff2d4"), true)
	_ending_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_ending_quote)

	_ending_body = _lbl("", 18, Color("#e8dccd"), false)
	_ending_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ending_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev.add_child(_ending_body)

	_ending_stats = _lbl("", 15, Color("#b9a8c4"), false)
	_ending_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(_ending_stats)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	ev.add_child(btn_row)

	_ending_keep_btn = _btn(I18n.t("ending.keep_exploring"), true)
	_ending_keep_btn.custom_minimum_size = Vector2(210, 46)
	_ending_keep_btn.pressed.connect(func():
		close_dialog()
		keep_exploring_requested.emit())
	btn_row.add_child(_ending_keep_btn)

	_ending_title_btn = _btn(I18n.t("ending.return_title"), false)
	_ending_title_btn.custom_minimum_size = Vector2(190, 46)
	_ending_title_btn.pressed.connect(func():
		close_dialog()
		return_title_requested.emit())
	btn_row.add_child(_ending_title_btn)

	_backdrop.hide()
	get_viewport().size_changed.connect(_fit_cards)
	_fit_cards()


func _fit_cards() -> void:
	if not is_instance_valid(_line_wrap):
		return
	var vp := get_viewport().get_visible_rect().size
	var card: Control = _line_wrap.get_node("DialogCard")
	var half_w := minf(460.0, vp.x * 0.46)
	card.offset_left = -half_w
	card.offset_right = half_w


func open_lines(lines: Array[String], speaker: String = "", on_done: Callable = Callable()) -> void:
	if lines.is_empty():
		return
	_begin_modal("lines")
	_lines = lines
	_line_idx = 0
	_on_done = on_done
	_speaker_lbl.text = speaker
	_speaker_lbl.visible = not speaker.is_empty()
	_backdrop.color = Color(0.05, 0.03, 0.08, 0.45)
	_line_wrap.show()
	_ability_center.hide()
	_ending_center.hide()
	_render_line()


func open_ability(ability_id: String, on_done: Callable = Callable()) -> void:
	_begin_modal("ability")
	_on_done = on_done
	var icon_path: String = MvCatalog.ABILITY_ICONS.get(ability_id, "")
	_ability_icon.texture = load(icon_path) as Texture2D if not icon_path.is_empty() else null
	_ability_title.text = I18n.t("ability.unlocked", {"name": I18n.t("ability." + ability_id + ".name")})
	_ability_desc.text = I18n.t("ability." + ability_id + ".desc")
	_backdrop.color = Color(0.05, 0.03, 0.08, 0.72)
	_line_wrap.hide()
	_ability_center.show()
	_ending_center.hide()
	_ability_btn.grab_focus()


func open_ending(is_true: bool) -> void:
	_begin_modal("ending")
	_on_done = Callable()
	_backdrop.color = Color(0.04, 0.03, 0.09, 0.88)
	_ending_badge.text = I18n.t("ending.true.badge") if is_true else I18n.t("ending.normal.badge", {"letters": Progress.letter_count()})
	_ending_quote.text = I18n.t("ending.sister_line")
	_ending_body.text = I18n.t("ending.true.body") if is_true else I18n.t("ending.normal.body")
	var secs := int(Progress.play_seconds)
	var time_str := "%02d:%02d" % [int(secs / 60), secs % 60]
	_ending_stats.text = I18n.t("ending.stats", {
		"rooms": Progress.visited_count(),
		"total": MvCatalog.total_rooms(),
		"letters": Progress.letter_count(),
		"deaths": Progress.deaths,
		"time": time_str,
	})
	_line_wrap.hide()
	_ability_center.hide()
	_ending_center.show()
	_ending_keep_btn.grab_focus()


func _begin_modal(mode: String) -> void:
	if not is_open:
		_prior_pause = get_tree().paused
	is_open = true
	_mode = mode
	_cooldown = 0.16
	get_tree().paused = true
	get_tree().call_group("transient_input", "clear_input")
	_backdrop.show()
	_fit_cards()


func close_dialog() -> void:
	if not is_open:
		return
	var cb := _on_done
	_on_done = Callable()
	is_open = false
	_mode = ""
	_backdrop.hide()
	get_tree().paused = _prior_pause
	dialog_closed.emit()
	if cb.is_valid():
		cb.call()


func _render_line() -> void:
	_body_lbl.text = _lines[_line_idx]
	_page_lbl.text = "%d / %d" % [_line_idx + 1, _lines.size()] if _lines.size() > 1 else ""


func _advance_line() -> void:
	if _cooldown > 0.0:
		return
	_cooldown = 0.12
	_line_idx += 1
	if _line_idx >= _lines.size():
		close_dialog()
	else:
		GameAudio.play_ui(&"confirm")
		_render_line()


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not is_open or _mode != "lines":
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		_advance_line()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open or _cooldown > 0.0:
		return
	if _mode == "lines":
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("jump") or event.is_action_pressed("attack") or event.is_action_pressed("interact"):
			_advance_line()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("ui_cancel"):
			close_dialog()
			get_viewport().set_input_as_handled()
	elif _mode == "ability":
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
			close_dialog()
			get_viewport().set_input_as_handled()


func _story_card(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 22
	sb.content_margin_bottom = 22
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 18
	return sb


func _lbl(text: String, sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.BOLD if bold else STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _btn(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", STYLE.BOLD if primary else STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 17)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		var base := Color("#9d3b46") if primary else Color(0.18, 0.13, 0.25, 0.92)
		if st == "hover":
			base = base.lightened(0.12)
		elif st == "pressed":
			base = base.darkened(0.12)
		sb.bg_color = base
		sb.border_color = Color("#f0cb86") if primary else Color(0.75, 0.63, 0.78, 0.55)
		sb.set_border_width_all(2 if primary else 1)
		sb.set_corner_radius_all(12)
		sb.content_margin_left = 18
		sb.content_margin_right = 18
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fff5e2"))
	return b
