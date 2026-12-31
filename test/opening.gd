extends SceneTree
## A new game opens with hide-and-seek: hide, the count stops at eight, the house is changed,
## and walking back to the bedroom ends the chapter. Pass `-- --shots=DIR` with a display.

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
	var script: GDScript = load("res://scripts/mv/mv_nights.gd")
	script.chapter = "opening"
	var n: Node = (load("res://scenes/mv_nights.tscn") as PackedScene).instantiate()
	var done := [false]
	n.finished.connect(func(): done[0] = true)
	script.next_scene = "res://scenes/mv_title.tscn"
	root.add_child(n)
	var progress: Node = root.get_node("/root/Progress")
	_ok(not n._skip.visible, "no skip the first time")
	await create_timer(2.0).timeout
	await _shot("1_talk")
	while n.scene != "op_hide":
		await process_frame
	n.cam = 700.0
	await create_timer(3.0).timeout
	await _shot("2_hide")
	n._touch_thing("table")
	_ok(n.scene == "op_hidden", "hid under the table")
	n._come_out()
	_ok(n.scene == "op_hidden", "cannot leave before the count stops")
	while not n._can_come_out:
		await process_frame
	await _shot("3_hidden")
	n._come_out()
	await create_timer(1.5).timeout
	await _shot("4_out")
	_ok(n.scene == "op_out" and n._changed, "house changed")
	n.cam = 0.0
	n._move = -1
	await create_timer(3.0).timeout
	await _shot("5_room")
	var waited := 0.0
	while not done[0] and waited < 40.0:
		await create_timer(0.5).timeout
		waited += 0.5
	_ok(done[0], "chapter ends on its own")
	_ok(progress.opening_seen, "skippable from the second time")
	progress.reset_new_game()
	_ok(progress.opening_seen, "a new game keeps that")
	print("opening: ", "OK" if bad == 0 else "%d failed" % bad)
	quit(1 if bad else 0)
