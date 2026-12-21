extends RefCounted

const Lobby = preload("res://scripts/lobby.gd")
const Quest = preload("res://scripts/modules/quest/quest_panel.gd")
const Mail = preload("res://scripts/modules/mail/mail_panel.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const PB = Lobby.PB
const C = PB.CmdID
const E = PB.ErrorCode
const Social = preload("res://scripts/net/mock_social.gd")
var tree: SceneTree
var check: Callable
var net: Lobby.Network
var state: Lobby.State
var social: Social

func _frames() -> void:
	for i: int in 8:
		await tree.process_frame

func _changed() -> void:
	await tree.scene_changed
	await _frames()

func run(main: SceneTree,verify: Callable) -> void:
	tree = main
	check = verify
	net = tree.root.get_node("NetClient")
	state = tree.root.get_node("GameState")
	for span: Array in [[8001,8006],[8101,8107],[9001,9005],[9013,9014]]:
		for cmd: int in range(span[0],span[1]+1):
			check.call(PB.COMMANDS.has(cmd),"M10 cmd "+str(cmd))
	for cmd: int in [C.CMD_PVE_CHALLENGE_RESP,C.CMD_ARENA_CHALLENGE_RESP,C.CMD_CROSS_BOSS_CHALLENGE_RESP]:
		check.call(PB.SCHEMAS[PB.COMMANDS[cmd]][10][0]=="replay_id","replay tag 10")
	net.logout()
	tree.change_scene_to_file(Lobby.LOBBY)
	await _changed()
	social = net._mock.gameplay.social
	var home: Lobby = tree.current_scene
	for key: String in ["quest","mail"]:
		check.call(home.shortcuts[key].get_node("Art").texture!=null and home.shortcuts[key].get_node("Alert").visible,"F21 shortcut "+key)
	check.call(state.daily.quests.size()==6 and state.claimable(),"login quest")
	check.call(home.marquee.playing and state.messages.size()==6,"system broadcast and initial messages")
	home.chat.preview.pressed.emit()
	await _frames()
	check.call(home.chat.rows.get_child_count()==5,"four world messages plus replay")
	home.chat.tabs[1].pressed.emit()
	check.call(home.chat.rows.get_child_count()==1,"system filter")
	home.chat.tabs[0].pressed.emit()
	home.chat.edit.text = "江湖再会"
	home.chat.send_button.pressed.emit()
	await _frames()
	check.call(state.messages.size()==7 and state.messages.back().content=="江湖再会" and home.chat.edit.text=="","send + notify dedup")
	check.call(social.handle(C.CMD_CHAT_SEND_REQ,{"content":"again","replay_id":""}).code==E.ERR_CHAT_COOLDOWN,"chat cooldown")
	home.chat.close()
	home.shortcuts.mail.pressed.emit()
	await _changed()
	await _mail()
	await _quests()
	await _battle()
	for i: int in [2,3]:
		var lobby: Lobby = tree.current_scene
		lobby.chat.watch(social.reports.keys()[i])
		await _changed()
		var replay: Battle = tree.current_scene
		var art: String = replay._art_key(replay.director.units[-1].hero,-1)
		check.call(art.begins_with("hero_") if i==2 else art=="boss_cross_1","correct replay defender "+str(i))
		replay.hud.exit_replay.pressed.emit()
		await _changed()
	print("F21: quests, mail, push, sharing and campaign/arena/boss replays checked")
	tree.unload_current_scene()
	net.logout()
	await _frames()

func _mail() -> void:
	var mail: Mail = tree.current_scene
	check.call(state.unread==1 and mail.letters.get_child_count()==1 and mail.remove.disabled,"welcome attachment protected")
	var gold: int = state.player.gold
	check.call(social.handle(C.CMD_MAIL_DELETE_REQ,{"mail_id":mail.selected}).code==E.ERR_MAIL_UNCLAIMED,"no deleting unclaimed gifts")
	mail.claim.pressed.emit()
	await _frames()
	check.call(state.unread==0 and state.player.gold==gold+5000 and mail.claim.disabled,"individual mail claim")
	mail.close_modal()
	mail.go(Lobby.LOBBY)
	await _changed()
	var home: Lobby = tree.current_scene
	check.call(not home.shortcuts.mail.get_node("Alert").visible,"read dot cleared")
	social.deliver("A","B",[])
	social.deliver("C","D",[{"kind":"gold","count":5}])
	net.request(C.CMD_HEARTBEAT_REQ)
	await _frames()
	check.call(state.unread==2 and home.shortcuts.mail.get_node("Alert").visible,"8107 real-time unread")
	home.shortcuts.mail.pressed.emit()
	await _changed()
	mail = tree.current_scene
	mail.letters.get_child(1).pressed.emit()
	check.call(mail.selected==state.mails[1].mail_id and not mail.remove.disabled,"select letter")
	mail.claim_all.pressed.emit()
	await _frames()
	check.call(state.unread==0 and state.player.gold==gold+5005 and mail.claim_all.disabled,"collect all once")
	mail.close_modal()
	mail.clean.pressed.emit()
	await _frames()
	check.call(state.mails.is_empty() and mail.letters.get_child_count()==0,"clear read")
	mail.go(Lobby.LOBBY)
	await _changed()

func _quests() -> void:
	var home: Lobby = tree.current_scene
	home.shortcuts.quest.pressed.emit()
	await _changed()
	var start: Quest = tree.current_scene
	start.tasks[6].pressed.emit()
	await _changed()
	check.call(tree.current_scene.scene_file_path.ends_with("shop_panel.tscn"),"daily task jump")
	tree.change_scene_to_file(Lobby.LOBBY)
	await _changed()
	home = tree.current_scene
	check.call(social.handle(C.CMD_QUEST_CHEST_CLAIM_REQ,{"threshold":20}).code==E.ERR_QUEST_INCOMPLETE,"locked chest")
	net.request(C.CMD_PVE_CHALLENGE_REQ,{"stage_id":1})
	net.request(C.CMD_ARENA_CHALLENGE_REQ,{"target_uid":int(preload("res://assets/configs/arena.json").data[0].bots[0].uid)})
	net.request(C.CMD_CROSS_BOSS_CHALLENGE_REQ)
	net.request(C.CMD_GACHA_DRAW_REQ,{"pool_id":1,"count":1})
	net.request(C.CMD_SHOP_BUY_REQ,{"goods_id":1,"count":1})
	await _frames()
	check.call(social.reports.size()==4,"all three fights archived")
	home.shortcuts.quest.pressed.emit()
	await _changed()
	var panel: Quest = tree.current_scene
	check.call(panel.tasks.size()==6 and panel.chests.size()==4,"daily list")
	for task: Dictionary in state.daily.quests:
		check.call(task.progress==task.target,"daily event "+str(task.quest_id))
		if task.progress==task.target:
			panel.tasks[task.quest_id].pressed.emit()
			await _frames()
			panel.close_modal()
	check.call(state.daily.activity==100 and panel.meter.value==100 and state.claimable(),"chest dot at full activity")
	var xp: int = net._mock.gameplay.pass_state.exp
	for limit: int in [20,50,80,100]:
		check.call(not panel.chests[limit].disabled,"available "+str(limit))
		panel.chests[limit].pressed.emit()
		await _frames()
		panel.close_modal()
		check.call(limit in state.daily.claimed_chests and panel.chests[limit].disabled,"claimed "+str(limit))
	check.call(net._mock.gameplay.pass_state.exp==xp+500 and not state.claimable(),"chests grant pass XP")
	check.call(social.handle(C.CMD_QUEST_CLAIM_REQ,{"quest_id":1}).code==E.ERR_ALREADY_CLAIMED,"duplicate quest")
	net._mock.gameplay.day -= 1
	net.request(C.CMD_QUEST_LIST_REQ)
	await _frames()
	check.call(state.daily.activity==0 and state.daily.claimed_chests.is_empty() and state.claimable(),"daily reset")

func _battle() -> void:
	var key: String = social.reports.keys()[1]
	var original: Dictionary = social.reports[key]
	state.pending_battle = original.duplicate(true)
	tree.change_scene_to_file("res://scenes/battle/battle_25d.tscn")
	await _changed()
	var battle: Battle = tree.current_scene
	battle.director.skip()
	check.call(battle.hud.share.visible and not battle.hud.view_only,"settlement share")
	social.last_send = -2000
	battle.hud.share.pressed.emit()
	await _frames()
	check.call(battle.hud.shared and state.messages.back().replay_id==key,"shared archive")
	battle.hud.return_button.pressed.emit()
	await _changed()
	var home: Lobby = tree.current_scene
	home.chat.open()
	await _frames()
	home.chat.tabs[2].pressed.emit()
	check.call(home.chat.rows.get_child_count()==2,"shared reports filter")
	var gold: int = state.player.gold
	home.chat.rows.get_child(-1).get_node("Watch").pressed.emit()
	await _changed()
	battle = tree.current_scene
	check.call(battle.hud.view_only and battle.hud.replay_tag.visible and battle.hud.exit_replay.visible,"read-only playback")
	check.call(PB.encode("BattleReport",battle.response.report)==PB.encode("BattleReport",original.report),"byte-identical archive")
	battle.director.skip()
	check.call(not battle.hud.share.visible and battle.hud.return_button.visible and state.player.gold==gold,"no rewards or reshare")
	battle.hud.replay_button.pressed.emit()
	battle.hud.exit_replay.pressed.emit()
	await _changed()
	check.call(tree.current_scene is Lobby and state.pending_battle.is_empty(),"one-click exit")
	social.reports[key].expires = 0
	check.call(social.handle(C.CMD_REPLAY_GET_REQ,{"replay_id":key}).code==E.ERR_REPLAY_NOT_FOUND,"expired replay")
