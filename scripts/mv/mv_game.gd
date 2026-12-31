extends Node2D
## Main gameplay controller for "여우와 잊힌 글자".

const PAUSE_MENU_SCRIPT := preload("res://scripts/pause_menu.gd")
const TOUCH_INPUT_SCRIPT := preload("res://scripts/touch_input.gd")
const NIGHTS := preload("res://scripts/mv/mv_nights.gd")
const NIGHTS_SCENE := "res://scenes/mv_nights.tscn"
const TITLE_SCENE := "res://scenes/mv_title.tscn"

const LIGHTING_SHADER := """
shader_type canvas_item;

uniform vec2 lantern_uv = vec2(0.5, 0.5);
uniform float aspect = 1.7778;
uniform float candle_lit = 1.0;
uniform float intensity = 0.22;
uniform float flicker = 0.0;

void fragment() {
	vec2 d = UV - lantern_uv;
	d.x *= aspect;
	float dist = length(d);

	// Warm lantern halo vs eerie moonlit ghost vision
	float rad = mix(0.42, 0.56 + flicker * 0.025, candle_lit);
	float edge = smoothstep(rad * 0.35, rad + 0.36, dist);
	vec3 dark_col = mix(vec3(0.05, 0.09, 0.19), vec3(0.07, 0.04, 0.11), candle_lit);
	float vig_alpha = edge * clamp(0.46 + intensity * 0.85, 0.18, 0.82);

	// Subtle spectral cyan tint when candle is extinguished
	vec3 tint = mix(vec3(0.14, 0.28, 0.48), vec3(0.12, 0.07, 0.03), candle_lit);
	float wash = (1.0 - candle_lit) * (0.14 + intensity * 0.25);

	vec3 final_col = mix(dark_col, tint, wash);
	float final_a = clamp(vig_alpha + wash * 0.45, 0.0, 0.85);
	COLOR = vec4(final_col, final_a);
}
"""

const Controls := preload("res://scripts/controls.gd")
var _candle_told := false
var current_room_id := "a1"
var current_room_data: Dictionary = {}

var _level: MvLevel
var _entities: MvEntities
var _player: MvPlayer
var _camera: Camera2D
var _motes_layer: Node2D
var _motes: Array[Dictionary] = []

var _light_layer: CanvasLayer
var _light_rect: ColorRect
var _light_mat: ShaderMaterial

var _fade_layer: CanvasLayer
var _fade_rect: ColorRect

var _hud: MvHud
var _map: MvMap
var _book: MvBook
var _dialog: MvDialog
var _pause: CanvasLayer
var _touch: Node

var _transitioning := false
var _shake := 0.0
var _time := 0.0
var _active_prompt := ""
var _in_boss_fight := false
## 처음 세 방에서만, 그때 필요한 글쇠 하나를 보여 준다. 한 번 해 보면 다시 나오지 않는다.
var _learned := {}
var _walked := 0.0


