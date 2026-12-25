extends RefCounted
class_name MvMoon
## Five moon phases shared by the forgotten letters and the forest bells.
## 0 = new, 1 = crescent, 2 = half, 3 = gibbous, 4 = full. Shape and pitch are the only link
## between the two; the game never states it in words.

const PITCH := [523.25, 587.33, 659.25, 783.99, 880.0]
const TERMINATOR := [1.0, 0.55, 0.0, -0.55, -1.0]

static var _tones: Dictionary = {}


static func draw(ci: CanvasItem, c: Vector2, r: float, phase: int, glow: Color) -> void:
	ci.draw_circle(c, r, Color(0.08, 0.06, 0.14, 0.92))
	if phase >= 4:
		ci.draw_circle(c, r, glow)
	elif phase > 0:
		var k: float = TERMINATOR[phase]
		var pts := PackedVector2Array()
		for i in 17:
			var a := -PI * 0.5 + PI * float(i) / 16.0
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		for i in range(15, 0, -1):
			var a := -PI * 0.5 + PI * float(i) / 16.0
			pts.append(c + Vector2(cos(a) * k, sin(a)) * r)
		ci.draw_colored_polygon(pts, glow)
	ci.draw_arc(c, r, 0.0, TAU, 28, Color(glow.r, glow.g, glow.b, 0.9), 1.6, true)


static func tone(phase: int) -> AudioStreamWAV:
	if _tones.has(phase):
		return _tones[phase]
	var rate := 22050
	var n := int(rate * 1.5)
	var data := PackedByteArray()
	data.resize(n * 2)
	var f: float = PITCH[phase]
	for i in n:
		var t := float(i) / rate
		var s := sin(TAU * f * t) * exp(-t * 3.2) + 0.32 * sin(TAU * f * 2.76 * t) * exp(-t * 6.5)
		data.encode_s16(i * 2, int(clampf(s * 0.42 * minf(1.0, t * 220.0), -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	_tones[phase] = w
	return w
