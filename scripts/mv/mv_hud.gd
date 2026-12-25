extends CanvasLayer
class_name MvHud
## In-game HUD: hearts, 5 forgotten letter slots, room & candle status, unlocked abilities,
## boss health bar, toast banners, prompt pill, and responsive touch controls.

signal pause_pressed
signal map_pressed
signal touch_jump
signal touch_attack
signal touch_dash
signal touch_candle

const STYLE := preload("res://scripts/menu_style.gd")

var _root: Control
var _hearts_box: HBoxContainer
var _letters_box: HBoxContainer
var _room_lbl: Label
var _candle_pill: PanelContainer
var _candle_lbl: Label
var _ability_box: HBoxContainer
var _toast_pill: PanelContainer
var _toast_lbl: Label
var _toast_timer := 0.0
var _prompt_pill: PanelContainer
var _prompt_lbl: Label

var _boss_bar_wrap: PanelContainer
var _boss_name_lbl: Label
var _boss_fill: ColorRect
var _boss_max := 1
var _boss_cur := 1

var _touch_pad: Control
var _btn_jump: Button
var _btn_attack: Button
var _btn_dash: Button
var _btn_candle: Button
var _map_btn: Button
var _pause_btn: Button


func _ready() -> void:
	layer = 15
	_build_ui()
	ViewportPolicy.safe_area_changed.connect(_layout)
	ViewportPolicy.input_mode_changed.connect(_refresh_touch)
	get_viewport().size_changed.connect(_layout)
	TuningStore.value_changed.connect(_on_tuning_changed)
	Progress.progress_changed.connect(refresh_progress)
	_apply_opacity()
	_refresh_touch()
	_layout()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# --- Top-left status card ---
	var tl := VBoxContainer.new()
	tl.name = "TopLeftStatus"
	tl.add_theme_constant_override("separation", 6)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(tl)

	var stat_card := PanelContainer.new()
	stat_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stat_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stat_card.add_theme_stylebox_override("panel", _dark_pill(14, 8))
	tl.add_child(stat_card)

	var stat_v := VBoxContainer.new()
	stat_v.add_theme_constant_override("separation", 6)
	stat_card.add_child(stat_v)

	_hearts_box = HBoxContainer.new()
	_hearts_box.add_theme_constant_override("separation", 6)
	stat_v.add_child(_hearts_box)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	stat_v.add_child(row2)

	_letters_box = HBoxContainer.new()
	_letters_box.add_theme_constant_override("separation", 5)
	row2.add_child(_letters_box)

	_room_lbl = _lbl("", 15, Color("#e8d9c8"))
	_room_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl.add_child(_room_lbl)

	_candle_pill = PanelContainer.new()
	_candle_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_candle_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_candle_pill.add_theme_stylebox_override("panel", _dark_pill(12, 4))
	_candle_lbl = _lbl("", 13, Color("#ffd78a"))
	_candle_pill.add_child(_candle_lbl)
	tl.add_child(_candle_pill)

	# --- Top-right Map & Pause buttons ---
	var tr := HBoxContainer.new()
	tr.name = "TopRightButtons"
	tr.add_theme_constant_override("separation", 10)
	_root.add_child(tr)

	_map_btn = _hud_btn(I18n.t("hud.map") + " (M)")
	_map_btn.pressed.connect(func(): map_pressed.emit())
	tr.add_child(_map_btn)

	_pause_btn = _hud_btn("|| " + I18n.t("hud.pause"))
	_pause_btn.pressed.connect(func(): pause_pressed.emit())
	tr.add_child(_pause_btn)

	# --- Bottom-left unlocked ability strip ---
	_ability_box = HBoxContainer.new()
	_ability_box.name = "AbilityBar"
	_ability_box.add_theme_constant_override("separation", 8)
	_ability_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_ability_box)

	# --- Top-center toast banner ---
	_toast_pill = PanelContainer.new()
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tstyle := _dark_pill(22, 10)
	tstyle.border_color = Color("#e8c37c")
	tstyle.set_border_width_all(2)
	_toast_pill.add_theme_stylebox_override("panel", tstyle)
	_toast_lbl = _lbl("", 19, Color("#fff2d6"))
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_pill.add_child(_toast_lbl)
	_toast_pill.hide()
	_root.add_child(_toast_pill)

	# --- Interact prompt pill ---
	_prompt_pill = PanelContainer.new()
	_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_pill.add_theme_stylebox_override("panel", _dark_pill(16, 7))
	_prompt_lbl = _lbl("", 16, Color("#d4eaff"))
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_pill.add_child(_prompt_lbl)
	_prompt_pill.hide()
	_root.add_child(_prompt_pill)

	# --- Boss health bar (bottom center) ---
	_boss_bar_wrap = PanelContainer.new()
	_boss_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bstyle := _dark_pill(18, 10)
	bstyle.border_color = Color("#c85a5a")
	bstyle.set_border_width_all(2)
	_boss_bar_wrap.add_theme_stylebox_override("panel", bstyle)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	_boss_bar_wrap.add_child(bv)
	_boss_name_lbl = _lbl("", 18, Color("#ffe3d0"))
	_boss_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_boss_name_lbl)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.16, 0.08, 0.12, 0.95)
	bar_bg.custom_minimum_size = Vector2(440.0, 14.0)
	bv.add_child(bar_bg)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color("#d84c5c")
	_boss_fill.size = Vector2(440.0, 14.0)
	bar_bg.add_child(_boss_fill)
	_boss_bar_wrap.hide()
	_root.add_child(_boss_bar_wrap)

	# --- Touch action buttons (right-bottom cluster, visible only on touch) ---
	_touch_pad = Control.new()
	_touch_pad.name = "TouchActions"
	_touch_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_touch_pad)

	_btn_jump = _touch_btn(I18n.t("hud.touch.jump"), Color(0.32, 0.22, 0.44, 0.78))
	_btn_attack = _touch_btn(I18n.t("hud.touch.attack"), Color(0.56, 0.22, 0.26, 0.78))
	_btn_dash = _touch_btn(I18n.t("hud.touch.dash"), Color(0.18, 0.36, 0.48, 0.78))
	_btn_candle = _touch_btn(I18n.t("hud.touch.candle"), Color(0.48, 0.36, 0.18, 0.78))
	_btn_jump.pressed.connect(func(): touch_jump.emit())
	_btn_attack.pressed.connect(func(): touch_attack.emit())
	_btn_dash.pressed.connect(func(): touch_dash.emit())
	_btn_candle.pressed.connect(func(): touch_candle.emit())
	for b: Button in [_btn_jump, _btn_attack, _btn_dash, _btn_candle]:
		_touch_pad.add_child(b)

	refresh_progress()


