extends Node2D
class_name MvEcho
## A ghostly fox that silently repeats one movement. It teaches by being watched:
## no name, no key, nothing to pick up. The player could do the same from the first minute.

const IDLE := preload("res://assets/fox/hero/idle_0.png")
const RUN := preload("res://assets/fox/hero/run_02.png")
const JUMP := preload("res://assets/fox/hero/jump_0.png")
const FALL := preload("res://assets/fox/hero/fall_0.png")
const DASH := preload("res://assets/fox/hero/dash_0.png")
const WALL := preload("res://assets/fox/hero/wall_0.png")
const GHOST := preload("res://assets/fox/enemies/ghost_0.png")
const LOOP := 3.6
const SIZE := 104.0

var kind := "dash"
var lit := true
var _t := 0.0
var _ghost: Node2D
var _calls: Array[Array] = []


func _ready() -> void:
	# Only the fox goes through this shader, so the lantern in the candle echo stays warm.
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	float l = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
	COLOR.rgb = mix(vec3(0.16, 0.34, 0.62), vec3(0.86, 0.97, 1.0), smoothstep(0.05, 0.75, l));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_ghost = Node2D.new()
	_ghost.material = mat
	_ghost.draw.connect(_draw_ghost)
	add_child(_ghost)


func _process(delta: float) -> void:
	_t = fmod(_t + delta, LOOP)
	queue_redraw()


func _fox(tex: Texture2D, feet: Vector2, flip: bool, a: float) -> void:
	var fade := clampf(minf(_t * 3.0, (LOOP - _t) * 3.0), 0.0, 1.0)
	var base := 0.62 if lit else 0.95
	_calls.append([tex, feet, flip, a * base * fade])


func _draw_ghost() -> void:
	for c: Array in _calls:
		_ghost.draw_set_transform(c[1], 0.0, Vector2(-1.0 if c[2] else 1.0, 1.0))
		_ghost.draw_texture_rect(c[0], Rect2(-SIZE * 0.5, -SIZE * 0.96, SIZE, SIZE), false, Color(1.0, 1.0, 1.0, c[3]))


func _draw() -> void:
	_calls.clear()
	match kind:
		"dash":
			_draw_dash()
		"double":
			_draw_double()
		"climb":
			_draw_climb()
		"candle":
			_draw_candle()
	_ghost.queue_redraw()


func _draw_dash() -> void:
	if _t < 1.1:
		_fox(RUN, Vector2(-150.0 + 70.0 * _t, 0.0), false, 1.0)
	elif _t < 1.35:
		var x := lerpf(-73.0, 130.0, (_t - 1.1) / 0.25)
		for i in 4:
			_fox(DASH, Vector2(maxf(-73.0, x - i * 34.0), 0.0), false, 1.0 - i * 0.24)
	else:
		var trail := clampf(1.0 - (_t - 1.35) * 1.6, 0.0, 1.0)
		for i in 3:
			_fox(DASH, Vector2(96.0 - i * 48.0, 0.0), false, trail * 0.4)
		_fox(IDLE, Vector2(130.0, 0.0), false, 1.0)


func _draw_double() -> void:
	var y := 0.0
	var tex := IDLE
	if _t > 0.7 and _t <= 1.2:
		var u := (_t - 0.7) / 0.5
		y = -110.0 * (1.0 - (1.0 - u) * (1.0 - u))
		tex = JUMP
	elif _t > 1.2 and _t <= 1.7:
		var u := (_t - 1.2) / 0.5
		y = -110.0 - 100.0 * (1.0 - (1.0 - u) * (1.0 - u))
		tex = JUMP
		draw_arc(Vector2(0.0, -110.0), 18.0 + u * 46.0, 0.0, TAU, 28, Color(0.7, 0.93, 1.0, 0.9 * (1.0 - u)), 4.0, true)
	elif _t > 1.7 and _t <= 2.5:
		var u := (_t - 1.7) / 0.8
		y = -210.0 * (1.0 - u * u)
		tex = FALL
	_fox(tex, Vector2(0.0, y), false, 1.0)


func _draw_climb() -> void:
	var wall_col := Color(0.62, 0.86, 1.0, 0.42)
	draw_line(Vector2(-72.0, 0.0), Vector2(-72.0, -250.0), wall_col, 4.0)
	draw_line(Vector2(72.0, 0.0), Vector2(72.0, -250.0), wall_col, 4.0)
	var hop := mini(int(_t / 0.8), 3)
	var u := (_t - hop * 0.8) / 0.8
	var from_right := hop % 2 == 0
	var y0 := -float(hop) * 52.0
	if u < 0.4:
		_fox(WALL, Vector2(52.0 if from_right else -52.0, y0 + u * 22.0), not from_right, 1.0)
	else:
		var k := (u - 0.4) / 0.6
		var x := lerpf(52.0, -52.0, k) * (1.0 if from_right else -1.0)
		_fox(JUMP, Vector2(x, y0 + 9.0 - 61.0 * sin(k * PI * 0.5)), from_right, 1.0)


func _draw_candle() -> void:
	var on := _t < 1.3
	var k := clampf((_t - 1.3) * 2.0, 0.0, 1.0)
	if on:
		draw_circle(Vector2(26.0, -36.0), 44.0 + 3.0 * sin(_t * 14.0), Color(1.0, 0.76, 0.36, 0.30))
		draw_circle(Vector2(26.0, -36.0), 9.0, Color(1.0, 0.88, 0.55, 0.95))
	_fox(IDLE, Vector2.ZERO, false, 1.0)
	# A closed wall on the right: solid with the light on, open mist with it off.
	var wall := Rect2(86.0, -120.0, 34.0, 120.0)
	draw_rect(wall, Color(0.45, 0.62, 0.95, lerpf(0.60, 0.08, k)))
	draw_rect(wall, Color(0.75, 0.90, 1.0, 0.7), false, 2.0)
	if not on:
		draw_texture_rect(GHOST, Rect2(74.0, -112.0, 62.0, 62.0), false, Color(0.9, 0.97, 1.0, k * 0.85))
