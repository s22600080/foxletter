extends RefCounted
## 키보드 조작키 바꾸기. 기본 키를 새 키로 바꾼 표만 저장한다. 게임패드·터치는 그대로다.

const SAVE_PATH := "user://controls.json"
## [이름 키, 기본 키]
const ROWS := [
	["left", KEY_A], ["right", KEY_D], ["up", KEY_W], ["down", KEY_S], ["jump", KEY_SPACE],
	["attack", KEY_J], ["interact", KEY_E], ["map", KEY_M], ["book", KEY_B],
	["secret1", KEY_K], ["secret2", KEY_C],
]
const ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"jump", &"attack", &"interact", &"map", &"book", &"dash", &"candle"]
## 메뉴와 음량에 쓰는 키는 조작키로 받지 않는다.
const RESERVED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_MINUS, KEY_EQUAL, KEY_PLUS]

static var _defaults: Dictionary = {}
static var _map: Dictionary = {}


static func load_and_apply() -> void:
	_map = {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			for row in ROWS:
				var value: Variant = parsed.get(str(row[1]))
				if value is float and int(value) > 0 and not int(value) in RESERVED:
					_map[int(row[1])] = int(value)
	_apply()


static func key_for(default_key: int) -> int:
	return _map.get(default_key, default_key)


static func key_name(default_key: int) -> String:
	return OS.get_keycode_string(key_for(default_key))


## 이미 다른 줄이 쓰는 키를 고르면 두 줄의 키를 서로 맞바꾼다.
static func rebind(default_key: int, new_key: int) -> bool:
	if new_key in RESERVED or new_key == KEY_NONE:
		return false
	var old := key_for(default_key)
	for row in ROWS:
		if int(row[1]) != default_key and key_for(row[1]) == new_key:
			_map[int(row[1])] = old
	_map[default_key] = new_key
	for key: int in _map.keys():
		if _map[key] == key:
			_map.erase(key)
	_apply()
	_save()
	return true


static func reset() -> void:
	_map = {}
	_apply()
	_save()


static func hint() -> String:
	return "이동: %s / %s · 점프: %s · 공격: %s · 살펴보기: %s\n지도: %s · 수첩: %s · 일시정지: Esc · 그리고 %s, %s" % [
		key_name(KEY_A), key_name(KEY_D), key_name(KEY_SPACE), key_name(KEY_J), key_name(KEY_E),
		key_name(KEY_M), key_name(KEY_B), key_name(KEY_K), key_name(KEY_C)]


static func _save() -> void:
	var out := {}
	for key: int in _map:
		out[str(key)] = _map[key]
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(out))


static func _apply() -> void:
	var taken: Array = _map.values()
	for action in ACTIONS:
		if not InputMap.has_action(action):
			continue
		if not _defaults.has(action):
			_defaults[action] = InputMap.action_get_events(action)
		InputMap.action_erase_events(action)
		var used: Array = []
		for event: InputEvent in _defaults[action]:
			if not event is InputEventKey:
				InputMap.action_add_event(action, event)
				continue
			var code: int = event.physical_keycode
			if _map.has(code):
				code = _map[code]
			elif code in taken:
				continue  # 다른 조작에 준 키는 여기서 뺀다.
			if code in used:
				continue
			used.append(code)
			var replaced := InputEventKey.new()
			replaced.physical_keycode = code as Key
			InputMap.action_add_event(action, replaced)
