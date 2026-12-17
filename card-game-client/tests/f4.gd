extends RefCounted

const Campaign = preload("res://scripts/modules/campaign/campaign_panel.gd")
const PortraitView = preload("res://scripts/modules/hero/portrait.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")
const Game = preload("res://scripts/modules/gameplay.gd")
const Net = preload("res://scripts/autoload/net_client.gd")
const State = preload("res://scripts/autoload/game_state.gd")
const BattleScene = preload("res://scripts/battle/battle_25d.gd")
const Login = preload("res://scripts/login.gd")
const Lobby = preload("res://scripts/lobby.gd")
const PB = preload("res://scripts/net/pb_messages.gd")
const C = PB.CmdID
var tree: SceneTree
var net: Net
var state: State
var check: Callable
var press: Callable
var server: TCPServer = TCPServer.new()
var peer: StreamPeerTCP
var document: Dictionary
var payload: PackedByteArray
var downloads: int = 0
var updates: Array[String] = []
var live: bool = false

func run(main: SceneTree, verify: Callable, click: Callable) -> void:
	tree = main
	check = verify
	press = click
	net = tree.root.get_node("NetClient")
	state = tree.root.get_node("GameState")
	await _assets()
	await _journey("")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="--f4-local" and args[1].begins_with("http://127.0.0.1:"):
		await _journey(args[1])

func _serve() -> void:
	if server.is_connection_available():
		peer = server.take_connection()
	if peer == null:
		return
	peer.poll()
	if peer.get_available_bytes()==0:
		return
	var request: String = peer.get_utf8_string(peer.get_available_bytes())
	var body: PackedByteArray = JSON.stringify(document).to_utf8_buffer()
	if request.begins_with("GET /art.png "):
		body = payload
		downloads += 1
	peer.put_data(("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: %d\r\n\r\n" % body.size()).to_utf8_buffer()+body)

func _assets() -> void:
	var a: Assets = Assets.new()
	a.cache_dir = "user://test_assets_%d" % Time.get_ticks_usec()
	tree.root.add_child(a)
	var key: String = "shop_goods_101"
	var display: Game.Icon = Game.Icon.new()
	display.size = Vector2(90,90)
	tree.root.add_child(display)
	display.bind(key,"","商品",a)
	var portrait: PortraitView = PortraitView.new()
	tree.root.add_child(portrait)
	portrait.setup(1002,a)
	var original_size: Vector2 = portrait.art.get_size()
	portrait.size = Vector2(128,128)
	var initial: Texture2D = a.get_texture(key,"")
	check.call(initial.has_meta("placeholder"),"fallback before update")
	a.asset_updated.connect(func(k: String) -> void: updates.append(k))
	var test: Image = Image.create(31,42,false,Image.FORMAT_RGB8)
	test.fill(Color.TEAL)
	payload = test.save_png_to_buffer()
	var sha: HashingContext = HashingContext.new()
	sha.start(HashingContext.HASH_SHA256)
	sha.update(payload)
	var digest: String = sha.finish().hex_encode()
	document = {"version":1,"overrides":{key:{"url":"art.png","sha256":digest}}}
	document.overrides.hero_1002 = document.overrides[key].duplicate()
	var ok: bool = server.listen(0,"127.0.0.1")==OK
	check.call(ok,"asset HTTP listen")
	if not ok:
		a.queue_free()
		return
	tree.process_frame.connect(_serve)
	var url: String = "http://127.0.0.1:%d/manifest.json" % server.get_local_port()
	check.call(await a.refresh(url),"manifest install")
	check.call(updates.has(key) and updates.has("hero_1002") and a.get_texture(key,"").get_width()==31,"live replacement")
	check.call(display.texture.get_width()==31 and not display.caption.visible and portrait.art.get_width()==31,"visible shop and portrait hot refresh")
	check.call(await a.refresh(url) and downloads==1 and updates.size()==2,"unchanged cache")
	var restored: Assets = Assets.new()
	restored.cache_dir = a.cache_dir
	restored.restore()
	check.call(restored.get_texture(key,"").get_height()==42,"restart offline")
	restored.free()
	document.version = 2
	document.overrides[key].sha256 = "0".repeat(64)
	check.call(not await a.refresh(url) and a.version==1 and updates.size()==2,"hash rejection retains current generation")
	document.version = 0
	document.overrides = {}
	check.call(not await a.refresh(url) and updates.size()==2,"reject stale generation")
	document.version = 3
	check.call(await a.refresh(url) and a.get_texture(key,"").has_meta("placeholder") and updates.size()==4,"manifest removal")
	check.call(display.caption.visible and portrait.art.get_size()==original_size,"visible fallback restored")
	display.queue_free()
	portrait.queue_free()
	tree.process_frame.disconnect(_serve)
	server.stop()
	peer = null
	DirAccess.remove_absolute(a.cache_dir.path_join("index.json"))
	DirAccess.remove_absolute(a.cache_dir.path_join(digest+".img"))
	DirAccess.remove_absolute(a.cache_dir)
	a.queue_free()

