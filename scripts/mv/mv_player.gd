extends CharacterBody2D
class_name MvPlayer
## Fox heroine controller: coyote/buffer/variable jump, double jump, dash, wall slide/jump,
## melee lantern-claw attack, candle toggle, hit invulnerability & safe-ground respawn.

signal hp_changed(current: int, max_hp: int)
signal died
signal candle_toggled(lit: bool)
signal attacked(rect: Rect2, facing: int)

const SPRITE_H := 256.0
const FEET_Y := 246.0
const VISUAL_SCALE := 0.44
const COLLIDER_W := 34.0
const COLLIDER_H := 68.0
const WALL_SLIDE_SPEED := 145.0
const WALL_JUMP_X := 420.0
const WALL_JUMP_Y := 730.0
const DASH_DURATION := 0.16
const ATTACK_DURATION := 0.18
const INVULN_DURATION := 1.05

const TEX_IDLE := [
	preload("res://assets/fox/hero/idle_0.png"),
	preload("res://assets/fox/hero/idle_1.png"),
]
const TEX_RUN := [
	preload("res://assets/fox/hero/run_00.png"),
	preload("res://assets/fox/hero/run_01.png"),
	preload("res://assets/fox/hero/run_02.png"),
	preload("res://assets/fox/hero/run_03.png"),
	preload("res://assets/fox/hero/run_04.png"),
	preload("res://assets/fox/hero/run_05.png"),
]
const TEX_JUMP := preload("res://assets/fox/hero/jump_0.png")
const TEX_FALL := preload("res://assets/fox/hero/fall_0.png")
const TEX_DASH := preload("res://assets/fox/hero/dash_0.png")
const TEX_HURT := preload("res://assets/fox/hero/hurt_0.png")
const TEX_ATTACK := [
	preload("res://assets/fox/hero/attack_0.png"),
	preload("res://assets/fox/hero/attack_1.png"),
]
const TEX_WALL := preload("res://assets/fox/hero/wall_0.png")

var hp := 4
var max_hp := 4
var facing := 1
var controls_locked := false
var touch_vector := Vector2.ZERO

var _coyote := 0.0
var _jump_buf := 0.0
var _air_jumps := 0
var _dash_timer := 0.0
var _dash_cd := 0.0
var _dash_air_used := false
var _attack_timer := 0.0
var _attack_cd := 0.0
var _hurt_timer := 0.0
var _invuln := 0.0
var _wall_dir := 0
var _wall_lock := 0.0
var _was_on_floor := false
var _anim_time := 0.0
var _last_safe_pos := Vector2.ZERO
var _still_time := 0.0

var _sprite: Sprite2D
var _slash: Node2D
var _hide_ring: Node2D
var _slash_timer := 0.0
var _slash_facing := 1
var _lantern_glow: Sprite2D

# Cached tuning parameters (reloaded on NEXT_RUN / NEXT_ACTION boundaries)
var move_speed := 330.0
var acceleration := 2100.0
var friction := 2400.0
var jump_power := 780.0
var jump_release_speed := 300.0
var gravity := 1700.0
var coyote_time := 0.12
var jump_buffer := 0.13
var attack_cooldown := 0.26
var dash_speed := 780.0
var dash_cooldown := 0.55


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2  # Player
	collision_mask = 1 | 8  # World (1) + GhostWall (layer 4 -> bit 8)
	floor_snap_length = 8.0

	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(COLLIDER_W, COLLIDER_H)
	shape.shape = box
	shape.position = Vector2(0, -COLLIDER_H * 0.5)
	add_child(shape)

	_lantern_glow = Sprite2D.new()
	_lantern_glow.z_index = -1
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.42),
		Color(1.0, 1.0, 1.0, 0.20),
		Color(1.0, 1.0, 1.0, 0.05),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 256
	gtex.height = 256
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	_lantern_glow.texture = gtex
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lantern_glow.material = add_mat
	add_child(_lantern_glow)

	_sprite = Sprite2D.new()
	_sprite.texture = TEX_IDLE[0]
	_sprite.scale = Vector2(VISUAL_SCALE, VISUAL_SCALE)
	# Align feet (y=246 on 256px canvas, center at 128) cleanly onto y=0 ground line.
	_sprite.position = Vector2(0.0, -(FEET_Y - SPRITE_H * 0.5) * VISUAL_SCALE)
	add_child(_sprite)

	_slash = Node2D.new()
	_slash.z_index = 4
	_slash.draw.connect(_draw_slash)
	add_child(_slash)

	_hide_ring = Node2D.new()
	_hide_ring.z_index = -1
	_hide_ring.draw.connect(_draw_hide_ring)
	add_child(_hide_ring)

	refresh_tuning()
	sync_max_hp(true)
	apply_candle_collision(Progress.candle_lit)


