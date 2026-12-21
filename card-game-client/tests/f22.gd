extends RefCounted

const Hero = preload("res://scripts/modules/hero/hero_panel.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Tower = preload("res://scripts/modules/tower/tower_view.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const PB = Lobby.PB
const C = PB.CmdID
const E = PB.ErrorCode
var tree: SceneTree
var check: Callable
var state: Lobby.State
var net: Lobby.Network

func _frames() -> void:
	for i: int in 9:
		await tree.process_frame

func _scene() -> void:
	await tree.scene_changed
	await _frames()

func run(main: SceneTree,verify: Callable) -> void:
	tree = main
	check = verify
	state = tree.root.get_node("GameState")
	net = tree.root.get_node("NetClient")
	net.logout()
	for code: int in range(3017,3023)+range(7101,7109):
		check.call(PB.COMMANDS.has(code),"M11 "+str(code))
	check.call(PB.SCHEMAS.TowerChallengeResp[10][0]=="replay_id","tower replay_id tag")
	var lang: Node = tree.root.get_node("I18n")
	var before: String = lang.locale
	for locale: String in ["zh_CN","en_US","ja_JP"]:
		lang.set_language(locale,false)
		for key: String in ["F22_TITLE","F22_BONDS","F22_B1","F22_B6","F22_UP","F22_ROLL","F22_FLOOR"]:
			check.call(tr(key)!=key and not tr(key).is_empty(),"tower localization "+locale+key)
	lang.set_language(before,false)
	tree.change_scene_to_file(Lobby.HERO)
	await _scene()
	var ui: Hero = tree.current_scene
	ui._formation()
	await _frames()
	check.call(state.bonds.size()==6 and ui.field.badges.size()==6,"bond response")
	check.call(ui.field.bonds[1].active and ui.field.bonds[5].active,"two active bonds")
	var power: int = ui.field.total
	ui.field.placed.emit(1,0)
	check.call(not ui.field.bonds[1].active and ui.field.bonds[5].progress==2 and ui.field.total<power,"removed member recalculates")
	ui.field.placed.emit(1,1007)
	check.call(ui.field.total==power,"restored draft power")
	ui.field.badges[0].pressed.emit()
	check.call(ui.field.hint.text.contains("+15") and ui.field.hint.text.contains("10%"),"rage and percentage")
	var bonds: Array = Hero.Data.evaluate([1001,1004,1005,1010,1007],state.bonds)
	check.call(bonds[0].active and bonds[4].active,"stackable bonds")
	ui._close_formation()
	await _forge(ui)
	ui.go(Lobby.LOBBY)
	await _scene()
	await _tower()
	tree.unload_current_scene()
	net.logout()
	await _frames()
	print("F22: bonds, forge, locks, tower, sweep, ranking, share and replay checked")

func _forge(ui: Hero) -> void:
	var uid: int = state.hero(1002).equip_uids[1]
	var armor: Dictionary = Hero.Data.find(state.equips,uid,"equip_uid")
	var gold: int = state.player.gold
	var power: int = state.hero(1002).power
	ui._bag()
	ui._forge(uid,true)
	ui.enhance.pressed.emit()
	await _frames()
	var item: Dictionary = Hero.Data.find(state.equips,uid,"equip_uid")
	check.call(item.level==1 and state.player.gold==gold-500 and item.flat.hp==270,"enhance price and HP")
	check.call(state.hero(1002).power>power,"owner power refreshed")
	var gems: int = state.player.diamond
	ui.stamps[0].pressed.emit()
	ui.reforge.pressed.emit()
	await _frames()
	item = Hero.Data.find(state.equips,uid,"equip_uid")
	check.call(item.affixes[0]==armor.affixes[0] and item.affixes[1]!=armor.affixes[1],"locked and rolled affixes")
	check.call(state.player.gold==gold-2000 and state.player.diamond==gems-50,"reforge costs")
	ui.stamps[1].pressed.emit()
	check.call(ui.reforge.disabled,"cannot lock every affix")
	ui._forge_back()
	check.call(is_instance_valid(ui.detail),"return to bag")
	ui._forge(uid,false)
	for level: int in range(2,16):
		ui.enhance.pressed.emit()
		await _frames()
	check.call(ui.enhance.disabled and state.player.gold==gold-61500,"level 15 cap and cost")
	check.call(net._mock._reply(C.CMD_EQUIP_ENHANCE_REQ,{"equip_uid":uid}).code==E.ERR_EQUIP_MAX_LEVEL,"max rejected")
	ui._forge_back()
	await _frames()

func _tower() -> void:
	var home: Lobby = tree.current_scene
	check.call(home.shortcuts.tower.get_node("Art").texture!=null,"tower shortcut")
	state.modules.tower = false
	home.shortcuts.tower.pressed.emit()
	var warning: AcceptDialog = tree.root.get_node("UIManager").get_child(0)
	check.call(tree.current_scene==home and warning.visible,"tower gate")
	warning.hide()
	state.modules.tower = true
	home.shortcuts.tower.pressed.emit()
	await _scene()
	var tower: Tower = tree.current_scene
	check.call(tower.steps.size()==30 and tower.sweep.disabled and not tower.backdrop.texture.has_meta("placeholder"),"tower preview and background")
	for i: int in range(1,31):
		check.call(tower._spec(i).is_boss==(i%5==0),"boss interval "+str(i))
	tower.steps[4].pressed.emit()
	check.call(tower.selected==5 and tower.current==1,"preview does not unlock")
	check.call(net._mock._reply(C.CMD_TOWER_CHALLENGE_REQ,{"floor":2}).code==E.ERR_TOWER_FLOOR_LOCKED,"no skipping")
	check.call(net._mock._reply(C.CMD_TOWER_SWEEP_REQ,{}).code==E.ERR_TOWER_NO_CLEAR_FLOOR,"no sweeping before clear")
	var gold: int = state.player.gold
	tower.challenge.pressed.emit()
	await _scene()
	var battle: Battle = tree.current_scene
	var report: PackedByteArray = PB.encode("BattleReport",battle.response.report)
	battle.director.skip()
	check.call(battle.hud.share.visible and battle.response.max_floor==1 and state.player.gold==gold+1100,"tower reward")
	battle.hud.share.pressed.emit()
	await _frames()
	check.call(battle.hud.shared and state.messages.back().replay_id==battle.hud.replay_id,"tower share")
	battle.hud.return_button.pressed.emit()
	await _scene()
	tower = tree.current_scene
	tower.close_modal()
	check.call(tower.current==2 and not tower.sweep.disabled,"next floor")
	tower.sweep.pressed.emit()
	await _frames()
	tower.close_modal()
	check.call(tower.sweep.disabled and state.player.gold==gold+1210,"sweep once")
	check.call(net._mock._reply(C.CMD_TOWER_SWEEP_REQ,{}).code==E.ERR_TOWER_ALREADY_SWEPT,"duplicate sweep")
	net._mock.gameplay.day -= 1
	check.call(not net._mock._reply(C.CMD_TOWER_INFO_REQ,{}).swept_today,"daily reset")
	tower.rank_tab.pressed.emit()
	check.call(tower.ranking_open and tower.info[C.CMD_TOWER_RANK_RESP].entries[0].score==1,"tower board")
	tower.go(Lobby.LOBBY)
	await _scene()
	home = tree.current_scene
	home.chat.open()
	await _frames()
	home.chat.tabs[2].pressed.emit()
	home.chat.rows.get_child(-1).get_node("Watch").pressed.emit()
	await _scene()
	battle = tree.current_scene
	check.call(battle.hud.view_only and battle.arena_replay and report==PB.encode("BattleReport",battle.response.report),"tower replay bytes and art")
	battle.director.skip()
	check.call(not battle.hud.share.visible and state.player.gold==gold+1210,"no replay rewards")
