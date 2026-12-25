extends SceneTree
## Minimal bounded verification for "여우와 잊힌 글자" Metroidvania core mechanics.

var _fails: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		push_error("[FAIL] " + msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame

	var progress := root.get_node_or_null("/root/Progress")
	_assert(progress != null, "Progress autoload must exist")
	if progress == null:
		quit(1)
		return

	var catalog = load("res://scripts/mv/mv_catalog.gd")
	_assert(catalog != null, "MvCatalog script must load")
	if catalog == null:
		quit(1)
		return

	# Disable disk save mutations during test
	progress.persistence_enabled = false
	progress.reset_new_game()
	progress.intro_seen = true

	var title_scene := load("res://scenes/mv_title.tscn") as PackedScene
	var game_scene := load("res://scenes/game.tscn") as PackedScene
	_assert(title_scene != null and game_scene != null, "Title and game scenes must load")
	if title_scene == null or game_scene == null:
		quit(1)
		return

	# 1. Title scene instantiates cleanly with localized Korean title
	var title := title_scene.instantiate()
	root.add_child(title)
	await process_frame
	await process_frame
	var title_lbl := title.find_child("GameTitle", true, false) as Label
	_assert(title_lbl != null and title_lbl.text == "여우와 잊힌 글자", "Title label must display Korean game name")
	var lic_btn := title.find_child("OpenSourceLicensesButton", true, false) as Button
	_assert(lic_btn != null, "Open Source Licenses button must exist on title screen")
	title.queue_free()
	await process_frame

	# 2. All 16 rooms load with symmetric exits and unique grid coords
	var idx: Array = catalog.load_index()
	_assert(idx.size() == 16, "Expected 16 rooms in index, got %d" % idx.size())
	var by_id := {}
	var grids := {}
	for r: Dictionary in idx:
		by_id[r.id] = catalog.load_room(str(r.id))
		_assert(not (by_id[r.id] as Dictionary).is_empty(), "Room %s failed to load" % r.id)
		var gkey := "%d,%d" % [int(r.grid[0]), int(r.grid[1])]
		_assert(not grids.has(gkey), "Duplicate grid coord %s" % gkey)
		grids[gkey] = r.id
	var opp := {"left": "right", "right": "left", "up": "down", "down": "up"}
	for rid: String in by_id:
		var exits: Dictionary = by_id[rid].get("exits", {})
		for dir: String in exits:
			var target_id: String = exits[dir].to
			_assert(by_id.has(target_id), "Exit %s->%s target missing" % [rid, target_id])
			var back: Dictionary = by_id[target_id].get("exits", {})
			_assert(back.has(opp[dir]) and back[opp[dir]].to == rid, "Asymmetric exit %s.%s -> %s" % [rid, dir, target_id])

	# 3. Boot gameplay scene, test movement, jump, attack, dash, candle ghost-wall mask
	var game := game_scene.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await physics_frame
	await physics_frame

	var player = game.get_node("Player")
	var entities = game.get_node("Entities")
	var world_map = game.get_node("WorldMap")
	var dialog = game.get_node("StoryDialog")

	_assert(game.current_room_id == "a1", "Initial room must be a1")
	_assert(player.hp == player.max_hp and player.max_hp >= 4, "Player starts at full HP")

	# Test jump action from ground
	var y_before: float = player.global_position.y
	player.trigger_jump_input()
	for _i in 8:
		await physics_frame
	_assert(player.global_position.y < y_before - 10.0, "Jump must lift player upward")

	# Every action works from the first minute: a new game carries no locks at all
	player.facing = 1
	player.trigger_dash_input()
	_assert(player.velocity.x > 500.0, "Dash must work in a brand new game")

	# Test Black Candle ghost wall collision mask toggle (layer 4 -> bit 8)
	_assert((player.collision_mask & 8) != 0, "GhostWall mask must be ON while candle is lit")
	player.trigger_candle_input()
	_assert(not progress.candle_lit, "Candle toggle must turn candle OFF")
	_assert((player.collision_mask & 8) == 0, "GhostWall mask must be OFF while candle is extinguished")
	player.trigger_candle_input()
	_assert(progress.candle_lit and (player.collision_mask & 8) != 0, "Candle toggle must restore GhostWall mask")

	# 4. Test room load into c3 (ghost wall room) and h4 (boss room)
	game._load_room("c3", catalog.tile_to_world(4.0, 21.0))
	await process_frame
	_assert(game.current_room_id == "c3" and progress.is_visited("c3"), "Room c3 loads and marks visited")

	game._load_room("h4", catalog.tile_to_world(10.0, 21.0))
	await physics_frame
	entities.step(0.05, player)
	_assert(not entities.boss.is_empty() and entities.boss.started, "Boss teacup_lady must trigger when player enters arena")
	if dialog.is_open:
		dialog.close_dialog()
	var bpos: Vector2 = entities.boss.pos
	var hit_box := Rect2(bpos.x - 40.0, bpos.y - 120.0, 80.0, 100.0)
	for _k in 40:
		if not entities.boss.alive:
			break
		entities.on_player_attack(hit_box, 1)
	_assert(not entities.boss.alive and progress.is_boss_defeated("teacup_lady"), "Boss must die from player attacks and persist")

	# 5. Test Map overlay and Letter collection -> True Ending ("찾았다, 언니.")
	world_map.open_map("h4")
	_assert(world_map.is_open and paused, "World map opens and pauses tree")
	world_map.close_map()
	_assert(not world_map.is_open and not paused, "World map closes and resumes tree")

	# Knowing is the only key: collecting all letters is not enough for the true ending
	for lid: String in progress.LETTER_ORDER:
		progress.hear_letter(lid)
	_assert(progress.letter_count() == 5, "All 5 letters heard")
	_assert(not progress.record_ending(), "Hearing letters alone must not give the true ending")

	# A new game with an empty journal can sing the song in the first room right away
	progress.reset_new_game()
	game._load_room("a1", catalog.tile_to_world(5.5, 21.0))
	await physics_frame
	var ring := func(phase: int) -> void:
		for b: Dictionary in entities.bells:
			if int(b.phase) == phase:
				entities.on_player_attack(Rect2(b.pos.x - 30.0, b.pos.y - 10.0, 60.0, 20.0), 1)
	_assert(entities.bells.size() == 5, "Five bells hang in the first room")
	for ph: int in progress.song_phases():
		ring.call(ph)
	_assert(not progress.lullaby_sung, "The song must not count while the candle is lit")
	player.trigger_candle_input()
	for ph: int in [0, 1, 2, 3, 4]:
		ring.call(ph)
	_assert(not progress.lullaby_sung, "A wrong order must not open the gate")
	for ph: int in progress.song_phases():
		ring.call(ph)
	_assert(progress.lullaby_sung, "The right order in the dark must open the gate")
	game._load_room("f1", catalog.tile_to_world(20.0, 21.0))
	await physics_frame
	entities.step(0.05, player)
	_assert(entities.boss.asleep and not entities.boss.started, "The witch sleeps after the lullaby")
	_assert(entities.sister_obj.node.visible, "The sister can be reached while the witch sleeps")
	var is_true: bool = progress.record_ending()
	_assert(is_true and progress.true_ending, "Singing the whole lullaby gives the true ending")
	progress.hear_letter("l3")
	progress.mark_boss_defeated("teacup_lady")
	dialog.open_ending(is_true)
	await process_frame
	_assert(dialog.is_open and dialog._ending_quote.text == "“찾았다, 언니.”", "Ending displays iconic sister line")
	dialog.close_dialog()

	# 6. Save dictionary roundtrip
	var snap: Dictionary = progress.to_dict()
	progress.reset_new_game()
	_assert(progress.letter_count() == 0 and not progress.lullaby_sung, "Reset clears progress")
	progress.from_dict(snap)
	_assert(progress.has_letter("l3") and not progress.lullaby_sung and progress.is_boss_defeated("teacup_lady"), "Save roundtrip restores full state")

	game.queue_free()
	await process_frame

	if _fails.is_empty():
		print("[PASS] mv_verify: 16 rooms, open actions, bell song, candle ghost-wall, boss combat, map, true ending, save roundtrip verified")
		quit(0)
	else:
		print("[FAIL] %d checks failed" % _fails.size())
		quit(1)
