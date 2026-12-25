extends Control
## Dark fairytale title screen for "여우와 잊힌 글자".

const STYLE := preload("res://scripts/menu_style.gd")
const SETTINGS_SCRIPT := preload("res://scripts/settings_panel.gd")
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
var _controls_lbl: Label
var _footer_bar: HBoxContainer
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
	float left_fade = smoothstep(0.72, 0.0, UV.x);
	float bot_fade = smoothstep(0.55, 1.0, UV.y);
	float a = clamp(0.28 + left_fade * 0.56 + bot_fade * 0.34, 0.25, 0.88);
	COLOR = vec4(0.06, 0.04, 0.10, a);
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

	# 4. Left-aligned title lockup & menu buttons
	_content_box = VBoxContainer.new()
	_content_box.name = "TitleContent"
	_content_box.add_theme_constant_override("separation", 14)
	add_child(_content_box)

	var brand_pill := PanelContainer.new()
	brand_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var bp_sb := StyleBoxFlat.new()
	bp_sb.bg_color = Color(0.18, 0.11, 0.24, 0.82)
	bp_sb.border_color = Color("#d8b074")
	bp_sb.set_border_width_all(1)
	bp_sb.set_corner_radius_all(999)
	bp_sb.content_margin_left = 14
	bp_sb.content_margin_right = 14
	bp_sb.content_margin_top = 4
	bp_sb.content_margin_bottom = 4
	brand_pill.add_theme_stylebox_override("panel", bp_sb)
	brand_pill.add_child(_lbl(I18n.t("title.brand"), 14, Color("#f2cf94"), true))
	_content_box.add_child(brand_pill)

	var title_lbl := Label.new()
	title_lbl.name = "GameTitle"
	title_lbl.text = I18n.t("title.name")
	title_lbl.add_theme_font_override("font", STYLE.DISPLAY)
	title_lbl.add_theme_font_size_override("font_size", 58)
	title_lbl.add_theme_color_override("font_color", Color("#fff2d6"))
	title_lbl.add_theme_color_override("font_outline_color", Color("#251228"))
	title_lbl.add_theme_constant_override("outline_size", 10)
	title_lbl.add_theme_color_override("font_shadow_color", Color(0.05, 0.02, 0.08, 0.65))
	title_lbl.add_theme_constant_override("shadow_offset_y", 4)
	_content_box.add_child(title_lbl)

	var sub_lbl := _lbl(I18n.t("title.subtitle"), 18, Color("#e4d5c6"), false)
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.custom_minimum_size = Vector2(440, 0)
	_content_box.add_child(sub_lbl)

	var has_save := Progress.has_save()
	if has_save:
		var prog_lbl := _lbl(I18n.t("title.progress", {
			"rooms": Progress.visited_count(),
			"total_rooms": MvCatalog.total_rooms(),
			"letters": Progress.letter_count(),
		}), 15, Color("#f5d494"), true)
		_content_box.add_child(prog_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	_content_box.add_child(spacer)

	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 10)
	btn_col.custom_minimum_size = Vector2(310, 0)
	btn_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_content_box.add_child(btn_col)

	if has_save:
		_primary_btn = _menu_btn(I18n.t("title.continue"), true)
		_primary_btn.name = "ContinueButton"
		_primary_btn.pressed.connect(_start_continue)
		btn_col.add_child(_primary_btn)

		var new_btn := _menu_btn(I18n.t("title.new_game"), false)
		new_btn.name = "NewGameButton"
		new_btn.pressed.connect(_start_new)
		btn_col.add_child(new_btn)
	else:
		_primary_btn = _menu_btn(I18n.t("title.play"), true)
		_primary_btn.name = "PlayButton"
		_primary_btn.pressed.connect(_start_new)
		btn_col.add_child(_primary_btn)

	if has_save:
		var nights := HBoxContainer.new()
		nights.add_theme_constant_override("separation", 10)
		btn_col.add_child(nights)
		var tales := ["first", "second"] if Progress.true_ending else ["first"]
		for which: String in tales:
			var nb := _menu_btn(I18n.t("title.%s_night" % which), false)
			nb.name = which.capitalize() + "NightButton"
			nb.custom_minimum_size.x = 0.0
			nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nb.pressed.connect(_open_night.bind(which, TITLE_SCENE))
			nights.add_child(nb)

	var settings_btn := _menu_btn(I18n.t("settings.title"), false)
	settings_btn.name = "SettingsButton"
	settings_btn.pressed.connect(_open_settings)
	btn_col.add_child(settings_btn)

	# 5. Footer: controls hint + Open Source Licenses
	_footer_bar = HBoxContainer.new()
	_footer_bar.name = "FooterBar"
	_footer_bar.add_theme_constant_override("separation", 16)
	_footer_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_footer_bar)

	_controls_lbl = _lbl("", 14, Color("#d4c3d8"), false)
	_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_controls_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_controls_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_controls_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_controls_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_bar.add_child(_controls_lbl)

	var lic_btn := _footer_btn(I18n.t("ui.open_source_licenses"))
	lic_btn.name = "OpenSourceLicensesButton"
	lic_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lic_btn.pressed.connect(func(): LICENSES.open(self))
	_footer_bar.add_child(lic_btn)