func _ready() -> void:
	TuningStore.apply_boundary("NEXT_RUN")

	_level = MvLevel.new()
	_level.name = "Level"
	add_child(_level)

	_entities = MvEntities.new()
	_entities.name = "Entities"
	add_child(_entities)

	_player = MvPlayer.new()
	_player.name = "Player"
	_player.z_index = 4
	add_child(_player)

	_camera = Camera2D.new()
	_camera.name = "Camera"
	_camera.enabled = true
	add_child(_camera)

	_motes_layer = Node2D.new()
	_motes_layer.name = "AmbientMotes"
	_motes_layer.z_index = 7
	_motes_layer.draw.connect(_draw_motes)
	add_child(_motes_layer)
	_init_motes()

	# Atmospheric candle / spectral moonlight shader layer
	_light_layer = CanvasLayer.new()
	_light_layer.layer = 8
	add_child(_light_layer)
	_light_rect = ColorRect.new()
	_light_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_light_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = LIGHTING_SHADER
	_light_mat = ShaderMaterial.new()
	_light_mat.shader = sh
	_light_rect.material = _light_mat
	_light_layer.add_child(_light_rect)

	# Room transition fade curtain
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 25
	add_child(_fade_layer)
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0.05, 0.03, 0.08, 0.0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade_rect)

	# UI overlays
	_hud = MvHud.new()
	_hud.name = "Hud"
	add_child(_hud)

	_touch = TOUCH_INPUT_SCRIPT.new()
	_touch.name = "TouchInput"
	add_child(_touch)
	_hud.bind_touch_input(_touch)

	_map = MvMap.new()
	_map.name = "WorldMap"
	add_child(_map)

	_book = MvBook.new()
	_book.name = "StoryBook"
	add_child(_book)

	_dialog = MvDialog.new()
	_dialog.name = "StoryDialog"
	add_child(_dialog)

	_pause = PAUSE_MENU_SCRIPT.new()
	_pause.name = "PauseMenu"
	add_child(_pause)

	_connect_signals()

	# Start gameplay audio and load saved checkpoint room
	GameAudio.set_bgm_track(&"lullaby")
	GameAudio.begin_game()
	if not Progress.started:
		Progress.started = true
		Progress.save()

	_load_room(Progress.checkpoint_room, Progress.checkpoint_pos)
	_player.heal_full()
	_snap_camera()
	_apply_filter_tuning()

	# Play 4-line dark fairytale intro once on a brand new adventure
	if not Progress.intro_seen:
		Progress.intro_seen = true
		Progress.save()
		var intro: Array[String] = [
			I18n.t("story.intro.1"),
			I18n.t("story.intro.2"),
			I18n.t("story.intro.3"),
			I18n.t("story.intro.4"),
			I18n.t("story.intro.goal"),
		]
		_dialog.open_lines(intro)


func _connect_signals() -> void:
	_player.hp_changed.connect(_hud.set_hp)
	_player.died.connect(_on_player_died)
	_player.candle_toggled.connect(_on_candle_toggled)
	_player.attacked.connect(_entities.on_player_attack)
	_player.attacked.connect(func(_rect: Rect2, _facing: int): _learned["attack"] = true)

	_entities.checkpoint_touched.connect(func(_pos: Vector2): _hud.show_toast(I18n.t("hud.checkpoint_saved"), 2.8))
	_entities.letter_heard.connect(_on_letter_heard)
	_entities.song_finished.connect(_on_song_finished)
	_entities.song_missed.connect(func(): _hud.show_toast(_missed_line(), 4.6))
	_entities.gate_entered.connect(_on_gate_entered)
	_entities.shortcut_entered.connect(_on_shortcut_entered)
	_entities.chime_opened.connect(func(_id: String): _hud.show_toast(I18n.t("shortcut.chime_opened"), 3.4))
	_entities.mirror_opened.connect(func(_id: String): _hud.show_toast(I18n.t("shortcut.mirror_opened"), 3.2))
	_entities.page_found.connect(_on_page_found)
	_entities.page_open_requested.connect(_on_page_open_requested)
	_entities.boss_rule_triggered.connect(func(key: String): _hud.show_toast(I18n.t(key), 3.6))
	_entities.npc_prompt_changed.connect(_on_npc_prompt_changed)
	_entities.npc_interacted.connect(_on_npc_interacted)
	_entities.boss_started.connect(_on_boss_started)
	_entities.boss_hp_changed.connect(_hud.update_boss_bar)
	_entities.boss_defeated.connect(_on_boss_defeated)
	_entities.sister_reached.connect(_on_sister_reached)
	_entities.shake_requested.connect(_add_shake)

	_hud.pause_pressed.connect(_toggle_pause)
	_hud.map_pressed.connect(_toggle_map)
	_hud.book_pressed.connect(_toggle_book)
	_hud.touch_jump.connect(_player.trigger_jump_input)
	_hud.touch_attack.connect(_player.trigger_attack_input)
	_hud.touch_dash.connect(_player.trigger_dash_input)
	_hud.touch_candle.connect(_player.trigger_candle_input)

	_pause.restart_requested.connect(_respawn_at_checkpoint)
	_pause.main_menu_requested.connect(_return_to_title)

	_dialog.return_title_requested.connect(_return_to_title)
	_dialog.second_night_requested.connect(_open_second_night)
	_dialog.keep_exploring_requested.connect(func():
		GameAudio.set_bgm_track(&"lullaby"))

	TuningStore.value_changed.connect(_on_tuning_changed)


