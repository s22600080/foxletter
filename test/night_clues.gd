extends SceneTree
## First-night clues stay honest (footprints lie on the floor and lead to the hiding place, the
## "not me" line has no tap prompt and moves on by itself) and the HUD never covers the forest bells.
## Pass `-- --shots=DIR` with a display to save screenshots.

var shots := ""
var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, what: String) -> void:
	if not cond:
		bad += 1
		print("[FAIL] ", what)


func _shot(name: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots + "/" + name + ".png")


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	root.size = Vector2i(1280, 720)
	root.get_node("/root/Progress").persistence_enabled = false
	var n: Node = (load("res://scenes/mv_nights.tscn") as PackedScene).instantiate()
	root.add_child(n)
	while n.scene != "match":
		await process_frame

	# Counting: the ninth count is not the player's, and nothing asks for a tap there.
	n.scene = "explore"
	n._start_count()
	while n.busy:
		await process_frame
	for i in 8:
		n._count_tap()
	while n.busy:
		await process_frame
	_ok(n._count == 9, "ninth count")
	await create_timer(2.6).timeout
	await _shot("not_me")
	await create_timer(1.2).timeout
	_ok(n._count == 10, "moves on by itself")
	while n.scene != "seek" or n.busy:
		await process_frame

	# Footprints: from every place in the house they walk toward the goal and never past it.
	for step in 3:
		for cam: float in [0.0, 350.0, 715.0, 1050.0, 1400.0]:
			n.step = step
			n.cam = cam
			n.target = 240.0
			n._marks.clear()
			n._next_step = 99.0
			await n._footsteps()
			var goal: float = n.SPOT[step]
			var last := INF
			_ok(n._marks.size() >= 3, "prints for step %d at %d" % [step, cam])
			for m: Dictionary in n._marks:
				var d := absf(goal - float(m.x))
				_ok(m.floor and d <= last, "step %d at %d leads to the goal" % [step, cam])
				last = d
			if absf(goal - cam - 500.0) < 480.0:
				_ok(last <= 60.0, "step %d at %d ends at the goal" % [step, cam])
			await _shot("prints_%d_%d" % [step, cam])
	n.queue_free()
	await process_frame

	# Bells: from the ledges below them the whole belfry is under the HUD row.
	var g: Node = (load("res://scenes/game.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 10:
		await process_frame
	if g._dialog != null and g._dialog.has_method("close"):
		g._dialog.close()
	paused = false
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(890, 700)]:
		root.size = size
		for spot: Vector2 in [Vector2(21.5, 15.0), Vector2(27.0, 16.0), Vector2(31.0, 11.0), Vector2(23.0, 21.0)]:
			g._player.global_position = spot * 48.0
			g._player.velocity = Vector2.ZERO
			await process_frame
			g._player.global_position = spot * 48.0
			g._snap_camera()
			await process_frame
			var xf: Transform2D = g._player.get_viewport().get_canvas_transform()
			var tr: Control = g._hud._root.get_node("TopRightButtons")
			var beam: float = (xf * Vector2(0.0, g._entities.bells[0].pos.y - 150.0)).y
			var feet: float = (xf * g._player.global_position).y
			var h := root.get_visible_rect().size.y
			_ok(feet < h - 40.0, "player on screen at %s" % spot)
			if spot.y < 20.0:
				_ok(beam >= tr.position.y + tr.size.y, "bells clear of the HUD at %s %s (%.0f)" % [spot, size, beam])
			await _shot("bells_%d_%d_%d" % [size.x, spot.x, spot.y])
	print("[PASS] night_clues" if bad == 0 else "[FAIL] night_clues %d" % bad)
	quit(0 if bad == 0 else 1)