func _start_continue() -> void:
	if _starting:
		return
	_starting = true
	get_tree().change_scene_to_file(GAME_SCENE)


func _start_new() -> void:
	if _starting:
		return
	_starting = true
	Progress.reset_new_game()
	_open_night("first", GAME_SCENE)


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
	_settings.open_panel()


func _refresh_controls() -> void:
	if is_instance_valid(_controls_lbl):
		_controls_lbl.text = I18n.t("title.controls.touch" if ViewportPolicy.touch_mode else "title.controls")


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := ViewportPolicy.safe_insets
	var left_pad := maxf(48.0, vp.x * 0.065) + s.x
	var max_w := minf(520.0, vp.x - left_pad - 32.0 - s.z)
	_content_box.size.x = max_w
	var c_h := _content_box.get_combined_minimum_size().y
	_content_box.position = Vector2(left_pad, clampf((vp.y - c_h) * 0.44, 36.0 + s.y, maxf(36.0, vp.y - c_h - 90.0)))

	_footer_bar.position = Vector2(28.0 + s.x, vp.y - 60.0 - s.w)
	_footer_bar.size = Vector2(maxf(200.0, vp.x - 56.0 - s.x - s.z), 46.0)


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
		var a := 0.25 + 0.45 * (0.5 + 0.5 * sin(_time * 2.1 + m.phase))
		_fx.draw_circle(Vector2(m.u * vp.x, m.v * vp.y), m.r, Color(1.0, 0.85, 0.52, a))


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
	b.custom_minimum_size = Vector2(310, 54 if primary else 46)
	b.add_theme_font_override("font", STYLE.BOLD if primary else STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 21 if primary else 18)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		var base := Color("#9d3a46") if primary else Color(0.14, 0.10, 0.20, 0.86)
		if st == "hover":
			base = base.lightened(0.12)
		elif st == "pressed":
			base = base.darkened(0.10)
		sb.bg_color = base
		sb.border_color = Color("#f3ce8a") if primary else Color(0.74, 0.62, 0.78, 0.55)
		sb.set_border_width_all(2 if primary else 1)
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#fff6e4"))
	return b


func _footer_btn(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_override("font", STYLE.MEDIUM)
	b.add_theme_font_size_override("font_size", 14)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.10, 0.22, 0.78) if st == "normal" else Color(0.24, 0.16, 0.34, 0.90)
		sb.border_color = Color(0.78, 0.68, 0.84, 0.42)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override(st, sb)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("#eee1f2"))
	b.accessibility_name = text
	return b
