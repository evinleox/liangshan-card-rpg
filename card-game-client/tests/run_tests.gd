extends SceneTree

const Campaign = preload("res://scripts/modules/campaign/campaign_panel.gd")
const Codec = preload("res://scripts/net/codec.gd")
const PB = preload("res://scripts/net/pb_messages.gd")
const Net = preload("res://scripts/autoload/net_client.gd")
const State = preload("res://scripts/autoload/game_state.gd")
var kick_reason: int = 0
var checks: int = 0
var failures: int = 0
var net: Net
var state: State

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func _run() -> void:
	# Use the landscape design viewport even on the 64x64 headless display.
	root.size = Vector2i(1280,720)
	Campaign.progress_path = "user://test_ch1_%d.cfg" % Time.get_ticks_usec()
	net = root.get_node("NetClient")
	state = root.get_node("GameState")
	await preload("res://tests/f8.gd").new().run(self,_check)
	preload("res://tests/f5.gd").verify(_check)
	preload("res://tests/f6.gd").verify(_check)
	_codec()
	_protobuf()
	await _mock()
	await _real()
	net.logout()
	_battle()
	preload("res://tests/f11.gd").new().run(self,_check)
	preload("res://tests/f12.gd").new().run(self,_check)
	preload("res://tests/f13.gd").new().run(self,_check)
	await preload("res://tests/f15.gd").new().run(self,_check)
	await preload("res://tests/f16.gd").new().run(self,_check)
	await preload("res://tests/f17.gd").new().run(self,_check)
	await preload("res://tests/f18.gd").new().run(self,_check,_press)
	await preload("res://tests/f19.gd").new().run(self,_check)
	await _f3()
	await preload("res://tests/f7.gd").new().run(self,_check)
	await preload("res://tests/f9.gd").new().run(self,_check)
	await preload("res://tests/f10.gd").new().run(self,_check)
	await preload("res://tests/f20.gd").new().run(self,_check)
	await preload("res://tests/f21.gd").new().run(self,_check)
	await preload("res://tests/f22.gd").new().run(self,_check)
	await preload("res://tests/f4.gd").new().run(self,_check,_press)
	if FileAccess.file_exists(Campaign.progress_path):
		DirAccess.remove_absolute(Campaign.progress_path)
	root.get_node("AudioManager").stop_all()
	# Give the audio mixer time to release pending playback handles.
	await create_timer(0.15).timeout
	print("F1 + F2 + F3 + F4 + F5 + F6 + F7 + F8 + F9 + F10 + F11 + F12 + F13 + F15 + F16 + F17 + F18 + F19 + F20 + F21 + F22: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _codec() -> void:
	var frame: PackedByteArray = Codec.encode(1001, 0xfedcba98, "0801".hex_decode())
	_check(frame.hex_encode() == "0000000803e9fedcba980801", "big endian")
	for split: int in range(1, frame.size()):
		var reader: Codec = Codec.new()
		_check(reader.feed(frame.slice(0, split)).is_empty() and not reader.failed, "partial")
		var packets: Array[Dictionary] = reader.feed(frame.slice(split) + Codec.encode(1003, 2, PackedByteArray()))
		_check(packets.size() == 2 and packets[0].cmd == 1001 and packets[0].seq == 0xfedcba98 and packets[0].payload.hex_encode() == "0801" and packets[1].cmd == 1003 and packets[1].payload.is_empty(), "coalesced")
	for prefix: String in ["00000005", "00100001", "ffffffff"]:
		var bad: Codec = Codec.new()
		_check(bad.feed(prefix.hex_decode()).is_empty() and bad.failed and bad.feed(frame).is_empty(), "bad length")
	var body: PackedByteArray = PackedByteArray()
	body.resize(Codec.MAX_BODY - 6)
	var largest: PackedByteArray = Codec.encode(65535, 0xffffffff, body)
	_check(largest.size() == Codec.MAX_BODY + 4 and Codec.new().feed(largest).size() == 1, "1 MiB")
	body.append(0)
	_check(Codec.encode(1, 1, body).is_empty(), "oversize")

func _roundtrip(message: String, data: Dictionary) -> void:
	var encoded: PackedByteArray = PB.encode(message, data)
	_check(PB.decode(message, encoded) == data, message)

func _protobuf() -> void:
	_check(PB.encode("AuthReq", {"uid": 150, "token": "abc"}).hex_encode() == "0896011203616263", "auth bytes")
	_check(PB.decode("AuthResp", PackedByteArray()) == {"code": 0}, "default OK")
	_check(PB.decode("Error", "0825980601".hex_decode()) == {"code": 37}, "skip unknown")
	_check(PB.encode("Attr", {"hp": -1}).hex_encode() == "08ffffffffffffffffff01", "negative")
	_check(PB.decode("Hero", "200022020102".hex_decode()).equip_uids == [0,1,2], "unpacked + packed")
	for invalid: String in ["00", "08ff", "120201", "08ffffffffffffffffff02", "0a01ff"]:
		_check(PB.decode("AuthReq", invalid.hex_decode()).has("_error"), "malformed " + invalid)
	var attr: Dictionary = {"hp": 9223372036854775807, "atk": 31, "def": 12, "spd": 90}
	_roundtrip("Hero", {"hero_id": 1, "level": 5, "star": 3, "equip_uids": [0,2,0,0,0,0,0,0,0,9007199254740993],
		"attr": attr, "power": 800, "rarity": "SR"})
	_roundtrip("Equip", {"equip_uid": 100, "cfg_id": 8, "slot": 9, "level": 1, "flat": attr, "pct": attr, "owner_hero_id": 1, "set_id": 3, "exclusive_hero_id": 0, "affixes": [{"flat":attr}]})
	var unit: Dictionary = {"pos": 1, "hero_id": 2, "attr": attr, "normal_skill_id": 7,
		"ultimate_skill_id": 1000, "rage": 30, "normal_skill_ids": [7,8,9], "rarity": "SSR", "star": 4, "start_buffs": [{"type":"ATK_UP","duration":2,"value":1500}]}
	var effect: Dictionary = {"target": {"attacker": false, "pos": 1}, "kind": "damage",
		"amount": -150, "hp_after": 0, "rage_after": 90, "buff": "眩晕", "duration": 2}
	var event: Dictionary = {"actor": {"attacker": true, "pos": 1}, "kind": "skill",
		"skill_id": 1000, "effects": [effect, effect]}
	_roundtrip("BattleReport", {"seed": -9223372036854775807, "attacker": {"units": [unit, unit]},
		"defender": {"units": [unit]}, "rounds": [{"round": 1, "events": [event, event]},
		{"round": 2, "events": [event]}], "attacker_won": false, "timeout": true, "total_damage": 9007199254740993})

func _mock() -> void:
	net.login("离线")
	await process_frame
	_check(net.phase == Net.Phase.ONLINE, "mock auth")
	var seq: int = net.request(1005)
	_check(seq > 0 and net.request(1003) == seq + 1, "sequence")
	net.request(3001)
	net.request(2005)
	await process_frame
	_check(state.player.get("nickname") == "离线" and state.heroes.size() == 5 and state.equips.size() == 23, "mock cache")
	net.request(1005)
	net.mode = Net.Mode.REAL
	await process_frame
	_check(state.player.is_empty() and net.phase == Net.Phase.IDLE, "stale reply")

# A loopback Login + Gate fixture. Use independent byte vectors for both responses.
func _real() -> void:
	var server: TCPServer = TCPServer.new()
	var listening: bool = server.listen(0, "127.0.0.1") == OK
	_check(listening, "listen")
	if not listening:
		return
	var host: String = "127.0.0.1:%d" % server.get_local_port()
	net.kicked.connect(func(reason: int) -> void: kick_reason = reason)
	net.login("test", "fixture", "http://" + host)
	var http: StreamPeerTCP
	var gate: WebSocketPeer
	var request_text: String = ""
	var sent: bool = false
	var dropped: bool = false
	var connections: int = 0
	var kick_sent: bool = false
	var done: bool = false
	var deadline: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline and not done:
		await process_frame
		if server.is_connection_available():
			if http == null:
				http = server.take_connection()
			else:
				connections += 1
				gate = WebSocketPeer.new()
				_check(gate.accept_stream(server.take_connection()) == OK, "ws accept")
		if http != null and gate == null and not request_text.ends_with("}"):
			http.poll()
			if http.get_available_bytes() > 0:
				request_text += http.get_utf8_string(http.get_available_bytes())
				if request_text.ends_with("}"):
					_check(request_text.begins_with("POST /api/v1/login ") and JSON.parse_string(request_text.get_slice("\r\n\r\n", 1)) == {"account":"test", "password":"fixture"}, "login body")
					var body: String = JSON.stringify({"code":0, "uid":150, "token":"abc", "ws_addr":"ws://" + host + "/ws"})
					http.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s" % [body.length(), body]).to_utf8_buffer())
		if gate == null:
			continue
		gate.poll()
		if gate.get_available_packet_count() > 0:
			var bytes: PackedByteArray = gate.get_packet()
			_check(not gate.was_string_packet() and bytes.size() >= 10, "binary")
			if bytes.size() < 10:
				break
			var seq: PackedByteArray = bytes.slice(6, 10)
			if bytes.slice(4, 6).hex_encode() == "03e9":
				_check(bytes.slice(10).hex_encode() == "0896011203616263", "real auth")
				gate.send("0000000603ea".hex_decode() + seq)
			else:
				_check(bytes.slice(0, 6).hex_encode() == "0000000603ed", "real player request")
				gate.send("0000000903ee".hex_decode() + seq + "109601".hex_decode())
		if net.phase == Net.Phase.ONLINE and not sent:
			sent = true
			net.request(1005)
		if not dropped and state.player.get("uid") == 150:
			_check(connections == 1, "REAL HTTP + WS")
			dropped = true
			gate.close(1000)
		elif dropped and connections == 2 and net.phase == Net.Phase.ONLINE and not kick_sent:
			_check(gate.send("0000000803ef000000000801".hex_decode()) == OK, "send duplicate login")
			kick_sent = true
		done = kick_sent and net.phase == Net.Phase.IDLE
	_check(dropped and connections == 2, "reconnect")
	_check(done and kick_reason == 1 and state.player.is_empty(), "kick clears session")
	net.logout()
	if gate != null:
		gate.close()
	server.stop()

const Director = preload("res://scripts/battle/battle_director.gd")
const Demo = preload("res://scripts/battle/demo_report.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const BattleScene = preload("res://scenes/battle/battle_25d.tscn")

func _battle() -> void:
	var data: Dictionary = Demo.load_response()
	var report: Dictionary = data.report
	_check(report.attacker.units.size() == 5 and report.defender.units.size() == 9, "5v9")
	var expected: Array[Dictionary] = []
	var actions: Array[Dictionary] = []
	var buffs: Dictionary = {}
	var templates: Dictionary = {}
	var config: Dictionary = Battle.CONFIG.data
	for hero: int in range(1001,1011):
		for slot: int in range(1,5):
			var cfg: Dictionary = config.get(str(hero*10+slot),{})
			_check(cfg.get("anim_type") in ["melee_dash","ranged_proj","aoe_sky","ally_aura"] and cfg.has("camera_shake") and cfg.has("color"),"configured skill %d" % (hero*10+slot))
	for log: Dictionary in report.rounds:
		for event: Dictionary in log.events:
			actions.append(event)
			if event.skill_id:
				templates[config[str(event.skill_id)].anim_type] = true
			for effect: Dictionary in event.effects:
				expected.append(effect)
				if effect.kind == "BUFF_APPLY":
					buffs[effect.buff] = true
	_check(templates.size() == 4 and buffs.has_all(["STUN","POISON","ATK_UP"]), "demo coverage")
	var director: Director = Director.new()
	var seen: Array[Dictionary] = []
	var played: Array[Dictionary] = []
	var finishes: Array[int] = []
	director.started.connect(func(event: Dictionary) -> void: played.append(event))
	director.applied.connect(func(effect: Dictionary, _instant: bool) -> void: seen.append(effect))
	director.finished.connect(func() -> void: finishes.append(1))
	director.prepare(report,data.rewards)
	director.advance(180.0)
	_check(director.done and director.current_round == 4, "completed all rounds")
	_check(played == actions and seen == expected, "action and effect order")
	_check(director.result == {"won":true,"timeout":false,"damage":10206,"rewards":data.rewards}, "server settlement")
	var final_units: Dictionary = director.units.duplicate(true)
	for pos: int in range(1,10):
		_check(final_units[-pos].dead and final_units[-pos].hp == 0, "death %d" % pos)
	for delay: float in [0.0,0.41,1.0,16.0]:
		seen.clear()
		finishes.clear()
		director.prepare(report,data.rewards)
		if delay > 0:
			director.advance(delay)
		director.skip()
		director.skip()
		director.advance(5.0)
		_check(seen == expected and finishes.size() == 1, "skip once at %f" % delay)
		_check(director.units == final_units, "HP, rage and status after skip")
	var other: Dictionary = report.duplicate(true)
	other.timeout = true
	other.attacker_won = false
	other.total_damage = 777
	other.rounds = []
	director.prepare(other)
	director.advance(1.0)
	_check(director.done and not director.result.won and director.result.timeout and director.result.damage == 777, "authoritative timeout")
	var scene: Battle = BattleScene.instantiate()
	root.add_child(scene)
	scene.set_process(false)
	_check(scene.units.size() == 14 and scene.director.current_round == 1, "scene autostart")
	scene.hud.speed_button.pressed.emit()
	scene._process(0.25)
	_check(scene.director.speed == 2 and is_equal_approx(scene.director.elapsed,0.5), "2x")
	scene.hud.speed_button.pressed.emit()
	_check(scene.director.speed == 1, "1x")
	scene.hud.skip_button.pressed.emit()
	_check(scene.director.done and scene.hud.replay_button.visible and scene.vfx.cast == null and scene.floats.is_empty(), "immediate settlement")
	_check(scene.units[-1].fall==1 and scene.units[-1].visible and scene.units[1].position == scene.units[1].home, "skip clears motion")
	scene.hud.replay_button.pressed.emit()
	_check(not scene.director.done and scene.units[-1].visible, "replay")
	for i: int in 1800:
		scene._process(0.09)
		if scene.director.done:
			break
	_check(scene.director.done and scene.director.units == final_units and scene.hud.replay_button.visible, "full scene playback")
	for n: int in [1,5]:
		var small: Dictionary = other.duplicate(true)
		small.defender.units.resize(n)
		scene.play_response({"report":small})
		_check(scene.units.size() == n+5 and scene.units[-n].home.x > 0, "5v%d" % n)
	scene.free()
	print("BattleDirector: %d actions, %d effects, %d rounds" % [actions.size(), expected.size(), report.rounds.size()])


const HeroPage = preload("res://scripts/modules/hero/hero_panel.gd")
const LoginPage = preload("res://scripts/login.gd")
const LobbyPage = preload("res://scripts/lobby.gd")
const Portrait = preload("res://scripts/modules/hero/portrait.gd")
const Data = preload("res://scripts/hero_data.gd")

func _press(parent: Node, caption: String) -> void:
	for child: Node in parent.find_children("*","Button",true,false):
		var b: Button = child as Button
		if b.is_visible_in_tree() and b.text == caption and not b.disabled:
			b.pressed.emit()
			return
	_check(false,"missing button " + caption)

func _settle() -> void:
	for frame: int in 5:
		await process_frame

func _art() -> void:
	var folder: String = "user://test_portrait_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join("hero_1002")
	var assets: Node = root.get_node("AssetManager")
	var test_art: Image = Image.create(29,31,false,Image.FORMAT_RGB8)
	test_art.fill(Color.CORAL)
	_check(assets.get_texture(folder+"empty",path+".png").has_meta("placeholder"),"fallback")
	_check(test_art.save_png(path+".png")==OK and assets.get_texture(folder+"png",path+".png").get_width()==29,"raw PNG")
	test_art.resize(43,44)
	_check(test_art.save_jpg(path+".jpg")==OK and assets.get_texture(folder+"both",path+".jpg").get_width()==29,"PNG priority")
	DirAccess.remove_absolute(path+".png")
	DirAccess.remove_absolute(path+".jpg")
	DirAccess.remove_absolute(folder)

func _f3() -> void:
	_art()
	change_scene_to_file(LoginPage.LOGIN)
	await _settle()
	var login: LoginPage = current_scene as LoginPage
	login.realm.pressed.emit()
	login._expand()
	_check(login.address.editable,"developer endpoint")
	login._select_realm(true)
	login._account()
	_check(login.password.editable and login.password.secret,"real mode")
	login._select_realm(false)
	login._account()
	login.account.text = "演武堂"
	login._save_account()
	login.submit.pressed.emit()
	await _settle()
	var lobby: LobbyPage = current_scene as LobbyPage
	_check(lobby != null and state.player.nickname == "演武堂" and state.power()>0 and state.badge().contains("7天"),"authenticated lobby")
	if not lobby:
		return
	state.modules.shop = false
	lobby.build()
	lobby.shortcuts.shop.pressed.emit()
	var dialog: AcceptDialog = root.get_node("UIManager").get_child(0)
	_check(dialog.visible and dialog.dialog_text=="该玩法暂未开放","disabled module")
	dialog.hide()
	lobby.shortcuts.hero.pressed.emit()
	await _settle()
	var ui: HeroPage = current_scene as HeroPage
	_check(ui != null and ui.slots.size()==10 and ui.active_styles.size()==9,"10 slots and set glow")
	if not ui:
		return
	ui._bag()
	_check(ui.modal.find_children("GearArt","",true,false).size()==state.equips.size(),"bag icons %d / %d" % [ui.modal.find_children("GearArt","",true,false).size(),state.equips.size()])
	ui.close_modal()
	var art: Portrait = ui.portrait
	art.set_process(false)
	for i: int in 5:
		_check(art.automatic>0 and art.automatic<=6.0 and (i==0 or art.automatic>=4.0),"idle interval")
		art._process(art.automatic)
		_check(art.pulses==i+1,"automatic signature")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	art._gui_input(click)
	_check(art.pulses==6 and art.rig.player.current_animation=="flourish","click signature")
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.pressed = true
	art._gui_input(touch)
	_check(art.pulses==7,"touch signature")
	for id: int in [1001,1005,1007,1008,1002]:
		ui._select(id)
		_check(ui.portrait.hero_id==id and ui.portrait.art.get_width()>0,"live portrait %d" % id)
		ui.portrait.trigger()
		ui.portrait._process(0.35)
		await process_frame
	var original: Dictionary = state.hero(1002).duplicate(true)
	for i: int in 10:
		ui.slots[i].pressed.emit()
		_press(ui.modal,"卸下")
		await process_frame
		_check(state.hero(1002).equip_uids[i]==0,"remove %d" % i)
		ui.slots[i].pressed.emit()
		_press(ui.modal,"穿戴")
		await process_frame
		_check(state.hero(1002)==original,"restore %d" % i)
	ui._select(1007)
	ui._gear(1)
	_press(ui.modal,"转移穿戴")
	await process_frame
	_check(state.hero(1002).equip_uids[1]==0 and state.hero(1007).equip_uids[1]==original.equip_uids[1] and state.hero(1002).power<original.power,"transfer and recalc")
	var count: int = state.equips.size()
	ui._gear(0)
	_press(ui.modal,"合成专武")
	await process_frame
	_check(state.equips.size()==count+1 and state.fragments(301007)==0,"weapon synthesis")
	ui._select(1004)
	ui._synthesize()
	await process_frame
	_check(state.hero(1004).is_empty() and state.fragments(201004)==20,"insufficient fragments")
	ui._select(1003)
	_press(ui.page,"合成武将   30 / 30")
	await process_frame
	_check(state.hero(1003).star==1 and state.fragments(201003)==0,"synthesis")
	ui._select(1002)
	for i: int in 2:
		_press(ui.page,"升品")
		_press(ui.modal,"确认升品")
		await process_frame
	for i: int in 4:
		_press(ui.page,"升星")
		_press(ui.modal,"确认升星")
		await process_frame
	var h: Dictionary = state.hero(1002)
	_check(h.rarity=="SSR" and h.star==5 and state.player.gold==30000 and state.fragments(201002)==20,"tier and star max cost")
	var s: Dictionary = Data.scaled(Data.find(Data.SKILLS.data,10024),h.rarity,h.star)
	_check(s.ratio==24025 and s.prob==6300,"stun scaling")
	_check(Data.scaled(Data.find(Data.SKILLS.data,10014),"SSR",5)=={"ratio":0,"value":3875,"prob":10000},"guaranteed buff")
	_check(Data.scaled({"ratio":10000,"buff":{"type":"POISON","value":2500,"prob":7900}},"SSR",5).prob==8000,"80 percent cap")
	_press(ui.page,tr("UI_FORMATION"))
	ui._pick(0)
	ui._pick(1)
	ui._pick(2)
	ui._assign(1003)
	_press(ui.modal,"保存阵容")
	await process_frame
	_check(state.formation(1)[0].hero_id==1007 and state.formation(1)[2].hero_id==1003 and state.formation(2)[0].hero_id==1002,"PVE swap and substitute")
	ui._formation()
	ui._switch(2)
	ui._pick(4)
	ui._assign(0)
	ui._save()
	await process_frame
	_check(state.formation(2).size()==4 and state.formation(1).size()==5,"independent defense")
	for invalid: Array in [[],[{"pos":6,"hero_id":1001}],[{"pos":1,"hero_id":1001},{"pos":2,"hero_id":1001}],[{"pos":1,"hero_id":1004}]]:
		_check(Data.formation_error(invalid,state.heroes)!=0,"reject illegal formation")
	ui.go(LobbyPage.LOBBY)
	await _settle()
	lobby = current_scene as LobbyPage
	_check(state.lead_hero()==1007,"saved attack leader on return from defense editor")
	lobby.leave()
	await _settle()
	_check(current_scene is LoginPage and state.player.is_empty(),"logout")
	print("F3: login, module flags, art, idle, equips, progression and formation checked")
