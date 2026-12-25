extends Node2D
class_name MvLevel
## Renders a room's painted backdrop, seamless tiled solid terrain, one-way platforms,
## spikes, candle-reactive ghost walls, storybook props, exit glow cues, and boss seals.

const T := MvCatalog.TILE

var room_data: Dictionary = {}
var zone := "woods"
var spike_rects: Array[Rect2] = []
var exit_zones: Dictionary = {}

var _bg_sprite: Sprite2D
var _tile_tex: Texture2D
var _terrain_draw: Node2D
var _ghost_bodies: Array[StaticBody2D] = []
var _ghost_rects: Array[Rect2] = []
var _ghost_plat_rects: Array[Rect2] = []
var _chalk_marks: Array[Dictionary] = []
var _ghost_draw: Node2D
var _chalk_draw: Node2D
var _seal_body: StaticBody2D
var _seal_rects: Array[Rect2] = []
var _seal_draw: Node2D
var _props_draw: Node2D
var _boss_locked := false
var _candle_lit := true
var _time := 0.0


func build_room(data: Dictionary, candle_lit: bool) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	room_data = data
	zone = str(data.get("zone", "woods"))
	_candle_lit = candle_lit
	_boss_locked = false
	spike_rects.clear()
	exit_zones.clear()
	_ghost_bodies.clear()
	_ghost_rects.clear()
	_ghost_plat_rects.clear()
	_chalk_marks.clear()
	_seal_rects.clear()

	# 1. Backdrop (covers full room smoothly)
	var back_fill := ColorRect.new()
	back_fill.color = Color(0.06, 0.04, 0.09, 1.0)
	back_fill.position = Vector2.ZERO
	back_fill.size = Vector2(MvCatalog.ROOM_PIXEL_W, MvCatalog.ROOM_PIXEL_H)
	back_fill.z_index = -25
	back_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back_fill)

	var bg_path: String = MvCatalog.ZONE_BG.get(zone, MvCatalog.ZONE_BG["woods"])
	var bg_tex := load(bg_path) as Texture2D
	_bg_sprite = Sprite2D.new()
	_bg_sprite.texture = bg_tex
	_bg_sprite.centered = false
	_bg_sprite.z_index = -20
	if bg_tex != null:
		# Crop out painted under-floor soil skirts on indoor zone illustrations so the
		# architectural floor sits cleanly at the room's gameplay ground (y = 1008px).
		var crop_h := float(bg_tex.get_height())
		var top_y := 0.0
		var target_bottom := MvCatalog.ROOM_PIXEL_H
		if zone == "house":
			crop_h = 552.0
			top_y = 64.0
			target_bottom = 1020.0
		elif zone == "cellar":
			crop_h = 638.0
			top_y = 48.0
			target_bottom = 1020.0
		elif zone == "tower":
			crop_h = 726.0
			top_y = 44.0
			target_bottom = 1020.0
		var tex_w := float(bg_tex.get_width())
		if crop_h < float(bg_tex.get_height()):
			_bg_sprite.region_enabled = true
			_bg_sprite.region_rect = Rect2(0.0, 0.0, tex_w, crop_h)
		var target_h := target_bottom - top_y
		var sc := maxf(MvCatalog.ROOM_PIXEL_W / tex_w, target_h / crop_h)
		_bg_sprite.scale = Vector2(sc, sc)
		_bg_sprite.position = Vector2((MvCatalog.ROOM_PIXEL_W - tex_w * sc) * 0.5, top_y)
	_bg_sprite.modulate = Color(0.84, 0.80, 0.90, 1.0)
	add_child(_bg_sprite)

	# Subtle storybook props layer behind terrain/actors
	_props_draw = Node2D.new()
	_props_draw.z_index = -10
	_props_draw.draw.connect(_draw_props)
	add_child(_props_draw)

	# Hidden moonlight chalk diagrams (only glowing when candle is OFF)
	for cm: Variant in data.get("chalk", []):
		if cm is Dictionary:
			_chalk_marks.append(cm)
	_chalk_draw = Node2D.new()
	_chalk_draw.z_index = -1
	_chalk_draw.draw.connect(_draw_chalk)
	add_child(_chalk_draw)

	# 2. Solid terrain collisions & seamless tiled visuals
	var tile_path: String = MvCatalog.ZONE_TILE.get(zone, MvCatalog.ZONE_TILE["woods"])
	_tile_tex = load(tile_path) as Texture2D
	var world_body := StaticBody2D.new()
	world_body.name = "SolidTerrain"
	world_body.collision_layer = 1
	world_body.collision_mask = 0
	add_child(world_body)

	for r: Variant in data.get("solid", []):
		if not r is Array or r.size() < 4:
			continue
		var rect := Rect2(float(r[0]) * T, float(r[1]) * T, float(r[2]) * T, float(r[3]) * T)
		var col := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = rect.size
		col.shape = box
		col.position = rect.get_center()
		world_body.add_child(col)

	# 3. One-way platforms
	var plat_body := StaticBody2D.new()
	plat_body.name = "OneWayPlatforms"
	plat_body.collision_layer = 1
	plat_body.collision_mask = 0
	add_child(plat_body)

	for p: Variant in data.get("platform", []):
		if not p is Array or p.size() < 3:
			continue
		var prect := Rect2(float(p[0]) * T, float(p[1]) * T, float(p[2]) * T, 18.0)
		var col := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = prect.size
		col.shape = box
		col.position = prect.get_center()
		col.one_way_collision = true
		col.one_way_collision_margin = 6.0
		plat_body.add_child(col)

	# 4. Spikes hazard rectangles
	for sp: Variant in data.get("spikes", []):
		if not sp is Array or sp.size() < 3:
			continue
		var sx := float(sp[0]) * T + 6.0
		var sy := float(sp[1]) * T - 20.0
		var sw := float(sp[2]) * T - 12.0
		spike_rects.append(Rect2(sx, sy, maxf(12.0, sw), 20.0))

	_terrain_draw = Node2D.new()
	_terrain_draw.z_index = -2
	_terrain_draw.draw.connect(_draw_terrain)
	add_child(_terrain_draw)

	# 5. Candle-reactive Ghost Walls (layer 4 -> bit 8)
	for gw: Variant in data.get("ghost", []):
		if not gw is Array or gw.size() < 4:
			continue
		var grect := Rect2(float(gw[0]) * T, float(gw[1]) * T, float(gw[2]) * T, float(gw[3]) * T)
		_ghost_rects.append(grect)
		var gb := StaticBody2D.new()
		gb.collision_layer = 8
		gb.collision_mask = 0
		var col := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = grect.size
		col.shape = box
		col.position = grect.get_center()
		gb.add_child(col)
		add_child(gb)
		_ghost_bodies.append(gb)

	# 5b. Moonlight Ghost Platforms (layer 5 -> bit 16: intangible when LIT, walkable steps when DARK)
	var gplat_body := StaticBody2D.new()
	gplat_body.name = "GhostPlatforms"
	gplat_body.collision_layer = 16
	gplat_body.collision_mask = 0
	add_child(gplat_body)
	for gp: Variant in data.get("ghost_platform", []):
		if not gp is Array or gp.size() < 3:
			continue
		var gprect := Rect2(float(gp[0]) * T, float(gp[1]) * T, float(gp[2]) * T, 18.0)
		_ghost_plat_rects.append(gprect)
		var col := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = gprect.size
		col.shape = box
		col.position = gprect.get_center()
		col.one_way_collision = true
		col.one_way_collision_margin = 6.0
		gplat_body.add_child(col)

	_ghost_draw = Node2D.new()
	_ghost_draw.z_index = 2
	_ghost_draw.draw.connect(_draw_ghost_walls)
	add_child(_ghost_draw)

	# 6. Exit triggers + boss seal barriers
	var exits: Dictionary = data.get("exits", {})
	if exits.has("left"):
		exit_zones["left"] = Rect2(-24.0, 15.0 * T, 60.0, 7.0 * T)
		_seal_rects.append(Rect2(0.0, 16.0 * T, 2.0 * T, 5.0 * T))
	if exits.has("right"):
		exit_zones["right"] = Rect2(MvCatalog.ROOM_PIXEL_W - 36.0, 15.0 * T, 60.0, 7.0 * T)
		_seal_rects.append(Rect2(MvCatalog.ROOM_PIXEL_W - 2.0 * T, 16.0 * T, 2.0 * T, 5.0 * T))
	if exits.has("up"):
		exit_zones["up"] = Rect2(2.0 * T, -24.0, MvCatalog.ROOM_PIXEL_W - 4.0 * T, 62.0)
	if exits.has("down"):
		exit_zones["down"] = Rect2(2.0 * T, MvCatalog.ROOM_PIXEL_H - 36.0, MvCatalog.ROOM_PIXEL_W - 4.0 * T, 64.0)

	_seal_body = StaticBody2D.new()
	_seal_body.name = "BossSeal"
	_seal_body.collision_layer = 0
	_seal_body.collision_mask = 0
	for sr: Rect2 in _seal_rects:
		var col := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = sr.size
		col.shape = box
		col.position = sr.get_center()
		_seal_body.add_child(col)
	add_child(_seal_body)

	_seal_draw = Node2D.new()
	_seal_draw.z_index = 5
	_seal_draw.draw.connect(_draw_seals)
	add_child(_seal_draw)

	set_candle_lit(candle_lit)


