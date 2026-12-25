extends RefCounted
class_name MvInk
## Storybook ink drawing used by the two nights: small SVG-style path strings, soft boxes and foxes.

const INK := Color("#2c1b18")
const NONE := Color(0, 0, 0, 0)

static var _paths: Dictionary = {}
static var _boxes: Dictionary = {}
static var _rx: RegEx


static func parse(d: String) -> Array:
	if _paths.has(d):
		return _paths[d]
	if _rx == null:
		_rx = RegEx.create_from_string("[A-Za-z]|-?\\d*\\.?\\d+")
	var tk: Array[String] = []
	for m in _rx.search_all(d):
		tk.append(m.get_string())
	var out: Array = []
	var cur := PackedVector2Array()
	var p := Vector2.ZERO
	var start := Vector2.ZERO
	var ctrl := Vector2.ZERO
	var cmd := ""
	var i := 0
	while i < tk.size():
		if tk[i].length() == 1 and not tk[i].is_valid_int():
			cmd = tk[i]
			i += 1
			if cmd == "Z" or cmd == "z":
				out.append({"pts": cur, "closed": true})
				cur = PackedVector2Array()
				p = start
				continue
		var rel := cmd == cmd.to_lower()
		var o := p if rel else Vector2.ZERO
		match cmd.to_upper():
			"M", "L":
				var n := o + Vector2(float(tk[i]), float(tk[i + 1]))
				i += 2
				if cmd.to_upper() == "M":
					if cur.size() > 1:
						out.append({"pts": cur, "closed": false})
					cur = PackedVector2Array()
					start = n
					cmd = "l" if rel else "L"
				cur.append(n)
				p = n
				ctrl = n
			"H":
				p.x = o.x + float(tk[i])
				i += 1
				cur.append(p)
				ctrl = p
			"V":
				p.y = o.y + float(tk[i])
				i += 1
				cur.append(p)
				ctrl = p
			"Q", "T":
				var c := p * 2.0 - ctrl
				if cmd.to_upper() == "Q":
					c = o + Vector2(float(tk[i]), float(tk[i + 1]))
					i += 2
				var n := o + Vector2(float(tk[i]), float(tk[i + 1]))
				i += 2
				if cur.is_empty():
					cur.append(p)
				for k in range(1, 11):
					var u := k / 10.0
					cur.append(p.lerp(c, u).lerp(c.lerp(n, u), u))
				ctrl = c
				p = n
			_:
				i += 1
	if cur.size() > 1:
		out.append({"pts": cur, "closed": false})
	_paths[d] = out
	return out


static func path(ci: CanvasItem, d: String, fill: Color = NONE, w: float = 3.0, line: Color = INK) -> void:
	for s: Dictionary in parse(d):
		var pts: PackedVector2Array = s.pts
		if fill.a > 0.0 and pts.size() > 2:
			ci.draw_colored_polygon(pts, fill)
		if w > 0.0:
			var l := pts
			if s.closed:
				l = pts.duplicate()
				l.append(pts[0])
			ci.draw_polyline(l, line, w, true)


static func box(ci: CanvasItem, x: float, y: float, w: float, h: float, fill: Color) -> void:
	if not _boxes.has(fill):
		var sb := StyleBoxFlat.new()
		sb.bg_color = fill
		sb.border_color = INK
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		_boxes[fill] = sb
	ci.draw_style_box(_boxes[fill], Rect2(x, y, w, h))


static func oval(ci: CanvasItem, x: float, y: float, rx: float, ry: float, fill: Color, w: float = 3.0) -> void:
	var pts := PackedVector2Array()
	for k in 28:
		var a := TAU * k / 28.0
		pts.append(Vector2(x + cos(a) * rx, y + sin(a) * ry))
	if fill.a > 0.0:
		ci.draw_colored_polygon(pts, fill)
	if w > 0.0:
		pts.append(pts[0])
		ci.draw_polyline(pts, INK, w, true)


static func fox(ci: CanvasItem, base: Transform2D, x: float, y: float, s: float, c: Color = Color("#d9773f")) -> void:
	ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(s, s), 0.0, Vector2(x, y)))
	path(ci, "M-26-26Q-22-8-24 2Q-14 22 0 26Q14 22 24 2Q22-8 26-26L9-13Q0-16-9-13Z", c)
	path(ci, "M-23 3Q-10 6 0 25Q-14 21-23 3Z", Color("#fbf0dc"), 0.0)
	path(ci, "M23 3Q10 6 0 25Q14 21 23 3Z", Color("#fbf0dc"), 0.0)
	ci.draw_circle(Vector2(-9, -1), 3.0, INK)
	ci.draw_circle(Vector2(9, -1), 3.0, INK)
	ci.draw_circle(Vector2(0, 20), 4.0, INK)
	ci.draw_set_transform_matrix(base)
