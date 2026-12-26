extends SceneTree
## Automated verification for Metroidbrainia expansion:
## - GhostPlatform (layer 5) & Dark Secret Door S1 (a3 <-> c1)
## - Hide-and-Seek Stillness & Mirror Door S2 (h5 <-> t1)
## - 2-Moon Mini-Chime Door S3 (h3 <-> t2)
## - Boss rule solutions: Teacup reflection & chandelier (h4), Knight pillar crash (c2), Witch hide-and-seek (f1)
## - Torn Storybook Notebook (MvBook) & save roundtrip for pages/shortcuts
## - mv_nights 5th-moon double-tap guard & skip safety

var _fails: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		push_error("[FAIL] " + msg)


func _tick(n: int = 1) -> void:
	for _i in n:
		await physics_frame


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame

	var progress := root.get_node_or_null("/root/Progress")
	var catalog = load("res://scripts/mv/mv_catalog.gd")
	_assert(progress != null and catalog != null, "Progress and MvCatalog must load")
	if progress == null or catalog == null:
		quit(1)
		return

	progress.persistence_enabled = false
	progress.reset_new_game()
	progress.intro_seen = true

	var game := (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(game)
	await _tick(6)

	var player = game.get_node("Player")
	var entities = game.get_node("Entities")
	var book = game.get_node("StoryBook")
	var world_map = game.get_node("WorldMap")
	var dialog = game.get_node("StoryDialog")
	player.hp = 99

	# 1. GhostPlatform collision layer 5 (bit 16) + S1 Woods <-> Cellar (a3 <-> c1)
	_assert((player.collision_mask & 16) == 0, "GhostPlatform mask must be OFF while candle is lit")
	game._load_room("a3", catalog.tile_to_world(5.5, 8.8))
	await _tick(2)
	_assert(not entities.try_interact(), "Dark secret door must not be usable while candle is lit")

	player.trigger_candle_input()
	_assert(not progress.candle_lit and (player.collision_mask & 16) != 0, "GhostPlatform mask must be ON in the dark")
	player.place_at(catalog.tile_to_world(5.5, 8.6))
	await _tick(18)
	_assert(player.is_on_floor() and absf(player.global_position.y - 9.0 * 48.0) < 16.0,
		"Player must stand solidly on moonlight ghost_platform in a3 (y=%.1f)" % player.global_position.y)
	_assert(entities.try_interact(), "Dark secret door in a3 must trigger in the dark")
	await _tick(35)
	_assert(game.current_room_id == "c1" and progress.has_shortcut("woods_cellar"),
		"S1 shortcut must travel a3 -> c1 and record woods_cellar")
	# Reverse direction c1 -> a3
	player.place_at(catalog.tile_to_world(5.5, 11.8))
	await _tick(8)
	_assert(entities.try_interact(), "S1 shortcut in c1 must work in reverse")
	await _tick(35)
	_assert(game.current_room_id == "a3", "S1 reverse shortcut must return c1 -> a3")

	# 2. Hide-and-Seek stillness & S2 Mirror Corridor <-> Tower Lower (h5 <-> t1)
	game._load_room("h5", catalog.tile_to_world(28.5, 15.0))
	await _tick(4)
	_assert(not player.is_hiding(), "Player must not be hiding immediately after entering")
	# Stand still in the dark for > 1.5s so hiding activates and mirror eye closes
	await _tick(110)
	_assert(player.is_hiding(), "Standing still in the dark must activate is_hiding()")
	_assert(entities.mirror_doors.size() == 1 and entities.mirror_doors[0].open >= 0.9,
		"Watching mirror in h5 must close its eye and open while hiding")
	_assert(entities.try_interact(), "Open mirror door in h5 must accept interact")
	await _tick(35)
	_assert(game.current_room_id == "t1" and progress.has_shortcut("mirror_tower"),
		"S2 shortcut must travel h5 -> t1 and record mirror_tower")
	# Reverse direction t1 -> h5
	await _tick(110)
	_assert(entities.try_interact(), "S2 reverse mirror in t1 must open while hiding")
	await _tick(35)
	_assert(game.current_room_id == "h5", "S2 reverse mirror must return t1 -> h5")

	# 3. 2-Moon Mini-Chime S3 Attic <-> Clockwork Room (h3 <-> t2)
	game._load_room("h3", catalog.tile_to_world(31.0, 14.0))
	await _tick(4)
	var ring_mini := func(phase: int) -> void:
		for b: Dictionary in entities.mini_bells:
			if int(b.phase) == phase:
				entities.on_player_attack(Rect2(b.pos.x - 24.0, b.pos.y - 12.0, 48.0, 24.0), 1)
	# Must NOT open while candle is lit
	player.trigger_candle_input() # turn ON
	_assert(progress.candle_lit, "Candle should now be ON")
	ring_mini.call(2)
	ring_mini.call(4)
	_assert(entities.chime_doors[0].open < 0.1, "Mini-chime must not open while candle is lit")
	# Must open in the dark with [2, 4]
	player.trigger_candle_input() # turn OFF
	ring_mini.call(2)
	ring_mini.call(4)
	_assert(entities.chime_doors[0].open >= 0.9, "Mini-chime [2, 4] in the dark must open chime_door in h3")
	player.place_at(catalog.tile_to_world(35.0, 14.0))
	await _tick(4)
	_assert(entities.try_interact(), "Open chime door in h3 must allow entering")
	await _tick(35)
	_assert(game.current_room_id == "t2" and progress.has_shortcut("attic_tower"),
		"S3 shortcut must travel h3 -> t2 and record attic_tower")
	# Reverse t2 -> h3
	ring_mini.call(2)
	ring_mini.call(4)
	player.place_at(catalog.tile_to_world(34.2, 11.0))
	await _tick(4)
	_assert(entities.try_interact(), "S3 reverse chime door in t2 must open")
	await _tick(35)
	_assert(game.current_room_id == "h3", "S3 reverse chime door must return t2 -> h3")

	# 4a. Boss 1: Teacup Lady reflection AND chandelier one-shot rule
	progress.reset_new_game()
	progress.intro_seen = true
	player.trigger_candle_input() # OFF for dark chandelier test later
	game._load_room("h4", catalog.tile_to_world(12.0, 21.0))
	await _tick(4)
	if dialog.is_open:
		dialog.close_dialog()
	var hp0: int = entities.boss.hp
	entities._spawn_proj(Vector2(660.0, 940.0), Vector2(-320.0, 0.0), "teacup")
	entities.on_player_attack(Rect2(620.0, 900.0, 80.0, 80.0), 1)
	_assert(entities.projectiles.size() == 1 and entities.projectiles[0].reflected,
		"Player slash must deflect Teacup Lady's teacup projectile")
	for _k in 90:
		await _tick(1)
		if entities.boss.hp < hp0:
			break
	_assert(entities.boss.hp <= hp0 - 4, "Reflected teacup must deal heavy rule damage (was %d, now %d)" % [hp0, entities.boss.hp])
	# Now drop chandelier in the dark -> instant defeat
	var cpos: Vector2 = entities.chandelier.pos
	entities.on_player_attack(Rect2(cpos.x - 40.0, cpos.y - 60.0, 80.0, 80.0), 1)
	_assert(not entities.boss.alive and progress.is_boss_defeated("teacup_lady"),
		"Striking cracked chandelier in the dark must shatter Teacup Lady's curse")

	# 4b. Boss 2: Pendulum Knight lured into Clockwork Pillar in the dark
	game._load_room("c2", catalog.tile_to_world(7.0, 21.0))
	if not progress.candle_lit:
		player.trigger_candle_input() # turn ON near left pillar (tx=5.5)
	await _tick(4)
	if dialog.is_open:
		dialog.close_dialog()
	entities.step(0.05, player)
	if dialog.is_open:
		dialog.close_dialog()
	# Extinguish candle beside left pillar so _last_lit_pos stays near pillar!
	player.trigger_candle_input() # OFF
	player.place_at(catalog.tile_to_world(18.0, 12.0)) # safely up on center platform
	var khp0: int = entities.boss.hp
	entities.boss.state = "charge"
	entities.boss.vel = Vector2(-560.0, 0.0)
	entities.boss.timer = 1.5
	entities.boss.pos = Vector2(360.0, 21.0 * 48.0)
	for _k in 40:
		await _tick(1)
		if entities.boss.hp < khp0:
			break
	_assert(entities.boss.hp <= khp0 - 6 and entities.boss.state == "stunned",
		"Pendulum Knight must crash into clockwork pillar near last light and become stunned")

	# 4c. Boss 3: Hide-and-Seek Witch misses and enters 'searching' while player hides
	game._load_room("f1", catalog.tile_to_world(10.0, 21.0))
	if progress.candle_lit:
		player.trigger_candle_input() # OFF
	await _tick(6)
	if dialog.is_open:
		dialog.close_dialog()
	await _tick(65)
	_assert(player.is_hiding(), "Player must be hiding in f1")
	entities.boss.state = "cast"
	entities.boss.timer = 0.01
	await _tick(4)
	_assert(entities.boss.state == "searching", "Witch must miss and enter 'searching' state when fox hides in the dark")
	var whp0: int = entities.boss.hp
	var wb: Vector2 = entities.boss.pos
	entities.on_player_attack(Rect2(wb.x - 40.0, wb.y - 120.0, 80.0, 100.0), 1)
	_assert(entities.boss.hp == whp0 - 2, "Hitting searching Witch must deal 2x damage")

	# 5. Torn Storybook Pages & MvBook & Map & Save Roundtrip
	game._load_room("a2", catalog.tile_to_world(17.5, 11.0))
	await _tick(5)
	_assert(progress.has_page("p1"), "Touching page p1 in a2 must add it to notebook")
	book.open_book("p1")
	await process_frame
	_assert(book.is_open and paused and book.current_index == 0, "MvBook must open to p1 and pause tree")
	book._step_page(1)
	_assert(book.current_index == 1, "MvBook must step to next page")
	book.close_book()
	_assert(not book.is_open and not paused, "MvBook must close and resume tree")

	# 유령의 말은 수첩에 남고, 종은 위쪽 단추에 가려지지 않는다
	_assert(progress.hear_words("story.ghost_a1") and not progress.hear_words("story.ghost_a1"), "Ghost words are kept once")
	book.open_book()
	book.current_index = book.words_index
	book._refresh()
	_assert(book._rhyme_lbl.text.contains(root.get_node("I18n").t("story.ghost_a1").replace("\n", " ")), "Notebook must show what the ghost said")
	book.close_book()
	game._load_room("a1", catalog.tile_to_world(31.0, 21.0))
	game._snap_camera()
	await _tick(4)
	var tr: Control = game._hud._root.get_node("TopRightButtons")
	for bell: Dictionary in entities.bells:
		var on_screen: Vector2 = root.get_canvas_transform() * (bell.pos as Vector2)
		_assert(not tr.get_global_rect().grow(20.0).has_point(on_screen), "HUD buttons must not cover a bell")

	# 셋째 방에도 촛불이 있고, 불꽃은 제자리에서 멀리까지 쫓아오지 않는다
	game._load_room("a3", catalog.tile_to_world(4.0, 21.0))
	await _tick(4)
	_assert(progress.checkpoint_room == "a3", "Third room must save at its candle")
	game._load_room("a2", catalog.tile_to_world(36.0, 21.0))
	await _tick(240)
	for en: Dictionary in entities.enemies:
		if en.kind == "imp":
			_assert((en.pos as Vector2).distance_to(en.home) < 200.0, "Imp must stay near its perch")

	progress.mark_shortcut("woods_cellar")
	progress.mark_shortcut("mirror_tower")
	world_map.open_map("a2")
	await process_frame
	_assert(world_map.is_open, "Map must render with shortcut arcs and page markers")
	world_map.close_map()

	var snap: Dictionary = progress.to_dict()
	progress.reset_new_game()
	_assert(progress.page_count() == 0 and progress.shortcuts.is_empty(), "Reset clears pages and shortcuts")
	progress.from_dict(snap)
	_assert(progress.words.size() == 1 and progress.words.has("story.ghost_a1"), "Save roundtrip must keep ghost words")
	_assert(progress.has_page("p1") and progress.has_shortcut("woods_cellar") and progress.has_shortcut("mirror_tower"),
		"Save roundtrip must preserve torn pages and discovered shortcuts")

	game.queue_free()
	await process_frame

	# 6. mv_nights 5th-moon rapid double-tap guard
	var nights_script = load("res://scripts/mv/mv_nights.gd")
	nights_script.chapter = "second"
	var nights = (load("res://scenes/mv_nights.tscn") as PackedScene).instantiate()
	root.add_child(nights)
	await process_frame
	nights.scene = "stars"
	nights._listening = false
	nights.busy = false
	nights.star_i = 4
	var last_phase: int = progress.song_phases()[4]
	nights._star_tap(last_phase)
	nights._star_tap(last_phase) # rapid second tap must not crash with out-of-bounds!
	_assert(nights.star_i == 5 and nights.busy, "5th-moon double tap must lock busy cleanly without index crash")
	nights._leaving = true
	nights.queue_free()
	await process_frame

	if _fails.is_empty():
		print("[PASS] metroidbrainia_verify: 3 bidirectional shortcuts, ghost platforms, hide-and-seek, 3 boss rules, MvBook, map, save roundtrip, nights safety all verified")
		quit(0)
	else:
		print("[FAIL] metroidbrainia_verify: %d checks failed" % _fails.size())
		quit(1)
