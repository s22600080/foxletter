extends CanvasLayer
class_name MvMap
## Interconnected world map overlay toggled via M / Tab / HUD Map button.

const STYLE := preload("res://scripts/menu_style.gd")
const MAP_W := 880.0
const MAP_H := 300.0

const PAGE_IN_ROOM := {
	"a2": "p1",
	"h1": "p2",
	"h2": "p3",
	"c1": "p4",
	"c3": "p5",
	"t1": "p6",
}

const SHORTCUT_ARCS := {
	"woods_cellar": ["a3", "c1", 62.0, Color("#7cd2ff")],
	"mirror_tower": ["h5", "t1", 50.0, Color("#c9a8ff")],
	"attic_tower": ["h3", "t2", -38.0, Color("#ffe39e")],
	"moon_gate": ["a1", "f1", -96.0, Color("#fff0b5")],
}

var is_open := false
var current_room := "a1"
var _prior_pause := false
var _overlay: ColorRect
var _panel: PanelContainer
var _panel_sb: StyleBoxFlat
var _vbox: VBoxContainer
var _title_lbl: Label
var _canvas: Control
var _stats_lbl: Label
var _legend_lbl: Label
var _close_btn: Button
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 35
	_build_ui()
	get_viewport().size_changed.connect(_layout)
	ViewportPolicy.safe_area_changed.connect(_layout)
	_layout()


func _build_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.06, 0.04, 0.09, 0.84)
	add_child(_overlay)

	_panel = PanelContainer.new()
	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.09, 0.06, 0.15, 0.97)
	_panel_sb.border_color = Color("#d8b27c")
	_panel_sb.set_border_width_all(2)
	_panel_sb.border_width_bottom = 4
	_panel_sb.set_corner_radius_all(20)
	_panel_sb.set_content_margin_all(24)
	_panel_sb.shadow_color = Color(0.02, 0.01, 0.05, 0.58)
	_panel_sb.shadow_size = 24
	_panel_sb.shadow_offset = Vector2(0, 10)
	_panel.add_theme_stylebox_override("panel", _panel_sb)
	_overlay.add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(_vbox)

	_title_lbl = Label.new()
	_title_lbl.text = I18n.t("map.title")
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_override("font", STYLE.BOLD)
	_title_lbl.add_theme_font_size_override("font_size", 28)
	_title_lbl.add_theme_color_override("font_color", Color("#ffe9c8"))
	_vbox.add_child(_title_lbl)

	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(MAP_W, MAP_H)
	_canvas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_canvas.draw.connect(_draw_map)
	_vbox.add_child(_canvas)

	_stats_lbl = Label.new()
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_lbl.add_theme_font_override("font", STYLE.MEDIUM)
	_stats_lbl.add_theme_font_size_override("font_size", 16)
	_stats_lbl.add_theme_color_override("font_color", Color("#dfd0c0"))
	_vbox.add_child(_stats_lbl)

	_legend_lbl = Label.new()
	_legend_lbl.text = I18n.t("map.legend")
	_legend_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend_lbl.add_theme_font_override("font", STYLE.FONT)
	_legend_lbl.add_theme_font_size_override("font_size", 14)
	_legend_lbl.add_theme_color_override("font_color", Color("#a996b2"))
	_vbox.add_child(_legend_lbl)

	_close_btn = Button.new()
	_close_btn.text = I18n.t("menu.close")
	_close_btn.custom_minimum_size = Vector2(140, 40)
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_btn.add_theme_font_override("font", STYLE.MEDIUM)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var csb := StyleBoxFlat.new()
		if st == "hover" or st == "focus":
			csb.bg_color = Color(0.24, 0.17, 0.34, 0.96)
			csb.border_color = Color("#f3ce86")
		elif st == "pressed":
			csb.bg_color = Color(0.11, 0.08, 0.17, 0.96)
			csb.border_color = Color("#c89f68")
		else:
			csb.bg_color = Color(0.16, 0.11, 0.24, 0.94)
			csb.border_color = Color("#cfa87e")
		csb.set_border_width_all(1)
		csb.border_width_bottom = 2 if st != "pressed" else 1
		csb.set_corner_radius_all(10)
		csb.content_margin_left = 18
		csb.content_margin_right = 18
		csb.content_margin_top = 6
		csb.content_margin_bottom = 6
		_close_btn.add_theme_stylebox_override(st, csb)
	for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_close_btn.add_theme_color_override(ck, Color("#fbf0dc"))
	_close_btn.pressed.connect(close_map)
	_vbox.add_child(_close_btn)

	_overlay.hide()


