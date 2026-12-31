extends Control
## Dark fairytale title screen for "여우와 잊힌 글자".

const STYLE := preload("res://scripts/menu_style.gd")
const SETTINGS_SCRIPT := preload("res://scripts/settings_panel.gd")
const MENU_MODAL := preload("res://scripts/menu_modal.gd")
const LICENSES := preload("res://scripts/manus/open_source_licenses.gd")
const BG_TEX := preload("res://assets/fox/ui/title_bg.png")
const GAME_SCENE := "res://scenes/game.tscn"
const NIGHTS_SCENE := "res://scenes/mv_nights.tscn"
const TITLE_SCENE := "res://scenes/mv_title.tscn"
const NIGHTS := preload("res://scripts/mv/mv_nights.gd")

var _bg: TextureRect
var _scrim: ColorRect
var _fx: Control
var _content_box: VBoxContainer
var _brand_pill: PanelContainer
var _brand_lbl: Label
var _title_lbl: Label
var _sub_lbl: Label
var _prog_lbl: Label
var _spacer: Control
var _btn_col: VBoxContainer
var _menu_btns: Array[Dictionary] = []
var _footer_box: BoxContainer
var _controls_lbl: Label
var _lic_btn: Button
var _primary_btn: Button
var _settings: CanvasLayer
var _starting := false
var _time := 0.0
var _motes: Array[Dictionary] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_init_motes()
	_build_ui()
	GameAudio.begin_title()
	ViewportPolicy.safe_area_changed.connect(_layout)
	ViewportPolicy.input_mode_changed.connect(_refresh_controls)
	get_viewport().size_changed.connect(_layout)
	_refresh_controls()
	_layout()
	_layout.call_deferred()
	if is_instance_valid(_primary_btn):
		_primary_btn.grab_focus()


