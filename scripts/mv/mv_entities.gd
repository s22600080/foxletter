extends Node2D
class_name MvEntities
## Manages room enemies (ghost, doll, imp, crow), 3 bosses (teacup_lady, pendulum_knight, witch),
## projectiles (including deflectable teacups), checkpoints, movement echoes, singing letters,
## forest bells, mini-chime bells, the moon gate, knowledge shortcut doors (dark / mirror / chime),
## torn storybook pages, boss rule props (chandelier, clockwork pillars), ghost NPCs, and the sister.

signal checkpoint_touched(pos: Vector2)
signal letter_heard(letter_id: String, first_time: bool)
signal song_finished(in_the_dark: bool)
## 다섯 번을 쳤는데 노래가 되지 않았다
signal song_missed
## 방금 틀린 노래에서 앞에서부터 맞은 종의 수
var missed_right := 0
signal gate_entered
signal shortcut_entered(target_room: String, target_pos: Vector2, shortcut_id: String)
signal chime_opened(shortcut_id: String)
signal mirror_opened(shortcut_id: String)
signal page_found(page_id: String, first_time: bool)
signal page_open_requested(page_id: String)
signal boss_rule_triggered(rule_key: String)
signal npc_prompt_changed(text: String)
signal npc_interacted(dialog_key: String)
signal boss_started(boss_id: String, boss_name: String, max_hp: int)
signal boss_hp_changed(current_hp: int, max_hp: int)
signal boss_defeated(boss_id: String)
signal sister_reached
signal shake_requested(strength: float)

const T := MvCatalog.TILE

const TEX := {
	"ghost_0": preload("res://assets/fox/enemies/ghost_0.png"),
	"ghost_1": preload("res://assets/fox/enemies/ghost_1.png"),
	"doll_0": preload("res://assets/fox/enemies/doll_0.png"),
	"doll_1": preload("res://assets/fox/enemies/doll_1.png"),
	"imp_0": preload("res://assets/fox/enemies/imp_0.png"),
	"imp_1": preload("res://assets/fox/enemies/imp_1.png"),
	"crow_0": preload("res://assets/fox/enemies/crow_0.png"),
	"crow_1": preload("res://assets/fox/enemies/crow_1.png"),
	"teacup_lady_0": preload("res://assets/fox/bosses/teacup_lady_0.png"),
	"teacup_lady_1": preload("res://assets/fox/bosses/teacup_lady_1.png"),
	"pendulum_knight_0": preload("res://assets/fox/bosses/pendulum_knight_0.png"),
	"pendulum_knight_1": preload("res://assets/fox/bosses/pendulum_knight_1.png"),
	"witch_0": preload("res://assets/fox/bosses/witch_0.png"),
	"witch_1": preload("res://assets/fox/bosses/witch_1.png"),
	"teacup_proj": preload("res://assets/fox/projectiles/teacup_0.png"),
	"ghost_npc": preload("res://assets/fox/story/ghost_npc.png"),
	"sister": preload("res://assets/fox/story/sister.png"),
	"letter": preload("res://assets/fox/items/letter.png"),
	"candle_0": preload("res://assets/fox/ui/candle_checkpoint_0.png"),
	"candle_1": preload("res://assets/fox/ui/candle_checkpoint_1.png"),
}

var enemies: Array[Dictionary] = []
var boss: Dictionary = {}
var projectiles: Array[Dictionary] = []
var letters: Array[Dictionary] = []
var bells: Array[Dictionary] = []
var mini_bells: Array[Dictionary] = []
var gate: Dictionary = {}
var secret_doors: Array[Dictionary] = []
var mirror_doors: Array[Dictionary] = []
var chime_doors: Array[Dictionary] = []
var pages: Array[Dictionary] = []
var chandelier: Dictionary = {}
var knight_pillars: Array[Dictionary] = []
var echoes: Array[MvEcho] = []
var checkpoints: Array[Dictionary] = []
var npcs: Array[Dictionary] = []
var sister_obj: Dictionary = {}
var bursts: Array[Dictionary] = []
var ripples: Array[Dictionary] = []

var _candle_lit := true
var _time := 0.0
var _room_id := ""
var _back_draw: Node2D
var _fx_draw: Node2D
var _active_prompt_text := ""
var _active_interact: Dictionary = {}
var _rung: Array[int] = []
var _tries := 0
var _mini_rung: Array[int] = []
var _last_lit_pos := Vector2(960.0, 1008.0)
var _tone: AudioStreamPlayer


func clear_all() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	enemies.clear()
	boss.clear()
	projectiles.clear()
	letters.clear()
	bells.clear()
	mini_bells.clear()
	gate.clear()
	secret_doors.clear()
	mirror_doors.clear()
	chime_doors.clear()
	pages.clear()
	chandelier.clear()
	knight_pillars.clear()
	echoes.clear()
	_rung.clear()
	_tries = 0
	_mini_rung.clear()
	checkpoints.clear()
	npcs.clear()
	sister_obj.clear()
	bursts.clear()
	ripples.clear()
	_active_prompt_text = ""
	_active_interact.clear()


func spawn_room(room_id: String, data: Dictionary, candle_lit: bool) -> void:
	clear_all()
	_room_id = room_id
	_candle_lit = candle_lit
	TuningStore.apply_boundary("NEXT_STAGE")

	# Background interactive layer behind player (z_index = 2 < player z_index = 4)
	_back_draw = Node2D.new()
	_back_draw.z_index = 2
	_back_draw.draw.connect(_draw_back)
	add_child(_back_draw)

	# Foreground effects layer in front of player (z_index = 6)
	_fx_draw = Node2D.new()
	_fx_draw.z_index = 6
	_fx_draw.draw.connect(_draw_fx)
	add_child(_fx_draw)

	_tone = AudioStreamPlayer.new()
	_tone.bus = &"GameSFX"
	_tone.volume_db = -9.0
	_tone.max_polyphony = 4
	add_child(_tone)

	var base_spd := TuningStore.get_value("enemy_speed")
	var boss_scale := TuningStore.get_value("boss_hp_scale")

	for e: Variant in data.get("entities", []):
		if not e is Dictionary:
			continue
		var kind := str(e.get("t", ""))
		var pos := MvCatalog.tile_to_world(float(e.get("tx", 10.0)), float(e.get("ty", 21.0)))
		match kind:
			"checkpoint":
				_spawn_checkpoint(pos)
			"echo":
				_spawn_echo(str(e.get("id", "")), pos)
			"letter":
				_spawn_letter(str(e.get("id", "")), pos)
			"bell":
				bells.append({"pos": pos, "phase": int(e.get("phase", 0)), "swing": 0.0, "glow": 0.0})
			"mini_bell":
				mini_bells.append({"pos": pos, "phase": int(e.get("phase", 0)), "swing": 0.0, "glow": 0.0})
			"moon_gate":
				gate = {"pos": pos, "open": 0.0, "used": false}
			"secret_door":
				var sp_a: Variant = e.get("spawn", [4.0, 21.0])
				secret_doors.append({
					"id": str(e.get("id", "")),
					"pos": pos,
					"to": str(e.get("to", "")),
					"spawn": MvCatalog.tile_to_world(float(sp_a[0]), float(sp_a[1])),
					"glow": 0.0,
				})
			"mirror_door":
				var sp_m: Variant = e.get("spawn", [4.0, 21.0])
				mirror_doors.append({
					"id": str(e.get("id", "")),
					"pos": pos,
					"to": str(e.get("to", "")),
					"spawn": MvCatalog.tile_to_world(float(sp_m[0]), float(sp_m[1])),
					"eye_close": 0.0,
					"open": 0.0,
					"announced": false,
				})
			"chime_door":
				var sp_c: Variant = e.get("spawn", [4.0, 21.0])
				var seq_arr: Array[int] = []
				for v: Variant in e.get("seq", [2, 4]):
					seq_arr.append(int(v))
				chime_doors.append({
					"id": str(e.get("id", "")),
					"pos": pos,
					"to": str(e.get("to", "")),
					"spawn": MvCatalog.tile_to_world(float(sp_c[0]), float(sp_c[1])),
					"seq": seq_arr,
					"open": 0.0,
				})
			"page":
				pages.append({
					"id": str(e.get("id", "")),
					"pos": pos + Vector2(0.0, -34.0),
					"base_y": pos.y - 34.0,
					"near": false,
				})
			"chandelier":
				if not Progress.is_boss_defeated("teacup_lady"):
					chandelier = {"pos": pos, "dropped": false, "fall_y": pos.y, "sway": 0.0}
			"knight_pillar":
				knight_pillars.append({"pos": pos, "hits": 0, "cooldown": 0.0})
			"ghost_npc":
				_spawn_npc(pos, str(e.get("dialog", "")))
			"sister":
				_spawn_sister(pos)
			"ghost", "doll", "imp", "crow":
				_spawn_enemy(kind, pos, base_spd)
			"boss":
				var bid := str(e.get("id", ""))
				var echo_id := str(e.get("echo", ""))
				if not Progress.is_boss_defeated(bid):
					_spawn_boss(bid, pos, echo_id, boss_scale)
				elif not echo_id.is_empty():
					_spawn_echo(echo_id, Vector2(960.0, 21.0 * T))

	set_candle_lit(candle_lit)


