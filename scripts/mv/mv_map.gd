extends CanvasLayer
class_name MvMap
## Interconnected world map overlay toggled via M / Tab / HUD Map button.

const STYLE := preload("res://scripts/menu_style.gd")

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
var _canvas: Control
var _stats_lbl: Label
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 35
	_build_ui()


func _build_ui() -> void:
	_overlay = ColorRect.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.06, 0.04, 0.09, 0.84)
	add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.09, 0.17, 0.96)
	sb.border_color = Color("#b8957a")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = I18n.t("map.title")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", STYLE.BOLD)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color("#ffe9c8"))
	vbox.add_child(title)

	_canvas = Control.new()
	_canvas.custom_minimum_size = Vector2(880, 300)
	_canvas.draw.connect(_draw_map)
	vbox.add_child(_canvas)

	_stats_lbl = Label.new()
	_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_lbl.add_theme_font_override("font", STYLE.MEDIUM)
	_stats_lbl.add_theme_font_size_override("font_size", 16)
	_stats_lbl.add_theme_color_override("font_color", Color("#dfd0c0"))
	vbox.add_child(_stats_lbl)

	var legend := Label.new()
	legend.text = I18n.t("map.legend")
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.add_theme_font_override("font", STYLE.FONT)
	legend.add_theme_font_size_override("font_size", 14)
	legend.add_theme_color_override("font_color", Color("#a996b2"))
	vbox.add_child(legend)

	var close_btn := Button.new()
	close_btn.text = I18n.t("menu.close")
	close_btn.custom_minimum_size = Vector2(140, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_btn.add_theme_font_override("font", STYLE.MEDIUM)
	close_btn.pressed.connect(close_map)
	vbox.add_child(close_btn)

	_overlay.hide()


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
				_canvas.draw_circle(rect.get_center(), rad, Color("#ffe38a"))
			elif not str(r.boss_id).is_empty() and not Progress.is_boss_defeated(str(r.boss_id)):
				mark = "▲"
			elif not str(r.letter_id).is_empty() and not Progress.has_letter(str(r.letter_id)):
				mark = "★"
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
