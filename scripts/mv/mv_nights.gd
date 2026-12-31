extends Control
## The two nights, seen through the older sister's eyes.
## Opening: every new game starts here, seen by the younger sister (hide-and-seek).
## First night: an optional chapter from the title screen. Second night: the last chapter, after the true ending.
## The lullaby breaks off after its ninth note; the five notes that are missing are the very
## ones the forest bells ask for, so a careful ear already owns the key of the main game.

signal finished

const STYLE := preload("res://scripts/menu_style.gd")
const TITLE_SCENE := "res://scenes/mv_title.tscn"
const SIZE := Vector2(1000.0, 600.0)
const SISTER := preload("res://assets/fox/story/sister.png")
const HIDING := ["curtain", "table", "wardrobe"]
const HEAD := [[392.0, 0.7], [440.0, 0.35], [392.0, 0.35], [330.0, 1.0], [349.0, 0.7], [392.0, 0.35], [349.0, 0.35], [294.0, 1.0], [330.0, 0.7]]
const TAIL_LEN := [0.7, 0.35, 0.5, 0.9, 1.4]
const CREAM := Color("#f6e6c8")
const GOLD := Color("#ffcf7a")
const DIM := Color("#8d7a90")
const PAPER := Color("#f7ecd2")
const WOOD := Color("#7a4a30")
const SPOT := [1215.0, 1530.0, 2205.0]
const ITEM := {"bowlB": [0, Vector2(300, 315)], "cupB": [0, Vector2(390, 300)], "spoonB": [0, Vector2(215, 315)],
	"bowlS": [1, Vector2(690, 320)], "cupS": [1, Vector2(610, 305)], "spoonS": [1, Vector2(765, 320)]}
const RATE := 16000

## Set by whoever opens this scene.
static var chapter := "first"
static var next_scene := TITLE_SCENE

var scene := ""
var cam := 0.0
var light := Vector2(500, 330)
var radius := 0.0
var target := 0.0
var step := 0
var strokes: Array[PackedVector2Array] = []
var items: Array[Dictionary] = []
var star_i := 0
var waiting_nine := false
var cover := 0.14
var busy := false

var _changed := false
var _morning := false
var _count := 0
var _curtain := 0.0
var _cloth := 0.0
var _door := 0.0
var _creak := 0.0
var _move := 0
var _drag := {}
var _mouse := Vector2.ZERO
var _t := 0.0
var _next_step := 0.0
var _big: Array = []
var _says: Array[Dictionary] = []
var _marks: Array[Dictionary] = []
var _eye := Vector2.INF
var _eye_t := 5.0
var _kid_x := 560.0
var _kid_h := 130.0
var _kid_pos := Vector2.ZERO
var _awake := false
var _chair_out := 0.0
var _hinted := false
var _lit_star := -1
var _wrong := 0
var _listening := true
var _nine_id := 0
var _leaving := false
var _touch_id := -1
var _count_idle := 0.0
var _seek_wrong := 0
var _sister_x := -1.0  # 첫머리에 서 있는 언니(집 좌표). 음수면 없다.
var _hid_in := ""
var _can_come_out := false
var _seek_time := 0.0
var _seek_hint := 0
var _seek_hint_t := 0.0
var _seek_hint_wrong := 0
var _seek_hint_cd := 0.0
var _seek_wobble := 0.0
var _hint_eye_t := 0.0