func set_candle_lit(lit: bool) -> void:
	_candle_lit = lit
	if is_instance_valid(_bg_sprite):
		_bg_sprite.modulate = Color(0.86, 0.82, 0.90, 1.0) if lit else Color(0.54, 0.64, 0.86, 1.0)
	if is_instance_valid(_ghost_draw):
		_ghost_draw.queue_redraw()
	if is_instance_valid(_chalk_draw):
		_chalk_draw.queue_redraw()


func set_boss_locked(locked: bool) -> void:
	_boss_locked = locked
	if is_instance_valid(_seal_body):
		_seal_body.collision_layer = 1 if locked else 0
	if is_instance_valid(_seal_draw):
		_seal_draw.queue_redraw()


func check_exit(player_pos: Vector2) -> String:
	if _boss_locked:
		return ""
	var probe := player_pos + Vector2(0.0, -32.0)
	for dir: String in exit_zones:
		var rect: Rect2 = exit_zones[dir]
		if rect.has_point(probe):
			return dir
	return ""


func check_spikes(player_pos: Vector2) -> bool:
	var pbox := Rect2(player_pos.x - 13.0, player_pos.y - 26.0, 26.0, 24.0)
	for sr: Rect2 in spike_rects:
		if pbox.intersects(sr):
			return true
	return false


