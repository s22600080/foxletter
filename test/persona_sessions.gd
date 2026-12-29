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
    var game_scene := load("res://scenes/game.tscn") as PackedScene
    _check(game_scene != null, "Gameplay scene failed to load")
    if game_scene != null:
        for i in range(50):
            paused = false
            progress.reset_new_game()
            progress.intro_seen = true
            var game := game_scene.instantiate()
            root.add_child(game)
            for _frame in range(3):
                await physics_frame
            var player := game.get_node_or_null("Player")
            var world_map := game.get_node_or_null("WorldMap")
            _check(player != null, "P%02d player missing in gameplay session" % [i + 1])
            if player != null:
                var settle_timer := create_timer(1.0)
                while settle_timer.time_left > 0.0 and not player.is_on_floor():
                    await physics_frame
                match i % 6:
                    0:
                        var before_y: float = player.global_position.y
                        player.trigger_jump_input()
                        for _frame in range(8):
                            await physics_frame
                        _check(player.global_position.y < before_y - 10.0, "P%02d jump input failed" % [i + 1])
                    1:
                        player.facing = 1
                        player.trigger_dash_input()
                        _check(player.velocity.x > 500.0, "P%02d dash input failed" % [i + 1])
                    2:
                        player.trigger_candle_input()
                        _check(not progress.candle_lit, "P%02d candle did not extinguish" % [i + 1])
                        player.trigger_candle_input()
                        _check(progress.candle_lit, "P%02d candle did not relight" % [i + 1])
                    3:
                        _check(world_map != null, "P%02d map overlay missing" % [i + 1])
                        if world_map != null:
                            world_map.open_map("a1")
                            _check(world_map.is_open and paused, "P%02d map did not pause gameplay" % [i + 1])
                            world_map.close_map()
                            _check(not world_map.is_open and not paused, "P%02d map did not resume gameplay" % [i + 1])
                    4:
                        # Repeated-action profile: candle state must remain reversible.
                        var initial_candle: bool = progress.candle_lit
                        player.trigger_candle_input()
                        _check(progress.candle_lit != initial_candle, "P%02d first candle toggle failed" % [i + 1])
                        player.trigger_candle_input()
                        _check(progress.candle_lit == initial_candle, "P%02d second candle toggle did not restore state" % [i + 1])
                        player.trigger_candle_input()
                        _check(progress.candle_lit != initial_candle, "P%02d third candle toggle failed" % [i + 1])
                    5:
                        # Navigation-heavy profile: open/close the map twice and verify pause recovery.
                        _check(world_map != null, "P%02d map overlay missing" % [i + 1])
                        if world_map != null:
                            for _attempt in range(2):
                                world_map.open_map("a1")
                                _check(world_map.is_open and paused, "P%02d map did not pause on attempt %d" % [i + 1, _attempt + 1])
                                world_map.close_map()
                                _check(not world_map.is_open and not paused, "P%02d map did not resume on attempt %d" % [i + 1, _attempt + 1])
            game.queue_free()
            await process_frame
            paused = false
            if (i + 1) % 10 == 0:
                print("[PERSONA] %d/50 gameplay sessions" % (i + 1))
    if failures.is_empty():
        print("[PASS] 50 isolated title and gameplay persona sessions across five viewport profiles")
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