func bind_touch_input(touch: Node) -> void:
	if touch == null:
		return
	touch.action_buttons[_btn_jump] = func(): touch_jump.emit()
	touch.action_buttons[_btn_attack] = func(): touch_attack.emit()
	touch.action_buttons[_btn_dash] = func(): touch_dash.emit()
	touch.action_buttons[_btn_candle] = func(): touch_candle.emit()
	touch.excluded_controls.append(_map_btn)
	touch.excluded_controls.append(_pause_btn)


func set_hp(cur: int, max_v: int) -> void:
	for c in _hearts_box.get_children():
		_hearts_box.remove_child(c)
		c.queue_free()
	for i in max_v:
		var h := Label.new()
		h.text = "♥"
		h.add_theme_font_override("font", STYLE.BOLD)
		h.add_theme_font_size_override("font_size", 24)
		h.add_theme_color_override("font_color", Color("#e85266") if i < cur else Color(0.38, 0.28, 0.36, 0.55))
		_hearts_box.add_child(h)
	_layout()


func set_room(room_id: String, zone: String) -> void:
	_room_lbl.text = "%s · %s" % [MvCatalog.zone_name(zone), MvCatalog.room_name(room_id)]
	_layout()


func set_prompt(text: String) -> void:
	if text.is_empty():
		_prompt_pill.hide()
	else:
		_prompt_lbl.text = text
		_prompt_pill.show()
		_layout()


func show_toast(text: String, seconds: float = 3.0) -> void:
	_toast_lbl.text = text
	_toast_pill.show()
	_toast_timer = seconds
	_layout()


func show_boss_bar(boss_name: String, max_hp: int) -> void:
	_boss_name_lbl.text = boss_name
	_boss_max = maxi(1, max_hp)
	_boss_cur = _boss_max
	_update_boss_fill()
	_boss_bar_wrap.show()
	_layout()


func update_boss_bar(cur_hp: int, max_hp: int) -> void:
	_boss_max = maxi(1, max_hp)
	_boss_cur = clampi(cur_hp, 0, _boss_max)
	_update_boss_fill()


func hide_boss_bar() -> void:
	_boss_bar_wrap.hide()


func _update_boss_fill() -> void:
	var ratio := float(_boss_cur) / float(_boss_max)
	_boss_fill.size.x = 440.0 * ratio