func set_candle_lit(lit: bool) -> void:
	_candle_lit = lit
	for echo: MvEcho in echoes:
		echo.lit = lit
	for en: Dictionary in enemies:
		if en.kind == "ghost" and is_instance_valid(en.sprite):
			en.sprite.modulate = Color(0.75, 0.85, 1.0, 0.22) if lit else Color(0.95, 0.98, 1.0, 0.98)


func _make_sprite(tex: Texture2D, scale_val: float, base_y_px: float, canvas_h: float, z: int = 1) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.scale = Vector2(scale_val, scale_val)
	sp.position = Vector2(0.0, -(base_y_px - canvas_h * 0.5) * scale_val)
	sp.z_index = z
	return sp


func _spawn_checkpoint(pos: Vector2) -> void:
	var lit_here := Progress.checkpoint_room == _room_id
	var holder := Node2D.new()
	holder.position = pos
	var sp := _make_sprite(TEX["candle_1"] if lit_here else TEX["candle_0"], 0.45, 248.0, 256.0, 0)
	holder.add_child(sp)
	add_child(holder)
	checkpoints.append({"node": holder, "sprite": sp, "pos": pos, "lit": lit_here, "cooldown": 0.0})


func _spawn_echo(kind: String, pos: Vector2) -> void:
	var echo := MvEcho.new()
	echo.kind = kind
	echo.lit = _candle_lit
	echo.position = pos
	echo.z_index = 1
	add_child(echo)
	echoes.append(echo)


