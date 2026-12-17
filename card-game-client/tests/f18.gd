extends RefCounted

const Audio = preload("res://scripts/autoload/audio_manager.gd")
const Shop = preload("res://scripts/modules/shop/shop_panel.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const Cases = preload("res://tests/f11.gd")
const PB = preload("res://scripts/net/pb_messages.gd")
const Mock = preload("res://scripts/net/mock_server.gd")
const Catalog = preload("res://scripts/i18n/catalog.gd")
var tree: SceneTree
var audio: Audio
var check: Callable

func _money() -> void:
	var names: Dictionary = {
		"gold":["铜钱","Copper Cash","銅銭"],"diamond":["金锭","Gold Ingot","金錠"],
		"arena_coin":["演武令","Arena Token","演武令"],"boss_coin":["忠义勋","Loyalty Crest","忠義勲"]}
	var ui: Dictionary = Catalog.read("res://assets/i18n/ui.csv")
	for kind: String in names:
		var key: String = "icon_"+kind
		var tex: Texture2D = tree.root.get_node("AssetManager").get_texture(key,"res://assets/art/ui/%s.png" % key)
		check.call(not tex.has_meta("placeholder") and ui["UI_"+kind.to_upper()]==PackedStringArray(names[kind]),"localized currency and icon "+kind)
	for table: String in ["ui","extra","content"]:
		var lines: Dictionary = Catalog.read("res://assets/i18n/"+table+".csv")
		var clean: bool = true
		for line: PackedStringArray in lines.values():
			var en: String = line[1].replace("Gold Ingot","").to_lower()
			clean = clean and not ("金币" in line[0] or "钻" in line[0] or "diamond" in en or " gold " in (" "+en+" ") or "元宝" in line[2] or "金貨" in line[2] or "ダイヤ" in line[2] or "ゴールド" in line[2])
		check.call(clean,"currency copy "+table)
	var wallet: Dictionary = {"arena_coin":1<<40,"boss_coin":1<<42}
	var decoded: Dictionary = PB.decode("PlayerInfoResp",PB.encode("PlayerInfoResp",wallet))
	check.call(decoded.arena_coin==wallet.arena_coin and decoded.boss_coin==wallet.boss_coin,"int64 wallets")
	check.call(PB.decode("PlayerInfoResp",PackedByteArray()).arena_coin==0,"legacy wallet")
	var mock: Mock = Mock.new()
	for tab: String in ["arena","crossboss"]:
		var goods: Array = mock.gameplay.handle(PB.CmdID.CMD_SHOP_LIST_REQ,{"tab":tab}).goods
		check.call(goods.size()==5 and goods.all(func(g: Dictionary) -> bool: return g.tab==tab),"filtered shelf "+tab)
		var g: Dictionary = goods[0]
		mock.gameplay.set(g.currency,0)
		var items: Dictionary = mock.items.duplicate(true)
		var result: Dictionary = mock.gameplay.handle(PB.CmdID.CMD_SHOP_BUY_REQ,{"goods_id":g.goods_id,"count":1})
		check.call(result.code==PB.ErrorCode.ERR_CURRENCY_NOT_ENOUGH and items==mock.items and mock.gameplay.purchases.get(g.goods_id,0)==0,"insufficient "+tab)

func _open(path: String,track: String) -> void:
	tree.change_scene_to_file("res://scenes/"+path+".tscn")
	await tree.scene_changed
	for i: int in 8:
		await tree.process_frame
	check.call(audio.current_bgm==track and audio.music[audio.active].stream==audio.streams[track],"track "+path)

func _exchange(press: Callable) -> void:
	var shop: Shop = tree.current_scene as Shop
	check.call(shop.tabs.size()==3 and shop.selected=="general" and shop.shelf.get_child_count()==4,"general shelf")
	check.call(shop.state.balance("arena_coin")==800 and shop.state.balance("boss_coin")==600,"demo balances")
	for i: int in [1,2]:
		shop.tabs[i].pressed.emit()
		var kind: String = "arena_coin" if i==1 else "boss_coin"
		var other: String = "boss_coin" if i==1 else "arena_coin"
		var before: int = shop.state.balance(kind)
		var saved: int = shop.state.balance(other)
		var spec: Dictionary = Shop.Data.find(shop.info[Shop.C.CMD_SHOP_LIST_RESP].goods,101 if i==1 else 201,"goods_id")
		check.call(shop.selected==spec.tab and shop.shelf.get_child_count()==5 and shop.exchange_balance.text.contains(str(before)),"active shelf "+kind)
		for art: Shop.Icon in shop.shelf.find_children("*","TextureRect",true,false):
			check.call(not art.texture.has_meta("placeholder"),"real shelf art "+art.key)
		press.call(shop.page,shop.tr("UI_BUY"))
		press.call(shop.modal,shop.tr("TXT_CONFIRM_PURCHASE"))
		for frame: int in 8:
			await tree.process_frame
		check.call(shop.state.balance(kind)==before-spec.price and shop.state.balance(other)==saved,"deduct only "+kind)
		check.call(shop.selected==spec.tab and shop.exchange_balance.text.contains(str(before-spec.price)),"refresh "+kind)
		shop.close_modal()

func _sound() -> void:
	check.call(audio.music.size()==2 and audio.voices.size()==6 and Audio.CROSSFADE==0.55,"mixer layout")
	for key: String in Audio.MUSIC+Audio.EFFECTS:
		var wav: AudioStreamWAV = audio.streams[key]
		check.call(wav.get_length()>0 and wav.format==AudioStreamWAV.FORMAT_16_BITS,key+" PCM")
		if key in Audio.MUSIC:
			check.call(wav.loop_mode==AudioStreamWAV.LOOP_FORWARD and wav.loop_end==roundi(wav.get_length()*wav.mix_rate),key+" loop")
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("i18n","locale","ja_JP")
	cfg.save(audio.settings_path)
	audio.configure(true,false,0.31,0.64)
	audio.bgm_muted = false
	audio.bgm_volume = 0
	audio.load_settings()
	check.call(audio.bgm_muted and not audio.sfx_muted and is_equal_approx(audio.bgm_volume,0.31) and is_equal_approx(audio.sfx_volume,0.64),"separate audio settings persisted")
	check.call(cfg.load(audio.settings_path)==OK and cfg.get_value("i18n","locale")=="ja_JP","preserve locale")
	audio.configure(false,false,0.2,0.2)
	var toggle: Button = tree.current_scene.find_child("SoundToggle",true,false) as Button
	toggle.pressed.emit()
	check.call(audio.bgm_muted and audio.sfx_muted,"mute")
	audio.history.clear()
	audio.play_sfx("sfx_hit")
	check.call(audio.history.is_empty(),"muted effect")
	toggle.pressed.emit()
	check.call(not audio.bgm_muted and not audio.sfx_muted,"unmute")
	toggle.pressed.emit()
	toggle.pressed.emit()
	check.call("sfx_click" in audio.history,"generic click")
	for i: int in 6:
		audio.play_sfx("sfx_hit")
	check.call(audio.voices.all(func(v: AudioStreamPlayer) -> bool: return v.playing),"six simultaneous voices")

func _combat() -> void:
	var b: Battle = tree.current_scene as Battle
	b.set_process(false)
	var data: Dictionary = Cases.new()._report("ULTIMATE",10024)
	data.report.attacker_won = true
	audio.history.clear()
	b.play_response(data)
	check.call(audio.history==["sfx_ult_cutin"],"ultimate cue")
	b.director.speed = 2
	b._process(b.director.strike/2.0)
	check.call(audio.history.back()=="sfx_slash","strike at double speed")
	b._process((b.director.impact-b.director.elapsed+0.01)/2.0)
	check.call(audio.history.back()=="sfx_crit","heavy impact")
	b.director.skip()
	check.call(audio.history.back()=="sfx_victory","victory")
	for effect: String in ["DAMAGE","CRIT","HEAL","SHIELD","BUFF_APPLY"]:
		data = Cases.new()._report("NORMAL",10021)
		data.report.attacker_won = false
		var log: Dictionary = data.report.rounds[0].events[0].effects[0]
		log.kind = effect
		log.buff = "ATK_UP"
		log.duration = 2
		b.play_response(data)
		b._process(b.director.impact+0.001)
		var cue: String = {"DAMAGE":"sfx_hit","CRIT":"sfx_crit","HEAL":"sfx_heal"}.get(effect,"sfx_buff")
		check.call(audio.history.back()==cue,"report sound "+effect)
	b.play_response(data)
	audio.history.clear()
	b.director.skip()
	check.call(audio.history==["sfx_defeat"],"skip silences skipped impacts")

func run(scene_tree: SceneTree,verify: Callable,press: Callable) -> void:
	tree = scene_tree
	check = verify
	audio = tree.root.get_node("AudioManager")
	var path: String = audio.settings_path
	var original: Array = [audio.bgm_muted,audio.sfx_muted,audio.bgm_volume,audio.sfx_volume]
	audio.settings_path = "user://f18_%d.cfg" % Time.get_ticks_usec()
	_money()
	await _open("login/login_scene","bgm_login")
	_sound()
	await _open("lobby/lobby_scene","bgm_town")
	var active: int = audio.active
	await _open("modules/shop/shop_panel","bgm_town")
	check.call(audio.active==active,"same music continues")
	await _exchange(press)
	await _open("modules/hero/hero_panel","bgm_hero")
	await _open("modules/crossboss/crossboss_panel","bgm_crossboss")
	await _open("battle/battle_25d","bgm_battle")
	_combat()
	audio.configure(original[0],original[1],original[2],original[3])
	DirAccess.remove_absolute(audio.settings_path)
	audio.settings_path = path
	tree.root.get_node("NetClient").logout()
	print("F18: four balances, exchanges, PCM, music transitions, mute and battle cues checked")
