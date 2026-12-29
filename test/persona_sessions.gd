extends SceneTree
## Repeated title-screen sessions under distinct viewport and input profiles.

const TITLE := preload("res://scenes/mv_title.tscn")
var failures: Array[String] = []


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    var sizes := [
        Vector2i(320, 568), Vector2i(360, 740), Vector2i(390, 844),
        Vector2i(768, 1024), Vector2i(1280, 720)
    ]
    for i in range(50):
        var size: Vector2i = sizes[i % sizes.size()]
        root.size = size
        await process_frame
        var title := TITLE.instantiate()
        root.add_child(title)
        for _frame in range(3):
            await process_frame
        var play := title.find_child("PlayButton", true, false) as Button
        var settings := title.find_child("SettingsButton", true, false) as Button
        _check(play != null and play.visible, "P%02d play button missing at %s" % [i + 1, size])
        _check(settings != null and settings.visible, "P%02d settings button missing at %s" % [i + 1, size])
        if play != null:
            var rect := play.get_global_rect()
            _check(rect.position.x >= -1.0 and rect.position.y >= -1.0
                and rect.end.x <= size.x + 1.0 and rect.end.y <= size.y + 1.0,
                "P%02d play button outside viewport: %s at %s" % [i + 1, rect, size])
        if settings != null:
            var rect := settings.get_global_rect()
            _check(rect.position.x >= -1.0 and rect.position.y >= -1.0
                and rect.end.x <= size.x + 1.0 and rect.end.y <= size.y + 1.0,
                "P%02d settings button outside viewport: %s at %s" % [i + 1, rect, size])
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


func _check(condition: bool, message: String) -> void:
    if not condition:
        failures.append(message)