func _process(delta: float) -> void:
	_time += delta
	if is_instance_valid(_ghost_draw) and (not _ghost_rects.is_empty() or not _ghost_plat_rects.is_empty()):
		_ghost_draw.queue_redraw()
	if is_instance_valid(_chalk_draw) and not _chalk_marks.is_empty():
		_chalk_draw.queue_redraw()
	if is_instance_valid(_props_draw):
		_props_draw.queue_redraw()


func _draw_terrain() -> void:
	var trim: Color = MvCatalog.ZONE_TRIM.get(zone, Color("#665577"))
	var outline := Color(0.07, 0.04, 0.09, 0.95)
	for r: Variant in room_data.get("solid", []):
		if not r is Array or r.size() < 4:
			continue
		var rect := Rect2(float(r[0]) * T, float(r[1]) * T, float(r[2]) * T, float(r[3]) * T)
		if _tile_tex != null:
			_terrain_draw.draw_texture_rect(_tile_tex, rect, true)
		else:
			_terrain_draw.draw_rect(rect, trim.darkened(0.5))
		# Top decorative ledge highlight & hand-inked outline
		_terrain_draw.draw_rect(Rect2(rect.position, Vector2(rect.size.x, 7.0)), trim.lightened(0.18))
		_terrain_draw.draw_rect(rect, outline, false, 3.0)

	# One-way platforms (ornate wooden/iron storybook beams)
	for p: Variant in room_data.get("platform", []):
		if not p is Array or p.size() < 3:
			continue
		var prect := Rect2(float(p[0]) * T, float(p[1]) * T, float(p[2]) * T, 18.0)
		_terrain_draw.draw_rect(prect, trim.darkened(0.28))
		_terrain_draw.draw_rect(Rect2(prect.position, Vector2(prect.size.x, 5.0)), trim.lightened(0.32))
		_terrain_draw.draw_rect(prect, outline, false, 2.5)
		# Small decorative brackets underneath
		_terrain_draw.draw_line(prect.position + Vector2(8, 18), prect.position + Vector2(18, 28), outline, 3.0)
		_terrain_draw.draw_line(prect.position + Vector2(prect.size.x - 8, 18), prect.position + Vector2(prect.size.x - 18, 28), outline, 3.0)

	# Spikes (thorny crimson-iron briars)
	for sr: Rect2 in spike_rects:
		var step := 22.0
		var count := maxi(1, int(sr.size.x / step))
		var w := sr.size.x / float(count)
		for i in count:
			var x0 := sr.position.x + i * w
			var y_bot := sr.position.y + sr.size.y
			var pts := PackedVector2Array([
				Vector2(x0, y_bot),
				Vector2(x0 + w * 0.5, sr.position.y - 2.0),
				Vector2(x0 + w, y_bot),
			])
			_terrain_draw.draw_colored_polygon(pts, Color("#8a2b3d"))
			_terrain_draw.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2]]), Color("#f4c2c2"), 2.0)

	# Soft doorway light cues at open exits
	var exits: Dictionary = room_data.get("exits", {})
	var door_col := Color(0.95, 0.85, 0.62, 0.14) if _candle_lit else Color(0.55, 0.80, 1.0, 0.18)
	if exits.has("left"):
		_terrain_draw.draw_rect(Rect2(0, 16.0 * T, 42.0, 5.0 * T), door_col)
	if exits.has("right"):
		_terrain_draw.draw_rect(Rect2(MvCatalog.ROOM_PIXEL_W - 42.0, 16.0 * T, 42.0, 5.0 * T), door_col)