## Letters stay where they are and sing whenever the fox comes close.
func _spawn_letter(id: String, pos: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = pos + Vector2(0.0, -44.0)
	var sp := Sprite2D.new()
	sp.texture = TEX["letter"]
	sp.scale = Vector2(0.56, 0.56)
	sp.z_index = 3
	holder.add_child(sp)
	var lbl := Label.new()
	lbl.text = Progress.glyph_for(id)
	lbl.add_theme_font_override("font", preload("res://assets/template/fonts/ui_bold.tres"))
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", Color("#ffeab8"))
	lbl.add_theme_color_override("font_outline_color", Color("#2a162e"))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.position = Vector2(-12.0, -64.0)
	holder.add_child(lbl)
	var moon := Node2D.new()
	moon.position = Vector2(0.0, -84.0)
	var phase := Progress.letter_phase(id)
	moon.draw.connect(func(): MvMoon.draw(moon, Vector2.ZERO, 14.0, phase, Color("#fff0c4")))
	holder.add_child(moon)
	add_child(holder)
	letters.append({"id": id, "node": holder, "base_y": holder.position.y, "phase": phase, "near": false})


func _spawn_npc(pos: Vector2, dialog_key: String) -> void:
	var holder := Node2D.new()
	holder.position = pos
	var sp := _make_sprite(TEX["ghost_npc"], 0.44, 246.0, 256.0, 0)
	sp.modulate = Color(0.66, 0.70, 0.88, 0.66)
	var glow := Node2D.new()
	glow.draw.connect(func():
		for i in 7:
			glow.draw_circle(Vector2(0.0, -46.0), 74.0 - i * 9.0, Color(0.55, 0.68, 1.0, 0.030)))
	holder.add_child(glow)
	holder.add_child(sp)
	add_child(holder)
	npcs.append({"node": holder, "sprite": sp, "pos": pos, "dialog": dialog_key, "base_y": pos.y})


func _spawn_sister(pos: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = pos
	var sp := _make_sprite(TEX["sister"], 0.48, 246.0, 256.0, 2)
	holder.add_child(sp)
	holder.visible = Progress.is_boss_defeated("witch") or Progress.lullaby_sung
	add_child(holder)
	sister_obj = {"node": holder, "sprite": sp, "pos": pos, "triggered": false}


func _spawn_enemy(kind: String, pos: Vector2, base_spd: float) -> void:
	var holder := Node2D.new()
	holder.position = pos
	var sc := 0.44 if kind != "crow" else 0.42
	var sp := _make_sprite(TEX[kind + "_0"], sc, 184.0, 192.0, 2)
	holder.add_child(sp)
	add_child(holder)
	# Light, crisp Metroidbrainia action: every regular enemy falls in 2 clean strikes.
	var hp := 2
	var speed := base_spd * (1.12 if kind == "doll" else (0.95 if kind == "ghost" else 1.20))
	enemies.append({
		"kind": kind,
		"node": holder,
		"sprite": sp,
		"pos": pos,
		"home": pos,
		"vel": Vector2(speed, 0.0),
		"hp": hp,
		"speed": speed,
		"dir": -1,
		"flash": 0.0,
		"phase": randf() * TAU,
		"alive": true,
	})


func _spawn_boss(bid: String, pos: Vector2, echo_id: String, hp_scale: float) -> void:
	var holder := Node2D.new()
	holder.position = pos
	var sp := _make_sprite(TEX[bid + "_0"], 0.56, 372.0, 384.0, 3)
	holder.add_child(sp)
	add_child(holder)
	# Lighter boss HP so standard combat is brisk while rule solutions finish even faster.
	var base_hp := 10 if bid == "teacup_lady" else (12 if bid == "pendulum_knight" else 16)
	var max_hp := maxi(5, roundi(base_hp * hp_scale))
	boss = {
		"id": bid,
		"name": I18n.t("boss." + bid),
		"echo": echo_id,
		"asleep": bid == "witch" and Progress.lullaby_sung,
		"node": holder,
		"sprite": sp,
		"pos": pos,
		"vel": Vector2.ZERO,
		"hp": max_hp,
		"max_hp": max_hp,
		"started": false,
		"alive": true,
		"flash": 0.0,
		"state": "idle",
		"timer": 1.0,
		"facing": -1,
	}


func on_player_attack(hit_rect: Rect2, facing: int) -> void:
	_try_ring(hit_rect, facing)
	_try_ring_mini(hit_rect, facing)
	_try_reflect_teacups(hit_rect)
	_try_drop_chandelier(hit_rect)

	# Damage regular enemies
	for en: Dictionary in enemies:
		if not en.alive:
			continue
		if en.kind == "ghost" and _candle_lit:
			continue
		var ebox := Rect2(en.pos.x - 32.0, en.pos.y - 72.0, 64.0, 72.0)
		if hit_rect.intersects(ebox):
			en.hp -= 1
			en.flash = 0.16
			en.pos.x += facing * 26.0
			GameAudio.play(&"hit")
			_add_burst(en.pos + Vector2(0, -36), Color("#ffe4b5"), 10)
			if en.hp <= 0:
				en.alive = false
				en.node.queue_free()
				_add_burst(en.pos + Vector2(0, -36), Color("#d896ff"), 18)

	# Damage boss (2x while witch is searching or knight is stunned)
	if not boss.is_empty() and boss.alive and boss.started:
		var bbox := Rect2(boss.pos.x - 68.0, boss.pos.y - 168.0, 136.0, 168.0)
		if hit_rect.intersects(bbox):
			var dmg := 2 if str(boss.state) in ["stunned", "searching"] else 1
			boss.hp = maxi(0, boss.hp - dmg)
			boss.flash = 0.16
			GameAudio.play(&"hit")
			_add_burst(boss.pos + Vector2(0, -86), Color("#ffd79e"), 14 if dmg == 1 else 22)
			boss_hp_changed.emit(boss.hp, boss.max_hp)
			if boss.hp <= 0:
				_kill_boss()


func _try_reflect_teacups(hit_rect: Rect2) -> void:
	if boss.is_empty() or not boss.alive or boss.id != "teacup_lady":
		return
	for pr: Dictionary in projectiles:
		if pr.kind != "teacup" or pr.reflected:
			continue
		var box := Rect2(pr.pos - Vector2(26, 26), Vector2(52, 52))
		if hit_rect.intersects(box):
			pr.reflected = true
			pr.life = 2.5
			var aim: Vector2 = ((boss.pos as Vector2) + Vector2(0, -88) - (pr.pos as Vector2)).normalized()
			pr.vel = aim * 640.0
			pr.spin = -16.0
			pr.sprite.modulate = Color(1.5, 1.32, 0.72, 1.0)
			GameAudio.play(&"hit")
			_add_burst(pr.pos, Color("#fff2b8"), 12)
			_add_ripple(pr.pos, Color("#ffe89e"), 42.0)


func _try_drop_chandelier(hit_rect: Rect2) -> void:
	if chandelier.is_empty() or chandelier.dropped or _candle_lit:
		return
	if boss.is_empty() or not boss.alive or boss.id != "teacup_lady":
		return
	var cbox := Rect2(chandelier.pos.x - 48.0, chandelier.pos.y - 78.0, 96.0, 108.0)
	if hit_rect.intersects(cbox):
		chandelier.dropped = true
		chandelier.fall_y = chandelier.pos.y
		boss.started = true
		GameAudio.play(&"land_boss")
		shake_requested.emit(14.0)
		_add_burst(chandelier.pos, Color("#ffe9a6"), 32)
		_add_burst(boss.pos + Vector2(0, -80), Color("#ffe9a6"), 28)
		_add_ripple(chandelier.pos, Color("#b8e4ff"), 90.0)
		boss.hp = 0
		boss_hp_changed.emit(0, boss.max_hp)
		boss_rule_triggered.emit("boss.rule.chandelier")
		_kill_boss()


func _kill_boss() -> void:
	if boss.is_empty() or not boss.alive:
		return
	boss.alive = false
	var drop := Vector2(clampf(boss.pos.x, 380.0, 1540.0), 21.0 * T)
	_add_burst(boss.pos + Vector2(0, -80), Color("#ffeab8"), 34)
	shake_requested.emit(12.0)
	GameAudio.play(&"seal")
	Progress.mark_boss_defeated(boss.id)
	if not str(boss.echo).is_empty():
		_spawn_echo(boss.echo, drop)
	if boss.id == "witch" and not sister_obj.is_empty() and is_instance_valid(sister_obj.node):
		sister_obj.node.visible = true
		_add_burst(sister_obj.pos + Vector2(0, -60), Color("#d9d0ff"), 28)
	if is_instance_valid(boss.node):
		boss.node.queue_free()
	boss_defeated.emit(boss.id)


## Only the nearest forest bell inside the swing rings.
func _try_ring(hit_rect: Rect2, facing: int) -> void:
	var best: Dictionary = {}
	var best_d := INF
	var from_x := hit_rect.position.x if facing > 0 else hit_rect.end.x
	for b: Dictionary in bells:
		var box := Rect2(b.pos.x - 20.0, b.pos.y - 26.0, 40.0, 52.0)
		var d := absf(b.pos.x - from_x)
		if hit_rect.intersects(box) and d < best_d:
			best = b
			best_d = d
	if best.is_empty():
		return
	best.swing = 1.0
	best.glow = 1.0
	_sing(best.phase)
	var col := Color("#ffe8a6") if _candle_lit else Color("#a9dcff")
	_add_burst(best.pos, col, 8)
	_add_ripple(best.pos, col, 64.0)
	var song := Progress.song_phases()
	_rung.append(int(best.phase))
	while _rung.size() > song.size():
		_rung.pop_front()
	_tries += 1
	if _rung != song and _tries % song.size() == 0 and not Progress.lullaby_sung:
		var right := 0
		while right < song.size() and _rung[right] == song[right]:
			right += 1
		missed_right = right
		song_missed.emit()
	if _rung == song:
		_rung.clear()
		_tries = 0
		if not _candle_lit and not Progress.lullaby_sung:
			Progress.lullaby_sung = true
			shake_requested.emit(6.0)
		song_finished.emit(not _candle_lit)


## Mini attic/tower chimes opening short bidirectional Metroidbrainia shortcuts.
func _try_ring_mini(hit_rect: Rect2, facing: int) -> void:
	var best: Dictionary = {}
	var best_d := INF
	var from_x := hit_rect.position.x if facing > 0 else hit_rect.end.x
	for b: Dictionary in mini_bells:
		var box := Rect2(b.pos.x - 22.0, b.pos.y - 28.0, 44.0, 56.0)
		var d := absf(b.pos.x - from_x)
		if hit_rect.intersects(box) and d < best_d:
			best = b
			best_d = d
	if best.is_empty():
		return
	best.swing = 1.0
	best.glow = 1.0
	_sing(best.phase)
	var col := Color("#ffe8a6") if _candle_lit else Color("#a9dcff")
	_add_burst(best.pos, col, 8)
	_add_ripple(best.pos, col, 52.0)
	_mini_rung.append(int(best.phase))
	while _mini_rung.size() > 4:
		_mini_rung.pop_front()
	for cd: Dictionary in chime_doors:
		var seq: Array[int] = cd.seq
		if _mini_rung.size() >= seq.size():
			var tail := _mini_rung.slice(_mini_rung.size() - seq.size())
			if tail == seq:
				_mini_rung.clear()
				if _candle_lit:
					song_finished.emit(false)
				elif cd.open < 1.0:
					cd.open = 1.0
					GameAudio.play(&"seal")
					shake_requested.emit(4.5)
					_add_burst(cd.pos + Vector2(0, -48), Color("#bfe6ff"), 24)
					chime_opened.emit(cd.id)


func _sing(phase: int) -> void:
	if is_instance_valid(_tone):
		_tone.stream = MvMoon.tone(phase)
		_tone.play()


func try_interact() -> bool:
	if _active_interact.is_empty():
		return false
	match str(_active_interact.kind):
		"door":
			shortcut_entered.emit(str(_active_interact.to), _active_interact.spawn as Vector2, str(_active_interact.id))
			return true
		"page":
			page_open_requested.emit(str(_active_interact.id))
			return true
		"npc":
			npc_interacted.emit(str(_active_interact.dialog))
			return true
		"candle":
			GameAudio.play(&"checkpoint")
			_add_burst((_active_interact.pos as Vector2) + Vector2(0, -68), Color("#ffcf78"), 10)
			checkpoint_touched.emit(_active_interact.pos)
			return true
	return false


func step(delta: float, player: MvPlayer) -> void:
	_time += delta
	var ppos := player.global_position
	var hiding := player.is_hiding()

	# 1. Checkpoints
	for cp: Dictionary in checkpoints:
		cp.cooldown = maxf(0.0, cp.cooldown - delta)
		if ppos.distance_to(cp.pos) < 62.0 and cp.cooldown <= 0.0:
			var first_light: bool = (not bool(cp.lit)) or Progress.checkpoint_room != _room_id
			cp.lit = true
			cp.cooldown = 3.0
			cp.sprite.texture = TEX["candle_1"]
			Progress.set_checkpoint(_room_id, cp.pos)
			player.heal_full()
			if first_light:
				GameAudio.play(&"checkpoint")
				_add_burst(cp.pos + Vector2(0, -68), Color("#ffcf78"), 16)
				checkpoint_touched.emit(cp.pos)

	# 2. Singing letters, bells, moon gate, torn pages, chandelier, pillars
	for lt: Dictionary in letters:
		lt.node.position.y = lt.base_y + sin(_time * 3.4) * 8.0
		var near: bool = ppos.distance_to(lt.node.position + Vector2(0, 32)) < 62.0
		if near and not lt.near:
			var first := Progress.hear_letter(lt.id)
			_sing(lt.phase)
			_add_burst(lt.node.position, Color("#ffe8a6"), 22 if first else 8)
			letter_heard.emit(lt.id, first)
		lt.near = near

	for pg: Dictionary in pages:
		pg.pos.y = pg.base_y + sin(_time * 2.8 + pg.pos.x * 0.01) * 6.0
		var near: bool = ppos.distance_to(pg.pos + Vector2(0, 26)) < 64.0
		if near and not pg.near:
			var first := Progress.collect_page(pg.id)
			if first:
				GameAudio.play(&"checkpoint")
				_add_burst(pg.pos, Color("#ffe8b0"), 20)
			page_found.emit(pg.id, first)
		pg.near = near

	for b: Dictionary in bells:
		b.swing = maxf(0.0, b.swing - delta * 0.8)
		b.glow = maxf(0.0, b.glow - delta * 0.4)
	for b: Dictionary in mini_bells:
		b.swing = maxf(0.0, b.swing - delta * 0.85)
		b.glow = maxf(0.0, b.glow - delta * 0.75)

	if not chandelier.is_empty():
		chandelier.sway = sin(_time * 2.1) * 0.08
		if chandelier.dropped and chandelier.fall_y < 21.0 * T:
			chandelier.fall_y = minf(21.0 * T, chandelier.fall_y + 920.0 * delta)

	for pil: Dictionary in knight_pillars:
		pil.cooldown = maxf(0.0, pil.cooldown - delta)

	if not gate.is_empty():
		gate.open = move_toward(gate.open, 1.0 if Progress.lullaby_sung else 0.0, delta * 0.8)
		if gate.open >= 1.0 and not gate.used and ppos.distance_to(gate.pos) < 46.0:
			gate.used = true
			Progress.mark_shortcut("moon_gate")
			gate_entered.emit()

	if _candle_lit:
		_last_lit_pos = ppos

	# 2b. Knowledge shortcut doors (Dark Secret Doors, Hide-and-Seek Mirrors, Mini-Chime Doors)
	var next_interact: Dictionary = {}
	var next_prompt := ""

	for sd: Dictionary in secret_doors:
		sd.glow = move_toward(sd.glow, 0.0 if _candle_lit else 1.0, delta * 2.4)
		if not _candle_lit and ppos.distance_to(sd.pos) < 76.0 and next_interact.is_empty():
			next_interact = {"kind": "door", "id": sd.id, "to": sd.to, "spawn": sd.spawn}
			next_prompt = I18n.t("hud.enter_door")

	for md: Dictionary in mirror_doors:
		var near_m := ppos.distance_to(md.pos) < 175.0
		if _candle_lit:
			md.eye_close = move_toward(md.eye_close, 0.0, delta * 2.5)
			md.open = move_toward(md.open, 0.0, delta * 2.5)
			md.announced = false
		elif hiding and near_m:
			md.eye_close = move_toward(md.eye_close, 1.0, delta * 1.8)
			if md.eye_close >= 0.95:
				md.open = move_toward(md.open, 1.0, delta * 2.2)
				if not md.announced:
					md.announced = true
					GameAudio.play(&"seal")
					_add_burst(md.pos + Vector2(0, -52), Color("#c6e8ff"), 18)
					mirror_opened.emit(md.id)
		if md.open >= 0.9 and ppos.distance_to(md.pos) < 84.0 and next_interact.is_empty():
			next_interact = {"kind": "door", "id": md.id, "to": md.to, "spawn": md.spawn}
			next_prompt = I18n.t("hud.enter_door")

	for cd: Dictionary in chime_doors:
		if cd.open >= 0.9 and ppos.distance_to(cd.pos) < 84.0 and next_interact.is_empty():
			next_interact = {"kind": "door", "id": cd.id, "to": cd.to, "spawn": cd.spawn}
			next_prompt = I18n.t("hud.enter_door")

	# 2c. Torn page inspect prompt (if no open door prompt took priority)
	if next_interact.is_empty():
		for pg: Dictionary in pages:
			if ppos.distance_to(pg.pos + Vector2(0, 26)) < 82.0:
				next_interact = {"kind": "page", "id": pg.id}
				next_prompt = I18n.t("hud.read_page")
				break

	# 3. Ghost NPCs
	for npc: Dictionary in npcs:
		npc.node.position.y = npc.base_y + sin(_time * 2.2) * 5.0
		if next_interact.is_empty() and ppos.distance_to(npc.pos) < 92.0:
			next_interact = {"kind": "npc", "dialog": npc.dialog}
			next_prompt = I18n.t("hud.interact")
	if next_interact.is_empty():
		for cp: Dictionary in checkpoints:
			if ppos.distance_to(cp.pos) < 62.0:
				next_interact = {"kind": "candle", "pos": cp.pos}
				next_prompt = I18n.t("hud.rest")

	_active_interact = next_interact
	if next_prompt != _active_prompt_text:
		_active_prompt_text = next_prompt
		npc_prompt_changed.emit(next_prompt)

	# 4. Sister (ending trigger)
	if not sister_obj.is_empty() and not sister_obj.triggered and is_instance_valid(sister_obj.node) and sister_obj.node.visible:
		if ppos.distance_to(sister_obj.pos) < 84.0:
			sister_obj.triggered = true
			sister_reached.emit()

	# 5. Regular Enemies
	_step_enemies(delta, player)

	# 6. Boss
	_step_boss(delta, player)

	# 7. Projectiles
	_step_projectiles(delta, player)

	# 8. Visual particle bursts & ripples
	for i in range(bursts.size() - 1, -1, -1):
		var b: Dictionary = bursts[i]
		b.t -= delta
		b.pos += b.vel * delta
		b.vel.y += 420.0 * delta
		if b.t <= 0.0:
			bursts.remove_at(i)
	for i in range(ripples.size() - 1, -1, -1):
		var rp: Dictionary = ripples[i]
		rp.t += delta
		if rp.t >= rp.dur:
			ripples.remove_at(i)
	if is_instance_valid(_back_draw):
		_back_draw.queue_redraw()
	if is_instance_valid(_fx_draw):
		_fx_draw.queue_redraw()


func _step_enemies(delta: float, player: MvPlayer) -> void:
	var ppos := player.global_position
	var hiding := player.is_hiding()
	var pbox := Rect2(ppos.x - 16.0, ppos.y - 64.0, 32.0, 62.0)

	for en: Dictionary in enemies:
		if not en.alive:
			continue
		en.flash = maxf(0.0, en.flash - delta)
		var frame := int((_time + en.phase) * 4.5) % 2
		en.sprite.texture = TEX[en.kind + "_" + str(frame)]

		match en.kind:
			"doll":
				var dx: float = ppos.x - float(en.pos.x)
				var spd: float = en.speed
				if absf(dx) < 280.0 and absf(ppos.y - en.pos.y) < 90.0:
					en.dir = 1 if dx > 0.0 else -1
					spd *= 1.32
				elif absf(en.pos.x - en.home.x) > 150.0:
					en.dir = -1 if en.pos.x > en.home.x else 1
				en.pos.x = clampf(en.pos.x + en.dir * spd * delta, 120.0, MvCatalog.ROOM_PIXEL_W - 120.0)
				en.sprite.flip_h = en.dir < 0
			"imp":
				# 불꽃은 제자리 둘레만 지키고, 한 번 부딪치면 잠시 물러난다. 끝없이 쫓기면 생각할 틈이 없다.
				en["rest"] = maxf(0.0, float(en.get("rest", 0.0)) - delta)
				var chase: bool = float(en.rest) <= 0.0 and ppos.distance_to(en.pos) < 340.0 and ppos.distance_to(en.home) < 460.0
				var target: Vector2 = ppos + Vector2(0, -40) if chase else en.home
				var diff: Vector2 = target - en.pos
				if diff.length() > 10.0:
					en.pos += diff.normalized() * en.speed * 0.72 * delta
				en.pos.y += sin(_time * 4.2 + en.phase) * 42.0 * delta
				en.sprite.flip_h = diff.x < 0.0
			"crow":
				# Hide-and-Seek rule: standing still in the dark hides you from swooping crows!
				var dist := ppos.distance_to(en.pos)
				if dist < 440.0 and not hiding:
					var dir_v: Vector2 = (ppos + Vector2(0, -36) - (en.pos as Vector2)).normalized()
					en.pos += dir_v * en.speed * 1.12 * delta
					en.sprite.flip_h = dir_v.x > 0.0
				else:
					var orbit: Vector2 = (en.home as Vector2) + Vector2(cos(_time * 1.4 + float(en.phase)) * 140.0, sin(_time * 2.2 + float(en.phase)) * 32.0)
					var d2: Vector2 = orbit - (en.pos as Vector2)
					en.pos += d2.limit_length(en.speed * delta)
					en.sprite.flip_h = d2.x > 0.0
			"ghost":
				# Hide-and-Seek rule: ghosts only chase in the dark when the fox moves!
				var drift: Vector2 = (en.home as Vector2) + Vector2(sin(_time * 1.2 + float(en.phase)) * 90.0, cos(_time * 1.8 + float(en.phase)) * 40.0)
				if not _candle_lit and not hiding and ppos.distance_to(en.pos) < 420.0:
					drift = ppos + Vector2(0, -38)
				var dv: Vector2 = drift - en.pos
				en.pos += dv.limit_length(en.speed * (0.95 if not _candle_lit else 0.45) * delta)

		en.node.position = en.pos
		if en.flash > 0.0:
			en.sprite.modulate = Color(1.8, 1.8, 1.8, 1.0)
		elif en.kind == "ghost":
			en.sprite.modulate = Color(0.75, 0.85, 1.0, 0.22) if _candle_lit else Color(0.95, 0.98, 1.0, 0.98)
		else:
			en.sprite.modulate = Color.WHITE

		if en.kind == "ghost" and _candle_lit:
			continue
		var ebox := Rect2(en.pos.x - 24.0, en.pos.y - 58.0, 48.0, 54.0)
		if pbox.intersects(ebox):
			player.take_damage(1, en.pos.x, false)
			if en.kind == "imp":
				en["rest"] = 2.2


func _step_boss(delta: float, player: MvPlayer) -> void:
	if boss.is_empty() or not boss.alive:
		return
	var ppos := player.global_position

	if boss.asleep:
		# Clearly slumped & peacefully breathing in moonlit slumber
		var breath := sin(_time * 1.35)
		boss.node.position = boss.pos + Vector2(0.0, 14.0 + 3.5 * breath)
		boss.sprite.rotation = -0.14 + 0.02 * breath
		boss.sprite.scale = Vector2(0.56, 0.54 + 0.015 * breath)
		boss.sprite.modulate = Color(0.56, 0.62, 0.92, 0.88)
		return

	# The knight follows the lantern, not the fox: in the dark he charges the last light.
	if boss.id == "pendulum_knight" and not _candle_lit:
		ppos = _last_lit_pos

	if not boss.started:
		if player.global_position.x > 300.0:
			boss.started = true
			GameAudio.play(&"boss_alert")
			boss_started.emit(boss.id, boss.name, boss.max_hp)
		return

	boss.flash = maxf(0.0, boss.flash - delta)
	boss.timer -= delta
	if str(boss.state) not in ["stunned", "searching"]:
		boss.facing = 1 if ppos.x >= boss.pos.x else -1
		boss.sprite.flip_h = boss.facing > 0
	var enraged: bool = boss.hp <= int(boss.max_hp * 0.5)
	var floor_y := 21.0 * T

	match boss.id:
		"teacup_lady":
			_ai_teacup_lady(delta, ppos, floor_y, enraged)
		"pendulum_knight":
			_ai_pendulum_knight(delta, ppos, floor_y, enraged)
		"witch":
			_ai_witch(delta, ppos, floor_y, enraged, player.is_hiding())

	if not boss.alive:
		return

	boss.pos.x = clampf(boss.pos.x, 220.0, MvCatalog.ROOM_PIXEL_W - 220.0)
	boss.pos.y = minf(boss.pos.y, floor_y)
	boss.node.position = boss.pos
	if str(boss.state) == "stunned":
		boss.sprite.rotation = sin(_time * 16.0) * 0.08
	elif str(boss.state) == "searching":
		boss.sprite.rotation = sin(_time * 3.5) * 0.06
	else:
		boss.sprite.rotation = 0.0

	if boss.flash > 0.0:
		boss.sprite.modulate = Color(1.9, 1.7, 1.7, 1.0)
	elif str(boss.state) == "stunned":
		boss.sprite.modulate = Color(0.84, 0.88, 1.0, 1.0)
	else:
		boss.sprite.modulate = Color.WHITE

	# Stunned bosses do not deal unfair contact damage while dazed
	if str(boss.state) != "stunned":
		var body := player.global_position
		var pbox := Rect2(body.x - 16.0, body.y - 64.0, 32.0, 62.0)
		var bbox := Rect2(boss.pos.x - 52.0, boss.pos.y - 148.0, 104.0, 144.0)
		if pbox.intersects(bbox):
			player.take_damage(1, boss.pos.x, false)


func _ai_teacup_lady(delta: float, ppos: Vector2, floor_y: float, enraged: bool) -> void:
	var spd_mul := 1.22 if enraged else 1.0
	if boss.state == "hop":
		boss.vel.y += 1400.0 * delta
		boss.pos += boss.vel * delta
		if boss.pos.y >= floor_y:
			boss.pos.y = floor_y
			boss.vel = Vector2.ZERO
			boss.state = "throw"
			boss.timer = 0.65 / spd_mul
			boss.sprite.texture = TEX["teacup_lady_1"]
			GameAudio.play(&"land_boss")
			shake_requested.emit(5.0)
	elif boss.state == "throw":
		if boss.timer <= 0.0:
			var dir: Vector2 = (ppos + Vector2(0, -40) - ((boss.pos as Vector2) + Vector2(0, -90))).normalized()
			for ang: float in [-0.26, 0.0, 0.26]:
				var v: Vector2 = dir.rotated(ang) * (390.0 * spd_mul)
				_spawn_proj(boss.pos + Vector2(0, -90), v, "teacup")
			GameAudio.play(&"attack")
			boss.state = "idle"
			boss.timer = 1.05 / spd_mul
			boss.sprite.texture = TEX["teacup_lady_0"]
	else:
		if boss.timer <= 0.0:
			boss.state = "hop"
			var target_x := 420.0 if boss.pos.x > 960.0 else 1500.0
			boss.vel = Vector2((target_x - boss.pos.x) * 0.95, -660.0)
			boss.sprite.texture = TEX["teacup_lady_1"]


func _ai_pendulum_knight(delta: float, ppos: Vector2, floor_y: float, enraged: bool) -> void:
	var spd_mul := 1.24 if enraged else 1.0
	if boss.state == "stunned":
		if boss.timer <= 0.0:
			boss.state = "idle"
			boss.timer = 0.75
			boss.sprite.texture = TEX["pendulum_knight_0"]
		return
	if boss.state == "charge":
		boss.pos.x += boss.vel.x * delta
		# Metroidbrainia Rule Solution: lure last lit candle beside a cracked Clockwork Pillar & extinguish!
		if not _candle_lit:
			for pil: Dictionary in knight_pillars:
				if pil.cooldown <= 0.0 and absf(boss.pos.x - pil.pos.x) < 76.0 and absf(_last_lit_pos.x - pil.pos.x) < 230.0:
					pil.hits += 1
					pil.cooldown = 1.6
					var crash_dmg := maxi(1, int(ceil(float(boss.max_hp) * 0.5)))
					boss.hp = maxi(0, boss.hp - crash_dmg)
					boss.flash = 0.28
					boss.pos.x += -signf(boss.vel.x) * 44.0
					boss.vel = Vector2.ZERO
					boss.state = "stunned"
					boss.timer = 2.4
					boss.sprite.texture = TEX["pendulum_knight_0"]
					GameAudio.play(&"land_boss")
					shake_requested.emit(12.0)
					_add_burst(pil.pos + Vector2(0, -84), Color("#ffe49e"), 26)
					_add_ripple(pil.pos + Vector2(0, -84), Color("#a8dcff"), 78.0)
					boss_hp_changed.emit(boss.hp, boss.max_hp)
					boss_rule_triggered.emit("boss.rule.knight")
					if boss.hp <= 0:
						_kill_boss()
					return
		if boss.timer <= 0.0 or boss.pos.x <= 240.0 or boss.pos.x >= MvCatalog.ROOM_PIXEL_W - 240.0:
			boss.state = "jump"
			boss.vel = Vector2((ppos.x - boss.pos.x) * 1.1, -780.0)
			boss.sprite.texture = TEX["pendulum_knight_1"]
	elif boss.state == "jump":
		boss.vel.y += 1650.0 * delta
		boss.pos += boss.vel * delta
		if boss.pos.y >= floor_y:
			boss.pos.y = floor_y
			boss.vel = Vector2.ZERO
			GameAudio.play(&"land_boss")
			shake_requested.emit(9.0)
			_spawn_proj(boss.pos + Vector2(-40, -24), Vector2(-410.0 * spd_mul, 0.0), "orb")
			_spawn_proj(boss.pos + Vector2(40, -24), Vector2(410.0 * spd_mul, 0.0), "orb")
			boss.state = "idle"
			boss.timer = 0.95 / spd_mul
			boss.sprite.texture = TEX["pendulum_knight_0"]
	else:
		if boss.timer <= 0.0:
			boss.state = "charge"
			boss.vel = Vector2(boss.facing * 520.0 * spd_mul, 0.0)
			boss.timer = 0.98
			boss.sprite.texture = TEX["pendulum_knight_1"]


func _ai_witch(delta: float, ppos: Vector2, floor_y: float, enraged: bool, player_hiding: bool) -> void:
	var spd_mul := 1.25 if enraged else 1.0
	boss.pos.y = floor_y - 18.0 + sin(_time * 3.0) * 14.0
	if boss.state == "searching":
		if boss.timer <= 0.0:
			boss.state = "teleport"
			boss.timer = 0.75 / spd_mul
		return
	if boss.state == "cast":
		if boss.timer <= 0.0:
			if player_hiding:
				# Hide-and-Seek rule: standing still in the dark makes her miss & search in confusion!
				for ang: float in [-1.15, -0.75, -0.35]:
					_spawn_proj(boss.pos + Vector2(0, -96), Vector2(boss.facing * cos(ang), sin(ang)) * 340.0, "orb")
				GameAudio.play(&"ghost")
				boss.state = "searching"
				boss.timer = 2.2
				boss.sprite.texture = TEX["witch_0"]
				boss_rule_triggered.emit("boss.rule.witch_hide")
				return
			var count := 5 if enraged else 3
			var base_dir: Vector2 = (ppos + Vector2(0, -40) - ((boss.pos as Vector2) + Vector2(0, -96))).normalized()
			for i in count:
				var spread := (float(i) - float(count - 1) * 0.5) * 0.24
				_spawn_proj(boss.pos + Vector2(0, -96), base_dir.rotated(spread) * (380.0 * spd_mul), "orb")
			GameAudio.play(&"ghost")
			boss.state = "teleport"
			boss.timer = 0.85 / spd_mul
			boss.sprite.texture = TEX["witch_0"]
	elif boss.state == "teleport":
		boss.sprite.modulate.a = clampf(boss.timer / 0.85, 0.2, 1.0)
		if boss.timer <= 0.0:
			_add_burst(boss.pos + Vector2(0, -80), Color("#b494ff"), 16)
			boss.pos.x = 340.0 if ppos.x > 960.0 else 1580.0
			_add_burst(boss.pos + Vector2(0, -80), Color("#b494ff"), 16)
			boss.sprite.modulate.a = 1.0
			boss.state = "idle"
			boss.timer = 0.75 / spd_mul
	else:
		if boss.timer <= 0.0:
			boss.state = "cast"
			boss.timer = 0.55 / spd_mul
			boss.sprite.texture = TEX["witch_1"]


func _spawn_proj(pos: Vector2, vel: Vector2, kind: String) -> void:
	var sp := Sprite2D.new()
	sp.texture = TEX["teacup_proj"] if kind == "teacup" else TEX["imp_0"]
	sp.scale = Vector2(0.46, 0.46) if kind == "teacup" else Vector2(0.32, 0.32)
	sp.position = pos
	sp.z_index = 4
	add_child(sp)
	projectiles.append({
		"kind": kind,
		"reflected": false,
		"sprite": sp,
		"pos": pos,
		"vel": vel,
		"life": 3.5,
		"spin": 7.0 if kind == "teacup" else 0.0,
	})


func _step_projectiles(delta: float, player: MvPlayer) -> void:
	var ppos := player.global_position
	var pbox := Rect2(ppos.x - 15.0, ppos.y - 60.0, 30.0, 56.0)
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		pr.life -= delta
		pr.pos += pr.vel * delta
		pr.sprite.position = pr.pos
		if pr.spin != 0.0:
			pr.sprite.rotation += pr.spin * delta

		var remove_me := false
		if pr.reflected:
			if not boss.is_empty() and boss.alive:
				var bbox := Rect2(boss.pos.x - 72.0, boss.pos.y - 172.0, 144.0, 172.0)
				if bbox.intersects(Rect2(pr.pos - Vector2(20, 20), Vector2(40, 40))):
					boss.hp = maxi(0, boss.hp - 4)
					boss.flash = 0.24
					boss.timer = maxf(boss.timer, 0.75)
					GameAudio.play(&"hit")
					shake_requested.emit(7.0)
					_add_burst(pr.pos, Color("#ffe69c"), 22)
					boss_hp_changed.emit(boss.hp, boss.max_hp)
					boss_rule_triggered.emit("boss.rule.teacup")
					if boss.hp <= 0:
						_kill_boss()
					remove_me = true
		else:
			var hit_p := pbox.has_point(pr.pos) or pbox.intersects(Rect2(pr.pos - Vector2(14, 14), Vector2(28, 28)))
			if hit_p:
				player.take_damage(1, pr.pos.x, false)
				remove_me = true

		if remove_me or pr.life <= 0.0 or pr.pos.x < 40.0 or pr.pos.x > MvCatalog.ROOM_PIXEL_W - 40.0 or pr.pos.y < 40.0 or pr.pos.y > MvCatalog.ROOM_PIXEL_H - 40.0:
			pr.sprite.queue_free()
			projectiles.remove_at(i)


func _add_burst(pos: Vector2, color: Color, count: int) -> void:
	var density := TuningStore.get_value("particles_density")
	if TuningStore.get_value("reduced_motion") > 0.5:
		density = minf(density, 0.25)
	var n := clampi(roundi(count * density), 0, 32)
	for _i in n:
		var ang := randf() * TAU
		var spd := randf_range(70.0, 260.0)
		bursts.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0, -80.0),
			"col": color,
			"t": randf_range(0.22, 0.52),
			"r": randf_range(2.5, 5.5),
		})


