extends Node2D
class_name MvEntities
## Manages room enemies (ghost, doll, imp, crow), 3 bosses (teacup_lady, pendulum_knight, witch),
## projectiles, checkpoints, movement echoes, singing letters, forest bells, the moon gate,
## ghost NPCs, and the sister.

signal checkpoint_touched(pos: Vector2)
signal letter_heard(letter_id: String, first_time: bool)
signal song_finished(in_the_dark: bool)
signal gate_entered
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
var gate: Dictionary = {}
var echoes: Array[MvEcho] = []
var checkpoints: Array[Dictionary] = []
var npcs: Array[Dictionary] = []
var sister_obj: Dictionary = {}
var bursts: Array[Dictionary] = []

var _candle_lit := true
var _time := 0.0
var _room_id := ""
var _fx_draw: Node2D
var _active_npc_dialog := ""
var _rung: Array[int] = []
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
	gate.clear()
	echoes.clear()
	_rung.clear()
	checkpoints.clear()
	npcs.clear()
	sister_obj.clear()
	bursts.clear()
	_active_npc_dialog = ""


func spawn_room(room_id: String, data: Dictionary, candle_lit: bool) -> void:
	clear_all()
	_room_id = room_id
	_candle_lit = candle_lit
	TuningStore.apply_boundary("NEXT_STAGE")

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
			"moon_gate":
				gate = {"pos": pos, "open": 0.0, "used": false}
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
			# Ghosts are translucent & untouchable while candle is ON; solid & visible when candle is OFF!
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


## Letters stay where they are and sing whenever the fox comes close. They can be heard again
## and again; nothing is carried away.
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
	sp.modulate = Color(0.85, 0.94, 1.0, 0.82)
	holder.add_child(sp)
	add_child(holder)
	npcs.append({"node": holder, "sprite": sp, "pos": pos, "dialog": dialog_key, "base_y": pos.y})


func _spawn_sister(pos: Vector2) -> void:
	var holder := Node2D.new()
	holder.position = pos
	var sp := _make_sprite(TEX["sister"], 0.48, 246.0, 256.0, 2)
	holder.add_child(sp)
	# Visible immediately once the witch is defeated (or faintly trapped behind witch during fight)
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
	var hp := 3 if kind == "doll" else 2
	var speed := base_spd * (1.15 if kind == "doll" else (0.95 if kind == "ghost" else 1.25))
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
	var base_hp := 14 if bid == "teacup_lady" else (18 if bid == "pendulum_knight" else 24)
	var max_hp := maxi(6, roundi(base_hp * hp_scale))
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
		"timer": 1.1,
		"facing": -1,
	}


func on_player_attack(hit_rect: Rect2, facing: int) -> void:
	_try_ring(hit_rect, facing)
	# Damage regular enemies
	for en: Dictionary in enemies:
		if not en.alive:
			continue
		if en.kind == "ghost" and _candle_lit:
			continue  # Ghosts are intangible while candle is lit!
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

	# Damage boss
	if not boss.is_empty() and boss.alive and boss.started:
		var bbox := Rect2(boss.pos.x - 68.0, boss.pos.y - 168.0, 136.0, 168.0)
		if hit_rect.intersects(bbox):
			boss.hp = maxi(0, boss.hp - 1)
			boss.flash = 0.16
			GameAudio.play(&"hit")
			_add_burst(boss.pos + Vector2(0, -86), Color("#ffd79e"), 14)
			boss_hp_changed.emit(boss.hp, boss.max_hp)
			if boss.hp <= 0:
				_kill_boss()


func _kill_boss() -> void:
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
	boss.node.queue_free()
	boss_defeated.emit(boss.id)


## Only the nearest bell inside the swing rings.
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
	_add_burst(best.pos, Color("#ffe8a6") if _candle_lit else Color("#a9dcff"), 8)
	var song := Progress.song_phases()
	_rung.append(int(best.phase))
	while _rung.size() > song.size():
		_rung.pop_front()
	if _rung == song:
		_rung.clear()
		if not _candle_lit and not Progress.lullaby_sung:
			Progress.lullaby_sung = true
			shake_requested.emit(6.0)
		song_finished.emit(not _candle_lit)


func _sing(phase: int) -> void:
	if is_instance_valid(_tone):
		_tone.stream = MvMoon.tone(phase)
		_tone.play()