func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var s := ViewportPolicy.safe_insets
	var margin_x := clampf(vp.x * 0.035, 10.0, 28.0)
	var margin_y := clampf(vp.y * 0.035, 10.0, 24.0)
	var safe_pos := Vector2(s.x + margin_x, s.y + margin_y)
	var max_w := maxf(240.0, vp.x - s.x - s.z - margin_x * 2.0)
	var max_h := maxf(180.0, vp.y - s.y - s.w - margin_y * 2.0)

	var narrow := max_w < 540.0
	var compact := max_h < 500.0
	var pad_x := 14.0 if narrow else (18.0 if compact else 24.0)
	var pad_y := 12.0 if compact or narrow else 22.0
	_panel_sb.content_margin_left = pad_x
	_panel_sb.content_margin_right = pad_x
	_panel_sb.content_margin_top = pad_y
	_panel_sb.content_margin_bottom = pad_y
	_panel_sb.set_corner_radius_all(14 if narrow else 20)

	var sep := 6 if compact or narrow else 12
	_vbox.add_theme_constant_override("separation", sep)

	var title_sz := 20 if narrow else (22 if compact else 28)
	var stats_sz := 13 if narrow or compact else 16
	var legend_sz := 11 if narrow else (12 if compact else 14)
	_title_lbl.add_theme_font_size_override("font_size", title_sz)
	_stats_lbl.add_theme_font_size_override("font_size", stats_sz)
	_legend_lbl.add_theme_font_size_override("font_size", legend_sz)
	_close_btn.add_theme_font_size_override("font_size", 14 if compact or narrow else 16)
	_close_btn.custom_minimum_size = Vector2(minf(140.0, max_w - pad_x * 2.0), 34.0 if compact or narrow else 40.0)

	var target_panel_w := minf(928.0, max_w)
	var inner_w := maxf(200.0, target_panel_w - pad_x * 2.0)
	_stats_lbl.custom_minimum_size = Vector2(inner_w, 0.0)
	_legend_lbl.custom_minimum_size = Vector2(inner_w, 0.0)

	# Estimate chrome height so the map canvas fills the remaining box comfortably without overflow.
	var chrome_est := pad_y * 2.0 + float(title_sz) * 1.45 + float(stats_sz) * (3.0 if narrow else 1.6) + float(legend_sz) * (4.4 if narrow else 1.8) + _close_btn.custom_minimum_size.y + float(sep) * 4.0 + 16.0
	var canvas_w := clampf(inner_w, 200.0, MAP_W)
	var aspect_h := canvas_w * (MAP_H / MAP_W)
	var avail_canvas_h := maxf(96.0, max_h - chrome_est)
	var canvas_h := clampf(minf(aspect_h, avail_canvas_h), 96.0, MAP_H)
	_canvas.custom_minimum_size = Vector2(canvas_w, canvas_h)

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
	_canvas.queue_redraw()


func toggle_map(room_id: String) -> void:
	if is_open:
		close_map()
	else:
		open_map(room_id)


func open_map(room_id: String) -> void:
	if is_open:
		return
	current_room = room_id
	is_open = true
	_prior_pause = get_tree().paused
	get_tree().paused = true
	_stats_lbl.text = I18n.t("map.stats", {
		"rooms": Progress.visited_count(),
		"total": MvCatalog.total_rooms(),
		"letters": Progress.letter_count(),
		"pages": Progress.page_count(),
	})
	_overlay.show()
	_layout()
	_layout.call_deferred()
	_canvas.queue_redraw()


func close_map() -> void:
	if not is_open:
		return
	is_open = false
	_overlay.hide()
	get_tree().paused = _prior_pause


func _process(delta: float) -> void:
	if is_open:
		_pulse += delta * 4.5
		_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("map") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close_map()
		get_viewport().set_input_as_handled()