func _add_ripple(pos: Vector2, col: Color, max_r: float) -> void:
	ripples.append({"pos": pos, "col": col, "max_r": max_r, "t": 0.0, "dur": 0.55})


# ---------------------------------------------------------------- drawing

func _draw_back() -> void:
	# 1. Forest bells crossbeam & ropes (so cords connect cleanly to a timber belfry!)
	if not bells.is_empty():
		var min_x := INF
		var max_x := -INF
		var beam_y: float = (bells[0].pos as Vector2).y - 150.0
		for b: Dictionary in bells:
			min_x = minf(min_x, b.pos.x)
			max_x = maxf(max_x, b.pos.x)
		var beam_col := Color("#3b2834") if _candle_lit else Color("#24304a")
		var rim_col := Color("#6a5160") if _candle_lit else Color("#4a6894")
		# Support chains/ropes up to the forest canopy ceiling (y = 96)
		_back_draw.draw_line(Vector2(min_x - 36.0, 96.0), Vector2(min_x - 36.0, beam_y), Color(0.36, 0.28, 0.34, 0.85), 4.0)
		_back_draw.draw_line(Vector2(max_x + 36.0, 96.0), Vector2(max_x + 36.0, beam_y), Color(0.36, 0.28, 0.34, 0.85), 4.0)
		var brect := Rect2(min_x - 54.0, beam_y - 8.0, (max_x - min_x) + 108.0, 14.0)
		_back_draw.draw_rect(brect, beam_col)
		_back_draw.draw_rect(Rect2(brect.position, Vector2(brect.size.x, 4.0)), rim_col)
		_back_draw.draw_rect(brect, Color(0.08, 0.05, 0.10, 0.92), false, 2.0)
		for b: Dictionary in bells:
			_draw_bell(_back_draw, b, 1.0)

	# 2. Mini attic/tower chime bells
	if not mini_bells.is_empty():
		var m_min := INF
		var m_max := -INF
		var m_y: float = (mini_bells[0].pos as Vector2).y - 108.0
		for b: Dictionary in mini_bells:
			m_min = minf(m_min, b.pos.x)
			m_max = maxf(m_max, b.pos.x)
		_back_draw.draw_rect(Rect2(m_min - 32.0, m_y - 5.0, (m_max - m_min) + 64.0, 10.0), Color("#3c2e42"))
		for b: Dictionary in mini_bells:
			_draw_bell(_back_draw, b, 0.76)

	# 3. Moon Gate (a1 -> f1)
	if not gate.is_empty():
		_draw_gate(_back_draw)

	# 4. Knowledge Shortcut Doors
	for sd: Dictionary in secret_doors:
		_draw_secret_door(_back_draw, sd)
	for md: Dictionary in mirror_doors:
		_draw_mirror_door(_back_draw, md)
	for cd: Dictionary in chime_doors:
		_draw_chime_door(_back_draw, cd)

	# 5. Boss Rule Props (h4 chandelier, c2 clockwork pillars)
	if not chandelier.is_empty():
		_draw_chandelier(_back_draw)
	for pil: Dictionary in knight_pillars:
		_draw_knight_pillar(_back_draw, pil)

	# 6. Torn Storybook Pages
	for pg: Dictionary in pages:
		_draw_page(_back_draw, pg)