func _build_ui() -> void:
	# 1. Full-bleed moonlit fox fairytale illustration
	_bg = TextureRect.new()
	_bg.name = "TitleBackdrop"
	_bg.texture = BG_TEX
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_bg)

	# 2. Left-weighted dark velvet gradient scrim so title & buttons read crisply over the art
	_scrim = ColorRect.new()
	_scrim.name = "TitleScrim"
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	float left_fade = smoothstep(0.78, 0.0, UV.x);
	float bot_fade = smoothstep(0.56, 1.0, UV.y);
	float top_fade = smoothstep(0.26, 0.0, UV.y);
	float candle_glow = exp(-distance(UV, vec2(0.22, 0.38)) * 4.2) * 0.14;
	float a = clamp(0.24 + left_fade * 0.60 + bot_fade * 0.36 + top_fade * 0.16, 0.24, 0.90);
	vec3 base_col = mix(vec3(0.045, 0.030, 0.085), vec3(0.14, 0.085, 0.12), candle_glow);
	COLOR = vec4(base_col, a);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_scrim.material = mat
	add_child(_scrim)

	# 3. Drifting candle embers & torn paper motes
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_motes)
	add_child(_fx)

	# 4. Title lockup & menu buttons
	_content_box = VBoxContainer.new()
	_content_box.name = "TitleContent"
	_content_box.add_theme_constant_override("separation", 10)
	add_child(_content_box)

	_brand_pill = PanelContainer.new()
	_brand_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bp_sb := StyleBoxFlat.new()
	bp_sb.bg_color = Color(0.11, 0.07, 0.18, 0.88)
	bp_sb.border_color = Color("#e4be7b")
	bp_sb.set_border_width_all(1)
	bp_sb.border_width_bottom = 2
	bp_sb.set_corner_radius_all(999)
	bp_sb.content_margin_left = 14
	bp_sb.content_margin_right = 14
	bp_sb.content_margin_top = 4
	bp_sb.content_margin_bottom = 4
	bp_sb.shadow_color = Color(0.02, 0.01, 0.05, 0.42)
	bp_sb.shadow_size = 8
	bp_sb.shadow_offset = Vector2(0, 3)
	_brand_pill.add_theme_stylebox_override("panel", bp_sb)
	_brand_lbl = _lbl(I18n.t("title.brand"), 14, Color("#f5d69b"), true)
	_brand_pill.add_child(_brand_lbl)
	_content_box.add_child(_brand_pill)

	_title_lbl = Label.new()
	_title_lbl.name = "GameTitle"
	_title_lbl.text = I18n.t("title.name")
	_title_lbl.add_theme_font_override("font", STYLE.DISPLAY)
	_title_lbl.add_theme_font_size_override("font_size", 54)
	_title_lbl.add_theme_color_override("font_color", Color("#fff5df"))
	_title_lbl.add_theme_color_override("font_outline_color", Color("#1c0e24"))
	_title_lbl.add_theme_constant_override("outline_size", 9)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.03, 0.01, 0.06, 0.78))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 5)
	_title_lbl.add_theme_constant_override("line_spacing", -2)
	_content_box.add_child(_title_lbl)

	_sub_lbl = _lbl(I18n.t("title.subtitle"), 17, Color("#e4d5c6"), false)
	_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content_box.add_child(_sub_lbl)

	var has_save := Progress.has_save()
	if has_save:
		_prog_lbl = _lbl(I18n.t("title.progress", {
			"rooms": Progress.visited_count(),
			"total_rooms": MvCatalog.total_rooms(),
			"letters": Progress.letter_count(),
		}), 14, Color("#f5d494"), true)
		_prog_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_content_box.add_child(_prog_lbl)

	_spacer = Control.new()
	_spacer.custom_minimum_size = Vector2(0, 6)
	_content_box.add_child(_spacer)

	_btn_col = VBoxContainer.new()
	_btn_col.add_theme_constant_override("separation", 8)
	_btn_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content_box.add_child(_btn_col)

	if has_save:
		_primary_btn = _menu_btn(I18n.t("title.continue"), true)
		_primary_btn.name = "ContinueButton"
		_primary_btn.pressed.connect(_start_continue)
		_btn_col.add_child(_primary_btn)
		_menu_btns.append({"btn": _primary_btn, "primary": true, "in_row": false})

		var new_btn := _menu_btn(I18n.t("title.new_game"), false)
		new_btn.name = "NewGameButton"
		new_btn.pressed.connect(_ask_new)
		_btn_col.add_child(new_btn)
		_menu_btns.append({"btn": new_btn, "primary": false, "in_row": false})
	else:
		_primary_btn = _menu_btn(I18n.t("title.play"), true)
		_primary_btn.name = "PlayButton"
		_primary_btn.pressed.connect(_start_new)
		_btn_col.add_child(_primary_btn)
		_menu_btns.append({"btn": _primary_btn, "primary": true, "in_row": false})

	if true: # 이야기는 언제든 볼 수 있다
		var nights := HBoxContainer.new()
		nights.add_theme_constant_override("separation", 8)
		_btn_col.add_child(nights)
		var tales := ["first", "second"] if Progress.true_ending else ["first"]
		for which: String in tales:
			var nb := _menu_btn(I18n.t("title.%s_night" % which), false)
			nb.name = which.capitalize() + "NightButton"
			nb.custom_minimum_size.x = 0.0
			nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nb.pressed.connect(_open_night.bind(which, TITLE_SCENE))
			nights.add_child(nb)
			_menu_btns.append({"btn": nb, "primary": false, "in_row": true})

	var settings_btn := _menu_btn(I18n.t("settings.title"), false)
	settings_btn.name = "SettingsButton"
	settings_btn.pressed.connect(_open_settings)
	_btn_col.add_child(settings_btn)
	_menu_btns.append({"btn": settings_btn, "primary": false, "in_row": false})

	# 5. Footer: controls hint + Open Source Licenses (switches H/V orientation by viewport width)
	_footer_box = BoxContainer.new()
	_footer_box.name = "FooterBar"
	_footer_box.add_theme_constant_override("separation", 12)
	_footer_box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_footer_box)

	_controls_lbl = _lbl("", 14, Color("#d4c3d8"), false)
	_controls_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_controls_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_box.add_child(_controls_lbl)

	_lic_btn = _footer_btn(I18n.t("ui.open_source_licenses"))
	_lic_btn.name = "OpenSourceLicensesButton"
	_lic_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lic_btn.pressed.connect(func(): LICENSES.open(self))
	_footer_box.add_child(_lic_btn)