func _load_room(room_id: String, spawn_pos: Vector2) -> void:
	current_room_id = room_id
	current_room_data = MvCatalog.load_room(room_id)
	if current_room_data.is_empty():
		return
	_in_boss_fight = false
	_active_prompt = ""
	_hud.hide_boss_bar()
	_hud.set_prompt("")
	Progress.mark_visited(room_id)

	var zone := str(current_room_data.get("zone", "woods"))
	_level.build_room(current_room_data, Progress.candle_lit)
	_entities.spawn_room(room_id, current_room_data, Progress.candle_lit)
	_player.place_at(spawn_pos)
	_player.apply_candle_collision(Progress.candle_lit)
	_hud.set_room(room_id, zone)
	_hud.refresh_progress()
	_snap_camera()


func _transition_to(dir: String) -> void:
	if _transitioning:
		return
	var exits: Dictionary = current_room_data.get("exits", {})
	if not exits.has(dir):
		return
	var target: Dictionary = exits[dir]
	var next_id := str(target.get("to", ""))
	var sp_arr: Variant = target.get("spawn", [4.0, 21.0])
	var next_pos := MvCatalog.tile_to_world(float(sp_arr[0]), float(sp_arr[1]))
	if next_id.is_empty():
		return
	await _travel(next_id, next_pos, dir == "up")


func _travel(next_id: String, next_pos: Vector2, rising: bool = false) -> void:
	if _transitioning:
		return
	_transitioning = true
	_player.controls_locked = true
	GameAudio.play(&"door")
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.14)
	await tw.finished
	if not is_inside_tree():
		return
	_load_room(next_id, next_pos)
	if rising:
		_player.velocity.y = -280.0
	var tw2 := create_tween()
	tw2.tween_property(_fade_rect, "color:a", 0.0, 0.16)
	await tw2.finished
	if not is_inside_tree():
		return
	_player.controls_locked = false
	_transitioning = false


func _on_player_died() -> void:
	if _transitioning:
		return
	_transitioning = true
	_player.controls_locked = true
	Progress.record_death()
	_hud.show_toast(I18n.t("hud.hurt_respawn"), 2.8)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	await tw.finished
	if not is_inside_tree():
		return
	_respawn_at_checkpoint()
	var tw2 := create_tween()
	tw2.tween_property(_fade_rect, "color:a", 0.0, 0.25)
	await tw2.finished
	if not is_inside_tree():
		return
	_player.controls_locked = false
	_transitioning = false


func _respawn_at_checkpoint() -> void:
	TuningStore.apply_boundary("NEXT_RUN")
	_player.refresh_tuning()
	GameAudio.set_bgm_track(&"lullaby")
	_load_room(Progress.checkpoint_room, Progress.checkpoint_pos)
	_player.heal_full()


func _return_to_title() -> void:
	GameAudio.stop_game()
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)


func _open_second_night() -> void:
	GameAudio.stop_game()
	get_tree().paused = false
	NIGHTS.chapter = "second"
	NIGHTS.next_scene = TITLE_SCENE
	get_tree().change_scene_to_file(NIGHTS_SCENE)


func _on_candle_toggled(lit: bool) -> void:
	_level.set_candle_lit(lit)
	_entities.set_candle_lit(lit)
	_hud.refresh_progress()
	# 처음 불을 끈 사람은 눌러 둔 건지 껐다 켜는 건지 모른다. 한 번만 알려 준다.
	if not lit and not _candle_told:
		_candle_told = true
		_hud.show_toast(I18n.t("hud.candle_out", {"key": Controls.key_name(KEY_C)}), 4.0)


func _on_letter_heard(letter_id: String, first_time: bool) -> void:
	_hud.refresh_progress()
	if not first_time:
		return
	if Progress.letter_count() >= Progress.LETTER_ORDER.size():
		_hud.show_toast(I18n.t("letter.all_heard"), 5.0)
	else:
		_hud.show_toast(I18n.t("letter.heard", {"glyph": Progress.glyph_for(letter_id)}), 3.2)