func _draw_fx() -> void:
	for b: Dictionary in bursts:
		var col: Color = b.col
		col.a = clampf(b.t * 2.2, 0.0, 1.0)
		_fx_draw.draw_circle(b.pos, b.r, col)
	for rp: Dictionary in ripples:
		var u: float = float(rp.t) / float(rp.dur)
		var col: Color = rp.col
		col.a = (1.0 - u) * 0.72
		_fx_draw.draw_arc(rp.pos, lerpf(14.0, rp.max_r, u), 0.0, TAU, 28, col, 3.0 * (1.0 - u * 0.6), true)
	if not boss.is_empty() and boss.alive:
		var bpos: Vector2 = boss.pos
		if boss.asleep:
			# Dreaming silver rings + gentle floating moon above sleeping Witch
			for i in 3:
				var u := fmod(_time * 0.34 + i * 0.33, 1.0)
				var zp: Vector2 = bpos + Vector2(40.0 + u * 42.0, -142.0 - u * 74.0)
				_fx_draw.draw_arc(zp, 5.0 + u * 10.0, 0.0, TAU, 18, Color(0.82, 0.89, 1.0, 0.85 * (1.0 - u)), 2.5, true)
			MvMoon.draw(_fx_draw, bpos + Vector2(22.0, -172.0 + 4.0 * sin(_time * 1.5)), 11.0, 1, Color(0.88, 0.94, 1.0, 0.85))
		elif str(boss.state) == "stunned":
			# Spinning dazed stars above stunned Pendulum Knight
			for i in 3:
				var a := _time * 5.0 + i * TAU / 3.0
				var sp: Vector2 = bpos + Vector2(cos(a) * 34.0, -178.0 + sin(a) * 10.0)
				_fx_draw.draw_circle(sp, 5.0, Color("#ffe38a"))
		elif str(boss.state) == "searching":
			# Questioning rings above confused Witch
			var q: Vector2 = bpos + Vector2(0.0, -182.0 + 5.0 * sin(_time * 5.0))
			_fx_draw.draw_arc(q, 14.0, 0.0, TAU, 20, Color(0.76, 0.88, 1.0, 0.85), 2.5, true)