func refresh_progress() -> void:
	# Letter slots (달 님 도 자 요)
	for c in _letters_box.get_children():
		_letters_box.remove_child(c)
		c.queue_free()
	for lid: String in Progress.LETTER_ORDER:
		var got := Progress.has_letter(lid)
		var slot := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.26, 0.19, 0.30, 0.9) if got else Color(0.12, 0.09, 0.16, 0.72)
		sb.border_color = Color("#f0cb7e") if got else Color(0.45, 0.36, 0.52, 0.5)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(4)
		slot.add_theme_stylebox_override("panel", sb)
		var gl := _lbl(Progress.glyph_for(lid) if got else "?", 15, Color("#fff0c4") if got else Color(0.55, 0.48, 0.62, 0.65))
		gl.custom_minimum_size = Vector2(20, 20)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slot.add_child(gl)
		_letters_box.add_child(slot)

	# Candle badge
	_candle_pill.visible = Progress.has_ability("candle")
	if _candle_pill.visible:
		_candle_lbl.text = I18n.t("hud.candle_on") if Progress.candle_lit else I18n.t("hud.candle_off")
		_candle_lbl.add_theme_color_override("font_color", Color("#ffd78a") if Progress.candle_lit else Color("#98d2ff"))

	# Ability bar
	for c in _ability_box.get_children():
		_ability_box.remove_child(c)
		c.queue_free()
	var hints := {"dash": "Shift", "double": "Space×2", "climb": "벽", "candle": "C"}
	for ab: String in Progress.ABILITY_ORDER:
		if not Progress.has_ability(ab):
			continue
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", _dark_pill(8, 5))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		card.add_child(h)
		var tr := TextureRect.new()
		tr.texture = load(MvCatalog.ABILITY_ICONS[ab]) as Texture2D
		tr.custom_minimum_size = Vector2(26, 26)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
		h.add_child(_lbl(hints[ab], 13, Color("#e8d6c4")))
		_ability_box.add_child(card)

	_refresh_touch()
	_layout()


func _refresh_touch() -> void:
	if not is_instance_valid(_touch_pad):
		return
	var on := ViewportPolicy.touch_mode
	_touch_pad.visible = on
	_btn_dash.visible = on and Progress.has_ability("dash")
	_btn_candle.visible = on and Progress.has_ability("candle")
	_layout()


func _on_tuning_changed(key: String, _val: float) -> void:
	if key == "hud_opacity":
		_apply_opacity()


func _apply_opacity() -> void:
	if is_instance_valid(_root):
		_root.modulate.a = clampf(TuningStore.get_value("hud_opacity"), 0.45, 1.0)


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_pill.hide()


func _layout() -> void:
	if not is_instance_valid(_root):
		return
	var vp := get_viewport().get_visible_rect().size
	var s := ViewportPolicy.safe_insets
	var tl: Control = _root.get_node("TopLeftStatus")
	tl.size = tl.get_combined_minimum_size()
	tl.position = Vector2(18.0 + s.x, 16.0 + s.y)

	var tr: Control = _root.get_node("TopRightButtons")
	var tr_sz := tr.get_combined_minimum_size()
	tr.size = tr_sz
	tr.position = Vector2(vp.x - tr_sz.x - 18.0 - s.z, 16.0 + s.y)

	_ability_box.size = _ability_box.get_combined_minimum_size()
	_ability_box.position = Vector2(18.0 + s.x, vp.y - 54.0 - s.w)

	var tsz := _toast_pill.get_combined_minimum_size()
	_toast_pill.size = tsz
	_toast_pill.position = Vector2((vp.x - tsz.x) * 0.5, 22.0 + s.y)

	var psz := _prompt_pill.get_combined_minimum_size()
	_prompt_pill.size = psz
	_prompt_pill.position = Vector2((vp.x - psz.x) * 0.5, vp.y - 118.0 - s.w)

	var bsz := _boss_bar_wrap.get_combined_minimum_size()
	_boss_bar_wrap.size = bsz
	_boss_bar_wrap.position = Vector2((vp.x - bsz.x) * 0.5, vp.y - bsz.y - 22.0 - s.w)

	# Touch action buttons cluster at bottom-right
	var rx := vp.x - 24.0 - s.z
	var by := vp.y - 24.0 - s.w
	_btn_jump.position = Vector2(rx - 78.0, by - 78.0)
	_btn_attack.position = Vector2(rx - 168.0, by - 78.0)
	_btn_dash.position = Vector2(rx - 78.0, by - 164.0)
	_btn_candle.position = Vector2(rx - 168.0, by - 164.0)


func _dark_pill(h: int, v: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.08, 0.15, 0.80)
	sb.border_color = Color(0.72, 0.58, 0.68, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	return sb


func _hud_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_override("font", STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 15)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := _dark_pill(14, 6)
		if st == "hover":
			sb.bg_color = Color(0.20, 0.14, 0.26, 0.90)
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#f6e7d4"))
	return b


func _touch_btn(text: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.size = Vector2(74, 74)
	b.custom_minimum_size = Vector2(74, 74)
	b.add_theme_font_override("font", STYLE.BOLD)
	b.add_theme_font_size_override("font_size", 15)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg if st != "pressed" else bg.lightened(0.2)
		sb.border_color = Color(1.0, 0.93, 0.82, 0.65)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(37)
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fff6e4"))
	return b


func _lbl(text: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l