## 종은 처음부터 칠 수 있지만 차례는 숲을 돌며 듣는 노래다. 아직 덜 들었으면 여기서 붙잡혀 있지 말고 가 보라고 한다.
func _missed_line() -> String:
	var left := Progress.LETTER_ORDER.size() - Progress.letter_count()
	if left <= 0 and _entities.missed_right > 0:
		return I18n.t("song.missed_part", {"right": _entities.missed_right})
	return I18n.t("song.missed") if left <= 0 else I18n.t("song.missed_early", {"left": left})


func _on_song_finished(in_the_dark: bool) -> void:
	if not in_the_dark:
		_hud.show_toast(I18n.t("song.too_bright"), 4.0)
		return
	GameAudio.play(&"seal")
	GameAudio.set_bgm_track(&"ending")
	_hud.show_toast(I18n.t("song.answered"), 4.0)


func _on_gate_entered() -> void:
	_travel("f1", MvCatalog.tile_to_world(4.0, 21.0))


func _on_shortcut_entered(target_room: String, target_pos: Vector2, shortcut_id: String) -> void:
	var first := Progress.mark_shortcut(shortcut_id)
	if first and shortcut_id == "woods_cellar":
		_hud.show_toast(I18n.t("shortcut.dark_entered"), 3.4)
	_travel(target_room, target_pos)


func _on_page_found(_page_id: String, first_time: bool) -> void:
	_hud.refresh_progress()
	if first_time:
		_hud.show_toast(I18n.t("page.found"), 3.8)


func _on_page_open_requested(page_id: String) -> void:
	if _dialog.is_open or _pause.is_open or _map.is_open:
		return
	Progress.collect_page(page_id)
	_hud.refresh_progress()
	_book.open_book(page_id)


func _on_npc_prompt_changed(text: String) -> void:
	_active_prompt = text
	_hud.set_prompt(text)


func _on_npc_interacted(dialog_key: String) -> void:
	var line := I18n.t(dialog_key)
	if Progress.hear_words(dialog_key):
		_hud.show_toast(I18n.t("book.words_kept"), 3.0)
	_dialog.open_lines([line])


func _on_boss_started(boss_id: String, boss_name: String, max_hp: int) -> void:
	_in_boss_fight = true
	_level.set_boss_locked(true)
	_hud.show_boss_bar(boss_name, max_hp)
	_hud.show_toast(I18n.t("hud.boss_locked"), 2.4)
	GameAudio.set_bgm_track(&"boss")
	var taunt := I18n.t("story.boss." + boss_id)
	_dialog.open_lines([taunt], boss_name)


func _on_boss_defeated(boss_id: String) -> void:
	_in_boss_fight = false
	_level.set_boss_locked(false)
	_hud.hide_boss_bar()
	_hud.show_toast(I18n.t("hud.boss_cleared"), 3.0)
	GameAudio.set_bgm_track(&"ending" if boss_id == "witch" else &"lullaby")


func _on_sister_reached() -> void:
	var is_true := Progress.record_ending()
	GameAudio.set_bgm_track(&"ending")
	_dialog.open_ending(is_true)


func _add_shake(strength: float) -> void:
	if TuningStore.get_value("reduced_motion") > 0.5:
		return
	_shake = maxf(_shake, strength)


func _toggle_pause() -> void:
	if _dialog.is_open or _map.is_open or _book.is_open:
		return
	_pause.toggle_menu()


func _toggle_map() -> void:
	if _dialog.is_open or _pause.is_open or _book.is_open:
		return
	_map.toggle_map(current_room_id)


func _toggle_book() -> void:
	if _dialog.is_open or _pause.is_open or _map.is_open:
		return
	_book.toggle_book()


