extends RefCounted
class_name MvCatalog
## Central registry for rooms, zones, abilities, letters, and art textures.

const TILE := 48.0
const ROOM_W := 40
const ROOM_H := 24
const ROOM_PIXEL_W := ROOM_W * TILE
const ROOM_PIXEL_H := ROOM_H * TILE

const ZONE_BG := {
	"woods": "res://assets/fox/zones/woods_bg.png",
	"house": "res://assets/fox/zones/house_bg.png",
	"cellar": "res://assets/fox/zones/cellar_bg.png",
	"tower": "res://assets/fox/zones/tower_bg.png",
}

const ZONE_TILE := {
	"woods": "res://assets/fox/tiles/woods_tile.png",
	"house": "res://assets/fox/tiles/house_tile.png",
	"cellar": "res://assets/fox/tiles/cellar_tile.png",
	"tower": "res://assets/fox/tiles/tower_tile.png",
}

const ZONE_TRIM := {
	"woods": Color("#584c66"),
	"house": Color("#7c4752"),
	"cellar": Color("#466e72"),
	"tower": Color("#64578a"),
}

const ZONE_AMBIENT := {
	"woods": Color(0.11, 0.08, 0.16, 1.0),
	"house": Color(0.15, 0.08, 0.11, 1.0),
	"cellar": Color(0.06, 0.11, 0.13, 1.0),
	"tower": Color(0.09, 0.08, 0.16, 1.0),
}

const ZONE_MAP_COLOR := {
	"woods": Color("#6c5686"),
	"house": Color("#9c5264"),
	"cellar": Color("#4c8288"),
	"tower": Color("#5c63a6"),
}

const ABILITY_ICONS := {
	"dash": "res://assets/fox/items/ab_dash.png",
	"double": "res://assets/fox/items/ab_double.png",
	"climb": "res://assets/fox/items/ab_climb.png",
	"candle": "res://assets/fox/items/ab_candle.png",
}

static var _index_cache: Array = []
static var _room_cache: Dictionary = {}


static func load_index() -> Array:
	if not _index_cache.is_empty():
		return _index_cache
	var text := FileAccess.get_file_as_string("res://data/rooms/index.json")
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary and parsed.get("rooms") is Array:
		_index_cache = parsed.rooms
	return _index_cache


static func load_room(room_id: String) -> Dictionary:
	if _room_cache.has(room_id):
		return (_room_cache[room_id] as Dictionary).duplicate(true)
	var path := "res://data/rooms/%s.json" % room_id
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_room_cache[room_id] = parsed
		return parsed.duplicate(true)
	push_error("Failed to load room JSON: " + path)
	return {}


static func total_rooms() -> int:
	return load_index().size()


static func _t(key: String) -> String:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		var i18n := (ml as SceneTree).root.get_node_or_null("/root/I18n")
		if i18n != null:
			return str(i18n.call("t", key))
	return key


static func room_name(room_id: String) -> String:
	return _t("room." + room_id)


static func zone_name(zone_id: String) -> String:
	return _t("zone." + zone_id)


static func tile_to_world(tx: float, ty: float) -> Vector2:
	return Vector2(tx * TILE, ty * TILE)
