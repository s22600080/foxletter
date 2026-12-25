extends SceneTree
## Plays with real inputs from the first checkpoint: a brand new save, no teleporting.
## Someone who knows the rules must reach the true ending from room a1 alone.
## Contains the solution. Pass `-- --shots=DIR` with a display to save screenshots.

var game: Node
var player: Node
var dialog: Node
var progress: Node
var shots := ""
var frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _tick(n: int = 1) -> void:
	for _i in n:
		await physics_frame
		frames += 1


func _shot(name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots + "/" + name + ".png")


func _walk(x: float, limit: int = 240) -> bool:
	var act := "move_right" if player.global_position.x < x else "move_left"
	Input.action_press(act)
	var n := 0
	while n < limit and absf(player.global_position.x - x) > 9.0:
		await _tick()
		n += 1
	Input.action_release(act)
	await _tick(8)
	return n < limit


func _hop(x: float, double: bool) -> void:
	var act := "move_right" if player.global_position.x < x else "move_left"
	player.trigger_jump_input()
	Input.action_press(act)
	var again := double
	for n in 90:
		await _tick()
		if again and n > 10 and player.velocity.y > -40.0:
			player.trigger_jump_input()
			again = false
		if absf(player.global_position.x - x) < 10.0:
			Input.action_release(act)
		if n > 14 and player.is_on_floor():
			break
	Input.action_release(act)
	await _tick(8)


func _ty() -> float:
	return player.global_position.y / 48.0


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	root.size = Vector2i(1280, 720)
	await process_frame
	progress = root.get_node("/root/Progress")
	progress.persistence_enabled = false
	progress.reset_new_game()
	progress.intro_seen = true
	game = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _tick(20)
	player = game.get_node("Player")
	dialog = game.get_node("StoryDialog")
	player.hp = 99
	await _shot("1_start")

	await _walk(11.5 * 48.0)
	await _hop(15.0 * 48.0, false)
	await _hop(21.0 * 48.0, false)
	await _hop(27.0 * 48.0, false)
	print("ledge row ", _ty())
	# A single jump must fall short of the bells
	await _hop(27.2 * 48.0, false)
	var single := _ty()
	await _hop(28.0 * 48.0, true)
	print("single row %.1f, double row %.1f" % [single, _ty()])
	var ok := single > 15.0 and _ty() < 11.2
	await _shot("2_bells_lit")
	player.trigger_candle_input()
	var bells: Array = game.get_node("Entities").bells
	for ph: int in progress.song_phases():
		for b: Dictionary in bells:
			if int(b.phase) != ph:
				continue
			await _walk(b.pos.x - 46.0)
			player.facing = 1
			player.trigger_attack_input()
			await _tick(4)
			if ph == 1:
				await _shot("3_ring_dark")
			await _tick(20)
	print("sung ", progress.lullaby_sung)
	ok = ok and progress.lullaby_sung
	await _tick(80)
	await _shot("4_gate")
	Input.action_press("move_right")
	for _i in 300:
		await _tick()
		if game.current_room_id == "f1":
			break
	Input.action_release("move_right")
	await _tick(40)
	print("room ", game.current_room_id)
	ok = ok and game.current_room_id == "f1"
	Input.action_press("move_right")
	for i in 420:
		await _tick()
		if player.global_position.x > 1180.0 and player.global_position.x < 1190.0:
			await _shot("5_witch_asleep")
		if dialog.is_open:
			break
	Input.action_release("move_right")
	await _shot("6_ending")
	ok = ok and dialog.is_open and progress.true_ending
	print("true ending ", progress.true_ending, " in %.0f s, hearts lost %d" % [frames / 60.0, 99 - player.hp])
	dialog.close_dialog()

	if not shots.is_empty():
		var spots := {"a3": [15.5, 11.0], "h3": [11.0, 14.0], "c3": [13.0, 21.0], "t3": [22.0, 21.0]}
		progress.reset_new_game()
		player.apply_candle_collision(true)
		for rid: String in spots:
			game._load_room(rid, Vector2(spots[rid][0], spots[rid][1]) * 48.0)
			await _tick(75)
			await _shot("7_" + rid)
		progress.mark_boss_defeated("teacup_lady")
		progress.mark_boss_defeated("pendulum_knight")
		game._load_room("h4", Vector2(16.0, 21.0) * 48.0)
		await _tick(85)
		await _shot("7_h4")
		game._load_room("c2", Vector2(16.0, 21.0) * 48.0)
		await _tick(110)
		await _shot("7_c2")
	print("[PASS] knowledge_route" if ok else "[FAIL] knowledge_route")
	quit(0 if ok else 1)
