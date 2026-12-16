extends "res://scripts/ui/page.gd"

const Town = preload("res://scripts/lobby/town_3d.gd")
const FeatureGate = preload("res://scripts/lobby/feature_gate.gd")
const ENTRIES: Dictionary = {"campaign":"TXT_CAMPAIGN","hero":"TXT_HEROES_FORMATION","gacha":"MOD_GACHA","shop":"TXT_SHOP","arena":"TXT_ARENA","cross_boss":"TXT_CROSS_BOSS","monthlycard":"TXT_MONTHLY_CARD","battlepass":"TXT_BATTLE_PASS"}
@onready var town: Town = $Town
var rank_seq: int = 0
var cooldown: float = 0
var rank_blocked: bool = false

func _ready() -> void:
	super._ready()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.gui_input.connect(town.handle_input)
	town.selected.connect(_entry)
	state.changed.connect(_changed)

func build() -> void:
	clear_page()
	header(tr("TXT_LOG_OUT"),leave)
	var x: int = 16
	for key: String in ENTRIES:
		var w: int = 183 if key=="hero" else 115
		var b: Button = button(page,tr(ENTRIES[key]),x,648,w,58,_entry.bind(key),true,18,key=="campaign")
		if not FeatureGate.enabled(state.modules,key):
			b.modulate = Color("838383")
		x += w+6
	button(page,tr("TXT_RANKS"),x,648,88,58,_magnify)
	button(page,tr("TXT_WATCH"),x+94,648,1264-x-94,58,go.bind("res://scenes/battle/battle_25d.tscn"))
	rank_seq = 0
	rank_blocked = false
	_poll()

func _magnify() -> void:
	if not FeatureGate.allow(state.modules,"arena",get_node("/root/UIManager")):
		return
	var p: Panel = dialog(tr("TXT_SERVER_RANKINGS"),700,545)
	var enlarged: TextureRect = TextureRect.new()
	enlarged.position = Vector2(30,65)
	enlarged.texture = town.board.texture
	p.add_child(enlarged)
	button(p,tr("TXT_ENTER_ARENA"),238,454,224,60,_entry.bind("arena"),true,20,true)

func _process(delta: float) -> void:
	if busy or state.player.is_empty():
		return
	cooldown -= delta
	if cooldown<=0:
		_poll()

func _poll() -> void:
	cooldown = 10.0
	if not FeatureGate.enabled(state.modules,"arena") or rank_blocked:
		town.board.refresh([],"ERR_MODULE_DISABLED")
		return
	if net.phase==Network.Phase.ONLINE and not rank_seq:
		rank_seq = net.request(Cmd.CMD_ARENA_RANK_REQ,{"limit":3})
		town.board.refresh(state.arena_top,"TXT_SYNCING" if state.arena_top.is_empty() else "")

func _changed(cmd: int) -> void:
	if cmd==Cmd.CMD_ARENA_RANK_RESP and FeatureGate.enabled(state.modules,"arena"):
		town.board.refresh(state.arena_top)
	elif cmd==Cmd.CMD_ARENA_CHALLENGE_RESP:
		_poll()

func _response(cmd: int,seq: int,data: Dictionary) -> void:
	if cmd==Cmd.CMD_ARENA_RANK_RESP and seq==rank_seq:
		rank_seq = 0
		if data.code:
			rank_blocked = data.code==PB.ErrorCode.ERR_MODULE_DISABLED
			town.board.refresh([],"ERR_MODULE_DISABLED" if rank_blocked else "TXT_UNAVAILABLE")
		return
	super._response(cmd,seq,data)

func _entry(key: String) -> void:
	if busy or not FeatureGate.allow(state.modules,key,get_node("/root/UIManager")):
		return
	if key=="pass":
		var p: Panel = dialog(tr("NPC_PASS"),520,216)
		button(p,tr("TXT_MONTHLY_CARD"),37,97,211,64,_entry.bind("monthlycard"),true)
		button(p,tr("TXT_BATTLE_PASS"),272,97,211,64,_entry.bind("battlepass"),true)
	elif ENTRIES.has(key):
		var folder: String = key.replace("_","")
		go("res://scenes/modules/%s/%s_panel.tscn" % [folder,folder])