func _wait() -> void:
	var deadline: int = Time.get_ticks_msec()+8000
	for i: int in 4:
		await tree.process_frame
	while Time.get_ticks_msec()<deadline:
		var current: Node = tree.current_scene
		if current and (not current is Game and not current is Login or not current.busy):
			return
		await tree.process_frame
	check.call(false,"UI did not settle")

func _open(key: String) -> Game:
	var path: String = "res://scenes/modules/%s/%s_panel.tscn" % [key,key]
	check.call(tree.change_scene_to_file(path)==OK,key+" scene")
	await _wait()
	var view: Game = tree.current_scene as Game
	check.call(view!=null and not view.blocked and not view.busy,key+" loaded")
	return view

func _fight(view: Game,cmd: int,req: Dictionary,opponents: int) -> Game:
	if view is Campaign:
		var chapter: Campaign = view as Campaign
		chapter._challenge(req.stage_id)
		check.call(chapter.dialogue and chapter.dialogue.segment=="pre_%d" % req.stage_id and not chapter.busy,"story before packet")
		if chapter.dialogue:
			if req.stage_id==1:
				var story: Campaign.Story = chapter.dialogue
				for i: int in story.lines.size():
					story.reveal()
					story.advance()
			else:
				chapter.dialogue.skip.pressed.emit()
	else:
		view.action(cmd,req)
	await _wait()
	var battle: BattleScene = tree.current_scene as BattleScene
	check.call(battle!=null,"battle route %d" % cmd)
	if not battle:
		return view
	check.call(battle.response.report.defender.units.size()==opponents,"server formation %d" % cmd)
	battle.hud.skip_button.pressed.emit()
	check.call(battle.director.done and battle.hud.return_button.visible,"battle skip")
	battle.hud.return_button.pressed.emit()
	await _wait()
	check.call(tree.current_scene is Game,"battle return")
	return tree.current_scene as Game

