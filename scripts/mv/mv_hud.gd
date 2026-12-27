extends CanvasLayer
class_name MvHud
## In-game HUD: hearts, journal of heard letters (in the order they were found), room name,
## boss health bar, toast banners, prompt pill, and responsive touch controls.

signal pause_pressed
signal map_pressed
signal book_pressed
signal touch_jump
signal touch_attack
signal touch_dash
signal touch_candle

const STYLE := preload("res://scripts/menu_style.gd")

var _root: Control
var _hearts_box: HBoxContainer
var _letters_box: HBoxContainer
var _room_lbl: Label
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
var _book_btn: Button
var _map_btn: Button
var _pause_btn: Button
var _tr_down := 0.0
var _tr_low := false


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

	_room_lbl = _lbl("", 15, Color("#f2e4ce"))
	_room_lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.03, 0.10, 0.92))
	_room_lbl.add_theme_constant_override("outline_size", 4)
	_room_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.01, 0.05, 0.65))
	_room_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_room_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl.add_child(_room_lbl)

	# --- Top-right Map & Pause buttons ---
	var tr := HBoxContainer.new()
	tr.name = "TopRightButtons"
	tr.add_theme_constant_override("separation", 10)
	_root.add_child(tr)

	_book_btn = _hud_btn(I18n.t("hud.book") + " (B)")
	_book_btn.pressed.connect(func(): book_pressed.emit())
	tr.add_child(_book_btn)

	_map_btn = _hud_btn(I18n.t("hud.map") + " (M)")
	_map_btn.pressed.connect(func(): map_pressed.emit())
	tr.add_child(_map_btn)

	_pause_btn = _hud_btn("|| " + I18n.t("hud.pause"))
	_pause_btn.pressed.connect(func(): pause_pressed.emit())
	tr.add_child(_pause_btn)

	# --- Top-center toast banner ---
	_toast_pill = PanelContainer.new()
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tstyle := _dark_pill(22, 10)
	tstyle.bg_color = Color(0.09, 0.06, 0.15, 0.94)
	tstyle.border_color = Color("#f0cc84")
	tstyle.set_border_width_all(2)
	tstyle.border_width_bottom = 3
	_toast_pill.add_theme_stylebox_override("panel", tstyle)
	_toast_lbl = _lbl("", 19, Color("#fff5df"))
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_pill.add_child(_toast_lbl)
	_toast_pill.hide()
	_root.add_child(_toast_pill)

	# --- Interact prompt pill ---
	_prompt_pill = PanelContainer.new()
	_prompt_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pstyle := _dark_pill(18, 8)
	pstyle.border_color = Color(0.74, 0.86, 0.98, 0.56)
	_prompt_pill.add_theme_stylebox_override("panel", pstyle)
	_prompt_lbl = _lbl("", 16, Color("#e4f2ff"))
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_pill.add_child(_prompt_lbl)
	_prompt_pill.hide()
	_root.add_child(_prompt_pill)

	# --- Boss health bar (bottom center) ---
	_boss_bar_wrap = PanelContainer.new()
	_boss_bar_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bstyle := _dark_pill(18, 10)
	bstyle.bg_color = Color(0.08, 0.05, 0.13, 0.94)
	bstyle.border_color = Color("#df7878")
	bstyle.set_border_width_all(2)
	bstyle.border_width_bottom = 3
	_boss_bar_wrap.add_theme_stylebox_override("panel", bstyle)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	_boss_bar_wrap.add_child(bv)
	_boss_name_lbl = _lbl("", 18, Color("#ffebd8"))
	_boss_name_lbl.add_theme_font_override("font", STYLE.BOLD)
	_boss_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_boss_name_lbl)
	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.15, 0.07, 0.12, 0.96)
	bar_bg.custom_minimum_size = Vector2(440.0, 14.0)
	bv.add_child(bar_bg)
	_boss_fill = ColorRect.new()
	_boss_fill.color = Color("#e35668")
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
	touch.excluded_controls.append(_book_btn)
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
		h.add_theme_color_override("font_color", Color("#f25a6e") if i < cur else Color(0.36, 0.26, 0.38, 0.52))
		h.add_theme_color_override("font_outline_color", Color("#2a0e1a") if i < cur else Color(0.08, 0.05, 0.12, 0.45))
		h.add_theme_constant_override("outline_size", 3)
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
	# Journal slots fill in the order the letters were found, never in the order of the song.
	for c in _letters_box.get_children():
		_letters_box.remove_child(c)
		c.queue_free()
	for i in Progress.LETTER_ORDER.size():
		var got: bool = i < Progress.heard.size()
		var lid: String = Progress.heard[i] if got else ""
		var slot := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.21, 0.15, 0.29, 0.95) if got else Color(0.09, 0.06, 0.14, 0.78)
		sb.border_color = Color("#f4cf82") if got else Color(0.48, 0.39, 0.54, 0.48)
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2 if got else 1
		sb.set_corner_radius_all(7)
		sb.set_content_margin_all(4)
		slot.add_theme_stylebox_override("panel", sb)
		var gl := _lbl(Progress.glyph_for(lid) if got else "?", 15, Color("#fff0c4") if got else Color(0.55, 0.48, 0.62, 0.65))
		gl.custom_minimum_size = Vector2(20, 20)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(gl)
		if got:
			var moon := Control.new()
			moon.custom_minimum_size = Vector2(20, 18)
			var phase := Progress.letter_phase(lid)
			moon.draw.connect(func(): MvMoon.draw(moon, Vector2(10, 9), 7.0, phase, Color("#fff0c4")))
			col.add_child(moon)
		slot.add_child(col)
		_letters_box.add_child(slot)

	if is_instance_valid(_book_btn):
		var pc := Progress.page_count()
		_book_btn.text = "%s %d/%d (B)" % [I18n.t("hud.book"), pc, Progress.PAGE_ORDER.size()] if pc > 0 else I18n.t("hud.book") + " (B)"

	_refresh_touch()
	_layout()