func _draw_bell(ci: CanvasItem, b: Dictionary, sc: float) -> void:
	var ang: float = sin(_time * 11.0) * 0.32 * float(b.swing)
	var top: Vector2 = b.pos + Vector2(0.0, -96.0 * sc)
	ci.draw_line(top + Vector2(0.0, -54.0 * sc), top, Color(0.45, 0.36, 0.42, 0.9), 3.0 * sc)
	ci.draw_set_transform(top, ang, Vector2(sc, sc))
	ci.draw_line(Vector2.ZERO, Vector2(0.0, 62.0), Color(0.45, 0.36, 0.42, 0.9), 3.0)
	var metal := Color("#b98a4a").lerp(Color("#ffe9a8"), float(b.glow)) if _candle_lit else Color("#4f6a94").lerp(Color("#d5efff"), float(b.glow))
	var pts := PackedVector2Array([Vector2(-11, 62), Vector2(11, 62), Vector2(20, 76), Vector2(24, 108), Vector2(32, 120), Vector2(-32, 120), Vector2(-24, 108), Vector2(-20, 76)])
	ci.draw_colored_polygon(pts, metal)
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(0.10, 0.06, 0.12, 0.95), 2.5, true)
	ci.draw_circle(Vector2(0, 124), 5.0, metal.darkened(0.3))
	MvMoon.draw(ci, Vector2(0, 92), 15.0, b.phase, Color("#fff4cf") if _candle_lit else Color("#cfe8ff"))
	ci.draw_set_transform(Vector2.ZERO)