func refresh_tuning() -> void:
	move_speed = TuningStore.get_value("move_speed")
	acceleration = TuningStore.get_value("acceleration")
	friction = TuningStore.get_value("friction")
	jump_power = TuningStore.get_value("jump_power")
	jump_release_speed = TuningStore.get_value("jump_release_speed")
	gravity = TuningStore.get_value("gravity")
	coyote_time = TuningStore.get_value("coyote_time")
	jump_buffer = TuningStore.get_value("jump_buffer")
	attack_cooldown = TuningStore.get_value("attack_cooldown")
	dash_speed = TuningStore.get_value("dash_speed")
	dash_cooldown = TuningStore.get_value("dash_cooldown")


func sync_max_hp(heal_full: bool = false) -> void:
	var new_max := Progress.max_hp()
	if new_max > max_hp and not heal_full:
		hp += (new_max - max_hp)
	max_hp = new_max
	if heal_full:
		hp = max_hp
	hp = clampi(hp, 0, max_hp)
	hp_changed.emit(hp, max_hp)


func heal_full() -> void:
	max_hp = Progress.max_hp()
	hp = max_hp
	hp_changed.emit(hp, max_hp)


func place_at(pos: Vector2) -> void:
	global_position = pos
	velocity = Vector2.ZERO
	_last_safe_pos = pos
	_dash_timer = 0.0
	_hurt_timer = 0.0
	_wall_lock = 0.0
	_still_time = 0.0


func apply_candle_collision(lit: bool) -> void:
	# Layer 4 (bit 8) = GhostWall (solid when ON, mist when OFF).
	# Layer 5 (bit 16) = GhostPlatform (mist when ON, walkable moonlight steps when OFF).
	if lit:
		collision_mask = 1 | 8
	else:
		collision_mask = 1 | 16
	if is_instance_valid(_lantern_glow):
		_update_lantern_glow()


func trigger_jump_input() -> void:
	if controls_locked:
		return
	_jump_buf = jump_buffer


func trigger_attack_input() -> void:
	if controls_locked or _attack_cd > 0.0 or _hurt_timer > 0.0:
		return
	TuningStore.apply_boundary("NEXT_ACTION")
	attack_cooldown = TuningStore.get_value("attack_cooldown")
	_attack_cd = attack_cooldown
	_attack_timer = ATTACK_DURATION
	_slash_timer = ATTACK_DURATION
	_slash_facing = facing
	GameAudio.play(&"attack")
	var reach_w := 86.0
	var reach_h := 66.0
	var rx := global_position.x + (10.0 if facing > 0 else -10.0 - reach_w)
	var ry := global_position.y - COLLIDER_H - 6.0
	attacked.emit(Rect2(rx, ry, reach_w, reach_h), facing)
	_slash.queue_redraw()


func trigger_dash_input() -> void:
	if controls_locked:
		return
	if _dash_cd > 0.0 or _dash_timer > 0.0:
		return
	if not is_on_floor() and _dash_air_used:
		return
	TuningStore.apply_boundary("NEXT_ACTION")
	dash_speed = TuningStore.get_value("dash_speed")
	dash_cooldown = TuningStore.get_value("dash_cooldown")
	_dash_timer = DASH_DURATION
	_dash_cd = dash_cooldown
	if not is_on_floor():
		_dash_air_used = true
	_invuln = maxf(_invuln, DASH_DURATION + 0.05)
	velocity = Vector2(facing * dash_speed, 0.0)
	GameAudio.play(&"dash")


func trigger_candle_input() -> void:
	if controls_locked:
		return
	if not Progress.toggle_candle():
		return
	apply_candle_collision(Progress.candle_lit)
	GameAudio.play(&"candle_on" if Progress.candle_lit else &"candle_off")
	candle_toggled.emit(Progress.candle_lit)