func _start_continue() -> void:
	if _starting:
		return
	_starting = true
	# 첫머리를 보다 말고 나갔으면 숲이 아니라 첫머리부터 이어 간다.
	if not Progress.intro_seen and not Progress.opening_seen:
		_open_night("opening", GAME_SCENE)
		return
	get_tree().change_scene_to_file(GAME_SCENE)


## 저장된 탐험이 있으면 지우기 전에 한 번 묻는다. 처음 고른 단추는 "그대로 두기"다.
func _ask_new() -> void:
	if _starting:
		return
	var ask := MENU_MODAL.new()
	add_child(ask)
	ask.heading("title.new_game")
	var text := STYLE.label(I18n.t("title.confirm_new"), 19)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ask.content.add_child(text)
	var erase := STYLE.button(I18n.t("title.confirm_new_yes"), true)
	erase.name = "EraseSaveButton"
	erase.pressed.connect(func():
		ask.close_panel()
		_start_new())
	ask.content.add_child(erase)
	var keep := ask.add_close_button()
	keep.text = I18n.t("title.confirm_new_no")
	ask.open_panel()
	keep.grab_focus()


func _start_new() -> void:
	if _starting:
		return
	_starting = true
	Progress.reset_new_game()
	# 모험은 언니와의 숨바꼭질로 시작한다(건너뛸 수 있다). 끝나면 숲으로 간다.
	_open_night("opening", GAME_SCENE)


func _open_night(which: String, then: String) -> void:
	_starting = true
	NIGHTS.chapter = which
	NIGHTS.next_scene = then
	get_tree().change_scene_to_file(NIGHTS_SCENE)


func _open_settings() -> void:
	if is_instance_valid(_settings):
		return
	_settings = SETTINGS_SCRIPT.new()
	add_child(_settings)
	_settings.closed.connect(_refresh_controls)
	_settings.open_panel()


func _refresh_controls() -> void:
	if is_instance_valid(_controls_lbl):
		_controls_lbl.text = I18n.t("title.controls.touch") if ViewportPolicy.touch_mode else preload("res://scripts/controls.gd").hint()
		_layout()