func _input(event: InputEvent) -> void:
	if _transitioning or _dialog.is_open or _pause.is_open or _map.is_open or _book.is_open:
		return
	if event.is_action_pressed("pause"):
		_pause.open_menu()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("map"):
		_map.open_map(current_room_id)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("book"):
		_book.open_book()
		get_viewport().set_input_as_handled()
		return
	# Interact with nearby ghost NPC on E (anytime) or Up/W while firmly grounded
	if not _active_prompt.is_empty() and event.is_action_pressed("interact"):
		var is_up_key := event.is_action_pressed("jump")
		if (not is_up_key) or _player.is_on_floor():
			if _entities.try_interact():
				get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if _transitioning:
		return
	_player.touch_vector = _touch.vector
	_entities.step(delta, _player)

	# Check spike hazards
	if _level.check_spikes(_player.global_position):
		if _player.take_damage(1, _player.global_position.x, true):
			_add_shake(7.0)

	# Check room exit portals
	var exit_dir := _level.check_exit(_player.global_position)
	if not exit_dir.is_empty():
		_transition_to(exit_dir)


func _process(delta: float) -> void:
	_time += delta
	if not get_tree().paused and not _transitioning:
		var before := int(Progress.play_seconds / 10.0)
		Progress.play_seconds += delta
		if int(Progress.play_seconds / 10.0) != before:
			Progress.save() # 껐다 켜서 시간을 되돌리지 못하게
	_update_camera(delta)
	_update_lighting()
	_keep_bells_clear()
	_step_motes(delta)
	_teach_keys(delta)


func _teach_keys(delta: float) -> void:
	if ViewportPolicy.touch_mode or _dialog.is_open or not current_room_id in ["a1", "a2", "a3"]:
		return
	if absf(_player.velocity.x) > 60.0:
		_walked += delta
	if _walked > 0.6:
		_learned["move"] = true
	if _player.velocity.y < -200.0:
		_learned["jump"] = true
	if not _active_prompt.is_empty():
		return
	var line := ""
	if not _learned.has("move"):
		line = "hud.key_move"
	elif not _learned.has("jump"):
		line = "hud.key_jump"
	elif not _learned.has("attack") and _entities.enemies.any(func(en: Dictionary) -> bool: return en.kind != "ghost" and (en.pos as Vector2).distance_to(_player.global_position) < 260.0):
		line = "hud.key_attack"
	_hud.set_prompt(I18n.t(line) if line else "")


func _snap_camera() -> void:
	_update_camera(1.0, true)


func _update_camera(delta: float, snap: bool = false) -> void:
	var zoom_v := clampf(TuningStore.get_value("camera_zoom"), 0.75, 1.35) * ViewportPolicy.world_scale()
	_camera.zoom = Vector2(zoom_v, zoom_v)
	var vp := get_viewport().get_visible_rect().size
	var half := (vp * 0.5) / maxf(zoom_v, 0.1)
	var target := _player.global_position + Vector2(_player.facing * 48.0, -56.0)

	if half.x * 2.0 >= MvCatalog.ROOM_PIXEL_W:
		target.x = MvCatalog.ROOM_PIXEL_W * 0.5
	else:
		target.x = clampf(target.x, half.x, MvCatalog.ROOM_PIXEL_W - half.x)

	if half.y * 2.0 >= MvCatalog.ROOM_PIXEL_H:
		target.y = MvCatalog.ROOM_PIXEL_H * 0.5
	else:
		target.y = clampf(_bell_view_y(target.y, half.y, zoom_v), half.y, MvCatalog.ROOM_PIXEL_H - half.y)

	if snap:
		_camera.global_position = target
	else:
		var sm := clampf(TuningStore.get_value("camera_smoothing"), 1.0, 16.0)
		_camera.global_position = _camera.global_position.lerp(target, minf(1.0, sm * delta))

	if _shake > 0.05:
		_shake = move_toward(_shake, 0.0, 32.0 * delta)
		_camera.offset = Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	else:
		_camera.offset = Vector2.ZERO


## Near the forest bells, look up enough that the top HUD row never covers them,
## while the player keeps a clear margin above the bottom edge.
func _bell_view_y(y: float, half_y: float, zoom_v: float) -> float:
	if _entities.bells.is_empty():
		return y
	var first: Vector2 = _entities.bells[0].pos
	var last: Vector2 = _entities.bells[_entities.bells.size() - 1].pos
	var p := _player.global_position
	if p.x < first.x - 640.0 or p.x > last.x + 320.0:
		return y
	var hud := (72.0 + ViewportPolicy.safe_insets.y) / maxf(zoom_v, 0.1)
	var want := first.y - 170.0 - hud + half_y
	return minf(y, maxf(want, p.y + 130.0 - half_y))