var _stage: Control
var _world: Node2D
var _dark: ColorRect
var _dark_mat: ShaderMaterial
var _top: Node2D
var _skip: Button
var _voices: Array[AudioStreamPlayer] = []
var _voice_i := 0
var _tones := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameAudio.stop_game()
	var back := ColorRect.new()
	back.color = Color("#07040b")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_stage = Control.new()
	_stage.size = SIZE
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_world = Node2D.new()
	_world.draw.connect(_draw_world)
	_stage.add_child(_world)
	_dark = ColorRect.new()
	_dark.size = SIZE
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform vec2 at = vec2(500.0, 300.0);
uniform float r = 0.0;
void fragment() {
	float d = length(UV * vec2(1000.0, 600.0) - at);
	float a = r < 1.0 ? 1.0 : smoothstep(r * 0.55, r, d);
	float warm = r < 1.0 ? 0.0 : 0.22 * (1.0 - smoothstep(0.0, r * 1.15, d));
	float dark = a * 0.965;
	COLOR = vec4(mix(vec3(1.0, 0.70, 0.28), vec3(0.027, 0.016, 0.043), dark / max(dark + warm, 0.001)), max(dark, warm));
}
"""
	_dark_mat = ShaderMaterial.new()
	_dark_mat.shader = sh
	_dark.material = _dark_mat
	_stage.add_child(_dark)
	_top = Node2D.new()
	_top.draw.connect(_draw_top)
	_stage.add_child(_top)

	_skip = Button.new()
	_skip.text = I18n.t("night.skip") + ("" if ViewportPolicy.touch_mode else " (Esc)")
	_skip.name = "SkipButton"
	_skip.focus_mode = Control.FOCUS_NONE
	_skip.add_theme_font_override("font", STYLE.MEDIUM)
	_skip.add_theme_font_size_override("font_size", 15)
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var ssb := StyleBoxFlat.new()
		ssb.bg_color = Color(0.12, 0.08, 0.16, 0.78) if st != "hover" else Color(0.22, 0.15, 0.28, 0.90)
		ssb.border_color = Color(0.76, 0.64, 0.56, 0.55)
		ssb.set_border_width_all(1)
		ssb.set_corner_radius_all(10)
		ssb.content_margin_left = 14
		ssb.content_margin_right = 14
		ssb.content_margin_top = 6
		ssb.content_margin_bottom = 6
		_skip.add_theme_stylebox_override(st, ssb)
	for ck: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_skip.add_theme_color_override(ck, CREAM)
	_skip.pressed.connect(_leave)
	add_child(_skip)
	_skip.visible = _can_skip()
	for i in 12:
		var v := AudioStreamPlayer.new()
		v.bus = &"GameSFX"
		add_child(v)
		_voices.append(v)
	get_viewport().size_changed.connect(_layout)
	_layout()
	if chapter == "opening":
		_opening()
	elif chapter == "second":
		_night2()
	else:
		_night1()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var k := minf(vp.x / SIZE.x, vp.y / SIZE.y)
	_stage.scale = Vector2(k, k)
	_stage.position = (vp - SIZE * k) * 0.5
	_skip.size = _skip.get_combined_minimum_size()
	_skip.position = Vector2(vp.x - _skip.size.x - 16.0 - ViewportPolicy.safe_insets.z, 14.0 + ViewportPolicy.safe_insets.y)


## 첫머리는 처음 한 번은 끝까지 본다. 다시 볼 때부터 건너뛸 수 있다.
func _can_skip() -> bool:
	return chapter != "opening" or Progress.opening_seen


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	finished.emit()
	if is_inside_tree():
		get_tree().change_scene_to_file(next_scene)


func _alive() -> bool:
	return (not _leaving) and is_inside_tree()


func _wait(sec: float) -> void:
	if not _alive():
		return
	await get_tree().create_timer(sec).timeout


# ---------------------------------------------------------------- sound

func _song() -> Array:
	var out: Array = HEAD.duplicate()
	var ph := Progress.song_phases()
	for i in ph.size():
		out.append([MvMoon.PITCH[ph[i]], TAIL_LEN[i]])
	return out


func _bake(key: String, dur: float, fn: Callable, pan: float) -> AudioStreamWAV:
	if _tones.has(key):
		return _tones[key]
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 4)
	var l := minf(1.0, 1.0 - pan) * 32767.0
	var r := minf(1.0, 1.0 + pan) * 32767.0
	for i in n:
		var v: float = clampf(fn.call(float(i) / RATE), -1.0, 1.0)
		data.encode_s16(i * 4, int(v * l))
		data.encode_s16(i * 4 + 2, int(v * r))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.stereo = true
	w.mix_rate = RATE
	w.data = data
	_tones[key] = w
	return w


func _play(w: AudioStream, vol: float) -> void:
	var v := _voices[_voice_i]
	_voice_i = (_voice_i + 1) % _voices.size()
	v.stream = w
	v.volume_db = linear_to_db(maxf(vol, 0.001))
	v.play()


func _hum(f: float, dur: float, vol: float = 0.35, pan: float = 0.0) -> void:
	pan = snappedf(clampf(pan, -1.0, 1.0), 0.5)
	_play(_hum_wav(f, dur, pan), vol)


func _hum_wav(f: float, dur: float, pan: float) -> AudioStreamWAV:
	var d := dur * 1.25
	return _bake("h%.0f_%.2f_%.1f" % [f, d, pan], d, func(t: float) -> float:
		var a := minf(1.0, t / 0.09) * pow(1.0 - t / d, 1.6)
		return a * (0.62 * sin(TAU * f * t + 0.28 * sin(TAU * 4.6 * t)) + 0.24 * sin(PI * f * t)), pan)


## Short filtered noise: footsteps, cloth, a struck match.
func _rustle(dur: float, vol: float, freq: float, pan: float = 0.0) -> void:
	pan = snappedf(clampf(pan, -1.0, 1.0), 0.5)
	var st := [0.0, 0.0]
	var k := clampf(TAU * freq / RATE, 0.02, 0.95)
	_play(_bake("n%.2f_%.0f_%.1f" % [dur, freq, pan], dur, func(t: float) -> float:
		st[0] += k * (randf_range(-1.0, 1.0) - st[0])
		st[1] += k * 0.5 * (st[0] - st[1])
		return (st[0] - st[1]) * 1.6 * pow(1.0 - t / dur, 2.0), pan), vol)


func _lullaby(count: int, pan: float = 0.0, from: int = 0) -> void:
	var song := _song()
	for i in range(from, count):
		if not _alive():
			return
		_hum(song[i][0], song[i][1], 0.42, pan)
		await _wait(float(song[i][1]) * 0.78)


# ---------------------------------------------------------------- words

func _say(key: String, x: float = 500.0, y: float = 520.0, sz: int = 34, col: Color = CREAM, ms: float = 3.2) -> void:
	for s: Dictionary in _says.duplicate():
		if absf(s.y - y) < 40.0:
			_says.erase(s)
	_says.append({"text": I18n.t(key), "x": x, "y": y, "sz": sz, "col": col, "t": 0.0, "dur": ms})


func _show(key: String, y: float, sz: int, col: Color = CREAM) -> void:
	_big = [{"text": I18n.t(key), "x": 500.0, "y": y, "sz": sz, "col": col}]


func _mark(text: String, x: float, y: float, sz: int, col: Color, dur: float, on_floor: bool = false) -> void:
	_marks.append({"text": text, "x": x, "y": y, "sz": sz, "col": col, "t": 0.0, "dur": dur, "floor": on_floor})


# ---------------------------------------------------------------- opening (younger sister)

## 놀이가 따뜻해야 끊기는 순간이 아프다: 밝은 방 → 숨기 → 여덟에서 멈춘 목소리 → 하나뿐인 침대.
func _opening() -> void:
	scene = "op_talk"
	busy = true
	_sister_x = 330.0
	_full()
	radius = 1400.0
	await _wait(0.8)
	if not _alive():
		return
	_say("opening.her_bed", 195, 300, 26, CREAM, 3.0)
	_say("opening.my_bed", 685, 340, 26, CREAM, 3.0)
	await _wait(3.2)
	if not _alive():
		return
	for line: Array in [["opening.play", 2.6], ["opening.hide", 2.8], ["opening.promise", 3.2]]:
		_say(line[0], 500, 110, 36, Color("#ffd9a0"), line[1])
		_hum(392.0, 0.5, 0.2)
		await _wait(line[1] + 0.2)
		if not _alive():
			return
	scene = "op_hide"
	busy = false
	_say("opening.where", 500, 560, 28, CREAM, 4.5)
	for i in range(1, 6):
		await _wait(2.6)
		if not _alive() or scene != "op_hide":
			return
		_say("night.n%d" % i, 500, 90, 30 + i * 3, GOLD, 1.8)
		_hum(196.0 + i * 9.0, 0.4, 0.25, -0.5)


func _hide_in(id: String) -> void:
	scene = "op_hidden"
	busy = true
	_hid_in = id
	_move = 0
	_drag.clear()
	_says.clear()
	_sister_x = -1.0
	_rustle(0.5, 0.8, 500.0)
	target = 0.0
	radius = 0.0
	await _wait(1.4)
	if not _alive():
		return
	_say("opening.breathe", 500, 520, 26, DIM, 2.6)
	_lullaby(4, -0.5)
	await _wait(3.0)
	for i in range(6, 9):
		if not _alive():
			return
		_show("night.n%d" % i, 300, 50 + i * 4, GOLD)
		_hum(196.0 + i * 9.0, 0.4, 0.45 - (i - 6) * 0.12, -0.5)
		await _wait(1.5)
	if not _alive():
		return
	# 아홉이 오지 않는다. 아무 안내도 없이 잠깐 그대로 둔다.
	_big.clear()
	await _wait(4.0)
	if not _alive():
		return
	_say("opening.nine", 500, 300, 34, CREAM, 3.0)
	await _wait(3.2)
	if not _alive():
		return
	_can_come_out = true
	_show("opening.come_out", 520, 24, DIM)


func _come_out() -> void:
	if not _can_come_out:
		return
	_can_come_out = false
	_big.clear()
	_changed = true
	_curtain = 1.0 if _hid_in == "curtain" else 0.0
	_cloth = 1.0 if _hid_in == "table" else 0.0
	_door = 1.0 if _hid_in == "wardrobe" else 0.0
	scene = "op_out"
	busy = false
	light = Vector2(500, 380)
	target = 240.0
	_rustle(0.6, 0.8, 420.0)
	_say("opening.sister", 500, 110, 36, CREAM, 2.8)
	await _wait(5.0)
	if _alive() and scene == "op_out" and cam >= 40.0:
		_say("opening.to_room", 500, 560, 26, DIM, 4.0)


func _empty_room() -> void:
	scene = "op_end"
	busy = true
	_move = 0
	_says.clear()
	cam = 0.0
	target = 260.0
	target = 620.0
	await _glide(Vector2(420, 380), 1.4)
	if not _alive():
		return
	_say("opening.gone", 500, 100, 40)
	await _wait(3.4)
	if not _alive():
		return
	await _glide(Vector2(430, 230), 1.6)
	if not _alive():
		return
	_mark("♪", 520, 170, 56, CREAM, 3.0)
	await _lullaby(HEAD.size(), 0.5)
	if not _alive():
		return
	await _wait(1.0)
	_say("opening.cut", 500, 520, 30, CREAM, 3.4)
	await _wait(3.8)
	if not _alive():
		return
	_say("opening.my_turn", 500, 300, 44, GOLD, 3.6)
	await _wait(4.0)
	if not _alive():
		return
	Progress.opening_seen = true
	Progress.save()
	_leave()


# ---------------------------------------------------------------- first night

func _night1() -> void:
	scene = "hum"
	_show("night.first", 310, 56)
	# Prepare the song while the chapter card is up, one note per frame.
	for n: Array in _song():
		if not _alive():
			return
		for pan: float in [0.0, -1.0]:
			_hum_wav(n[0], n[1], pan)
		await get_tree().process_frame
	await _wait(1.6)
	if not _alive():
		return
	_big.clear()
	await _wait(0.7)
	if not _alive():
		return
	_mark("♪", 330, 250, 60, CREAM, 3.0)
	_lullaby(HEAD.size())
	await _wait(1.5)
	if not _alive():
		return
	_mark("♪", 660, 330, 50, CREAM, 3.0)
	await _wait(1.5)
	if not _alive():
		return
	_mark("♪", 470, 190, 56, CREAM, 3.0)
	await _wait(2.9)
	if not _alive():
		return
	scene = "match"
	_show("night.match", 470, 30, Color("#b9a590"))


func _strike() -> void:
	scene = "lit"
	_big.clear()
	_rustle(0.45, 1.0, 3200.0)
	light = Vector2(500, 330)
	target = 70.0
	await _wait(0.9)
	if not _alive():
		return
	target = 270.0
	scene = "explore"
	_say("night.who_sang", 500, 456, 30)
	_say("night.walk", 500, 80, 24, Color("#b9a590"), 4.2)


func _start_count() -> void:
	scene = "count"
	busy = true
	_move = 0
	_count = 0
	_count_idle = 0.0
	target = 0.0
	_says.clear()
	_say("night.play", 500, 200, 48, Color("#ffd9a0"), 2.6)
	await _wait(2.4)
	if not _alive():
		return
	_show("night.count_hint", 470, 28, DIM)
	_count_idle = 0.0
	busy = false


func _count_tap() -> void:
	if busy or _count >= 10:
		return
	_count_idle = 0.0
	_count += 1
	_show("night.n%d" % _count, 320, 90 + _count * 5)
	_hum(196.0 + _count * 9.0, 0.4, 0.4)
	if _count == 8:
		busy = true
		await _wait(1.7)
		if not _alive():
			return
		_count = 9
		_show("night.n9", 210, 70, GOLD)
		_hum(659.0, 1.0, 0.25, 1.0)
		await _wait(2.2)
		if not _alive():
			return
		_show("night.not_me", 320, 34, DIM)
		busy = false
		# No tap prompt here: the line is the scare. A tap still works, otherwise it moves on by itself.
		await _wait(3.0)
		if _alive() and scene == "count" and _count == 9 and not busy:
			_count_tap()
	elif _count == 10:
		busy = true
		await _wait(1.3)
		if not _alive():
			return
		_big.clear()
		_say("night.find", 760, 230, 44, GOLD, 2.8)
		await _wait(1.8)
		if not _alive():
			return
		scene = "seek"
		step = 0
		_reset_seek_hints()
		_next_step = 0.6
		target = 240.0
		busy = false


func _reset_seek_hints() -> void:
	_seek_wrong = 0
	_seek_time = 0.0
	_seek_hint = 0
	_seek_hint_t = 0.0
	_seek_hint_wrong = 0
	_seek_hint_cd = 0.0
	_seek_wobble = 0.0
	_hint_eye_t = 0.0


func _trigger_seek_hint_cue() -> void:
	if scene != "seek" or step < 0 or step >= SPOT.size():
		return
	var dx: float = SPOT[step] - (cam + 500.0)
	var pan := clampf(dx / 520.0, -1.0, 1.0)
	# Soft sound from the direction of the correct hiding spot (rustle + faint breathy chime)
	_rustle(0.24, 0.48, 920.0 if step == 0 else (1500.0 if step == 1 else 540.0), pan)
	_hum(523.0 if step == 0 else (587.0 if step == 1 else 440.0), 0.28, 0.16, pan)
	_hint_eye_t = 3.2
	if _seek_hint >= 2:
		_seek_wobble = 1.0


func _register_seek_miss() -> void:
	if scene != "seek" or busy:
		return
	_seek_wrong += 1
	if _seek_hint == 0 and _seek_wrong >= 3:
		_seek_hint = 1
		_seek_hint_t = 0.0
		_seek_hint_wrong = 0
		_seek_hint_cd = 5.5
		_trigger_seek_hint_cue()
	elif _seek_hint == 1:
		_seek_hint_wrong += 1
		if _seek_hint_wrong >= 2:
			_seek_hint = 2
			_seek_hint_cd = 4.2
			_trigger_seek_hint_cue()
		else:
			_trigger_seek_hint_cue()
	elif _seek_hint >= 2:
		_seek_hint_cd = 4.2
		_trigger_seek_hint_cue()


func _hint_eye_pos() -> Vector2:
	if step < 0 or step >= SPOT.size():
		return Vector2.INF
	var sx: float = SPOT[step] - cam
	var ty := 268.0 if step == 0 else (448.0 if step == 1 else 296.0)
	if sx > 920.0:
		return Vector2(894.0, ty)
	if sx < 80.0:
		return Vector2(80.0, ty)
	return Vector2(clampf(sx - 12.0, 80.0, 900.0), ty)


func _grow(prop: String, seconds: float) -> void:
	if not _alive():
		return
	var tw := create_tween()
	tw.tween_property(self, prop, 1.0, seconds)
	await tw.finished


func _touch_thing(id: String) -> void:
	if busy or id.is_empty():
		return
	if scene == "op_hide":
		if id in HIDING:
			_hide_in(id)
		return
	if scene == "op_out":
		_rustle(0.12, 0.7, 2400.0)
		if id == "cups":
			_say("opening.cup", 500, 560, 28)
		else:
			_say("night.no%d" % randi_range(1, 3), 500, 560, 28)
		return
	if id == "note" and scene == "explore":
		_start_count()
		return
	if id == "cups":
		_rustle(0.12, 0.7, 2400.0)
		_say("night.cups_one" if _changed else "night.cups_two", 500, 560, 28)
		if scene == "seek":
			_register_seek_miss()
		return
	if scene != "seek":
		_rustle(0.1, 0.4, 300.0)
		return
	if id == "curtain" and step == 0:
		busy = true
		_reset_seek_hints()
		_rustle(0.7, 0.7, 700.0)
		await _grow("_curtain", 0.45)
		if not _alive():
			return
		await _wait(0.5)
		if not _alive():
			return
		_say("night.giggle", 800 if cam < 900.0 else 520, 240, 40, GOLD, 1.8)
		step = 1
		_reset_seek_hints()
		_next_step = 1.5
		busy = false
	elif id == "table" and step == 1:
		busy = true
		_reset_seek_hints()
		await _grow("_cloth", 0.4)
		if not _alive():
			return
		_rustle(0.25, 0.8, 1900.0)
		_say("night.warm_cup", 500, 560, 28)
		await _wait(1.2)
		if not _alive():
			return
		step = 2
		_reset_seek_hints()
		_next_step = 0.9
		busy = false
	elif id == "wardrobe" and step == 2:
		_say("night.pull", 500, 560, 26)
	else:
		_rustle(0.15, 0.7, 260.0)
		_say("night.no%d" % randi_range(1, 3), 500, 560, 28)
		_register_seek_miss()


func _pull(dist: float, door0: float = 0.0) -> void:
	_door = maxf(_door, clampf(door0 + dist / 220.0, 0.0, 1.0))
	if _door - _creak > 0.07:
		_creak = _door
		_rustle(0.2, 0.5, 420.0, 0.5)
		_hum(98.0 + 12.0 * randi_range(0, 3), 0.16, 0.3, 0.5)
	if _door >= 1.0:
		_reset_seek_hints()
		_shoe_found()


func _shoe_found() -> void:
	scene = "shoe"
	busy = true
	_drag.clear()
	_move = 0
	await _wait(0.9)
	if not _alive():
		return
	target = 150.0
	light = Vector2(2205.0 - cam, 440.0)
	_say("night.shoe", 500, 120, 34)
	await _wait(2.6)
	if not _alive():
		return
	_lullaby(HEAD.size() + TAIL_LEN.size(), -1.0)
	_mark("♪", 60, 200, 60, CREAM, 3.0)
	await _wait(0.9)
	if not _alive():
		return
	_say("night.behind", 500, 120, 30)
	await _wait(2.4)
	if not _alive():
		return
	_changed = true
	_curtain = 0.0
	_cloth = 0.0
	scene = "back"
	target = 235.0
	busy = false


func _glide(to: Vector2, seconds: float) -> void:
	if not _alive():
		return
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "light", to, seconds)
	await tw.finished


func _one_bed() -> void:
	scene = "end"
	busy = true
	_move = 0
	cam = 0.0
	target = 250.0
	await _glide(Vector2(200, 420), 1.6)
	if not _alive():
		return
	_say("night.one_bed", 500, 100, 40)
	await _wait(2.2)
	if not _alive():
		return
	await _glide(Vector2(182, 200), 1.8)
	if not _alive():
		return
	_say("night.one_less", 600, 200, 32)
	await _wait(3.2)
	if not _alive():
		return
	_rustle(0.5, 1.0, 500.0)
	target = 0.0
	radius = 0.0
	await _wait(1.8)
	if not _alive():
		return
	_say("night.did_you", 500, 300, 50, GOLD, 3.8)
	await _wait(4.4)
	if not _alive():
		return
	_leave()


# ---------------------------------------------------------------- second night

func _full() -> void:
	target = 1400.0
	radius = maxf(radius, 700.0)
	light = Vector2(500, 320)


func _night2() -> void:
	scene = "card"
	_changed = true
	_show("night.second", 310, 56)
	for n: Array in _song():
		if not _alive():
			return
		_hum_wav(n[0], n[1], 0.0)
		await get_tree().process_frame
	_lullaby(4)
	await _wait(3.0)
	if not _alive():
		return
	_big.clear()
	_supper()


func _supper() -> void:
	scene = "table"
	_full()
	items.clear()
	var order := ["cupS", "bowlB", "spoonS", "cupB", "bowlS", "spoonB"]
	for i in order.size():
		var p := Vector2(140 + i * 145, 520)
		items.append({"k": order[i], "pos": p, "home": p, "done": false})
	_say("night.supper", 500, 70, 36, Color("#ffd9a0"), 4.2)


func _placed(side: int) -> int:
	var n := 0
	for it: Dictionary in items:
		if it.done and ITEM[it.k][0] == side:
			n += 1
	return n


func _drop(it: Dictionary) -> void:
	var slot: Vector2 = ITEM[it.k][1]
	if (it.pos as Vector2).distance_to(slot) < 115.0:
		it.pos = slot
		it.done = true
		_rustle(0.1, 0.7, 2600.0)
		_hum(HEAD[(_placed(0) + _placed(1)) % 9][0], 0.6, 0.3)
	else:
		it.pos = it.home
	if _placed(0) == 3 and _placed(1) == 0 and not _hinted:
		_hinted = true
		await _wait(0.9)
		if not _alive():
			return
		_say("night.chair_left", 500, 70, 32, CREAM, 3.6)
	elif _placed(0) + _placed(1) == 6 and not busy:
		busy = true
		await _wait(0.9)
		if not _alive():
			return
		_rustle(0.8, 0.8, 420.0, 0.5)
		await _grow("_chair_out", 0.5)
		if not _alive():
			return
		await _wait(0.7)
		if not _alive():
			return
		_say("night.chair_moves", 500, 70, 34)
		await _wait(2.6)
		if not _alive():
			return
		_say("night.my_seat", 710, 140, 34, GOLD, 2.8)
		await _wait(3.2)
		if not _alive():
			return
		busy = false
		scene = "draw"
		strokes.clear()
		_say("night.empty_spot", 260, 566, 26, CREAM, 5.0)


func _ink_len() -> float:
	var n := 0.0
	for s in strokes:
		for i in range(1, s.size()):
			n += s[i].distance_to(s[i - 1])
	return n


func _ink_box() -> Rect2:
	var r := Rect2(strokes[0][0], Vector2.ZERO)
	for s in strokes:
		for p in s:
			r = r.expand(p)
	return r


## What the player drew gets up and walks away.
func _wake() -> void:
	busy = true
	await _wait(0.6)
	if not _alive():
		return
	var b := _ink_box()
	_kid_pos = Vector2(b.get_center().x, b.end.y)
	_kid_h = maxf(maxf(b.size.y, b.size.x * 0.8), 40.0)
	_awake = true
	_hum(659.0, 0.4, 0.4)
	var home := _kid_pos
	for i in 45:
		if not _alive():
			return
		_kid_pos.y = home.y - absf(sin(i / 5.0)) * 22.0
		await _wait(0.03)
	if not _alive():
		return
	_say("night.eyes", 500, 575, 34)
	await _wait(1.4)
	if not _alive():
		return
	var h0 := _kid_h
	for i in 36:
		if not _alive():
			return
		var u := i / 35.0
		_kid_pos = Vector2(lerpf(home.x, 1150.0, u * u), lerpf(home.y, 520.0, u) - absf(sin(i / 2.5)) * 60.0)
		_kid_h = lerpf(h0, 150.0, u)
		if i % 5 == 0:
			_rustle(0.07, 0.7, 500.0, u)
		await _wait(0.03)
	if not _alive():
		return
	scene = "follow"
	busy = false
	cam = 0.0
	_kid_x = 560.0
	_kid_h = 130.0
	radius = 100.0
	target = 240.0
	_say("night.follow", 500, 90, 32)


func _stars() -> void:
	scene = "stars"
	busy = true
	_move = 0
	_full()
	_wrong = 0
	star_i = 0
	_listening = true
	_say("night.know_song", 500, 100, 38, GOLD, 3.2)
	await _wait(3.2)
	if not _alive():
		return
	await _sing(true)
	if not _alive():
		return
	await _wait(0.9)
	if not _alive():
		return
	_say("night.your_turn", 500, 100, 36, GOLD, 2.6)
	await _wait(1.2)
	if not _alive():
		return
	await _sing(false)
	if not _alive():
		return
	busy = false


func _sing(whole: bool) -> void:
	_listening = true
	star_i = 0
	var song := _song()
	var ph := Progress.song_phases()
	for i in (song.size() if whole else HEAD.size()):
		if not _alive():
			return
		_lit_star = ph[i - HEAD.size()] if i >= HEAD.size() else -1
		_hum(song[i][0], song[i][1], 0.45)
		await _wait(float(song[i][1]) * 0.66)
		if not _alive():
			return
		_lit_star = -1
		await _wait(0.07)
	_listening = false


func _star_tap(i: int) -> void:
	if _listening or busy or star_i >= 5:
		return
	_hum(MvMoon.PITCH[i], 0.7, 0.45)
	_lit_star = i
	if Progress.song_phases()[star_i] == i:
		star_i += 1
		var completed := star_i >= 5
		if completed:
			busy = true
		await _wait(0.23)
		if not _alive():
			return
		_lit_star = -1
		if completed:
			await _wait(1.1)
			if not _alive():
				return
			_say("night.song_whole", 500, 100, 38)
			await _wait(3.4)
			if not _alive():
				return
			busy = false
			scene = "hide"
			cover = 0.14
			_say("night.you_hide", 500, 90, 36, GOLD, 4.2)
	else:
		busy = true
		_wrong += 1
		star_i = 0
		_say("night.wrong", 500, 100, 32, GOLD, 1.6)
		await _wait(1.5)
		if not _alive():
			return
		_lit_star = -1
		await _sing(_wrong >= 2)
		if not _alive():
			return
		busy = false


func _hidden() -> void:
	scene = "count2"
	busy = true
	_drag.clear()
	target = 0.0
	radius = 0.0
	_rustle(0.5, 0.8, 400.0)
	await _wait(1.6)
	if not _alive():
		return
	for i in range(1, 9):
		if not _alive():
			return
		_show("night.n%d" % i, 320, 60 + i * 5, GOLD)
		_hum(196.0 + i * 9.0, 0.4, 0.4)
		await _wait(1.15)
	if not _alive():
		return
	_big.clear()
	busy = false
	waiting_nine = true
	_count_idle = 0.0
	_nine_id += 1
	_ask_nine(_nine_id)


func _ask_nine(id: int) -> void:
	while waiting_nine and id == _nine_id and _alive():
		await _wait(5.0)
		if not waiting_nine or not _alive():
			return
		_show("night.eight", 320, 48, Color("#b98d5c"))
		await _wait(2.6)
		if not waiting_nine or not _alive():
			return
		_show("night.forgot", 320, 36, Color("#b98d5c"))
		await _wait(3.6)
		if waiting_nine and _alive():
			_big.clear()


func _say_nine() -> void:
	if not waiting_nine:
		return
	waiting_nine = false
	_count_idle = 0.0
	busy = true
	_show("night.n9", 320, 96, Color("#bfe3ff"))
	_hum(523.0, 1.1, 0.45)
	await _wait(1.9)
	if not _alive():
		return
	_show("night.ten_shout", 320, 110, GOLD)
	await _wait(1.6)
	if not _alive():
		return
	_show("night.found", 320, 56, GOLD)
	await _wait(3.2)
	if not _alive():
		return
	_big.clear()
	scene = "morning"
	_morning = true
	_changed = false
	_curtain = 0.0
	_cloth = 0.0
	_door = 0.0
	cam = 0.0
	_lullaby(HEAD.size() + TAIL_LEN.size())
	_say("night.morning", 500, 90, 44, MvInk.INK, 3.0)
	await _wait(3.5)
	if not _alive():
		return
	_say("night.two", 500, 90, 38, MvInk.INK, 3.4)
	await _wait(3.8)
	if not _alive():
		return
	_say("night.in_frame", 500, 90, 38, MvInk.INK, 3.6)
	await _wait(4.0)
	if not _alive():
		return
	_show("night.end", 100, 48, MvInk.INK)
	scene = "done"
	_skip.text = I18n.t("ending.return_title")
	_layout()


# ---------------------------------------------------------------- input

func _in_house() -> bool:
	return scene in ["explore", "seek", "back", "follow", "op_talk", "op_hide", "op_out"]


func _logical(p: Vector2) -> Vector2:
	return (p - _stage.position) / _stage.scale.x


func _thing_at(p: Vector2) -> String:
	var w := p + Vector2(cam, 0.0)
	var rects := {
		"cups": Rect2(420, 400, 90, 60), "curtain": Rect2(1110, 108, 215, 324), "table": Rect2(1412, 383, 240, 110),
		"box": Rect2(1760, 420, 130, 90), "wardrobe": Rect2(2080, 110, 250, 390)}
	if scene == "explore" and Rect2(485, 495, 125, 95).has_point(w):
		return "note"
	for id: String in rects:
		if (rects[id] as Rect2).has_point(w):
			return id
	return ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(_logical(event.position))
		else:
			_release()
		accept_event()
	elif event is InputEventMouseMotion:
		_motion(_logical(event.position))
	elif event is InputEventScreenTouch:
		if event.pressed and _touch_id == -1:
			_touch_id = event.index
			_press(_logical(event.position))
		elif (not event.pressed) and event.index == _touch_id:
			_touch_id = -1
			_release()
		accept_event()
	elif event is InputEventScreenDrag and event.index == _touch_id:
		_motion(_logical(event.position))
		accept_event()


func _press(p: Vector2) -> void:
	_mouse = p
	if _in_house():
		light = p
		for d: int in [-1, 1]:
			if p.distance_to(Vector2(46.0 if d < 0 else 954.0, 330.0)) < 46.0:
				_move = d
				return
		_drag = {"kind": "look", "x": p.x, "id": _thing_at(p), "moved": false, "door0": _door}
		return
	match scene:
		"op_hidden":
			_come_out()
		"match":
			_drag = {"kind": "match", "x": p.x}
		"count":
			_count_tap()
		"table":
			if not busy:
				for it: Dictionary in items:
					if not it.done and (it.pos as Vector2).distance_to(p) < 56.0:
						_drag = {"kind": "item", "it": it}
		"draw":
			if busy:
				return
			if not strokes.is_empty() and Rect2(465, 525, 170, 58).has_point(p):
				strokes.clear()
				_rustle(0.14, 0.6, 1200.0)
			elif _ink_len() > 220.0 and Rect2(650, 525, 200, 58).has_point(p):
				_wake()
			elif Rect2(180, 80, 640, 420).has_point(p):
				strokes.append(PackedVector2Array([p]))
				_drag = {"kind": "pen"}
		"stars":
			if Rect2(40, 515, 210, 54).has_point(p) and not _listening and not busy:
				busy = true
				await _sing(true)
				busy = false
				return
			for i in 5:
				if p.distance_to(_star_pos(i)) < 56.0:
					_star_tap(i)
		"hide":
			_drag = {"kind": "blanket", "y": p.y, "c": cover}
		"count2":
			_say_nine()


func _motion(p: Vector2) -> void:
	_mouse = p
	if _in_house() and _move == 0:
		light = p
	if _drag.is_empty():
		return
	match str(_drag.kind):
		"match":
			if absf(p.x - _drag.x) > 170.0 and absf(p.y - 380.0) < 90.0:
				_drag.clear()
				_strike()
		"look":
			if absf(p.x - _drag.x) > 8.0:
				_drag.moved = true
			if scene == "seek" and step == 2 and _drag.id == "wardrobe" and not busy:
				_pull(absf(p.x - _drag.x), float(_drag.get("door0", 0.0)))
		"item":
			_drag.it.pos = p
		"pen":
			var q := p.clamp(Vector2(180, 80), Vector2(820, 500))
			var s := strokes[strokes.size() - 1]
			if s[s.size() - 1].distance_to(q) > 4.0:
				s.append(q)
				strokes[strokes.size() - 1] = s
		"blanket":
			cover = clampf(_drag.c + (_drag.y - p.y) / 420.0, 0.14, 1.0)
			if cover >= 1.0:
				_hidden()


func _release() -> void:
	var d := _drag
	_drag = {}
	_move = 0
	if d.is_empty():
		return
	if d.kind == "look" and not d.moved:
		_touch_thing(d.id)
	elif d.kind == "item":
		_drop(d.it)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _can_skip():
			_leave()
		return
	# 마우스 없이도 성냥을 그을 수 있다
	if scene == "match" and not event.is_echo() and (event.is_action_pressed("jump") or event.is_action_pressed("start")):
		_drag.clear()
		_strike()
		return
	if scene == "op_hidden" and not event.is_echo() and event.is_action_pressed("jump"):
		_come_out()
		return
	# 키보드만으로도 숨을 곳을 고를 수 있다: 화면 가운데에서 가장 가까운 곳
	if scene == "op_hide" and not event.is_echo() and (event.is_action_pressed("interact") or event.is_action_pressed("jump")):
		for id: String in HIDING:
			var mid: float = {"curtain": 1217.0, "table": 1532.0, "wardrobe": 2205.0}[id]
			if absf(mid - cam - 500.0) < 260.0:
				_touch_thing(id)
				break
		return
	if event.is_action_pressed("move_left"):
		_move = -1
	elif event.is_action_pressed("move_right"):
		_move = 1
	elif event.is_action_released("move_left") or event.is_action_released("move_right"):
		_move = 0
	elif event.is_action_pressed("jump") and not event.is_echo():
		if scene == "count":
			_count_tap()
		elif scene == "count2":
			_say_nine()


# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	_t += delta
	for arr: Array in [_says, _marks]:
		for s: Dictionary in arr.duplicate():
			s.t += delta
			if s.t >= s.dur:
				arr.erase(s)
	if _in_house() and _move != 0:
		cam = clampf(cam + _move * delta * 420.0, 0.0, 1400.0)
		if fmod(_t, 0.42) < delta:
			_rustle(0.09, 0.35, 180.0)
		if scene == "back" and cam < 40.0:
			_one_bed()
		elif scene == "op_out" and cam < 40.0:
			_empty_room()
	if scene in ["explore", "seek", "back", "op_out"]:
		_eye_t -= delta
		if _eye_t < 0.0:
			var side := Vector2(randf_range(760, 920) if light.x < 500.0 else randf_range(60, 230), randf_range(180, 370))
			_eye = side if _eye == Vector2.INF else Vector2.INF
			_eye_t = 2.6 if _eye != Vector2.INF else randf_range(5.0, 9.0)
		if _eye != Vector2.INF and _eye.distance_to(light) < 260.0:
			_eye = Vector2.INF
			_eye_t = 6.0
	else:
		_eye = Vector2.INF
	if scene == "seek" and not busy:
		_next_step -= delta
		if _next_step < 0.0:
			_next_step = 2.6
			_footsteps()
		_seek_time += delta
		if _seek_hint == 0 and _seek_time >= 30.0:
			_seek_hint = 1
			_seek_hint_t = 0.0
			_seek_hint_wrong = 0
			_seek_hint_cd = 5.5
			_trigger_seek_hint_cue()
		elif _seek_hint == 1:
			_seek_hint_t += delta
			if _seek_hint_t >= 15.0:
				_seek_hint = 2
				_seek_hint_cd = 4.2
				_trigger_seek_hint_cue()
		if _seek_hint >= 1:
			_seek_hint_cd -= delta
			if _seek_hint_cd <= 0.0:
				_seek_hint_cd = 5.5 if _seek_hint == 1 else 4.0
				_trigger_seek_hint_cue()
	if _hint_eye_t > 0.0:
		_hint_eye_t = maxf(0.0, _hint_eye_t - delta)
	if _seek_wobble > 0.0:
		_seek_wobble = maxf(0.0, _seek_wobble - delta * 0.72)
	if (scene == "count" and not busy and _count < 10) or (scene == "count2" and waiting_nine and not busy):
		_count_idle += delta
	else:
		_count_idle = 0.0
	if scene == "follow":
		_follow(delta)
	radius += (target - radius) * minf(1.0, delta / 0.26)
	var calm := TuningStore.get_value("reduced_motion") > 0.5
	var r := radius + (0.0 if calm else sin(_t * 11.0) * 5.0 + sin(_t * 27.0) * 3.0) if radius > 6.0 else 0.0
	_dark_mat.set_shader_parameter("at", light)
	_dark_mat.set_shader_parameter("r", r)
	_dark.visible = scene not in ["stars", "morning", "done"]
	_world.queue_redraw()
	_top.queue_redraw()


func _footsteps() -> void:
	var dx: float = SPOT[step] - (cam + 500.0)
	var pan := clampf(dx / 520.0, -1.0, 1.0)
	# Prints stay on the floor (world x) and walk from the viewer to the hiding place,
	# so a trail that leaves the screen never points at whatever stands by the edge.
	var goal: float = SPOT[step]
	var dir := signf(dx) if absf(dx) > 1.0 else 1.0
	var x := cam + 500.0 + dir * 120.0
	if absf(goal - cam - 500.0) < 300.0:
		x = goal - dir * 180.0
	var at_step := step
	for i in 7:
		if not _alive() or scene != "seek" or step != at_step or busy:
			return
		if (goal - x) * dir < -1.0:
			break
		_mark("· ·", x, 545 + (i % 2) * 14, 44, Color("#cfa77a"), 1.9, true)
		if i < 4:
			_rustle(0.08, 0.9, 520.0 if i % 2 else 430.0, pan)
		x += dir * 60.0
		await _wait(0.15)


func _follow(delta: float) -> void:
	var near := _kid_x - cam < 640.0
	if near and _kid_x < 1920.0:
		_kid_x += 195.0 * delta
		if fmod(_t, 0.22) < delta:
			_rustle(0.06, 0.6, 480.0, clampf((_kid_x - cam - 500.0) / 500.0, -1.0, 1.0))
	if _move != 0:
		light = Vector2(_kid_x - cam, 440.0)
	if _kid_x >= 1920.0 and cam > 1180.0:
		_stars()


# ---------------------------------------------------------------- drawing

func _star_pos(i: int) -> Vector2:
	return Vector2(200 + i * 135, 420 - i * 50 - (i % 2) * 22)


func _base(x: float = 0.0, y: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> Transform2D:
	return Transform2D(0.0, Vector2(sx, sy), 0.0, Vector2(x - (cam if _world_scrolls() else 0.0), y))


func _world_scrolls() -> bool:
	return scene in ["lit", "explore", "seek", "shoe", "back", "end", "follow", "morning", "done", "count", "op_talk", "op_hide", "op_out", "op_end"]


func _sway(top: float, speed: float = 1.57) -> Transform2D:
	var k := 0.0 if TuningStore.get_value("reduced_motion") > 0.5 else 0.022 * sin(_t * speed)
	return Transform2D(Vector2(1, 0), Vector2(k, 1), Vector2(-k * top, 0))


func _text(ci: CanvasItem, s: String, x: float, y: float, sz: int, col: Color) -> void:
	var w := STYLE.MEDIUM.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var pos := Vector2(x - w * 0.5, y)
	if col.get_luminance() > 0.32:
		ci.draw_string(STYLE.MEDIUM, pos + Vector2(2.0, 2.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(0.04, 0.02, 0.07, col.a * 0.78))
	ci.draw_string(STYLE.MEDIUM, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _doll(ci: CanvasItem, cx: float, by: float, h: float) -> void:
	if strokes.is_empty():
		return
	var b := _ink_box()
	var k := h / maxf(maxf(b.size.y, b.size.x * 0.8), 40.0)
	var off := Vector2(cx, by) - Vector2(b.get_center().x, b.end.y) * k
	for s in strokes:
		var pts := PackedVector2Array()
		for p in s:
			pts.append(p * k + off)
		if pts.size() > 1:
			ci.draw_polyline(pts, Color("#b5532c"), maxf(3.0, 8.0 * k), true)
	var ey := b.position.y * k + off.y + b.size.y * k * 0.32
	var d := maxf(7.0, b.size.x * k * 0.14)
	var ry := 1.0 if fmod(_t, 2.6) < 0.14 else 6.0
	for sx: float in [-d, d]:
		ci.draw_circle(Vector2(cx + sx, ey), 7.0, Color.WHITE)
		MvInk.oval(ci, cx + sx, ey, 4.5, ry, MvInk.INK, 0.0)


func _paper_wall(ci: CanvasItem, w: float, h: float) -> void:
	var a := Color("#8d6a72")
	var b := Color("#c79b7c")
	ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]), PackedColorArray([a, a, b, b]))
	var dot := Color(1, 1, 1, 0.08)
	for i in int(w / 70.0) + 1:
		for j in int(h / 90.0) + 1:
			var c := Vector2(i * 70.0 + 35.0 * (j % 2), j * 90.0 + 30.0)
			if c.y < h - 12.0:
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -10), c + Vector2(5, 0), c + Vector2(0, 10), c + Vector2(-5, 0)]), dot)


## 첫머리의 액자: 흰 언니와 작은 나. 달라진 집에서는 나만 남는다.
func _sisters_frame(ci: CanvasItem, base: Transform2D, x: float, y: float) -> void:
	MvInk.box(ci, x, y, 104, 92, WOOD)
	MvInk.box(ci, x + 9, y + 9, 86, 74, PAPER)
	if not _changed:
		MvInk.fox(ci, base, x + 36, y + 42, 0.8, Color("#c9bfd8"))
	MvInk.fox(ci, base, x + 70, y + 50, 0.55, Color("#d9773f"))


func _bed(ci: CanvasItem, x: float, small: bool, breathing: bool, flat: bool = false) -> void:
	var w := 170.0 if small else 250.0
	var y := 415.0 if small else 395.0
	MvInk.oval(ci, x + w * 0.5, y + 105.0, w * 0.6, 14.0, Color(0, 0, 0, 0.25), 0.0)
	MvInk.box(ci, x - 14.0, y - 70.0, 24.0, 170.0, Color("#6b3d2b"))
	MvInk.box(ci, x, y + 20.0, w, 62.0, Color("#eadfc6"))
	MvInk.path(ci, "M%d %dq-6-44 40-34q46-8 40 34Z" % [x + 14, y + 24], Color("#fdf8ea"))
	var lump := -10.0
	if breathing:
		lump = -58.0 - 7.0 * sin(_t * 1.75)
	elif small and not flat:
		lump = -62.0
	MvInk.path(ci, "M%d %dq%d %d %d 0v54H%dZ" % [x + w * 0.36, y + 24, w * 0.32, lump, w * 0.64, x + w * 0.36], Color("#d7a24a") if small else Color("#5f7f93"))
	MvInk.path(ci, "M%d %dv18M%d %dv18" % [x + 10, y + 82, x + w - 12, y + 82], MvInk.NONE, 10.0)


func _frame(ci: CanvasItem, base: Transform2D, x: float, y: float, n: int) -> void:
	MvInk.box(ci, x, y, 104, 92, WOOD)
	MvInk.box(ci, x + 9, y + 9, 86, 74, PAPER)
	MvInk.fox(ci, base, x + 34, y + 42, 0.75, Color("#b4532f"))
	if n > 1:
		MvInk.fox(ci, base, x + 72, y + 40, 0.72)
	if n > 2:
		MvInk.fox(ci, base, x + 53, y + 62, 0.5, Color("#e8a15c"))


func _window(ci: CanvasItem, base: Transform2D, x: float) -> void:
	MvInk.box(ci, x, 90, 200, 200, Color("#a9cbe0") if _morning else Color("#1f2850"))
	ci.draw_circle(Vector2(x + 140, 140), 28.0, Color("#fff3c0") if _morning else Color("#fdf0b4"))
	MvInk.path(ci, "M%d 90v200M%d 190h200" % [x + 100, x])
	ci.draw_set_transform_matrix(base * _sway(78.0))
	MvInk.path(ci, "M%d 78q40 120 6 232h40q-16-120 8-232Z" % [x - 26], Color("#8e3d45"))
	MvInk.path(ci, "M%d 78q-40 120-6 232h-40q16-120-8-232Z" % [x + 226], Color("#8e3d45"))
	ci.draw_set_transform_matrix(base)
	MvInk.path(ci, "M%d 78h272" % [x - 36], MvInk.NONE, 9.0)


func _shoe(ci: CanvasItem, base: Transform2D, x: float, y: float) -> void:
	ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(x, y)))
	MvInk.path(ci, "M0 0q2-28 24-26l8 12q26 2 24 22v6H0Z", Color("#f0bf3c"))
	MvInk.path(ci, "M10-14q10 6 18 0")
	ci.draw_set_transform_matrix(base)


func _draw_house(ci: CanvasItem) -> void:
	var base := _base()
	ci.draw_set_transform_matrix(base)
	_paper_wall(ci, 2400.0, 430.0)
	var f1 := Color("#6e4430")
	var f2 := Color("#3f251c")
	ci.draw_polygon(PackedVector2Array([Vector2(0, 430), Vector2(2400, 430), Vector2(2400, 600), Vector2(0, 600)]), PackedColorArray([f1, f1, f2, f2]))
	for y in [465, 507, 549, 591]:
		ci.draw_line(Vector2(0, y), Vector2(2400, y), Color(MvInk.INK, 0.35), 2.0)
	MvInk.path(ci, "M0 430H2400")
	# Bedroom
	_window(ci, base, 330.0)
	if _morning:
		MvInk.box(ci, 104, 140, 170, 108, WOOD)
		MvInk.box(ci, 115, 151, 148, 86, PAPER)
		MvInk.fox(ci, base, 144, 192, 0.75, Color("#b4532f"))
		MvInk.fox(ci, base, 188, 190, 0.72)
		_doll(ci, 236, 230, 62)
	else:
		if chapter == "opening":
			_sisters_frame(ci, base, 130, 150)
		else:
			_frame(ci, base, 130, 150, 2 if _changed else 3)
	if chapter == "opening":
		# 동생 시점: 남는 것은 내 작은 침대, 없어지는 것은 언니의 큰 침대다.
		if not _changed:
			_bed(ci, 70, false, false)
		else:
			ci.draw_dashed_line(Vector2(70, 496), Vector2(320, 496), Color(CREAM, 0.55), 4.0, 10.0)
		_bed(ci, 600, true, false, true)
	else:
		_bed(ci, 70, false, false)
		if not _changed:
			_bed(ci, 600, true, scene == "explore")
		else:
			ci.draw_dashed_line(Vector2(600, 516), Vector2(770, 516), Color(MvInk.INK, 0.3), 3.0, 8.0)
	MvInk.box(ci, 420, 440, 90, 14, WOOD)
	if chapter != "opening" or not _changed:
		MvInk.box(ci, 432, 412, 26, 28, PAPER)
	if chapter == "opening" or not _changed:
		MvInk.box(ci, 472, 418, 22, 22, Color("#f0bf3c"))
	if scene in ["lit", "explore"]:
		var nb := base * Transform2D(-0.157, Vector2(545, 548))
		ci.draw_set_transform_matrix(nb)
		MvInk.box(ci, -50, -33, 104, 70, PAPER)
		MvInk.fox(ci, nb, -20, 0, 0.55)
		MvInk.fox(ci, nb, 23, 6, 0.38, Color("#e8a15c"))
		MvInk.path(ci, "M-25 24q26 10 52 0", MvInk.NONE, 3.0, Color("#8e3d45"))
		ci.draw_set_transform_matrix(base)
	# Corridor
	MvInk.box(ci, 880, 70, 34, 380, Color("#4f2f22"))
	if chapter == "opening":
		_sisters_frame(ci, base, 960, 160)
	else:
		_frame(ci, base, 960, 160, 1 if _changed else 2)
	MvInk.box(ci, 1120, 110, 190, 320, Color("#2a1a26"))
	var calm_hint := TuningStore.get_value("reduced_motion") > 0.5
	var wob_amp := (0.35 if calm_hint else 1.0) * _seek_wobble
	if not _changed:
		var cw := sin(_t * 26.0) * 7.0 * wob_amp if (scene == "seek" and step == 0 and _seek_hint >= 2 and wob_amp > 0.01) else 0.0
		var c_shear := sin(_t * 22.0) * 0.055 * wob_amp if (scene == "seek" and step == 0 and _seek_hint >= 2 and wob_amp > 0.01) else 0.0
		var c_wob := Transform2D(Vector2(1.0, 0.0), Vector2(c_shear, 1.0), Vector2(cw - c_shear * 108.0, 0.0))
		ci.draw_set_transform_matrix(base * _sway(108.0) * c_wob * Transform2D(0.0, Vector2(1.0 - _curtain * 0.8, 1.0), 0.0, Vector2(1110.0 + _curtain * 165.0, 0.0)))
		MvInk.path(ci, "M0 108q30 160 0 324h210q-26-170 0-324Z", Color("#8e3d45"))
		MvInk.path(ci, "M50 112q18 160 0 316M105 112q-18 160 0 316M160 112q18 160 0 316", MvInk.NONE, 3.0, Color(MvInk.INK, 0.5))
		ci.draw_set_transform_matrix(base)
	MvInk.path(ci, "M1096 108h238", MvInk.NONE, 10.0)
	var tw := sin(_t * 30.0) * 5.0 * wob_amp if (scene == "seek" and step == 1 and _seek_hint >= 2 and wob_amp > 0.01) else 0.0
	if absf(tw) > 0.01:
		ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(tw, 0.0)))
	MvInk.box(ci, 1420, 385, 220, 22, WOOD)
	MvInk.path(ci, "M1440 407v80M1620 407v80", MvInk.NONE, 13.0)
	var hang := 92.0 - _cloth * 78.0 + (sin(_t * 24.0) * 4.0 * wob_amp if (scene == "seek" and step == 1 and _seek_hint >= 2) else 0.0)
	var scal := 14.0 - _cloth * 8.0
	ci.draw_colored_polygon(_cloth_shape(hang, scal), Color("#e9ddc4"))
	var edge := _cloth_shape(hang, scal)
	edge.append(edge[0])
	ci.draw_polyline(edge, MvInk.INK, 3.0, true)
	if _cloth > 0.6:
		MvInk.oval(ci, 1585, 500, 20, 12, PAPER)
	if absf(tw) > 0.01:
		ci.draw_set_transform_matrix(base)
	# Far room
	MvInk.box(ci, 1700, 70, 34, 380, Color("#4f2f22"))
	_window(ci, base, 1820.0)
	MvInk.box(ci, 1760, 420, 130, 90, Color("#b98752"))
	MvInk.path(ci, "M1760 420l65 34l65-34M1825 454v56")
	var ww := sin(_t * 28.0) * 4.8 * wob_amp if (scene == "seek" and step == 2 and _seek_hint >= 2 and wob_amp > 0.01) else 0.0
	if absf(ww) > 0.01:
		ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(ww, 0.0)))
	MvInk.box(ci, 2080, 110, 250, 390, Color("#5b3324"))
	MvInk.box(ci, 2100, 130, 210, 350, Color("#140b10"))
	if _door > 0.5:
		_shoe(ci, base * Transform2D(0.0, Vector2(ww, 0.0)), 2180, 462)
	var dx := _door * 75.0
	var dy := _door * 26.0
	MvInk.path(ci, "M2100 130L%d %dV%dL2100 480Z" % [2205 - dx, 130 + dy, 480 - dy], WOOD)
	MvInk.path(ci, "M2310 130L%d %dV%dL2310 480Z" % [2205 + dx, 130 + dy, 480 - dy], WOOD)
	ci.draw_circle(Vector2(2190 - dx, 310), 7.0, Color("#e8c25a"))
	ci.draw_circle(Vector2(2220 + dx, 310), 7.0, Color("#e8c25a"))
	MvInk.path(ci, "M2070 110h270", MvInk.NONE, 12.0)
	if absf(ww) > 0.01:
		ci.draw_set_transform_matrix(base)
	if _sister_x >= 0.0 and scene in ["op_talk", "op_hide"]:
		var bob := 0.0 if TuningStore.get_value("reduced_motion") > 0.5 else 3.0 * sin(_t * 2.0)
		ci.draw_set_transform_matrix(base)
		ci.draw_texture_rect(SISTER, Rect2(_sister_x, 330.0 + bob, 200, 200), false)
	if scene == "follow":
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		var hop := absf(sin(_t * 11.0)) * 18.0 if _kid_x < 1920.0 and _kid_x - cam < 640.0 else 0.0
		_doll(ci, _kid_x - cam, 500.0 - hop, _kid_h)


func _cloth_shape(hang: float, scal: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(1412, 383), Vector2(1648, 383)])
	for i in 31:
		var u := i / 30.0
		pts.append(Vector2(lerpf(1642.0, 1418.0, u), 383.0 + hang + scal * sin(u * TAU * 2.5)))
	return pts


func _draw_item(ci: CanvasItem, it: Dictionary) -> void:
	var small := str(it.k).ends_with("S")
	var c := Color("#f0bf3c") if small else PAPER
	var s := 0.68 if small else 1.0
	ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(s, s), 0.0, it.pos))
	if str(it.k).begins_with("bowl"):
		MvInk.path(ci, "M-40-6q4 34 40 34t40-34Z", c)
		MvInk.oval(ci, 0, -6, 40, 9, Color("#d9c7a5"))
	elif str(it.k).begins_with("cup"):
		MvInk.box(ci, -18, -24, 36, 46, c)
		MvInk.path(ci, "M18-12q22 2 0 24")
	else:
		MvInk.path(ci, "M0-4v34", MvInk.NONE, 9.0)
		MvInk.oval(ci, 0, -22, 13, 18, c)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_world() -> void:
	var ci := _world
	if _world_scrolls():
		_draw_house(ci)
		return
	match scene:
		"table":
			_paper_wall(ci, 1000, 600)
			MvInk.box(ci, 230, 120, 140, 170, Color("#6b3d2b"))
			MvInk.box(ci, 660 + _chair_out * 40, 170 - _chair_out * 10, 100, 130, Color("#8a5538"))
			ci.draw_rect(Rect2(0, 455, 1000, 145), Color("#3f251c"))
			MvInk.path(ci, "M160 380v80M840 380v80", MvInk.NONE, 20.0)
			MvInk.box(ci, 120, 270, 760, 110, Color("#8a5538"))
			MvInk.oval(ci, 300, 322, 70, 26, Color(0, 0, 0, 0.12), 0.0)
		"draw":
			_paper_wall(ci, 1000, 600)
			MvInk.box(ci, 140, 40, 720, 500, WOOD)
			MvInk.box(ci, 172, 72, 656, 436, PAPER)
			MvInk.fox(ci, Transform2D.IDENTITY, 300, 300, 3.2, Color("#b4532f"))
			MvInk.fox(ci, Transform2D.IDENTITY, 470, 290, 3.0)
			if _awake:
				_doll(ci, _kid_pos.x, _kid_pos.y, _kid_h)
			else:
				for s in strokes:
					if s.size() > 1:
						ci.draw_polyline(s, Color("#b5532c"), 8.0, true)
		"stars":
			ci.draw_rect(Rect2(0, 0, 1000, 600), Color("#151c3d"))
			var line := PackedVector2Array()
			for i in 5:
				line.append(_star_pos(i))
			ci.draw_polyline(line, Color(1, 1, 1, 0.12), 2.0)
			var ready_to_play := (not _listening) and (not busy)
			for i in 5:
				var on := i == _lit_star
				if on:
					ci.draw_circle(_star_pos(i), 56.0, Color(1.0, 0.84, 0.42, 0.3))
				elif ready_to_play:
					var rp := 0.22 + 0.14 * sin(_t * 3.4 + i)
					ci.draw_arc(_star_pos(i), 34.0, 0.0, TAU, 24, Color(1.0, 0.92, 0.65, rp), 2.2, true)
				var mcol := Color("#fff3b0") if on else (Color("#dce2ff") if ready_to_play else Color("#8f9ac8"))
				MvMoon.draw(ci, _star_pos(i), 34.0 if on else 26.0, i, mcol)
			_doll(ci, 890, 580, 120)
		"hide":
			_paper_wall(ci, 1000, 600)
			_bed(ci, 360, false, false)
			var y := 600.0 - cover * 640.0
			MvInk.path(ci, "M-20 %dq260-70 520 0t520 0V660H-20Z" % [y - 30], Color("#5f7f93"), 4.0)


func _draw_top() -> void:
	var ci := _top
	if _eye != Vector2.INF:
		var ry := 0.5 if fmod(_t, 3.1) < 0.15 else 4.5
		for dx: float in [0.0, 24.0]:
			MvInk.oval(ci, _eye.x + dx, _eye.y, 5.0, ry, Color("#ffd66b"), 0.0)
	if scene == "seek" and _seek_hint >= 1 and _hint_eye_t > 0.0:
		var he := _hint_eye_pos()
		if he != Vector2.INF:
			var ea := clampf(minf((3.2 - _hint_eye_t) / 0.25, _hint_eye_t / 0.45), 0.0, 1.0)
			var hry := 0.6 if fmod(_t * 1.4, 1.6) < 0.16 else 4.8
			for edx: float in [0.0, 24.0]:
				ci.draw_circle(Vector2(he.x + edx, he.y), 9.0, Color(1.0, 0.84, 0.42, 0.18 * ea))
				MvInk.oval(ci, he.x + edx, he.y, 5.2, hry, Color(1.0, 0.84, 0.42, 0.95 * ea), 0.0)
	match scene:
		"op_hidden":
			var glow := 0.10 + 0.03 * sin(_t * 1.6)
			ci.draw_rect(Rect2(488, 60, 24, 420), Color(1.0, 0.78, 0.45, glow * 0.6))
			ci.draw_rect(Rect2(496, 60, 8, 420), Color(1.0, 0.86, 0.6, glow * 2.2))
		"match":
			# Striker strip on matchbox
			ci.draw_rect(Rect2(354, 366, 292, 28), Color("#4c3938"))
			ci.draw_rect(Rect2(354, 366, 292, 28), Color("#26181a"), false, 2.0)
			for i in 30:
				ci.draw_circle(Vector2(372 + i * 9, 372 + (i * 7) % 17), 2.0, Color("#8d7a70"))
			var u := fmod(_t, 2.2) / 2.2
			var mx := _mouse.x if (not _drag.is_empty() and str(_drag.kind) == "match") else lerpf(384.0, 616.0, u)
			var ma := 1.0 if (not _drag.is_empty() and str(_drag.kind) == "match") else clampf(1.15 - u * 0.65, 0.28, 1.0)
			# Wooden matchstick tilted diagonally with red tip touching striker strip
			ci.draw_line(Vector2(mx, 380), Vector2(mx - 62.0, 312.0), Color(0.86, 0.71, 0.48, ma), 7.0)
			ci.draw_circle(Vector2(mx, 380), 8.5, Color(0.82, 0.24, 0.22, ma))
			ci.draw_circle(Vector2(mx + 4.0, 378.0), 4.0, Color(1.0, 0.78, 0.44, 0.6 * ma))
		"explore":
			var k := 0.7 + 0.5 * absf(sin(_t * 2.2))
			var c := Vector2(575.0 - cam, 516.0)
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(c + Vector2.from_angle(i * PI / 4.0 - PI / 2.0) * (16.0 if i % 2 == 0 else 5.0) * k)
			ci.draw_colored_polygon(pts, Color("#ffe6a0"))
		"table":
			for it: Dictionary in items:
				_draw_item(ci, it)
		"draw":
			if not busy:
				if not strokes.is_empty():
					MvInk.box(ci, 465, 525, 170, 58, Color("#dfd1b6"))
					_text(ci, I18n.t("night.redraw"), 550, 564, 24, MvInk.INK)
				if _ink_len() > 220.0:
					MvInk.box(ci, 650, 525, 200, 58, PAPER)
					_text(ci, I18n.t("night.done"), 750, 565, 28, MvInk.INK)
		"stars":
			for i in 5:
				var c := Vector2(420 + i * 40, 540)
				if i < star_i:
					ci.draw_circle(c, 9.0, Color("#ffd66b"))
				ci.draw_arc(c, 9.0, 0.0, TAU, 20, Color("#cfd6ff"), 2.0, true)
			var can_replay := (not _listening) and (not busy)
			MvInk.box(ci, 40, 515, 210, 54, Color("#2c3566") if can_replay else Color("#1c2240"))
			_text(ci, I18n.t("night.replay"), 145, 551, 26, CREAM if can_replay else Color(0.65, 0.68, 0.82, 0.55))
		"hide":
			if cover < 0.3:
				var y := 600.0 - cover * 640.0
				MvInk.path(ci, "M500 %dv-70m-24 24l24-24l24 24" % [y - 60], MvInk.NONE, 7.0, Color(CREAM, 0.8))
		"done":
			MvInk.box(ci, 330, 40, 340, 90, PAPER)
	if _in_house():
		for d: float in [-1.0, 1.0]:
			var c := Vector2(500.0 + d * 454.0, 330.0)
			ci.draw_circle(c, 36.0, Color(0, 0, 0, 0.4))
			ci.draw_polyline(PackedVector2Array([c + Vector2(-9 * d, -20), c + Vector2(13 * d, 0), c + Vector2(-9 * d, 20)]), CREAM, 6.0, true)
	for b: Dictionary in _big:
		_text(ci, b.text, b.x, b.y, b.sz, b.col)
	if _count_idle >= 3.0 and ((scene == "count" and not busy and _count < 9) or (scene == "count2" and waiting_nine and not busy)):
		var ca := clampf((_count_idle - 3.0) / 0.45, 0.0, 0.78) * (0.85 + 0.15 * sin(_t * 2.8))
		_text(ci, I18n.t("night.tap_to_count"), 500.0, 540.0, 20, Color("#b9a590", ca))
	for arr: Array in [_marks, _says]:
		for s: Dictionary in arr:
			var u: float = s.t / s.dur
			var a := clampf(minf(u / 0.2, (1.0 - u) / 0.25), 0.0, 1.0)
			var on_floor: bool = s.get("floor", false)
			var lift := 0.0 if on_floor else 24.0 * maxf(0.0, u - 0.75) * 4.0
			# 밝은 바닥이나 물건 위에서도 읽히게 말 뒤에 어두운 띠를 깐다
			if not on_floor and _in_house():
				var half := STYLE.MEDIUM.get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s.sz).x * 0.5 + 18.0
				var band := StyleBoxFlat.new()
				band.bg_color = Color(0.05, 0.03, 0.09, 0.62 * a)
				band.set_corner_radius_all(14)
				band.draw(ci.get_canvas_item(), Rect2(s.x - half, s.y - lift - s.sz * 1.02, half * 2.0, s.sz * 1.46))
			_text(ci, s.text, s.x - (cam if on_floor else 0.0), s.y - lift, s.sz, Color(s.col, a))
