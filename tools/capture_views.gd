extends SceneTree
## Captures 6 representative real-renderer frames into /home/ubuntu/foxletter/game-captures/ for visual inspection.

const OUT_DIR := "/home/ubuntu/foxletter/game-captures"


func _initialize() -> void:
	call_deferred("_run")


func _save(name: String) -> void:
	for _i in 6:
		await process_frame
	var tex := root.get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			img.save_png(OUT_DIR + "/" + name)
			print("[CAPTURED] " + name)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame

	var progress := root.get_node("/root/Progress")
	progress.persistence_enabled = false
	progress.reset_new_game()
	progress.intro_seen = true
	var catalog = load("res://scripts/mv/mv_catalog.gd")

	# 1. Title screen
	var title_scene := load("res://scenes/mv_title.tscn") as PackedScene
	var title := title_scene.instantiate()
	root.add_child(title)
	await _save("01_title.png")
	title.queue_free()
	await process_frame

	# 2. Starting room a1 (Moonlit Woods)
	var game_scene := load("res://scenes/game.tscn") as PackedScene
	var game := game_scene.instantiate()
	root.add_child(game)
	for _i in 8:
		await physics_frame
	await _save("02_woods_a1.png")

	# 3. Cellar c3 with Black Candle OFF (Ghost Vision + Ghost Walls)
	progress.unlock_ability("dash")
	progress.unlock_ability("double")
	progress.unlock_ability("climb")
	progress.unlock_ability("candle")
	progress.collect_letter("l1")
	progress.collect_letter("l2")
	var player = game.get_node("Player")
	game._load_room("c3", catalog.tile_to_world(13.0, 21.0))
	player.trigger_candle_input()  # Candle OFF -> Ghost Vision!
	for _i in 8:
		await physics_frame
	await _save("03_cellar_c3_ghost.png")

	# Turn candle back ON for boss fight
	player.trigger_candle_input()

	# 4. Boss fight h4 (Cracked Teacup Lady)
	game._load_room("h4", catalog.tile_to_world(20.0, 21.0))
	for _i in 6:
		await physics_frame
	var dialog = game.get_node("StoryDialog")
	if dialog.is_open:
		dialog.close_dialog()
	for _i in 6:
		await physics_frame
	await _save("04_boss_h4.png")

	# 4b. Final Clocktower room f1 (Hide-and-Seek Witch)
	game._load_room("f1", catalog.tile_to_world(20.0, 21.0))
	for _i in 6:
		await physics_frame
	if dialog.is_open:
		dialog.close_dialog()
	for _i in 6:
		await physics_frame
	await _save("04b_tower_f1.png")

	# 5. World Map overlay (mark several rooms visited so map renders rich structure)
	for rid: String in ["a1", "a2", "a3", "a4", "h1", "h2", "h3", "h4", "h5", "c1", "c2", "c3", "t1"]:
		progress.mark_visited(rid)
	var world_map = game.get_node("WorldMap")
	world_map.open_map("h4")
	await _save("05_world_map.png")
	world_map.close_map()

	# 6. True Ending ("찾았다, 언니.")
	for lid: String in progress.LETTER_ORDER:
		progress.collect_letter(lid)
	dialog.open_ending(true)
	await _save("06_true_ending.png")
	dialog.close_dialog()

	game.queue_free()
	await process_frame
	print("[DONE] captures complete")
	quit(0)