func take_damage(amount: int, from_x: float, spike_reset: bool = false) -> bool:
	if _invuln > 0.0 or hp <= 0:
		return false
	hp = maxi(0, hp - amount)
	_invuln = INVULN_DURATION
	_hurt_timer = 0.24
	_dash_timer = 0.0
	_still_time = 0.0
	var dir := 1 if global_position.x >= from_x else -1
	velocity = Vector2(dir * 290.0, -340.0)
	GameAudio.play(&"hurt")
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		died.emit()
		return true
	if spike_reset and _last_safe_pos != Vector2.ZERO:
		global_position = _last_safe_pos + Vector2(0, -6.0)
		velocity = Vector2(0, -180.0)
	return true


func is_invulnerable() -> bool:
	return _invuln > 0.0


## True when the candle is extinguished and the fox has stayed completely still on solid ground.
## Used by the Hide-and-Seek rule (watching mirrors, ghosts, crows, and the Witch).
func is_hiding() -> bool:
	return (not Progress.candle_lit) and _still_time >= 0.85


func hide_ratio() -> float:
	return clampf(_still_time / 0.85, 0.0, 1.0) if not Progress.candle_lit else 0.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	_coyote = maxf(0.0, _coyote - delta)
	_jump_buf = maxf(0.0, _jump_buf - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	_invuln = maxf(0.0, _invuln - delta)
	_wall_lock = maxf(0.0, _wall_lock - delta)
	if _slash_timer > 0.0:
		_slash_timer = maxf(0.0, _slash_timer - delta)
		_slash.queue_redraw()

	if controls_locked:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.y = minf(velocity.y + gravity * delta, 1100.0)
		move_and_slide()
		_update_visuals()
		return

	# Read discrete inputs
	if Input.is_action_just_pressed("jump"):
		_jump_buf = jump_buffer
	if Input.is_action_just_pressed("attack"):
		trigger_attack_input()
	if Input.is_action_just_pressed("dash"):
		trigger_dash_input()
	if Input.is_action_just_pressed("candle"):
		trigger_candle_input()

	var axis := Input.get_axis("move_left", "move_right")
	if absf(touch_vector.x) > absf(axis):
		axis = clampf(touch_vector.x, -1.0, 1.0)
	if _wall_lock <= 0.0 and _dash_timer <= 0.0 and absf(axis) > 0.12:
		facing = 1 if axis > 0.0 else -1

	if is_on_floor():
		_coyote = coyote_time
		_air_jumps = 1
		_dash_air_used = false
		_wall_dir = 0
		if not _was_on_floor:
			GameAudio.play(&"land")
		# Record safe landing point when firmly grounded away from spikes
		_last_safe_pos = global_position
	else:
		_wall_dir = _detect_wall(axis)

	# Active dash overrides gravity & horizontal drag
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity = Vector2(facing * dash_speed, 0.0)
	else:
		# Horizontal motion
		if _wall_lock <= 0.0 and _hurt_timer <= 0.0:
			var target_x := axis * move_speed
			var rate := acceleration if absf(axis) > 0.1 else friction
			if not is_on_floor():
				rate *= 0.78
			velocity.x = move_toward(velocity.x, target_x, rate * delta)
		# Gravity & wall slide
		velocity.y = minf(velocity.y + gravity * delta, 1150.0)
		if _wall_dir != 0 and velocity.y > WALL_SLIDE_SPEED:
			velocity.y = WALL_SLIDE_SPEED

	# Consume buffered jump: ground/coyote -> wall jump -> double jump
	if _jump_buf > 0.0 and _dash_timer <= 0.0:
		if _coyote > 0.0:
			velocity.y = -jump_power
			_coyote = 0.0
			_jump_buf = 0.0
			GameAudio.play(&"jump")
		elif _wall_dir != 0:
			velocity.y = -WALL_JUMP_Y
			velocity.x = -_wall_dir * WALL_JUMP_X
			facing = -_wall_dir
			_wall_lock = 0.16
			_jump_buf = 0.0
			_air_jumps = 1
			GameAudio.play(&"jump")
		elif _air_jumps > 0:
			velocity.y = -jump_power * 0.90
			_air_jumps -= 1
			_jump_buf = 0.0
			GameAudio.play(&"jump")

	# Variable jump height on early release
	if Input.is_action_just_released("jump") and velocity.y < -jump_release_speed:
		velocity.y = -jump_release_speed

	_was_on_floor = is_on_floor()
	move_and_slide()
	if (not Progress.candle_lit) and is_on_floor() and absf(velocity.x) < 12.0 and _attack_timer <= 0.0 and _dash_timer <= 0.0 and _hurt_timer <= 0.0:
		_still_time = minf(3.0, _still_time + delta)
	else:
		_still_time = 0.0
	_update_visuals()


func _detect_wall(axis: float) -> int:
	if is_on_floor():
		return 0
	if is_on_wall():
		var n := get_wall_normal()
		if n.x < -0.5 and (axis > 0.05 or facing > 0):
			return 1
		if n.x > 0.5 and (axis < -0.05 or facing < 0):
			return -1
	return 0


func _update_visuals() -> void:
	_sprite.flip_h = facing < 0
	if _hurt_timer > 0.0:
		_sprite.texture = TEX_HURT
	elif _dash_timer > 0.0:
		_sprite.texture = TEX_DASH
	elif _attack_timer > 0.0:
		_sprite.texture = TEX_ATTACK[0] if _attack_timer > ATTACK_DURATION * 0.55 else TEX_ATTACK[1]
	elif _wall_dir != 0 and not is_on_floor():
		_sprite.texture = TEX_WALL
		_sprite.flip_h = _wall_dir < 0
	elif not is_on_floor():
		_sprite.texture = TEX_JUMP if velocity.y < 0.0 else TEX_FALL
	elif absf(velocity.x) > 28.0:
		var idx := int(_anim_time * 11.0) % TEX_RUN.size()
		_sprite.texture = TEX_RUN[idx]
	else:
		var blink := fmod(_anim_time, 3.4) > 3.22
		_sprite.texture = TEX_IDLE[1] if blink else TEX_IDLE[0]

	if _invuln > 0.0 and _dash_timer <= 0.0:
		_sprite.modulate.a = 0.45 if int(_anim_time * 18.0) % 2 == 0 else 1.0
		_sprite.modulate.r = 1.0
		_sprite.modulate.g = 1.0
		_sprite.modulate.b = 1.0
	elif is_hiding():
		_sprite.modulate = Color(0.76, 0.88, 1.0, 0.62)
	else:
		_sprite.modulate = Color.WHITE
	if is_instance_valid(_hide_ring):
		_hide_ring.queue_redraw()
	_update_lantern_glow()


func _update_lantern_glow() -> void:
	if not is_instance_valid(_lantern_glow):
		return
	var pulse := 1.0 + 0.06 * sin(_anim_time * 5.0)
	_lantern_glow.position = Vector2(facing * 18.0, -34.0)
	if Progress.candle_lit:
		_lantern_glow.scale = Vector2(0.95 * pulse, 0.95 * pulse)
		_lantern_glow.modulate = Color(1.0, 0.80, 0.44, 0.85)
	else:
		_lantern_glow.scale = Vector2(0.82 * pulse, 0.82 * pulse)
		_lantern_glow.modulate = Color(0.54, 0.78, 1.0, 0.72)


func _draw_slash() -> void:
	if _slash_timer <= 0.0:
		return
	var t := _slash_timer / ATTACK_DURATION
	var c := Vector2(_slash_facing * 42.0, -38.0)
	var start_a := -1.15 if _slash_facing > 0 else PI - 1.15
	var end_a := 1.05 if _slash_facing > 0 else PI + 1.05
	var col := Color(1.0, 0.88, 0.62, 0.85 * t) if Progress.candle_lit else Color(0.66, 0.86, 1.0, 0.9 * t)
	_slash.draw_arc(c, 46.0, start_a, end_a, 18, col, 9.0 * t, true)
	_slash.draw_arc(c, 36.0, start_a + 0.15, end_a - 0.15, 16, Color(1.0, 0.97, 0.9, 0.95 * t), 4.0 * t, true)


func _draw_hide_ring() -> void:
	var r := hide_ratio()
	if r <= 0.18:
		return
	var k := clampf((r - 0.18) / 0.82, 0.0, 1.0)
	var center := Vector2(0.0, -34.0)
	var rad := lerpf(54.0, 38.0, k) + (2.0 * sin(_anim_time * 3.0) if k >= 1.0 else 0.0)
	var col := Color(0.68, 0.86, 1.0, 0.18 + 0.40 * k)
	_hide_ring.draw_arc(center, rad, 0.0, TAU, 32, col, 2.2, true)
	if k >= 1.0:
		_hide_ring.draw_circle(center, 34.0, Color(0.55, 0.78, 1.0, 0.10))
