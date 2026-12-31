extends Node
## Persistent store for rooms, checkpoints, bosses and the journal of heard letters.
## Nothing here unlocks movement: every action works from the first minute. What opens the
## game is what the player knows, so a finished player can reach the true ending right away.

signal progress_changed

const SAVE_PATH := "user://fox_progress.json"
const LETTER_GLYPHS := {
	"l1": "달",
	"l2": "님",
	"l3": "도",
	"l4": "자",
	"l5": "요",
}
const LETTER_ORDER := ["l1", "l2", "l3", "l4", "l5"]
const LETTER_PHASE := {"l1": 4, "l2": 1, "l3": 3, "l4": 0, "l5": 2}
const PAGE_ORDER := ["p1", "p2", "p3", "p4", "p5", "p6"]
const BASE_HP_BONUS := 1

var persistence_enabled := true
var started := false
var intro_seen := false
var opening_seen := false  # 새로 시작해도 남는다: 두 번째부터 첫머리를 건너뛸 수 있다.
var heard: Array[String] = []
var pages: Array[String] = []
var words: Array[String] = []  # 유령에게 들은 말(문장 키). 다시 읽는 데만 쓴다.
var shortcuts: Array[String] = []
var bosses: Dictionary = {}
var visited: Dictionary = {}
var checkpoint_room := "a1"
var checkpoint_pos := Vector2(180.0, 1008.0)
var candle_lit := true
var deaths := 0
var play_seconds := 0.0
var finished := false
var true_ending := false
## Lives only for this sitting: the song has to be known, not saved.
var lullaby_sung := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset_fields()
	load_save()


func _reset_fields() -> void:
	started = false
	intro_seen = false
	heard = []
	pages = []
	words = []
	shortcuts = []
	lullaby_sung = false
	bosses = {"teacup_lady": false, "pendulum_knight": false, "witch": false}
	visited = {"a1": true}
	checkpoint_room = "a1"
	checkpoint_pos = Vector2(180.0, 1008.0)
	candle_lit = true
	deaths = 0
	play_seconds = 0.0
	finished = false
	true_ending = false


func has_save() -> bool:
	return started


func reset_new_game() -> void:
	_reset_fields()
	started = true
	save()
	progress_changed.emit()


func has_letter(id: String) -> bool:
	return heard.has(id)


## Writes a letter into the journal. The journal only reminds the player; it opens nothing.
func hear_letter(id: String) -> bool:
	if not LETTER_GLYPHS.has(id) or heard.has(id):
		return false
	heard.append(id)
	save()
	progress_changed.emit()
	return true


func letter_phase(id: String) -> int:
	return int(LETTER_PHASE.get(id, 0))


## The bell order that sings 달님도 자요. Never shown to the player.
func song_phases() -> Array[int]:
	var out: Array[int] = []
	for id: String in LETTER_ORDER:
		out.append(letter_phase(id))
	return out


func letter_count() -> int:
	return heard.size()


func glyph_for(id: String) -> String:
	return str(LETTER_GLYPHS.get(id, "?"))


## Records a torn storybook page in the notebook. Pages only hold drawings & rhymes; they open nothing.
func collect_page(id: String) -> bool:
	if not PAGE_ORDER.has(id) or pages.has(id):
		return false
	pages.append(id)
	save()
	progress_changed.emit()
	return true


func has_page(id: String) -> bool:
	return pages.has(id)


func page_count() -> int:
	return pages.size()


## 유령에게 들은 말을 수첩에 남긴다. 아무것도 열지 않는다.
func hear_words(key: String) -> bool:
	if not key.begins_with("story.ghost_") or words.has(key):
		return false
	words.append(key)
	save()
	progress_changed.emit()
	return true


## Records a discovered loop shortcut purely so the world map draws its dotted arc.
func mark_shortcut(id: String) -> bool:
	if id.is_empty() or shortcuts.has(id):
		return false
	shortcuts.append(id)
	save()
	progress_changed.emit()
	return true


func has_shortcut(id: String) -> bool:
	return shortcuts.has(id)


func is_boss_defeated(id: String) -> bool:
	return bool(bosses.get(id, false))


func mark_boss_defeated(id: String) -> void:
	if not bosses.has(id):
		return
	bosses[id] = true
	save()
	progress_changed.emit()


func mark_visited(room_id: String) -> void:
	if not visited.get(room_id, false):
		visited[room_id] = true
		save()
		progress_changed.emit()


func is_visited(room_id: String) -> bool:
	return bool(visited.get(room_id, false))


func visited_count() -> int:
	var n := 0
	for k: Variant in visited:
		if visited[k]:
			n += 1
	return n


func set_checkpoint(room_id: String, pos: Vector2) -> void:
	checkpoint_room = room_id
	checkpoint_pos = pos
	started = true
	save()
	progress_changed.emit()


func toggle_candle() -> bool:
	candle_lit = not candle_lit
	progress_changed.emit()
	return true