func _journey(url: String) -> void:
	live = not url.is_empty()
	tree.change_scene_to_file(Login.LOGIN)
	await _wait()
	var login: Login = tree.current_scene as Login
	if live:
		login.realm.pressed.emit()
		login._expand()
		login.address.text = url
		login._custom_server()
		login._account()
		login.account.text = "f4_"+str(Time.get_ticks_usec())
		login.password.text = Crypto.new().generate_random_bytes(12).hex_encode()
		login._save_account()
		login.submit.pressed.emit()
	else:
		login._account()
		login.starter.pressed.emit()
	await _wait()
	check.call(tree.current_scene is Lobby and state.heroes.size()==1,"new player")
	if not tree.current_scene is Lobby:
		return
	var lobby: Lobby = tree.current_scene as Lobby
	lobby._entry("campaign")
	await _wait()
	var ui: Game = tree.current_scene as Game
	var intro: Campaign = ui as Campaign
	check.call(intro.dialogue and intro.dialogue.segment=="prologue","new player prologue")
	if intro.dialogue:
		intro.dialogue.skip.pressed.emit()
	for id: int in range(1,6):
		var cfg: Dictionary = preload("res://assets/configs/stages.json").data[id-1]
		ui = await _fight(ui,C.CMD_PVE_CHALLENGE_REQ,{"stage_id":id},cfg.enemies.size())
		check.call(state.player.max_stage_id==id+1 and state.heroes.size()==mini(5,id+1),"campaign unlock %d" % id)
		if state.player.max_stage_id!=id+1:
			return
		var stage_view: Campaign = ui as Campaign
		check.call(stage_view.dialogue and stage_view.dialogue.segment=="post_%d" % id and not stage_view.modal,"post before rewards")
		if stage_view.dialogue:
			stage_view.dialogue.skip.pressed.emit()
		check.call(is_instance_valid(ui.modal),"first clear popup")
		for h: Dictionary in state.heroes:
			check.call(h.equip_uids[0]!=0,"weapon for %d" % h.hero_id)
		ui.close_modal()
	ui = await _open("gacha")
	var before: int = state.player.diamond
	ui.action(C.CMD_GACHA_DRAW_REQ,{"pool_id":1,"count":10})
	await _wait()
	check.call(before-state.player.diamond==2700 and state.pity.has(1),"ten draw")
	ui.close_modal()
	ui.call("_select",2)
	if not live:
		net._mock.gameplay.pity[2] = 49
	ui.action(C.CMD_GACHA_DRAW_REQ,{"pool_id":2,"count":1})
	await _wait()
	check.call(state.pity.has(2) and (live or state.pity[2]==0),"separate weapon pity")
	ui = await _open("shop")
	check.call(ui.info[C.CMD_SHOP_LIST_RESP].goods.size()>=4,"shop list")
	before = state.player.gold
	press.call(ui.page,"购买")
	press.call(ui.modal,"确认购买")
	await _wait()
	check.call(state.player.gold==before-500,"confirmed purchase")
	ui.action(C.CMD_SHOP_BUY_REQ,{"goods_id":1,"count":3})
	await _wait()
	check.call(state.player.gold==before-500,"no charge beyond daily limit")
	ui = await _open("monthlycard")
	before = state.player.diamond
	press.call(ui.page,"激活")
	press.call(ui.modal,"确认激活")
	await _wait()
	press.call(ui.page,ui.tr("F17_CLAIM"))
	await _wait()
	ui.action(C.CMD_MONTHLY_CARD_CLAIM_REQ,{"card_id":1})
	await _wait()
	check.call(state.player.diamond==before+400,"one daily claim")
	ui = await _open("battlepass")
	press.call(ui.page,ui.tr("F17_UNLOCK"))
	press.call(ui.modal,"确认解锁")
	await _wait()
	for premium: bool in [false,true]:
		ui.action(C.CMD_BATTLE_PASS_CLAIM_REQ,{"level":1,"premium":premium})
		await _wait()
	var pass_data: Dictionary = ui.info[C.CMD_BATTLE_PASS_INFO_RESP].state
	check.call(pass_data.level>=5 and pass_data.premium and pass_data.free_claimed==[1] and pass_data.premium_claimed==[1],"premium and free tracks")
	ui = await _open("arena")
	var arena_before: int = state.balance("arena_coin")
	var target: int = ui.info[C.CMD_ARENA_LIST_OPPONENTS_RESP].opponents[0].uid
	ui = await _fight(ui,C.CMD_ARENA_CHALLENGE_REQ,{"target_uid":target},5)
	check.call(state.balance("arena_coin")>arena_before,"arena settlement credits tokens")
	check.call(not ui.info[C.CMD_ARENA_RANK_RESP].entries.is_empty(),"arena ranking")
	ui = await _open("crossboss")
	var boss_before: int = state.balance("boss_coin")
	ui = await _fight(ui,C.CMD_CROSS_BOSS_CHALLENGE_REQ,{},1)
	check.call(state.balance("boss_coin")>boss_before,"boss settlement credits crests")
	var boss: Dictionary = ui.info[C.CMD_CROSS_BOSS_INFO_RESP]
	check.call(boss.remaining==2 and boss.weekly_damage>0 and boss.rank>0,"weekly damage and attempt")
	if not live:
		boss_before = state.balance("boss_coin")
		ui.action(C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ,{"week_id":boss.claimable_week_id})
		await _wait()
		check.call(state.balance("boss_coin")>boss_before,"weekly settlement credits crests")
		check.call(state.player.titles.size()==1 and ui.info[C.CMD_CROSS_BOSS_INFO_RESP].claimable_week_id==0,"weekly reward")
		ui.close_modal()
		press.call(ui.page,ui.tr("F17_TITLES"))
		press.call(ui.modal,"佩戴")
		await _wait()
		check.call(state.player.equipped_title_id==1 and state.badge().contains("梁山第一猛将"),"title equipped")
		press.call(ui.modal,"卸下")
		await _wait()
		check.call(state.player.equipped_title_id==0,"title removed")
		var prior: int = state.player.diamond
		ui.action(C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ,{"week_id":boss.week_id-604800})
		await _wait()
		check.call(state.player.diamond==prior and state.player.titles.size()==1,"no duplicate weekly payout")
		for remaining: int in [1,0]:
			ui = await _fight(ui,C.CMD_CROSS_BOSS_CHALLENGE_REQ,{},1)
			check.call(ui.info[C.CMD_CROSS_BOSS_INFO_RESP].remaining==remaining,"boss daily counter")
		var total: int = ui.info[C.CMD_CROSS_BOSS_INFO_RESP].weekly_damage
		ui.action(C.CMD_CROSS_BOSS_CHALLENGE_REQ)
		await _wait()
		check.call(tree.current_scene==ui and net._mock.gameplay.damage==total,"reject fourth boss challenge")
	if live and not OS.get_environment("F5_LOCAL_ADMIN").is_empty():
		await preload("res://tests/f5.gd").new().run(tree,check,url)
	ui.leave()
	await _wait()
	print("F4: seven modules complete (", "REAL" if live else "MOCK", ")")