func try_interact() -> bool:
	if not _active_npc_dialog.is_empty():
		npc_interacted.emit(_active_npc_dialog)
		return true
	return false


func step(delta: float, player: MvPlayer) -> void:
	_time += delta
	var ppos := player.global_position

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

	# 2. Singing letters, bells and the moon gate
	for lt: Dictionary in letters:
		lt.node.position.y = lt.base_y + sin(_time * 3.4) * 8.0
		var near: bool = ppos.distance_to(lt.node.position + Vector2(0, 32)) < 62.0
		if near and not lt.near:
			var first := Progress.hear_letter(lt.id)
			_sing(lt.phase)
			_add_burst(lt.node.position, Color("#ffe8a6"), 22 if first else 8)
			letter_heard.emit(lt.id, first)
		lt.near = near
	for b: Dictionary in bells:
		b.swing = maxf(0.0, b.swing - delta * 0.8)
		b.glow = maxf(0.0, b.glow - delta * 0.7)
	if not gate.is_empty():
		gate.open = move_toward(gate.open, 1.0 if Progress.lullaby_sung else 0.0, delta * 0.8)
		if gate.open >= 1.0 and not gate.used and ppos.distance_to(gate.pos) < 46.0:
			gate.used = true
			gate_entered.emit()
	if _candle_lit:
		_last_lit_pos = ppos

	# 3. Ghost NPCs
	var nearest_dialog := ""
	for npc: Dictionary in npcs:
		npc.node.position.y = npc.base_y + sin(_time * 2.2) * 5.0
		if ppos.distance_to(npc.pos) < 92.0:
			nearest_dialog = npc.dialog
	if nearest_dialog != _active_npc_dialog:
		_active_npc_dialog = nearest_dialog
		npc_prompt_changed.emit(I18n.t("hud.interact") if not nearest_dialog.is_empty() else "")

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

	# 8. Visual particle bursts
	for i in range(bursts.size() - 1, -1, -1):
		var b: Dictionary = bursts[i]
		b.t -= delta
		b.pos += b.vel * delta
		b.vel.y += 420.0 * delta
		if b.t <= 0.0:
			bursts.remove_at(i)
	if is_instance_valid(_fx_draw):
		_fx_draw.queue_redraw()


func _step_enemies(delta: float, player: MvPlayer) -> void:
	var ppos := player.global_position
	var pbox := Rect2(ppos.x - 16.0, ppos.y - 64.0, 32.0, 62.0)

	for en: Dictionary in enemies:
		if not en.alive:
			continue
		en.flash = maxf(0.0, en.flash - delta)
		var frame := int((_time + en.phase) * 4.5) % 2
		en.sprite.texture = TEX[en.kind + "_" + str(frame)]

		match en.kind:
			"doll":
				# Ground patrol around home, charges slightly when player approaches
				var dx: float = ppos.x - float(en.pos.x)
				var spd: float = en.speed
				if absf(dx) < 280.0 and absf(ppos.y - en.pos.y) < 90.0:
					en.dir = 1 if dx > 0.0 else -1
					spd *= 1.35
				elif absf(en.pos.x - en.home.x) > 150.0:
					en.dir = -1 if en.pos.x > en.home.x else 1
				en.pos.x = clampf(en.pos.x + en.dir * spd * delta, 120.0, MvCatalog.ROOM_PIXEL_W - 120.0)
				en.sprite.flip_h = en.dir < 0
			"imp":
				# Bobbing fire wisp drifting toward player within range
				var target: Vector2 = ppos + Vector2(0, -40) if ppos.distance_to(en.pos) < 340.0 else en.home
				var diff: Vector2 = target - en.pos
				if diff.length() > 10.0:
					en.pos += diff.normalized() * en.speed * 0.72 * delta
				en.pos.y += sin(_time * 4.2 + en.phase) * 42.0 * delta
				en.sprite.flip_h = diff.x < 0.0
			"crow":
				# Swoops toward player when near, otherwise orbits high
				var dist := ppos.distance_to(en.pos)
				if dist < 440.0:
					var dir_v: Vector2 = (ppos + Vector2(0, -36) - (en.pos as Vector2)).normalized()
					en.pos += dir_v * en.speed * 1.15 * delta
					en.sprite.flip_h = dir_v.x > 0.0  # Crow sprite faces left by default
				else:
					var orbit: Vector2 = (en.home as Vector2) + Vector2(cos(_time * 1.4 + float(en.phase)) * 140.0, sin(_time * 2.2 + float(en.phase)) * 32.0)
					var d2: Vector2 = orbit - (en.pos as Vector2)
					en.pos += d2.limit_length(en.speed * delta)
					en.sprite.flip_h = d2.x > 0.0
			"ghost":
				# Only drifts and attacks when candle is OFF!
				var drift: Vector2 = (en.home as Vector2) + Vector2(sin(_time * 1.2 + float(en.phase)) * 90.0, cos(_time * 1.8 + float(en.phase)) * 40.0)
				if not _candle_lit and ppos.distance_to(en.pos) < 420.0:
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


