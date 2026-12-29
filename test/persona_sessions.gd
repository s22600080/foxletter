extends SceneTree
## Repeated title-screen sessions under distinct viewport profiles.

var failures: Array[String] = []


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    var progress := root.get_node_or_null("/root/Progress")
    if progress == null:
        push_error("Progress autoload missing")
        quit(1)
        return
    progress.persistence_enabled = false
    progress.reset_new_game()
    var title_scene := load("res://scenes/mv_title.tscn") as PackedScene
    if title_scene == null:
        push_error("Title scene failed to load")
        quit(1)
        return
    var sizes := [
        Vector2i(320, 568), Vector2i(360, 740), Vector2i(390, 844),
        Vector2i(768, 1024), Vector2i(1280, 720)
    ]
    for i in range(50):
        var size: Vector2i = sizes[i % sizes.size()]
        root.size = size
        await process_frame
        var title := title_scene.instantiate()
        root.add_child(title)
        for _frame in range(3):
            await process_frame
        var title_label := title.find_child("GameTitle", true, false) as Label
        var buttons: Array[Button] = []
        _collect_buttons(title, buttons)
        _check(title_label != null and title_label.visible, "P%02d title label missing at %s" % [i + 1, size])
        _check(buttons.size() >= 2, "P%02d menu controls missing (%d) at %s" % [i + 1, buttons.size(), size])
        for button: Button in buttons:
            var rect := button.get_global_rect()
            _check(rect.position.x >= -1.0 and rect.position.y >= -1.0
                and rect.end.x <= size.x + 1.0 and rect.end.y <= size.y + 1.0,
                "P%02d button outside viewport: %s at %s" % [i + 1, rect, size])
        title.queue_free()
        await process_frame
        if (i + 1) % 10 == 0:
            print("[PERSONA] %d/50 title sessions" % (i + 1))
    if failures.is_empty():
        print("[PASS] 50 isolated title-screen persona sessions across five viewport profiles")
        quit(0)
    else:
        for failure in failures:
            push_error(failure)
        quit(1)


func _collect_buttons(node: Node, output: Array[Button]) -> void:
    for child: Node in node.get_children():
        if child is Button:
            output.append(child as Button)
        _collect_buttons(child, output)


func _check(condition: bool, message: String) -> void:
    if not condition:
        failures.append(message)