func _keep_bells_clear() -> void:
	var points: Array[Vector2] = []
	var view := get_viewport().get_canvas_transform()
	for bell: Dictionary in _entities.bells:
		points.append(view * (bell.pos as Vector2))
	# 파란 여우의 몸짓도 단추에 가리지 않게 한다. 돌진은 오른쪽 끝까지 보여야 한다.
	for echo: MvEcho in _entities.echoes:
		points.append(view * (echo.position + Vector2(130.0 if echo.kind == "dash" else 0.0, -50.0)))
	_hud.avoid_top_right(points, 62.0 * _camera.zoom.x)


func _update_lighting() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var screen_pos := get_viewport().get_canvas_transform() * (_player.global_position + Vector2(_player.facing * 16.0, -40.0))
	var uv := Vector2(clampf(screen_pos.x / vp.x, 0.05, 0.95), clampf(screen_pos.y / vp.y, 0.05, 0.95))
	var reduced := TuningStore.get_value("reduced_motion") > 0.5
	_light_mat.set_shader_parameter("lantern_uv", uv)
	_light_mat.set_shader_parameter("aspect", vp.x / vp.y)
	_light_mat.set_shader_parameter("candle_lit", 1.0 if Progress.candle_lit else 0.0)
	_light_mat.set_shader_parameter("flicker", 0.0 if reduced else sin(_time * 7.5) * 0.6 + sin(_time * 13.0) * 0.4)


func _on_tuning_changed(key: String, _val: float) -> void:
	if key in ["filter_enabled", "filter_intensity"]:
		_apply_filter_tuning()


func _apply_filter_tuning() -> void:
	var on := TuningStore.get_value("filter_enabled") > 0.5
	_light_rect.visible = on or not Progress.candle_lit
	_light_mat.set_shader_parameter("intensity", clampf(TuningStore.get_value("filter_intensity"), 0.0, 0.5))


func _init_motes() -> void:
	_motes.clear()
	for i in 36:
		_motes.append({
			"pos": Vector2(randf_range(96.0, MvCatalog.ROOM_PIXEL_W - 96.0), randf_range(96.0, MvCatalog.ROOM_PIXEL_H - 120.0)),
			"spd": Vector2(randf_range(-14.0, 14.0), randf_range(-18.0, -5.0)),
			"r": randf_range(1.8, 3.8),
			"phase": randf() * TAU,
		})


func _step_motes(delta: float) -> void:
	var reduced := TuningStore.get_value("reduced_motion") > 0.5
	if not reduced:
		for m: Dictionary in _motes:
			m.pos += m.spd * delta
			m.pos.x += sin(_time * 1.1 + m.phase) * 8.0 * delta
			if m.pos.y < 80.0:
				m.pos.y = MvCatalog.ROOM_PIXEL_H - 120.0
			if m.pos.x < 80.0:
				m.pos.x = MvCatalog.ROOM_PIXEL_W - 80.0
			elif m.pos.x > MvCatalog.ROOM_PIXEL_W - 80.0:
				m.pos.x = 80.0
	_motes_layer.queue_redraw()


func _draw_motes() -> void:
	var density := TuningStore.get_value("particles_density")
	if TuningStore.get_value("reduced_motion") > 0.5:
		density = minf(density, 0.25)
	var count := clampi(roundi(_motes.size() * density), 0, _motes.size())
	var base_col := Color(1.0, 0.86, 0.58, 0.42) if Progress.candle_lit else Color(0.62, 0.86, 1.0, 0.52)
	for i in count:
		var m: Dictionary = _motes[i]
		var a := base_col.a * (0.55 + 0.45 * sin(_time * 2.4 + m.phase))
		_motes_layer.draw_circle(m.pos, m.r, Color(base_col.r, base_col.g, base_col.b, a))
