extends Node

signal locale_changed(locale: String)

const SUPPORTED_LOCALES := ["ko"]
const PREFERENCE_PATH := "user://language.cfg"
var _locale := "ko"
var _catalogs: Dictionary = {}


func _ready() -> void:
	for locale: String in SUPPORTED_LOCALES:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://localization/%s.json" % locale))
		assert(data is Dictionary, "Localization catalog must be an object: " + locale)
		_catalogs[locale] = data
	_locale = "ko"
	TranslationServer.set_locale(_locale)
	_sync_web_locale()


func get_locale() -> String:
	return _locale


func set_locale(locale: String) -> bool:
	if locale not in SUPPORTED_LOCALES:
		return false
	var changed := locale != _locale
	_locale = locale
	TranslationServer.set_locale(locale)
	_sync_web_locale()
	if changed:
		locale_changed.emit(locale)
	return true


func t(key: String, placeholders: Dictionary = {}) -> String:
	var active: Dictionary = _catalogs.get(_locale, {})
	var fallback: Dictionary = _catalogs.get("ko", {})
	var value := str(active.get(key, fallback.get(key, key)))
	for token: Variant in placeholders:
		value = value.replace("{%s}" % str(token), str(placeholders[token]))
	return value


func catalog(locale: String) -> Dictionary:
	return (_catalogs.get(locale, {}) as Dictionary).duplicate(true)


func _sync_web_locale() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try { localStorage.setItem('foxletter-language', 'ko'); } catch (_) {}", true)