func _layout() -> void:
	if not is_instance_valid(_content_box) or not is_instance_valid(_footer_box):
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var s := ViewportPolicy.safe_insets
	var portrait := vp.x < 560.0

	# 1. Lay out footer first so content_box always stays strictly above it.
	var footer_pad_x := 16.0 if portrait else 28.0
	var footer_w := maxf(200.0, vp.x - footer_pad_x * 2.0 - s.x - s.z)
	_footer_box.vertical = portrait
	if portrait:
		_footer_box.add_theme_constant_override("separation", 8)
		_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_controls_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_controls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_controls_lbl.add_theme_font_size_override("font_size", 12)
		_controls_lbl.custom_minimum_size = Vector2(footer_w, 0.0)
		_lic_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_lic_btn.custom_minimum_size = Vector2(0.0, 32.0)
		_lic_btn.add_theme_font_size_override("font_size", 13)
	else:
		_footer_box.add_theme_constant_override("separation", 16)
		_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		_controls_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_controls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_controls_lbl.add_theme_font_size_override("font_size", 13 if vp.y < 580.0 else 14)
		_controls_lbl.custom_minimum_size = Vector2.ZERO
		_lic_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		_lic_btn.custom_minimum_size = Vector2(0.0, 32.0 if vp.y < 580.0 else 36.0)
		_lic_btn.add_theme_font_size_override("font_size", 13 if vp.y < 580.0 else 14)

	_footer_box.size = Vector2(footer_w, 0.0)
	_footer_box.reset_size()
	var footer_h := maxf(36.0, _footer_box.get_combined_minimum_size().y)
	var footer_bottom_pad := (12.0 if portrait else 10.0) + s.w
	var footer_top := vp.y - footer_h - footer_bottom_pad
	_footer_box.position = Vector2(footer_pad_x + s.x, footer_top)
	_footer_box.size = Vector2(footer_w, footer_h)

	# 2. Compute safe bounds for title lockup & buttons above the footer.
	var top_pad := clampf(vp.y * 0.035, 14.0, 32.0) + s.y
	var gap_above_footer := 12.0 if vp.y < 580.0 else 18.0
	var avail_h := maxf(140.0, footer_top - top_pad - gap_above_footer)
	var left_pad := (20.0 if portrait else maxf(36.0, vp.x * 0.06)) + s.x
	var right_pad := (20.0 if portrait else 28.0) + s.z
	var avail_w := maxf(220.0, vp.x - left_pad - right_pad) if portrait else minf(520.0, maxf(260.0, vp.x - left_pad - right_pad))

	# 3. Adapt vertical density for shorter landscape viewports (e.g. 890x501 / 890x700 with 4 buttons).
	var compact := avail_h < 460.0
	var tight := avail_h < 360.0
	var vbox_sep := 4 if tight else (6 if compact else 10)
	var btn_sep := 5 if tight else (6 if compact else 8)
	_content_box.add_theme_constant_override("separation", vbox_sep)
	_btn_col.add_theme_constant_override("separation", btn_sep)
	_spacer.custom_minimum_size = Vector2(0.0, 2.0 if compact else 6.0)

	# Brand pill & subtitle / progress typography
	_brand_lbl.add_theme_font_size_override("font_size", 11 if tight else (12 if compact or portrait else 14))
	var bp_sb := _brand_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if bp_sb != null:
		bp_sb.content_margin_top = 2 if compact else 4
		bp_sb.content_margin_bottom = 2 if compact else 4

	_sub_lbl.add_theme_font_size_override("font_size", 13 if tight else (14 if compact else (15 if portrait else 17)))
	_sub_lbl.custom_minimum_size = Vector2(minf(440.0, avail_w), 0.0)
	if is_instance_valid(_prog_lbl):
		_prog_lbl.add_theme_font_size_override("font_size", 12 if tight else (13 if compact or portrait else 14))
		_prog_lbl.custom_minimum_size = Vector2(minf(440.0, avail_w), 0.0)

	# 4. Title text: wrap into two clean lines on narrow portrait screens and guarantee width fit.
	var single_title := I18n.t("title.name")
	var two_line_title := I18n.t("title.name.portrait")
	var target_title_sz := 34 if tight else (42 if compact else (44 if portrait else 54))
	var use_two_lines := portrait
	if not use_two_lines:
		var w1 := STYLE.DISPLAY.get_string_size(single_title, HORIZONTAL_ALIGNMENT_LEFT, -1, target_title_sz).x
		if w1 > avail_w - 8.0 and avail_w < 430.0:
			use_two_lines = true
	_title_lbl.text = two_line_title if use_two_lines else single_title
	var lines := _title_lbl.text.split("\n")
	while target_title_sz > 22:
		var max_lw := 0.0
		for ln: String in lines:
			max_lw = maxf(max_lw, STYLE.DISPLAY.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, target_title_sz).x)
		if max_lw <= avail_w - 8.0:
			break
		target_title_sz -= 2
	_title_lbl.add_theme_font_size_override("font_size", target_title_sz)
	_title_lbl.add_theme_constant_override("outline_size", clampi(int(roundf(target_title_sz * 0.16)), 4, 9))

	# 5. Menu buttons responsive sizing so all 4 rows (including Settings) fit comfortably.
	var btn_w := minf(310.0, avail_w)
	_btn_col.custom_minimum_size = Vector2(btn_w, 0.0)
	var pri_h := 36.0 if tight else (40.0 if compact else 48.0)
	var sec_h := 31.0 if tight else (35.0 if compact else 42.0)
	var pri_fs := 16 if tight else (18 if compact else 20)
	var sec_fs := 14 if tight else (15 if compact else 17)
	var pad_v := 4 if compact else 7
	for entry: Dictionary in _menu_btns:
		var b: Button = entry.btn
		var is_pri: bool = entry.primary
		var in_row: bool = entry.in_row
		b.custom_minimum_size = Vector2(0.0 if in_row else btn_w, pri_h if is_pri else sec_h)
		b.add_theme_font_size_override("font_size", pri_fs if is_pri else sec_fs)
		for st: String in ["normal", "hover", "pressed", "focus"]:
			var sb := b.get_theme_stylebox(st) as StyleBoxFlat
			if sb != null:
				sb.content_margin_top = pad_v
				sb.content_margin_bottom = pad_v

	# 6. Position & final safety scale guarantee so content never clips or overlaps footer.
	_content_box.scale = Vector2.ONE
	_content_box.size = Vector2(avail_w, 0.0)
	_content_box.reset_size()
	var c_size := _content_box.get_combined_minimum_size()
	var sc := 1.0
	if c_size.x > avail_w or c_size.y > avail_h:
		sc = minf(1.0, minf(avail_w / maxf(c_size.x, 1.0), avail_h / maxf(c_size.y, 1.0)))
		_content_box.scale = Vector2(sc, sc)
	var drawn_h := c_size.y * sc
	var max_y := maxf(top_pad, footer_top - gap_above_footer - drawn_h)
	var target_y := clampf(top_pad + (avail_h - drawn_h) * (0.36 if portrait else 0.44), top_pad, max_y)
	_content_box.position = Vector2(left_pad, target_y)