func _step_boss(delta: float, player: MvPlayer) -> void:
	if boss.is_empty() or not boss.alive:
		return
	var ppos := player.global_position

	if boss.asleep:
		boss.node.position = boss.pos + Vector2(0.0, 4.0 * sin(_time * 1.3))
		boss.sprite.modulate = Color(0.62, 0.66, 0.92, 0.9)
		return

	# The knight follows the lantern, not the fox: in the dark he keeps charging the last light.
	if boss.id == "pendulum_knight" and not _candle_lit:
		ppos = _last_lit_pos

	# Trigger boss encounter when player walks past the entrance threshold
	if not boss.started:
		if player.global_position.x > 300.0:
			boss.started = true
			GameAudio.play(&"boss_alert")
			boss_started.emit(boss.id, boss.name, boss.max_hp)
		return

	boss.flash = maxf(0.0, boss.flash - delta)
	boss.timer -= delta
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
			_ai_witch(delta, ppos, floor_y, enraged)

	boss.pos.x = clampf(boss.pos.x, 220.0, MvCatalog.ROOM_PIXEL_W - 220.0)
	boss.pos.y = minf(boss.pos.y, floor_y)
	boss.node.position = boss.pos
	boss.sprite.modulate = Color(1.9, 1.7, 1.7, 1.0) if boss.flash > 0.0 else Color.WHITE

	var body := player.global_position
	var pbox := Rect2(body.x - 16.0, body.y - 64.0, 32.0, 62.0)
	var bbox := Rect2(boss.pos.x - 52.0, boss.pos.y - 148.0, 104.0, 144.0)
	if pbox.intersects(bbox):
		player.take_damage(1, boss.pos.x, false)


func _ai_teacup_lady(delta: float, ppos: Vector2, floor_y: float, enraged: bool) -> void:
	var spd_mul := 1.25 if enraged else 1.0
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
			# Fan of cracked flying teacups
			var dir: Vector2 = (ppos + Vector2(0, -40) - ((boss.pos as Vector2) + Vector2(0, -90))).normalized()
			for ang: float in [-0.26, 0.0, 0.26]:
				var v: Vector2 = dir.rotated(ang) * (410.0 * spd_mul)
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
	var spd_mul := 1.28 if enraged else 1.0
	if boss.state == "charge":
		boss.pos.x += boss.vel.x * delta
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
			# Twin shockwave orbs along floor
			_spawn_proj(boss.pos + Vector2(-40, -24), Vector2(-420.0 * spd_mul, 0.0), "orb")
			_spawn_proj(boss.pos + Vector2(40, -24), Vector2(420.0 * spd_mul, 0.0), "orb")
			boss.state = "idle"
			boss.timer = 0.95 / spd_mul
			boss.sprite.texture = TEX["pendulum_knight_0"]
	else:
		if boss.timer <= 0.0:
			boss.state = "charge"
			boss.vel = Vector2(boss.facing * 520.0 * spd_mul, 0.0)
			boss.timer = 0.95
			boss.sprite.texture = TEX["pendulum_knight_1"]


