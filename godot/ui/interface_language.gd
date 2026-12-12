extends RefCounted
## One interface preference across match and driving trials. Match the system locale
## on first use, keep the existing v1 key, and don't overwrite unrelated settings.
const HAN := preload("res://visual/type/pitwall-han.otf")
static var prefs_path := "user://pitwall_ui.cfg"
static var initialized := false
static var english := true
static var cached_font: FontVariation

static func initialize() -> void:
	if initialized:
		return
	var prefs := ConfigFile.new()
	english = not OS.get_locale_language().to_lower().begins_with("zh")
	if prefs.load(prefs_path) == OK and prefs.has_section_key("hud", "english"):
		var stored: Variant = prefs.get_value("hud", "english")
		if stored is bool:
			english = stored
	initialized = true
	TranslationServer.set_locale("en" if english else "zh_CN")

static func select(use_english: bool) -> Error:
	initialize()
	english = use_english
	TranslationServer.set_locale("en" if english else "zh_CN")
	var prefs := ConfigFile.new()
	var loaded := prefs.load(prefs_path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return loaded
	prefs.set_value("hud", "english", use_english)
	return prefs.save(prefs_path)

static func font() -> FontVariation:
	if cached_font == null:
		cached_font = FontVariation.new()
		cached_font.base_font = ThemeDB.fallback_font
		cached_font.fallbacks = [HAN]
	return cached_font