func _init_motes() -> void:
	_motes.clear()
	for i in 28:
		_motes.append({
			"u": randf(),
			"v": randf(),
			"vy": randf_range(-0.025, -0.008),
			"r": randf_range(2.0, 4.2),
			"phase": randf() * TAU,
		})


func _process(delta: float) -> void:
	_time += delta
	if TuningStore.get_value("reduced_motion") <= 0.5:
		for m: Dictionary in _motes:
			m.v += m.vy * delta
			m.u += sin(_time * 0.8 + m.phase) * 0.004 * delta
			if m.v < -0.05:
				m.v = 1.05
	if is_instance_valid(_fx):
		_fx.queue_redraw()


func _draw_motes() -> void:
	var vp := get_viewport().get_visible_rect().size
	var reduced := TuningStore.get_value("reduced_motion") > 0.5
	var count := 8 if reduced else _motes.size()
	for i in count:
		var m: Dictionary = _motes[i]
		var pos := Vector2(m.u * vp.x, m.v * vp.y)
		var pulse := 0.5 + 0.5 * sin(_time * 2.1 + m.phase)
		var a := 0.22 + 0.50 * pulse
		var is_moon := (i % 4 == 0)
		var halo_col := Color(0.76, 0.84, 1.0, a * 0.20) if is_moon else Color(1.0, 0.78, 0.42, a * 0.22)
		var core_col := Color(0.90, 0.94, 1.0, a * 0.85) if is_moon else Color(1.0, 0.88, 0.58, a)
		_fx.draw_circle(pos, m.r * 2.3, halo_col)
		_fx.draw_circle(pos, m.r * 0.85, core_col)


func _lbl(text: String, sz: int, col: Color, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", STYLE.BOLD if bold else STYLE.MEDIUM)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _menu_btn(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(310, 48 if primary else 42)
	b.add_theme_font_override("font", STYLE.BOLD if primary else STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 20 if primary else 17)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		var base := Color("#b23a48") if primary else Color(0.10, 0.07, 0.16, 0.88)
		if st == "hover":
			base = Color("#c84756") if primary else Color(0.18, 0.12, 0.28, 0.94)
		elif st == "pressed":
			base = Color("#8f2c38") if primary else Color(0.08, 0.05, 0.13, 0.95)
		elif st == "focus":
			base = Color("#be4150") if primary else Color(0.16, 0.11, 0.25, 0.94)
		sb.bg_color = base
		if primary:
			sb.border_color = Color("#ffe3a8") if (st == "hover" or st == "focus") else Color("#f3ce86")
		else:
			sb.border_color = Color("#e8c37c") if (st == "hover" or st == "focus") else Color(0.78, 0.65, 0.54, 0.46)
		sb.set_border_width_all(2 if primary else 1)
		sb.border_width_bottom = 4 if (primary and st != "pressed") else (2 if st != "pressed" else 1)
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		sb.shadow_color = Color(0.02, 0.01, 0.05, 0.48 if primary else 0.34)
		sb.shadow_size = 12 if primary else 8
		sb.shadow_offset = Vector2(0, 4 if primary else 3)
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fff8ea"))
	return b


func _footer_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_override("font", STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 14)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.07, 0.16, 0.82) if st == "normal" else Color(0.19, 0.13, 0.29, 0.94)
		sb.border_color = Color("#e2be7c") if (st == "hover" or st == "focus") else Color(0.80, 0.66, 0.50, 0.40)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#f2e4d0"))
	b.accessibility_name = text
	return b