func _ai_witch(delta: float, ppos: Vector2, floor_y: float, enraged: bool) -> void:
	var spd_mul := 1.30 if enraged else 1.0
	boss.pos.y = floor_y - 18.0 + sin(_time * 3.0) * 14.0
	if boss.state == "cast":
		if boss.timer <= 0.0:
			var count := 5 if enraged else 3
			var base_dir: Vector2 = (ppos + Vector2(0, -40) - ((boss.pos as Vector2) + Vector2(0, -96))).normalized()
			for i in count:
				var spread := (float(i) - float(count - 1) * 0.5) * 0.24
				_spawn_proj(boss.pos + Vector2(0, -96), base_dir.rotated(spread) * (390.0 * spd_mul), "orb")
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
	projectiles.append({"sprite": sp, "pos": pos, "vel": vel, "life": 3.5, "spin": 7.0 if kind == "teacup" else 0.0})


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
		var hit_p := pbox.has_point(pr.pos) or pbox.intersects(Rect2(pr.pos - Vector2(14, 14), Vector2(28, 28)))
		if hit_p:
			player.take_damage(1, pr.pos.x, false)
		if hit_p or pr.life <= 0.0 or pr.pos.x < 40.0 or pr.pos.x > MvCatalog.ROOM_PIXEL_W - 40.0 or pr.pos.y < 40.0 or pr.pos.y > MvCatalog.ROOM_PIXEL_H - 40.0:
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


func _draw_fx() -> void:
	for b: Dictionary in bursts:
		var col: Color = b.col
		col.a = clampf(b.t * 2.2, 0.0, 1.0)
		_fx_draw.draw_circle(b.pos, b.r, col)
	for b: Dictionary in bells:
		_draw_bell(b)
	if not gate.is_empty():
		_draw_gate()
	if not boss.is_empty() and boss.alive and boss.asleep:
		for i in 3:
			var u := fmod(_time * 0.35 + i * 0.33, 1.0)
			_fx_draw.draw_arc(boss.pos + Vector2(46.0 + u * 34.0, -170.0 - u * 70.0), 5.0 + u * 9.0, 0.0, TAU, 18, Color(0.8, 0.86, 1.0, 0.8 * (1.0 - u)), 2.5, true)


func _draw_bell(b: Dictionary) -> void:
	var ang: float = sin(_time * 11.0) * 0.32 * float(b.swing)
	var top: Vector2 = b.pos + Vector2(0.0, -96.0)
	_fx_draw.draw_line(top + Vector2(0.0, -54.0), top, Color(0.45, 0.36, 0.42, 0.9), 3.0)
	_fx_draw.draw_set_transform(top, ang)
	_fx_draw.draw_line(Vector2.ZERO, Vector2(0.0, 62.0), Color(0.45, 0.36, 0.42, 0.9), 3.0)
	var metal := Color("#b98a4a").lerp(Color("#ffe9a8"), float(b.glow)) if _candle_lit else Color("#4f6a94").lerp(Color("#d5efff"), float(b.glow))
	var pts := PackedVector2Array([Vector2(-11, 62), Vector2(11, 62), Vector2(20, 76), Vector2(24, 108), Vector2(32, 120), Vector2(-32, 120), Vector2(-24, 108), Vector2(-20, 76)])
	_fx_draw.draw_colored_polygon(pts, metal)
	pts.append(pts[0])
	_fx_draw.draw_polyline(pts, Color(0.10, 0.06, 0.12, 0.95), 2.5, true)
	_fx_draw.draw_circle(Vector2(0, 124), 5.0, metal.darkened(0.3))
	MvMoon.draw(_fx_draw, Vector2(0, 92), 15.0, b.phase, Color("#fff4cf") if _candle_lit else Color("#cfe8ff"))
	_fx_draw.draw_set_transform(Vector2.ZERO)


func _draw_gate() -> void:
	var c: Vector2 = gate.pos + Vector2(0.0, -52.0)
	var k: float = gate.open
	_fx_draw.draw_arc(c, 46.0, 0.0, TAU, 40, Color(0.62, 0.58, 0.78, 0.55 + 0.45 * k), 6.0, true)
	for i in 5:
		var a := -PI * 0.5 + TAU * float(i) / 5.0
		_fx_draw.draw_circle(c + Vector2(cos(a), sin(a)) * 46.0, 5.0, Color(0.95, 0.88, 0.66, 0.35 + 0.65 * k))
	if k > 0.0:
		_fx_draw.draw_circle(c, 42.0 * k, Color(0.98, 0.95, 0.80, 0.80 + 0.12 * sin(_time * 3.0)))