func max_hp() -> int:
	var base := 4
	var tuning := get_node_or_null("/root/TuningStore")
	if tuning != null and tuning.has_method("get_value"):
		base = clampi(roundi(float(tuning.get_value("player_max_hp"))), 3, 7)
	return base + BASE_HP_BONUS


func record_death() -> void:
	deaths += 1
	save()


func record_ending() -> bool:
	finished = true
	var is_true := lullaby_sung
	if is_true:
		true_ending = true
	save()
	progress_changed.emit()
	return is_true


func to_dict() -> Dictionary:
	return {
		"version": 1,
		"started": started,
		"intro_seen": intro_seen,
		"opening_seen": opening_seen,
		"heard": heard.duplicate(),
		"pages": pages.duplicate(),
		"words": words.duplicate(),
		"shortcuts": shortcuts.duplicate(),
		"bosses": bosses.duplicate(true),
		"visited": visited.duplicate(true),
		"checkpoint_room": checkpoint_room,
		"checkpoint_pos": [checkpoint_pos.x, checkpoint_pos.y],
		"candle_lit": candle_lit,
		"deaths": deaths,
		"play_seconds": play_seconds,
		"finished": finished,
		"true_ending": true_ending,
	}


func from_dict(data: Dictionary) -> void:
	_reset_fields()
	started = bool(data.get("started", false))
	intro_seen = bool(data.get("intro_seen", false))
	opening_seen = bool(data.get("opening_seen", false))
	if data.get("heard") is Array:
		for k: Variant in data.heard:
			if LETTER_GLYPHS.has(str(k)) and not heard.has(str(k)):
				heard.append(str(k))
	elif data.get("letters") is Dictionary:  # saves made before the journal existed
		for k: String in LETTER_ORDER:
			if bool(data.letters.get(k, false)):
				heard.append(k)
	if data.get("pages") is Array:
		for p: Variant in data.pages:
			if PAGE_ORDER.has(str(p)) and not pages.has(str(p)):
				pages.append(str(p))
	if data.get("words") is Array:
		for w: Variant in data.words:
			var key := str(w)
			if key.begins_with("story.ghost_") and not words.has(key):
				words.append(key)
	if data.get("shortcuts") is Array:
		for sc: Variant in data.shortcuts:
			var sid := str(sc)
			if not sid.is_empty() and not shortcuts.has(sid):
				shortcuts.append(sid)
	if data.get("bosses") is Dictionary:
		for k: String in bosses.keys():
			bosses[k] = bool(data.bosses.get(k, false))
	if data.get("visited") is Dictionary:
		visited.clear()
		for k: Variant in data.visited:
			if bool(data.visited[k]):
				visited[str(k)] = true
		if visited.is_empty():
			visited["a1"] = true
	checkpoint_room = str(data.get("checkpoint_room", "a1"))
	var cp: Variant = data.get("checkpoint_pos", [180.0, 1008.0])
	if cp is Array and cp.size() >= 2:
		checkpoint_pos = Vector2(float(cp[0]), float(cp[1]))
	_check_place()
	candle_lit = bool(data.get("candle_lit", true))
	deaths = maxi(0, int(data.get("deaths", 0)))
	play_seconds = maxf(0.0, float(data.get("play_seconds", 0.0)))
	finished = bool(data.get("finished", false))
	true_ending = bool(data.get("true_ending", false))


## 없는 방이나 방 밖의 자리가 적힌 저장은 처음 촛불로 되돌린다
func _check_place() -> void:
	var path := "res://data/rooms/%s.json" % checkpoint_room
	var room: Variant = null
	if checkpoint_room.is_valid_identifier() and checkpoint_room != "index" and FileAccess.file_exists(path):
		room = JSON.parse_string(FileAccess.get_file_as_string(path))
	if room is Dictionary and room.get("size") is Array:
		var limit := Vector2(float(room.size[0]), float(room.size[1])) * 48.0
		if checkpoint_pos.is_finite() and Rect2(Vector2.ZERO, limit).has_point(checkpoint_pos):
			return
	checkpoint_room = "a1"
	checkpoint_pos = Vector2(180.0, 1008.0)


const RECORD_PATH := "user://records.json"

## 이 기기에서 가장 빨리 끝낸 시간. 새 기록이면 true. 처음부터 다시 시작해도 남는다.
func record_time(kind: String) -> bool:
	var all := best_times()
	if all.has(kind) and float(all[kind]) <= play_seconds:
		return false
	all[kind] = play_seconds
	if persistence_enabled:
		var f := FileAccess.open(RECORD_PATH, FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(all))
	return true


func best_times() -> Dictionary:
	if not persistence_enabled or not FileAccess.file_exists(RECORD_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECORD_PATH))
	return parsed if parsed is Dictionary else {}


func save() -> bool:
	if not persistence_enabled:
		return true
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if not ok:
		return false
	return DirAccess.rename_absolute(tmp, SAVE_PATH) == OK


func load_save() -> bool:
	if not persistence_enabled or not FileAccess.file_exists(SAVE_PATH):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary or int(parsed.get("version", 0)) != 1:
		return false
	from_dict(parsed)
	return true
