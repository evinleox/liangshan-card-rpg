extends RefCounted

const Lang = preload("res://scripts/autoload/i18n.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")
const Login = preload("res://scripts/login.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")

class TestSource extends Assets:
	var payload: String
	var content: String
	var revision: int = 1

	func _fetch(url: String,_limit: int) -> PackedByteArray:
		if url.ends_with("content.csv"):
			return content.to_utf8_buffer()
		if url.ends_with(".csv"):
			return payload.to_utf8_buffer()
		var row: Dictionary = {"sha256":payload.sha256_text(),"url":"ui.csv"}
		return JSON.stringify({"version":revision,"overrides":{"ui":row,"content":{"url":"content.csv","sha256":content.sha256_text()}}}).to_utf8_buffer()

func run(tree: SceneTree,check: Callable) -> void:
	var lang: Lang = tree.root.get_node("I18n")
	var settings: String = lang.settings_path
	lang.settings_path = "user://f8_%d.cfg" % Time.get_ticks_usec()
	var source: TestSource = TestSource.new()
	source.cache_dir = "user://translations_%d" % Time.get_ticks_usec()
	tree.root.add_child(source)
	lang.bind_assets(source)
	var keys: Dictionary = {}
	for kind: String in ["ui","content","extra"]:
		var rows: Dictionary = source.catalog(kind)
		check.call(not rows.is_empty(),"valid CSV "+kind)
		for key: String in rows:
			var valid: bool = not keys.has(key) and rows[key].size()==3
			for value: String in rows[key]:
				valid = valid and not value.strip_edges().is_empty()
			check.call(valid,"three locales "+key)
			keys[key] = rows[key]
	tree.change_scene_to_file(Login.LOGIN)
	await tree.scene_changed
	var login: Login = tree.current_scene as Login
	login._account()
	login.account.text = "Player42"
	login._save_account()
	var expected: Array = [
		["梁山聚义","该玩法暂未开放","林冲"],
		["Liangshan Legends","This feature is currently unavailable","Lin Chong"],
		["梁山聚義","この機能は現在開放されていません","林冲"]]
	for i: int in 3:
		login.selector.item_selected.emit(i)
		var cfg: ConfigFile = ConfigFile.new()
		check.call(cfg.load(lang.settings_path)==OK and cfg.get_value("i18n","locale")==Lang.Catalog.LOCALES[i],"settings persistence")
		check.call([tr("APP_TITLE"),tr("ERR_MODULE_DISABLED"),tr("HERO_1007_NAME")]==expected[i],"translated UI error and hero")
		check.call(login.logo.tooltip_text==expected[i][0] and login.username=="Player42","login refresh preserves input")
		var match_all: bool = true
		for key: String in keys:
			if tr(key)!=keys[key][i]:
				match_all = false
				printerr("Translation mismatch ",key)
		check.call(match_all,"all runtime keys "+lang.locale)
	check.call(not lang.set_language("xx_XX") and lang.locale=="ja_JP","unsupported locale rejected")
	var original: String = FileAccess.get_file_as_string("res://assets/i18n/ui.csv")
	source.payload = original.replace("梁山聚義","更新版")
	source.content = FileAccess.get_file_as_string("res://assets/i18n/content.csv").replace("Lin Chong,林冲","Lin Chong,林冲改")
	var url: String = "https://example.invalid/manifest.json"
	check.call(await source.refresh(url) and login.logo.tooltip_text=="更新版","live CSV replacement")
	check.call(tr("HERO_1007_NAME")=="林冲改","content CSV replacement")
	var cached: String = source.payload.sha256_text()
	source.revision = 2
	source.payload = original.replace("梁山聚義","")
	check.call(not await source.refresh(url) and tr("APP_TITLE")=="更新版","invalid CSV rejected atomically")
	lang.bind_assets(tree.root.get_node("AssetManager"))
	lang.set_language("zh_CN",false)
	source.queue_free()
	for file: String in [cached+".csv",source.content.sha256_text()+".csv",source.payload.sha256_text()+".csv","index.json"]:
		DirAccess.remove_absolute(source.cache_dir.path_join(file))
	DirAccess.remove_absolute(source.cache_dir)
	tree.change_scene_to_file(Lobby.LOBBY)
	await tree.scene_changed
	for i: int in 6:
		await tree.process_frame
	var lobby: Lobby = tree.current_scene as Lobby
	lobby.selector.item_selected.emit(1)
	check.call(lobby.town.plates.Shop.text=="Shopkeeper" and lobby.town.board.heading.text=="Arena Champions","English NPC and board")
	lang.set_language("ja_JP",false)
	check.call(lobby.town.plates.Shop.text=="珍宝閣店主" and lobby.town.board.heading.text=="梁山演武番付","Japanese NPC and board")
	lang.set_language("zh_CN",false)
	DirAccess.remove_absolute(lang.settings_path)
	lang.settings_path = settings
	lobby.leave()
	await tree.scene_changed
	tree.unload_current_scene()
	await tree.process_frame
	_art(check)
	print("F8: %d keys x 3 languages, hot CSV, town and 15 assets checked" % keys.size())

func _art(check: Callable) -> void:
	var manager: Assets = Assets.new()
	var paths: Array[String] = ["env/bg_login.jpg","enemies/boss_cross_1.png","enemies/enemy_shield.png",
		"enemies/enemy_archer.png","enemies/enemy_captain.png","ui/icon_gold.png","ui/icon_diamond.png",
		"ui/icon_pass_token.png","ui/title_plaque_gold.png","equips/slot_1_helmet.png","equips/slot_2_armor.png",
		"equips/slot_3_bracer.png","equips/slot_4_waist.png","equips/slot_5_greaves.png","equips/slot_6_boots.png"]
	for path: String in paths:
		var tex: Texture2D = manager.get_texture(path.get_file().get_basename(),"res://assets/art/"+path)
		check.call(not tex.has_meta("placeholder") and tex.get_size().x>0 and tex.get_size().y>0,path)
	manager.free()
	var battle: Battle = Battle.new()
	battle.hud.return_path = "res://scenes/modules/campaign/campaign_panel.tscn"
	check.call(battle._art_key(1003,-1)=="enemy_captain" and battle._art_key(1008,-2)=="enemy_archer" and battle._art_key(1002,-3)=="enemy_shield","PVE art mapping")
	battle.hud.return_path = "res://scenes/modules/arena/arena_panel.tscn"
	check.call(battle._art_key(1003,-1)=="hero_1003" and battle._art_key(9001,-1)=="boss_cross_1","arena and boss art")
	battle.hud.free()
	battle.vfx.free()
	battle.free()
