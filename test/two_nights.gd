extends SceneTree
## Plays both nights with real mouse events. Pass `-- --shots=DIR` with a display to save screenshots.


var n: Node
var shots := ""
var left := false


func _initialize() -> void:
	_run.call_deferred()


func _shot(name: String) -> void:
	if not shots.is_empty():
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots + "/" + name + ".png")


func _sleep(s: float) -> void:
	await create_timer(s).timeout


func _px(p: Vector2) -> Vector2:
	return n._stage.position + p * n._stage.scale.x


func _mouse(p: Vector2, down: int) -> void:
	var e: InputEventMouse
	if down < 0:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down == 1
	e.position = _px(p)
	e.global_position = e.position
	root.push_input(e, true)


func _tap(p: Vector2) -> void:
	_mouse(p, -1)
	_mouse(p, 1)
	await process_frame
	_mouse(p, 0)
	await process_frame


func _drag(a: Vector2, b: Vector2, steps: int = 16) -> void:
	_mouse(a, 1)
	for i in range(1, steps + 1):
		_mouse(a.lerp(b, float(i) / steps), -1)
		await process_frame
	_mouse(b, 0)
	await process_frame


func _until(cond: Callable, limit: float = 60.0) -> bool:
	var t := 0.0
	while t < limit:
		if cond.call():
			return true
		await _sleep(0.05)
		t += 0.05
	push_error("stuck")
	print("[FAIL] two_nights stuck in ", n.scene if is_instance_valid(n) else "?")
	quit(1)
	return false


func _go(cam: float) -> void:
	var right: bool = n.cam < cam
	_mouse(Vector2(954 if right else 46, 330), 1)
	await _until(func(): return (n.cam >= cam - 8.0) if right else (n.cam <= cam + 8.0) or n.scene == "end", 15.0)
	_mouse(Vector2(500, 330), 0)
	await process_frame


func _open(which: String) -> void:
	load("res://scripts/mv/mv_nights.gd").chapter = which
	left = false
	n = (load("res://scenes/mv_nights.tscn") as PackedScene).instantiate()
	n.finished.connect(func(): left = true)
	root.add_child(n)
	await process_frame


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	root.size = Vector2i(1280, 720)
	var progress := root.get_node("/root/Progress")
	progress.persistence_enabled = false
	await _open("first")
	await _until(func(): return n.scene == "match")
	await _shot("n1_match")
	await _drag(Vector2(370, 380), Vector2(630, 382))
	await _until(func(): return n.scene == "explore")
	_mouse(Vector2(330, 330), -1)
	await _sleep(1.2)
	await _shot("n2_bedroom")
	await _tap(Vector2(545, 548))
	await _until(func(): return n.scene == "count" and not n.busy)
	for i in 8:
		await _tap(Vector2(500, 300))
	await _sleep(2.2)
	await _shot("n3_nine")
	await _until(func(): return not n.busy)
	await _tap(Vector2(500, 300))
	await _until(func(): return n.scene == "seek" and not n.busy)
	await _go(700)
	await _tap(Vector2(1215 - n.cam, 300))
	await _until(func(): return n.step == 1 and not n.busy)
	await _shot("n4_curtain")
	await _go(1050)
	await _tap(Vector2(1530 - n.cam, 440))
	await _until(func(): return n.step == 2 and not n.busy)
	await _shot("n5_table")
	await _go(1390)
	var x: float = 2150.0 - n.cam
	await _drag(Vector2(x, 310), Vector2(x - 260, 310), 30)
	await _until(func(): return n.scene == "shoe")
	await _sleep(2.4)
	await _shot("n6_shoe")
	await _until(func(): return n.scene == "back")
	await _go(0)
	await _until(func(): return n.scene == "end")
	await _sleep(2.6)
	await _shot("n7_one_bed")
	await _until(func(): return left)
	print("first night done")
	n.queue_free()
	await _sleep(0.3)

	await _open("second")
	await _until(func(): return n.scene == "table")
	for big: bool in [true, false]:
		for it: Dictionary in n.items:
			if str(it.k).ends_with("B") == big:
				await _drag(it.pos, n.ITEM[it.k][1])
	await _sleep(1.0)
	await _shot("m1_table")
	await _until(func(): return n.scene == "draw")
	var pts := [Vector2(600, 330), Vector2(590, 430), Vector2(700, 430), Vector2(690, 330), Vector2(640, 260), Vector2(610, 220), Vector2(625, 270), Vector2(660, 270), Vector2(675, 220), Vector2(640, 260), Vector2(600, 330)]
	_mouse(pts[0], 1)
	for i in range(1, pts.size()):
		for k in range(1, 7):
			_mouse((pts[i - 1] as Vector2).lerp(pts[i], k / 6.0), -1)
			await process_frame
	_mouse(pts[-1], 0)
	await _sleep(0.3)
	await _shot("m2_draw")
	await _tap(Vector2(750, 555))
	await _sleep(1.6)
	await _shot("m3_awake")
	await _until(func(): return n.scene == "follow")
	_mouse(Vector2(954, 330), 1)
	await _sleep(2.0)
	await _shot("m4_follow")
	await _until(func(): return n.scene == "stars")
	_mouse(Vector2(500, 330), 0)
	await _until(func(): return not n.busy and not n._listening)
	await _tap(n._star_pos(0))  # a wrong note only starts the verse again
	await _sleep(0.3)
	await _until(func(): return not n.busy and not n._listening)
	await _shot("m5_moons")
	for ph: int in progress.song_phases():
		await _tap(n._star_pos(ph))
		await _sleep(0.35)
	await _until(func(): return n.scene == "hide")
	await _sleep(0.6)
	await _shot("m6_blanket")
	await _drag(Vector2(500, 560), Vector2(500, 90), 25)
	await _until(func(): return n.waiting_nine)
	await _tap(Vector2(500, 300))
	await _until(func(): return n.scene == "morning")
	await _sleep(1.0)
	await _until(func(): return n.scene == "done")
	await _shot("m7_morning")
	n._skip.pressed.emit()
	print("[PASS] two_nights" if left else "[FAIL] two_nights")
	quit(0 if left else 1)