func _refresh_touch() -> void:
	if not is_instance_valid(_touch_pad):
		return
	var on := ViewportPolicy.touch_mode
	_touch_pad.visible = on
	_btn_dash.visible = on
	_btn_candle.visible = on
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


## 종처럼 꼭 보여야 하는 것이 오른쪽 위 단추 자리에 오면 단추를 아래로 내린다.
func avoid_top_right(points: Array[Vector2], radius: float) -> void:
	var tr: Control = _root.get_node("TopRightButtons")
	var sz := tr.get_combined_minimum_size()
	var vp := get_viewport().get_visible_rect().size
	var s := ViewportPolicy.safe_insets
	var home := Rect2(vp.x - sz.x - 18.0 - s.z, 16.0 + s.y, sz.x, sz.y).grow(radius)
	var covers := func(down: float) -> bool:
		return points.any(func(p: Vector2) -> bool: return Rect2(home.position + Vector2(0, down), home.size).has_point(p))
	# 종이 있는 방에서 한 번 내려오면, 종을 가리지 않는 한 방을 옮길 때까지 그 자리에 둔다.
	# 누르려는 단추가 뛸 때마다 오르내리지 않게 한다.
	if _tr_low and not points.is_empty() and not covers.call(_tr_down):
		return
	var down := 0.0
	for i in points.size() + 1:
		if not covers.call(down): break
		for p in points:
			if Rect2(home.position + Vector2(0, down), home.size).has_point(p): down = maxf(down, p.y + radius + 1.0 - (16.0 + s.y))
	var low := down > 0.0
	if low == _tr_low and absf(down - _tr_down) < 1.0:
		return
	_tr_low = low
	_tr_down = down
	_layout()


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
	tr.position = Vector2(vp.x - tr_sz.x - 18.0 - s.z, 16.0 + s.y + _tr_down)

	var tsz := _toast_pill.get_combined_minimum_size()
	_toast_pill.size = tsz
	# 화면이 좁으면 알림이 위쪽 단추를 덮으니 단추 아래로 내린다
	var toast_at := Rect2(Vector2((vp.x - tsz.x) * 0.5, 22.0 + s.y), tsz)
	if toast_at.grow(8.0).intersects(Rect2(tr.position, tr_sz)):
		toast_at.position.y = tr.position.y + tr_sz.y + 12.0
	_toast_pill.position = toast_at.position

	var psz := _prompt_pill.get_combined_minimum_size()
	_prompt_pill.size = psz
	_prompt_pill.position = Vector2((vp.x - psz.x) * 0.5, vp.y - psz.y - 20.0 - s.w)

	if _boss_bar_wrap.visible:
		_prompt_pill.position.y -= 96.0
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
	sb.bg_color = Color(0.08, 0.06, 0.13, 0.86)
	sb.border_color = Color(0.84, 0.68, 0.48, 0.48)
	sb.set_border_width_all(1)
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(12)
	sb.content_margin_left = h
	sb.content_margin_right = h
	sb.content_margin_top = v
	sb.content_margin_bottom = v
	sb.shadow_color = Color(0.02, 0.01, 0.05, 0.42)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 3)
	return sb


func _hud_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 40)
	b.add_theme_font_override("font", STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 15)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := _dark_pill(14, 6)
		if st == "hover" or st == "focus":
			sb.bg_color = Color(0.17, 0.12, 0.25, 0.94)
			sb.border_color = Color("#f0cb82")
		elif st == "pressed":
			sb.bg_color = Color(0.06, 0.04, 0.11, 0.95)
			sb.border_width_bottom = 1
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fbf0dc"))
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
		sb.border_color = Color("#f7dcb0") if st == "pressed" else Color(0.95, 0.84, 0.66, 0.68)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(37)
		sb.shadow_color = Color(0.02, 0.01, 0.05, 0.48)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fff8ea"))
	return b


func _lbl(text: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l