func _draw_ghost_walls() -> void:
	for rect: Rect2 in _ghost_rects:
		var pulse := 0.5 + 0.5 * sin(_time * 4.2)
		if _candle_lit:
			# Solid eerie sealed wall with faint spectral eyes/runes hinting candle interaction
			_ghost_draw.draw_rect(rect, Color(0.16, 0.14, 0.28, 0.92))
			_ghost_draw.draw_rect(rect, Color(0.58, 0.72, 0.98, 0.75 + 0.2 * pulse), false, 3.0)
			# Draw wavy veil bars
			var step := 28.0
			var y := rect.position.y + 16.0
			while y < rect.end.y - 12.0:
				_ghost_draw.draw_line(
					Vector2(rect.position.x + 8.0, y),
					Vector2(rect.end.x - 8.0, y + 5.0 * sin(_time * 2.5 + y * 0.05)),
					Color(0.68, 0.82, 1.0, 0.35), 2.5
				)
				y += step
		else:
			# Candle OFF -> shimmering passable spectral mist!
			_ghost_draw.draw_rect(rect, Color(0.45, 0.74, 1.0, 0.14 + 0.08 * pulse))
			_ghost_draw.draw_rect(rect, Color(0.70, 0.90, 1.0, 0.45), false, 2.0)

	# Moonlight Ghost Platforms: whisper-faint dust when LIT, solid glowing silver steps when DARK!
	for prect: Rect2 in _ghost_plat_rects:
		var pulse := 0.5 + 0.5 * sin(_time * 3.8 + prect.position.x * 0.01)
		if _candle_lit:
			_ghost_draw.draw_dashed_line(prect.position + Vector2(4, 9), Vector2(prect.end.x - 4, prect.position.y + 9), Color(0.70, 0.85, 1.0, 0.14 + 0.06 * pulse), 2.0, 10.0)
			var dots := maxi(2, int(prect.size.x / 52.0))
			for i in dots:
				var u := (float(i) + 0.5) / float(dots)
				var dp := Vector2(lerpf(prect.position.x + 12.0, prect.end.x - 12.0, u), prect.position.y + 6.0 + sin(_time * 2.4 + i) * 3.0)
				_ghost_draw.draw_circle(dp, 2.2, Color(0.76, 0.90, 1.0, 0.22 + 0.12 * pulse))
		else:
			_ghost_draw.draw_rect(prect, Color(0.24, 0.42, 0.68, 0.84 + 0.08 * pulse))
			_ghost_draw.draw_rect(Rect2(prect.position, Vector2(prect.size.x, 5.0)), Color(0.84, 0.96, 1.0, 0.95))
			_ghost_draw.draw_rect(prect, Color(0.66, 0.88, 1.0, 0.92), false, 2.5)
			var dots := maxi(2, int(prect.size.x / 44.0))
			for i in dots:
				var u := (float(i) + 0.5) / float(dots)
				var dp := Vector2(lerpf(prect.position.x + 10.0, prect.end.x - 10.0, u), prect.position.y - 4.0 - absf(sin(_time * 2.6 + i)) * 8.0)
				_ghost_draw.draw_circle(dp, 2.6, Color(0.86, 0.96, 1.0, 0.65))


