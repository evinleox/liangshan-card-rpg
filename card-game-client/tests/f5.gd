extends RefCounted

const PB = preload("res://scripts/net/pb_messages.gd")
const C = PB.CmdID
const E = PB.ErrorCode
const Net = preload("res://scripts/autoload/net_client.gd")
const State = preload("res://scripts/autoload/game_state.gd")
const Data = preload("res://scripts/hero_data.gd")
var tree: SceneTree
var net: Net
var state: State
var check: Callable
var responses: Dictionary = {}

static func verify(verify_case: Callable) -> void:
	var notices: Array = [C.CMD_KICK_NOTIFY,C.CMD_MAIL_NOTIFY,C.CMD_CHAT_NOTIFY]
	verify_case.call(PB.REPLIES.size()*2+notices.size()==PB.COMMANDS.size(),"request response and push count")
	for cmd: int in notices:
		verify_case.call(PB.COMMANDS[cmd].ends_with("Notify") and not PB.REPLIES.has(cmd),"push only "+str(cmd))
	for cmd: int in PB.REPLIES:
		var reply: int = PB.REPLIES[cmd]
		verify_case.call(PB.COMMANDS[cmd].trim_suffix("Req")+"Resp"==PB.COMMANDS[reply] and PB.SCHEMAS[PB.COMMANDS[reply]][1][0]=="code","pair "+str(cmd))
	for name: String in PB.SCHEMAS:
		var defaults: Dictionary = PB.decode(name,PackedByteArray())
		verify_case.call(not defaults.has("_error") and PB.encode(name,defaults).is_empty(),name+" proto3 defaults")
	var cfg: ConfigFile = ConfigFile.new()
	verify_case.call(cfg.load("res://export_presets.cfg")==OK,"export presets")
	verify_case.call(cfg.get_value("preset.0","platform")=="Windows Desktop" and cfg.get_value("preset.0.options","binary_format/architecture")=="x86_64","Windows x64")
	verify_case.call(cfg.get_value("preset.1","platform")=="Android" and cfg.get_value("preset.1.options","gradle_build/use_gradle_build") and cfg.get_value("preset.1.options","gradle_build/export_format")==0,"Android APK")
	verify_case.call(cfg.get_value("preset.1.options","package/unique_name")=="com.liangshan.cardrpg" and cfg.get_value("preset.1.options","permissions/internet") and ProjectSettings.get_setting("display/window/handheld/orientation")==0,"package, internet, landscape")

func _capture(cmd: int, seq: int, data: Dictionary) -> void:
	responses[seq] = [cmd,data]

func _request(cmd: int, fields: Dictionary = {}, expected: int = 0) -> Dictionary:
	var seq: int = net.request(cmd,fields)
	var until: int = Time.get_ticks_msec()+5000
	while seq and not responses.has(seq) and Time.get_ticks_msec()<until:
		await tree.process_frame
	var row: Array = responses.get(seq,[])
	responses.erase(seq)
	check.call(row.size()==2 and row[0]==PB.REPLIES[cmd] and row[1].code==expected,PB.COMMANDS[cmd]+" expected "+str(expected))
	return {} if row.is_empty() else row[1]

func _toggle(url: String, enabled: bool) -> bool:
	return await _admin(url+"/admin/module/toggle",{"module":"shop","enabled":enabled})

func _admin(endpoint: String,body: Dictionary) -> bool:
	var http: HTTPRequest = HTTPRequest.new()
	tree.root.add_child(http)
	http.timeout = 5.0
	http.max_redirects = 0
	var headers: PackedStringArray = ["Content-Type: application/json","Authorization: Bearer "+OS.get_environment("F5_LOCAL_ADMIN")]
	var err: Error = http.request(endpoint,headers,HTTPClient.METHOD_POST,JSON.stringify(body))
	if err!=OK:
		http.queue_free()
		return false
	var reply: Array = await http.request_completed
	http.queue_free()
	return reply[0]==HTTPRequest.RESULT_SUCCESS and reply[1]==200