func _draw_gate(ci: CanvasItem) -> void:
	var c: Vector2 = gate.pos + Vector2(0.0, -58.0)
	var k: float = gate.open
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	if k > 0.02:
		# Ethereal glowing moon portal halo
		ci.draw_circle(c, 58.0 * k, Color(0.75, 0.88, 1.0, 0.16 * k + 0.06 * pulse))
		ci.draw_circle(c, 42.0 * k, Color(0.92, 0.95, 0.88, 0.72 * k))
		ci.draw_circle(c, 28.0 * k, Color(1.0, 0.99, 0.92, 0.82 * k))
		for j in 6:
			var a := _time * 1.4 + j * TAU / 6.0
			ci.draw_circle(c + Vector2(cos(a), sin(a)) * (38.0 * k), 3.2, Color(1.0, 0.96, 0.78, 0.85 * k))
	ci.draw_arc(c, 46.0, 0.0, TAU, 40, Color(0.68, 0.72, 0.92, 0.55 + 0.45 * k), 6.0, true)
	for i in 5:
		var a := -PI * 0.5 + TAU * float(i) / 5.0
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * 46.0, 5.2, Color(0.96, 0.90, 0.70, 0.35 + 0.65 * k))


func _draw_secret_door(ci: CanvasItem, sd: Dictionary) -> void:
	var c: Vector2 = sd.pos + Vector2(0.0, -50.0)
	var k: float = sd.glow
	var pulse := 0.5 + 0.5 * sin(_time * 3.4)
	# Barely a whisper in candlelight; opens as a luminous chalk moon-arch in the dark!
	var rim_a := 0.10 + 0.82 * k
	ci.draw_arc(c + Vector2(0, -14), 30.0, PI, TAU, 24, Color(0.72, 0.88, 1.0, rim_a), 3.5, true)
	ci.draw_line(c + Vector2(-30, -14), c + Vector2(-30, 48), Color(0.72, 0.88, 1.0, rim_a), 3.5)
	ci.draw_line(c + Vector2(30, -14), c + Vector2(30, 48), Color(0.72, 0.88, 1.0, rim_a), 3.5)
	if k > 0.05:
		ci.draw_rect(Rect2(c + Vector2(-26, -14), Vector2(52, 62)), Color(0.55, 0.78, 1.0, (0.34 + 0.12 * pulse) * k))
		ci.draw_circle(c + Vector2(0, -14), 26.0, Color(0.68, 0.88, 1.0, (0.38 + 0.10 * pulse) * k))
		MvMoon.draw(ci, c + Vector2(0, -14), 11.0, 1, Color(0.94, 0.98, 1.0, 0.9 * k))