func _draw_chalk() -> void:
	if _chalk_marks.is_empty():
		return
	var pulse := 0.5 + 0.5 * sin(_time * 2.8)
	var a := 0.04 if _candle_lit else (0.72 + 0.14 * pulse)
	var col := Color(0.84, 0.94, 1.0, a)
	var dim := Color(0.66, 0.82, 0.98, a * 0.65)
	for cm: Dictionary in _chalk_marks:
		var c := MvCatalog.tile_to_world(float(cm.get("tx", 10.0)), float(cm.get("ty", 10.0)))
		var kind := str(cm.get("k", ""))
		match kind:
			"dark_door_hint":
				_chalk_unlit_candle(c + Vector2(-42, 10), col)
				_chalk_draw.draw_dashed_line(c + Vector2(-18, 22), c + Vector2(18, -14), col, 2.5, 6.0)
				_chalk_draw.draw_arc(c + Vector2(40, -14), 16.0, PI, TAU, 16, col, 2.5, true)
				_chalk_draw.draw_line(c + Vector2(24, -14), c + Vector2(24, 14), col, 2.5)
				_chalk_draw.draw_line(c + Vector2(56, -14), c + Vector2(56, 14), col, 2.5)
			"chime_2_4":
				_chalk_unlit_candle(c + Vector2(-62, 4), col)
				if not _candle_lit:
					MvMoon.draw(_chalk_draw, c + Vector2(-18, 0), 14.0, 2, col)
					_chalk_draw.draw_line(c + Vector2(4, 0), c + Vector2(22, 0), col, 2.5)
					_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(15, -6), c + Vector2(22, 0), c + Vector2(15, 6)]), col, 2.5, true)
					MvMoon.draw(_chalk_draw, c + Vector2(46, 0), 14.0, 4, col)
				else:
					_chalk_draw.draw_arc(c + Vector2(-18, 0), 14.0, 0.0, TAU, 16, dim, 1.5)
					_chalk_draw.draw_arc(c + Vector2(46, 0), 14.0, 0.0, TAU, 16, dim, 1.5)
			"mirror_hide":
				_chalk_unlit_candle(c + Vector2(-58, 4), col)
				_chalk_draw.draw_arc(c + Vector2(-12, 0), 14.0, 0.0, TAU, 20, col, 2.2, true)
				_chalk_draw.draw_circle(c + Vector2(-12, 0), 4.5, col)
				_chalk_draw.draw_line(c + Vector2(10, 0), c + Vector2(26, 0), col, 2.2)
				_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(20, -5), c + Vector2(26, 0), c + Vector2(20, 5)]), col, 2.2, true)
				_chalk_draw.draw_arc(c + Vector2(52, -4), 14.0, 0.2, PI - 0.2, 16, col, 2.8, true)
			"teacup_rule":
				_chalk_draw.draw_line(c + Vector2(-24, -46), c + Vector2(-24, -18), col, 2.2)
				_chalk_draw.draw_rect(Rect2(c + Vector2(-38, -18), Vector2(28, 22)), col, false, 2.4)
				_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(-32, -32), c + Vector2(-22, -26), c + Vector2(-28, -20)]), Color(1.0, 0.90, 0.62, a), 2.5)
				_chalk_draw.draw_arc(c + Vector2(26, 0), 22.0, -PI * 0.75, PI * 0.2, 18, col, 2.4, true)
				_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(8, -18), c + Vector2(10, -8), c + Vector2(20, -10)]), col, 2.4)
			"knight_rule":
				_chalk_draw.draw_rect(Rect2(c + Vector2(-46, -24), Vector2(18, 48)), col, false, 2.5)
				_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(-44, -6), c + Vector2(-34, 2), c + Vector2(-40, 12)]), col, 2.2)
				_chalk_draw.draw_circle(c + Vector2(-14, 0), 7.0, Color(1.0, 0.85, 0.55, a))
				_chalk_draw.draw_line(c + Vector2(40, 0), c + Vector2(-2, 0), col, 2.8)
				_chalk_draw.draw_polyline(PackedVector2Array([c + Vector2(6, -8), c + Vector2(-2, 0), c + Vector2(6, 8)]), col, 2.8)
			"bell_dark":
				_chalk_unlit_candle(c + Vector2(-56, 6), col)
				for i in 5:
					var bx := c.x - 24.0 + i * 20.0
					_chalk_draw.draw_arc(Vector2(bx, c.y + 4.0), 6.0, PI, TAU, 10, col, 2.0)
					_chalk_draw.draw_line(Vector2(bx - 6.0, c.y + 4.0), Vector2(bx + 6.0, c.y + 4.0), col, 2.0)