func run(main: SceneTree, verify_case: Callable, url: String) -> void:
	tree = main
	check = verify_case
	net = tree.root.get_node("NetClient")
	state = tree.root.get_node("GameState")
	net.response.connect(_capture)
	await _request(C.CMD_HEARTBEAT_REQ)
	for goods_id: int in range(9100,9112):
		await _request(C.CMD_SHOP_BUY_REQ,{"goods_id":goods_id,"count":1})
	await _request(C.CMD_PLAYER_INFO_REQ)
	await _request(C.CMD_BAG_LIST_REQ)
	var subject: Dictionary = {"hero_id":1003}
	await _request(C.CMD_SYNTHESIZE_HERO_REQ,subject)
	await _request(C.CMD_SYNTHESIZE_HERO_REQ,subject,E.ERR_HERO_ALREADY_OWNED)
	var weapon: Dictionary = await _request(C.CMD_SYNTHESIZE_WEAPON_REQ,{"equip_cfg_id":4003})
	if not weapon.has("equip"):
		return
	var uid: int = weapon.equip.equip_uid
	await _request(C.CMD_EQUIP_ITEM_REQ,{"hero_id":1002,"equip_uid":uid},E.ERR_EQUIP_HERO_MISMATCH)
	for id: int in [4003,3011,3012,3013,3014,3015,3016,3037,3038,3039]:
		var e: Dictionary = Data.find(state.equips,id,"cfg_id")
		await _request(C.CMD_EQUIP_ITEM_REQ,{"hero_id":1003,"equip_uid":e.equip_uid})
	var hero: Dictionary = state.hero(1003)
	check.call(hero.equip_uids.size()==10 and not 0 in hero.equip_uids and hero.equip_uids[0]==uid,"ten occupied slots")
	check.call(Data.set_counts(state.equips,1003)=={1:6,3:3},"six armor and three accessories")
	check.call(not Data.find(state.equips,3011,"cfg_id").affixes.is_empty(),"affix mapping")
	var power: int = hero.power
	await _request(C.CMD_UNEQUIP_ITEM_REQ,{"hero_id":1003,"slot":9})
	check.call(state.hero(1003).power<power,"set removal")
	await _request(C.CMD_EQUIP_ITEM_REQ,{"hero_id":1003,"equip_uid":hero.equip_uids[9]})
	check.call(state.hero(1003).power==power,"re-equip full recalculation")
	for i: int in 2:
		await _request(C.CMD_UPGRADE_HERO_RARITY_REQ,subject)
	for i: int in 4:
		await _request(C.CMD_UPGRADE_HERO_STAR_REQ,subject)
	await _request(C.CMD_UPGRADE_HERO_STAR_REQ,subject,E.ERR_HERO_MAX_STAR)
	await _request(C.CMD_UPGRADE_HERO_RARITY_REQ,subject,E.ERR_HERO_MAX_RARITY)
	await _request(C.CMD_HERO_LIST_REQ)
	hero = state.hero(1003)
	check.call(hero.rarity=="SSR" and hero.star==5 and hero.power>power,"authoritative growth")
	var members: Array = state.formation(1).duplicate(true)
	members[0].hero_id = 1003
	await _request(C.CMD_SET_FORMATION_REQ,{"formation":{"type":1,"members":members}})
	var battle: Dictionary = await _request(C.CMD_PVE_CHALLENGE_REQ,{"stage_id":1})
	var snap: Dictionary = Data.find(battle.report.attacker.units,1003,"hero_id")
	check.call(snap.star==5 and snap.rarity=="SSR" and snap.rage>=50 and not snap.start_buffs.is_empty(),"set skill and rage in server report")
	await _request(C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ,{"week_id":0},E.ERR_NO_WEEKLY_REWARD)
	await _request(C.CMD_EQUIP_TITLE_REQ,{"title_id":0})
	var popup: AcceptDialog = tree.root.get_node("UIManager").get_child(0)
	check.call(not popup.visible,"no prior dialog")
	check.call(await _toggle(url,false),"disable shop")
	await _request(C.CMD_SHOP_LIST_REQ,{},E.ERR_MODULE_DISABLED)
	check.call(popup.visible and popup.dialog_text=="该玩法暂未开放","disabled module dialog")
	popup.hide()
	check.call(await _toggle(url,true),"restore shop")
	var shop: Dictionary = await _request(C.CMD_SHOP_LIST_REQ)
	check.call(not shop.goods.is_empty() and not popup.visible,"same connection after re-enable")
	var daily: Dictionary = await _request(C.CMD_QUEST_LIST_REQ)
	check.call(daily.quests.size()==6,"M10 daily quests")
	await _request(C.CMD_QUEST_CLAIM_REQ,{"quest_id":1})
	await _request(C.CMD_QUEST_CHEST_CLAIM_REQ,{"threshold":20})
	var inbox: Dictionary = await _request(C.CMD_MAIL_LIST_REQ)
	check.call(inbox.unread_count>0,"M10 welcome mail")
	await _request(C.CMD_MAIL_CLAIM_REQ,{"mail_id":0})
	await _request(C.CMD_MAIL_DELETE_REQ,{"mail_id":0})
	await _request(C.CMD_MAIL_LIST_REQ)
	check.call(await _admin(url+"/admin/mail/send",{"target_uid":state.player.uid,"title":"F21","content":"fixture","sender":"test"}),"M10 local mail fixture")
	check.call(await _admin(url+"/admin/broadcast",{"content":"F21 fixture"}),"M10 local announcement fixture")
	var deadline: int = Time.get_ticks_msec()+3000
	while (state.unread==0 or not state.announcements.has("F21 fixture")) and Time.get_ticks_msec()<deadline:
		await tree.process_frame
	check.call(state.unread==1 and state.mails.front().title=="F21","8107 live mail push")
	check.call(state.announcements.has("F21 fixture"),"9005 live announcement")
	var replay: Dictionary = await _request(C.CMD_REPLAY_GET_REQ,{"replay_id":battle.replay_id})
	check.call(not battle.replay_id.is_empty() and PB.encode("BattleReport",replay.report)==PB.encode("BattleReport",battle.report),"M10 report bytes")
	await _request(C.CMD_CHAT_SEND_REQ,{"replay_id":battle.replay_id})
	var history: Dictionary = await _request(C.CMD_CHAT_HISTORY_REQ,{"limit":50})
	check.call(not history.messages.is_empty() and history.messages.back().replay_id==battle.replay_id,"M10 world share")
	var bonds: Dictionary = await _request(C.CMD_BOND_LIST_REQ)
	check.call(bonds.bonds.size()==6,"M11 bond definitions")
	await _request(C.CMD_PLAYER_INFO_REQ)
	var armor: Dictionary = Data.find(state.equips,3011,"cfg_id")
	var before: int = state.player.gold
	var old_power: int = state.hero(1003).power
	var up: Dictionary = await _request(C.CMD_EQUIP_ENHANCE_REQ,{"equip_uid":armor.equip_uid})
	check.call(up.equip.level==armor.level+1,"M11 level")
	check.call(up.gold==before-(armor.level+1)*500,"M11 enhancement price")
	check.call(up.hero.power==state.hero(1003).power and up.hero.power>old_power,"M11 enhanced hero power")
	var roll: Dictionary = await _request(C.CMD_EQUIP_REFORGE_REQ,{"equip_uid":armor.equip_uid,"lock_indices":[0]})
	check.call(roll.equip.affixes[0]==armor.affixes[0] and roll.equip.affixes[1]!=armor.affixes[1],"M11 lock")
	check.call(await _admin(url+"/admin/module/toggle",{"module":"tower","enabled":false}),"M11 disable tower")
	await _request(C.CMD_TOWER_INFO_REQ,{},E.ERR_MODULE_DISABLED)
	check.call(popup.visible,"M11 disabled dialog")
	popup.hide()
	check.call(await _admin(url+"/admin/module/toggle",{"module":"tower","enabled":true}),"M11 enable tower")
	var tower: Dictionary = await _request(C.CMD_TOWER_INFO_REQ)
	check.call(tower.total_floors==30 and tower.next_floor.floor==1,"M11 tower preview")
	await _request(C.CMD_TOWER_SWEEP_REQ,{},E.ERR_TOWER_NO_CLEAR_FLOOR)
	await _request(C.CMD_TOWER_CHALLENGE_REQ,{"floor":2},E.ERR_TOWER_FLOOR_LOCKED)
	var climb: Dictionary = await _request(C.CMD_TOWER_CHALLENGE_REQ,{"floor":1})
	check.call(climb.max_floor==1 and not climb.replay_id.is_empty() and not climb.rewards.is_empty(),"M11 tower first clear")
	var board: Dictionary = await _request(C.CMD_TOWER_RANK_REQ,{"limit":50})
	check.call(board.my_rank>0 and board.entries[0].score==1,"M11 tower ranking")
	await _request(C.CMD_TOWER_SWEEP_REQ)
	await _request(C.CMD_TOWER_SWEEP_REQ,{},E.ERR_TOWER_ALREADY_SWEPT)
	await tree.create_timer(2.1).timeout
	await _request(C.CMD_CHAT_SEND_REQ,{"replay_id":climb.replay_id})
	var view: Dictionary = await _request(C.CMD_REPLAY_GET_REQ,{"replay_id":climb.replay_id})
	check.call(PB.encode("BattleReport",view.report)==PB.encode("BattleReport",climb.report),"M11 shared replay")
	net.response.disconnect(_capture)
	print("F5 live: OK")