func _draw_mirror_door(ci: CanvasItem, md: Dictionary) -> void:
	var c: Vector2 = md.pos + Vector2(0.0, -58.0)
	var k: float = md.open
	var ec: float = md.eye_close
	var pulse := 0.5 + 0.5 * sin(_time * 3.2)
	# Ornate fairytale silver mirror frame
	var frame_rect := Rect2(c + Vector2(-34, -56), Vector2(68, 112))
	ci.draw_rect(frame_rect, Color("#241b30") if k < 0.1 else Color(0.64, 0.84, 1.0, 0.45 + 0.35 * k))
	ci.draw_rect(frame_rect, Color("#c8b6d8") if _candle_lit else Color("#a4d2ff"), false, 4.0)
	if k > 0.1:
		ci.draw_circle(c, 36.0 * k, Color(0.86, 0.95, 1.0, (0.30 + 0.12 * pulse) * k))
	# Watching golden eye (open when candle ON or moving; closes peacefully when hiding!)
	var lid_h := lerpf(11.0, 1.2, ec)
	var eye_c := c + Vector2(0, -18)
	if ec < 0.88:
		MvInk.oval(ci, eye_c.x, eye_c.y, 19.0, lid_h, Color("#fff2d4"), 2.0)
		ci.draw_circle(eye_c, minf(6.5, lid_h * 0.72), Color("#e2a63c"))
		ci.draw_circle(eye_c, minf(3.0, lid_h * 0.42), Color("#1e1222"))
	else:
		# Peaceful sleeping eyelid curve
		ci.draw_arc(eye_c + Vector2(0, -4), 16.0, 0.25, PI - 0.25, 16, Color("#d4eaff"), 3.0, true)


func _draw_chime_door(ci: CanvasItem, cd: Dictionary) -> void:
	var c: Vector2 = cd.pos + Vector2(0.0, -52.0)
	var k: float = cd.open
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	var border := Color("#8a7da4") if k < 0.1 else Color("#cfe8ff")
	ci.draw_arc(c + Vector2(0, -12), 34.0, PI, TAU, 24, border, 4.5, true)
	ci.draw_line(c + Vector2(-34, -12), c + Vector2(-34, 50), border, 4.5)
	ci.draw_line(c + Vector2(34, -12), c + Vector2(34, 50), border, 4.5)
	if k > 0.05:
		ci.draw_rect(Rect2(c + Vector2(-30, -12), Vector2(60, 62)), Color(0.84, 0.92, 1.0, (0.55 + 0.14 * pulse) * k))
		ci.draw_circle(c + Vector2(0, -12), 30.0, Color(0.92, 0.96, 1.0, (0.62 + 0.12 * pulse) * k))
	else:
		ci.draw_rect(Rect2(c + Vector2(-30, -12), Vector2(60, 62)), Color(0.10, 0.08, 0.16, 0.72))
		# Two tiny dark moon sockets hinting it awaits a 2-moon chime
		for i in mini(2, (cd.seq as Array).size()):
			ci.draw_arc(c + Vector2(-12.0 + i * 24.0, 6.0), 7.0, 0.0, TAU, 16, Color(0.75, 0.82, 0.96, 0.45), 1.8)


func _draw_chandelier(ci: CanvasItem) -> void:
	var top := Vector2(chandelier.pos.x, 96.0)
	if chandelier.dropped:
		# Broken shards on the floor
		ci.draw_line(top, Vector2(chandelier.pos.x, chandelier.pos.y - 44.0), Color(0.55, 0.44, 0.36, 0.55), 3.0)
		var fy: float = chandelier.fall_y
		for dx: float in [-24.0, -8.0, 10.0, 26.0]:
			ci.draw_circle(Vector2(chandelier.pos.x + dx, fy - 6.0), 6.0, Color("#e8c882"))
		return
	var p: Vector2 = chandelier.pos
	ci.draw_line(top, p + Vector2(0, -28), Color("#6e5648"), 4.0)
	# Cracked chain link glows unmistakably in moonlight when candle is OFF!
	if not _candle_lit:
		var pulse := 0.65 + 0.35 * sin(_time * 6.0)
		ci.draw_circle(p + Vector2(0, -40), 16.0, Color(0.68, 0.92, 1.0, 0.32 * pulse))
		ci.draw_polyline(PackedVector2Array([p + Vector2(-10, -52), p + Vector2(6, -40), p + Vector2(-6, -28)]), Color("#fff3b0"), 3.2, true)
	# Upside-down gilded teapot chandelier
	ci.draw_set_transform(p, chandelier.sway)
	var body := PackedVector2Array([Vector2(-32, -24), Vector2(32, -24), Vector2(26, 18), Vector2(-26, 18)])
	ci.draw_colored_polygon(body, Color("#d4a456") if _candle_lit else Color("#8ab6e2"))
	body.append(body[0])
	ci.draw_polyline(body, Color("#241218"), 3.0, true)
	ci.draw_arc(Vector2(32, -4), 13.0, -1.2, 1.2, 12, Color("#d4a456") if _candle_lit else Color("#8ab6e2"), 4.0)
	ci.draw_line(Vector2(-30, -8), Vector2(-46, -22), Color("#d4a456") if _candle_lit else Color("#8ab6e2"), 5.0)
	ci.draw_set_transform(Vector2.ZERO)


func _draw_knight_pillar(ci: CanvasItem, pil: Dictionary) -> void:
	var p: Vector2 = pil.pos
	var cracked: int = pil.hits
	var h := 172.0 if cracked == 0 else (126.0 if cracked == 1 else 64.0)
	var rect := Rect2(p.x - 28.0, p.y - h, 56.0, h)
	var col := Color("#3d4a52") if _candle_lit else Color("#2f4962")
	ci.draw_rect(rect, col)
	ci.draw_rect(rect, Color("#14101c"), false, 3.0)
	# Embedded clockwork gear rim
	ci.draw_arc(Vector2(p.x, p.y - h * 0.55), 16.0, 0.0, TAU, 16, Color(0.74, 0.66, 0.44, 0.7), 3.0)
	# Glowing crack lines when candle is OFF (or after impact)
	var crack_a := 0.28 if _candle_lit and cracked == 0 else 0.92
	var crack_col := Color(0.74, 0.92, 1.0, crack_a) if not _candle_lit else Color(0.95, 0.80, 0.55, crack_a)
	ci.draw_polyline(PackedVector2Array([
		Vector2(p.x - 16, p.y - h + 22),
		Vector2(p.x + 6, p.y - h * 0.55),
		Vector2(p.x - 10, p.y - h * 0.28),
		Vector2(p.x + 14, p.y - 14),
	]), crack_col, 2.8, true)


func _draw_page(ci: CanvasItem, pg: Dictionary) -> void:
	var p: Vector2 = pg.pos
	var got := Progress.has_page(pg.id)
	var tilt := sin(_time * 2.2 + p.x * 0.01) * 0.12
	var glow_a := 0.20 if got else (0.34 + 0.16 * sin(_time * 4.0))
	ci.draw_circle(p, 26.0, Color(1.0, 0.88, 0.56, glow_a))
	ci.draw_set_transform(p, tilt)
	var r := Rect2(-15, -19, 30, 38)
	ci.draw_rect(r, Color("#f7ecd2") if not got else Color("#cbbda4"))
	ci.draw_rect(r, Color("#2c1b18"), false, 2.2)
	# Tiny hand-inked lines + red wax seal dot
	ci.draw_line(Vector2(-9, -9), Vector2(9, -9), Color("#6c5244"), 2.0)
	ci.draw_line(Vector2(-9, -2), Vector2(7, -2), Color("#6c5244"), 2.0)
	ci.draw_line(Vector2(-9, 5), Vector2(5, 5), Color("#6c5244"), 2.0)
	ci.draw_circle(Vector2(6, 11), 4.0, Color("#a83c48") if not got else Color("#6e5258"))
	ci.draw_set_transform(Vector2.ZERO)
