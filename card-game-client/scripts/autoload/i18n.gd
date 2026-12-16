extends Node

signal language_changed
const Catalog = preload("res://scripts/i18n/catalog.gd")
var settings_path: String = "user://settings.cfg"
var locale: String = "zh_CN"
var source_keys: Dictionary = {}
var translations: Array[Translation] = []
var assets: Node
var dirty: bool = false

func _ready() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(settings_path)==OK:
		var saved: Variant = config.get_value("i18n","locale","zh_CN")
		if saved is String and saved in Catalog.LOCALES:
			locale = saved
	for name_key: String in ["content","extra"]:
		var base: Dictionary = Catalog.read("res://assets/i18n/"+name_key+".csv")
		for key: String in base:
			source_keys[base[key][0]] = key
	bind_assets(get_node("/root/AssetManager"))

func bind_assets(source: Node) -> void:
	if is_instance_valid(assets):
		assets.asset_updated.disconnect(_mark_dirty)
		assets.refresh_finished.disconnect(_updated)
	assets = source
	dirty = false
	assets.asset_updated.connect(_mark_dirty)
	assets.refresh_finished.connect(_updated)
	reload_tables()

func _updated(success: bool) -> void:
	if success and dirty:
		dirty = false
		reload_tables()

func _mark_dirty(key: String) -> void:
	if key in Catalog.REMOTE:
		dirty = true

func reload_tables() -> void:
	var next: Array[Translation] = []
	for lang: String in Catalog.LOCALES:
		var table: Translation = Translation.new()
		table.locale = lang
		next.append(table)
	for source: String in ["ui","content","extra"]:
		var rows: Dictionary = assets.catalog(source)
		if rows.is_empty():
			push_error("Invalid translation table "+source)
			return
		for key: String in rows:
			for i: int in next.size():
				next[i].add_message(key,rows[key][i])
	for old: Translation in translations:
		TranslationServer.remove_translation(old)
	translations = next
	for table: Translation in translations:
		TranslationServer.add_translation(table)
	set_language(locale,false)

func set_language(lang: String,persist: bool = true) -> bool:
	if lang not in Catalog.LOCALES:
		return false
	if persist:
		var config: ConfigFile = ConfigFile.new()
		var err: Error = config.load(settings_path)
		if err!=OK and err!=ERR_FILE_NOT_FOUND:
			return false
		config.set_value("i18n","locale",lang)
		if config.save(settings_path)!=OK:
			return false
	locale = lang
	TranslationServer.set_locale(lang)
	language_changed.emit()
	return true

# Only for authored config values. Player names and free text never go through this lookup.
func content(value: String) -> String:
	return tr(source_keys[value]) if source_keys.has(value) else value