func _chalk_unlit_candle(p: Vector2, col: Color) -> void:
	_chalk_draw.draw_rect(Rect2(p + Vector2(-5, -8), Vector2(10, 22)), col, false, 2.2)
	_chalk_draw.draw_line(p + Vector2(0, -14), p + Vector2(0, -8), col, 2.0)
	_chalk_draw.draw_line(p + Vector2(-10, -22), p + Vector2(10, -8), col, 2.2)


func _draw_seals() -> void:
	if not _boss_locked:
		return
	for sr: Rect2 in _seal_rects:
		_seal_draw.draw_rect(sr, Color(0.18, 0.08, 0.14, 0.92))
		_seal_draw.draw_rect(sr, Color("#d86452"), false, 4.0)
		var x := sr.position.x + 16.0
		while x < sr.end.x - 8.0:
			_seal_draw.draw_line(Vector2(x, sr.position.y), Vector2(x, sr.end.y), Color(0.88, 0.45, 0.40, 0.75), 5.0)
			x += 22.0


func _draw_props() -> void:
	var reduced := TuningStore.get_value("reduced_motion") > 0.5
	var sway := 0.0 if reduced else sin(_time * 1.4) * 6.0
	if zone == "woods":
		# Hanging torn fairytale pages drifting from branches
		for i in 5:
			var px := 280.0 + i * 330.0
			var py := 160.0 + float((i * 73) % 140)
			_props_draw.draw_line(Vector2(px, 96.0), Vector2(px + sway, py), Color(0.5, 0.44, 0.58, 0.4), 1.5)
			_props_draw.draw_rect(Rect2(px + sway - 12.0, py, 24.0, 32.0), Color(0.88, 0.82, 0.72, 0.55))
	elif zone == "house":
		# Upside-down hanging teacups / flipped chairs motif from the original story!
		for i in 4:
			var px := 340.0 + i * 410.0
			var py := 132.0
			_props_draw.draw_line(Vector2(px, 96.0), Vector2(px, py), Color(0.75, 0.62, 0.52, 0.45), 2.0)
			# Upside-down teacup silhouette
			_props_draw.draw_rect(Rect2(px - 18.0, py, 36.0, 26.0), Color(0.85, 0.78, 0.72, 0.45))
			_props_draw.draw_arc(Vector2(px + 18.0, py + 13.0), 9.0, -1.3, 1.3, 10, Color(0.85, 0.78, 0.72, 0.45), 3.0)
	elif zone == "cellar":
		# Flickering distant candle clusters on shelves
		for i in 5:
			var px := 260.0 + i * 340.0
			var py := 420.0 + float((i % 2) * 110)
			_props_draw.draw_rect(Rect2(px - 28.0, py, 56.0, 6.0), Color(0.22, 0.28, 0.30, 0.75))
			for j in 3:
				var cx := px - 16.0 + j * 16.0
				_props_draw.draw_rect(Rect2(cx - 3.0, py - 24.0, 6.0, 24.0), Color(0.88, 0.84, 0.76, 0.65))
				if _candle_lit:
					var fl := 4.5 + (0.0 if reduced else sin(_time * 8.0 + i + j) * 1.2)
					_props_draw.draw_circle(Vector2(cx, py - 29.0), fl, Color(1.0, 0.80, 0.44, 0.75))
	elif zone == "tower":
		# Slowly turning faint clockwork gears in the rafters
		for i in 3:
			var gc := Vector2(420.0 + i * 540.0, 320.0 + float((i % 2) * 140))
			var rad := 76.0 + float(i * 14)
			var ang := 0.0 if reduced else _time * (0.28 if i % 2 == 0 else -0.22)
			_props_draw.draw_arc(gc, rad, 0.0, TAU, 28, Color(0.76, 0.64, 0.38, 0.22), 10.0)
			for k in 8:
				var a := ang + k * (TAU / 8.0)
				_props_draw.draw_line(gc + Vector2(cos(a), sin(a)) * 18.0, gc + Vector2(cos(a), sin(a)) * (rad + 12.0), Color(0.76, 0.64, 0.38, 0.24), 6.0)