func _draw_map() -> void:
	var rooms := MvCatalog.load_index()
	if rooms.is_empty():
		return
	var sz := _canvas.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return
	var k := minf(sz.x / MAP_W, sz.y / MAP_H)
	var off := (sz - Vector2(MAP_W, MAP_H) * k) * 0.5
	_canvas.draw_set_transform(off, 0.0, Vector2(k, k))

	# Subtle starlight chart backdrop inside the map canvas
	_canvas.draw_rect(Rect2(Vector2(6, 4), Vector2(MAP_W - 12.0, MAP_H - 8.0)), Color(0.06, 0.04, 0.11, 0.62))
	_canvas.draw_rect(Rect2(Vector2(6, 4), Vector2(MAP_W - 12.0, MAP_H - 8.0)), Color(0.84, 0.68, 0.48, 0.24), false, 1.5)

	var by_id: Dictionary = {}
	for r: Dictionary in rooms:
		by_id[r.id] = r

	var cell := Vector2(68.0, 62.0)
	var box := Vector2(56.0, 44.0)
	var origin := Vector2(28.0, 82.0)

	# Determine adjacent-unvisited rooms so players see unexplored doors
	var adjacent: Dictionary = {}
	for r: Dictionary in rooms:
		if Progress.is_visited(r.id):
			for dir: String in r.exits:
				var nb: String = r.exits[dir]
				if not Progress.is_visited(nb):
					adjacent[nb] = true

	# Draw connector links first
	for r: Dictionary in rooms:
		var vis := Progress.is_visited(r.id)
		if not vis:
			continue
		var c0 := origin + Vector2(float(r.grid[0]) * cell.x, float(r.grid[1]) * cell.y) + box * 0.5
		for dir: String in r.exits:
			var nb_id: String = r.exits[dir]
			if not by_id.has(nb_id):
				continue
			var nb: Dictionary = by_id[nb_id]
			var c1 := origin + Vector2(float(nb.grid[0]) * cell.x, float(nb.grid[1]) * cell.y) + box * 0.5
			_canvas.draw_line(c0, c1, Color(0.86, 0.78, 0.70, 0.55), 4.0)

	# Draw discovered Metroidbrainia shortcut arcs (dashed bezier curves)
	for sid: String in SHORTCUT_ARCS:
		if not Progress.has_shortcut(sid):
			continue
		var arc: Array = SHORTCUT_ARCS[sid]
		var ra_id: String = arc[0]
		var rb_id: String = arc[1]
		if not by_id.has(ra_id) or not by_id.has(rb_id):
			continue
		var ra: Dictionary = by_id[ra_id]
		var rb: Dictionary = by_id[rb_id]
		var p0 := origin + Vector2(float(ra.grid[0]) * cell.x, float(ra.grid[1]) * cell.y) + box * 0.5
		var p2 := origin + Vector2(float(rb.grid[0]) * cell.x, float(rb.grid[1]) * cell.y) + box * 0.5
		var mid := (p0 + p2) * 0.5 + Vector2(0.0, float(arc[2]))
		var col: Color = arc[3]
		var segs := 18
		for i in segs:
			if i % 2 == 1:
				continue
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var q0 := p0.lerp(mid, t0).lerp(mid.lerp(p2, t0), t0)
			var q1 := p0.lerp(mid, t1).lerp(mid.lerp(p2, t1), t1)
			_canvas.draw_line(q0, q1, col, 3.0, true)

	# Draw rooms
	var font := STYLE.BOLD
	for r: Dictionary in rooms:
		var rid: String = r.id
		var vis := Progress.is_visited(rid)
		var adj := bool(adjacent.get(rid, false))
		if not vis and not adj:
			continue
		var pos := origin + Vector2(float(r.grid[0]) * cell.x, float(r.grid[1]) * cell.y)
		var rect := Rect2(pos, box)
		var base_col: Color = MvCatalog.ZONE_MAP_COLOR.get(r.zone, Color("#666688"))
		if vis:
			_canvas.draw_rect(rect, base_col)
			_canvas.draw_rect(rect, Color("#f4e2cc") if rid == current_room else Color(0.18, 0.12, 0.24, 0.95), false, 3.0 if rid == current_room else 2.0)
			# Room markers
			var mark := ""
			if rid == current_room:
				var rad := 6.5 + 1.8 * sin(_pulse)
				_canvas.draw_circle(rect.get_center(), rad + 4.5, Color(1.0, 0.88, 0.52, 0.24))
				_canvas.draw_circle(rect.get_center(), rad, Color("#ffe38a"))
			elif not str(r.boss_id).is_empty() and not Progress.is_boss_defeated(str(r.boss_id)):
				mark = "▲"
			elif not str(r.letter_id).is_empty() and not Progress.has_letter(str(r.letter_id)):
				mark = "★ ◆" if bool(r.has_checkpoint) else "★"
			elif bool(r.has_checkpoint):
				mark = "◆"
			if not mark.is_empty():
				_canvas.draw_string(font, rect.position + Vector2(18, 30), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#fff2d4"))
			# Corner diamond marker when a torn storybook page in this room is still uncollected
			if PAGE_IN_ROOM.has(rid) and not Progress.has_page(str(PAGE_IN_ROOM[rid])):
				_canvas.draw_string(font, rect.position + Vector2(40, 15), "◇", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ffe38a"))
		else:
			_canvas.draw_rect(rect, Color(0.15, 0.11, 0.21, 0.98))
			_canvas.draw_rect(rect, Color(0.56, 0.48, 0.64, 0.55), false, 1.5)
			_canvas.draw_string(font, rect.position + Vector2(22, 29), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.66, 0.58, 0.72, 0.6))

	# Zone captions above map
	var z_headers := [
		["woods", 0.0],
		["house", 4.0],
		["cellar", 7.0],
		["tower", 9.0],
	]
	for zh: Array in z_headers:
		var zcol: Color = MvCatalog.ZONE_MAP_COLOR.get(zh[0], Color.WHITE).lightened(0.35)
		_canvas.draw_string(font, Vector2(origin.x + float(zh[1]) * cell.x, 30.0), I18n.t("map.zone." + str(zh[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, zcol)

	_canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
