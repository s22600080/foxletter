extends SceneTree
## The floating joystick must not keep walking after the mouse button is no longer held,
## even when the release never arrived (released over a button or outside the window).

const TOUCH := preload("res://scripts/touch_input.gd")


func _initialize() -> void:
	_run.call_deferred()


func _mouse(touch: Node, x: float, held: bool, pressed: Variant = null) -> void:
	var e: InputEventMouse
	if pressed == null:
		e = InputEventMouseMotion.new()
	else:
		e = InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	e.position = Vector2(x, 400)
	touch._unhandled_input(e)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var touch: Node = TOUCH.new()
	root.add_child(touch)
	await process_frame
	_mouse(touch, 300, true, true)
	_mouse(touch, 400, true)
	var dragging: bool = touch.vector.x > 0.5
	_mouse(touch, 420, false)  # the release was lost; the mouse only hovers now
	var stopped: bool = touch.vector == Vector2.ZERO
	_mouse(touch, 100, false)
	stopped = stopped and touch.vector == Vector2.ZERO
	print("drag walks: ", dragging, " / hover after lost release stops: ", stopped)
	quit(0 if dragging and stopped else 1)
