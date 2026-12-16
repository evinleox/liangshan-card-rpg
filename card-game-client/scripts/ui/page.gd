extends Control

const Icon = preload("res://scripts/ui/asset_icon.gd")
const Ink = preload("res://scripts/ui/landscape.gd")
const State = preload("res://scripts/autoload/game_state.gd")
const Network = preload("res://scripts/autoload/net_client.gd")
const Data = preload("res://scripts/hero_data.gd")
const PB = preload("res://scripts/net/pb_messages.gd")
const Cmd = PB.CmdID
const GOLD = Color("#D4AF37")
const PAPER = Color("#ffe6ac")
const MINT = Color("#9de1cd")
const MUTED = Color("#a0b5b1")
const JADE = Color("#1F3A3D")
const DARK = Color("#12161A")
const LOGIN: String = "res://scenes/login/login_scene.tscn"
const LOBBY: String = "res://scenes/lobby/lobby_scene.tscn"
const HERO: String = "res://scenes/modules/hero/hero_panel.tscn"
@onready var state: State = get_node("/root/GameState")
@onready var net: Network = get_node("/root/NetClient")
var page: Control
var modal: Control
var toast: Label
var timer: Timer
var waiting: Array[int] = []
var busy: bool = false
var opening: bool = false
var badge_label: Label
var badge_icon: Icon

func _ready() -> void:
	theme = get_node("/root/UIManager").shared
	var ink: Ink = Ink.new()
	ink.asset_key = "ui_"+scene_file_path.get_file().get_basename().trim_suffix("_scene").trim_suffix("_panel")
	add_child(ink)
	ink.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page = Control.new()
	add_child(page)
	page.size = Vector2(1280,720)
	page.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	timer = Timer.new()
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(_timeout)
	var badge_refresh: Timer = Timer.new()
	badge_refresh.wait_time = 1.0
	badge_refresh.autostart = true
	add_child(badge_refresh)
	badge_refresh.timeout.connect(_update_badge)
	net.authenticated.connect(_refresh)
	net.response.connect(_response)
	net.failed.connect(_failure)
	net.kicked.connect(_kick)
	net.reconnecting.connect(_retry)
	if scene_file_path == LOGIN:
		build()
	elif state.player.is_empty() and net.phase == Network.Phase.IDLE:
		start_login("梁山客","","",false)
	else:
		build()

func _update_badge() -> void:
	if is_instance_valid(badge_label):
		badge_label.text = state.badge()
		if is_instance_valid(badge_icon):
			badge_icon.visible = badge_label.text!="未佩戴称号"

func build() -> void:
	pass

func clear_page() -> void:
	close_modal()
	for child: Node in page.get_children():
		page.remove_child(child)
		child.queue_free()

func go(path: String) -> void:
	if not busy:
		get_tree().change_scene_to_file(path)

func leave() -> void:
	net.logout()
	busy = false
	go(LOGIN)

func start_login(account: String, password: String, address: String, real: bool) -> void:
	if busy:
		return
	if account.strip_edges().is_empty():
		notice("请输入账号")
		return
	busy = true
	opening = true
	timer.start(25)
	notice("正在连接…")
	net.mode = Network.Mode.REAL if real else Network.Mode.MOCK
	net.login(account.strip_edges(),password,address.strip_edges())

func _retry(attempt: int) -> void:
	busy = true
	timer.start(50)
	notice("正在重新连接  ·  第 %d 次" % attempt)

func _refresh() -> void:
	busy = true
	timer.start(12)
	waiting.clear()
	for cmd: int in [Cmd.CMD_PLAYER_INFO_REQ, Cmd.CMD_HERO_LIST_REQ, Cmd.CMD_BAG_LIST_REQ]:
		waiting.append(net.request(cmd))

func send(cmd: int, payload: Dictionary) -> void:
	if busy:
		return
	var seq: int = net.request(cmd,payload)
	if not seq:
		notice("尚未连接")
		return
	close_modal()
	busy = true
	waiting.assign([seq])
	timer.start(12)

func _response(cmd: int, seq: int, data: Dictionary) -> void:
	if seq not in waiting:
		return
	waiting.erase(seq)
	if data.code:
		if cmd in [Cmd.CMD_PLAYER_INFO_RESP,Cmd.CMD_HERO_LIST_RESP,Cmd.CMD_BAG_LIST_RESP]:
			net.logout()
			_failure(data.code)
			return
		busy = false
		timer.stop()
		if data.code != PB.ErrorCode.ERR_MODULE_DISABLED:
			notice(_message(data.code))
		return
	if not waiting.is_empty():
		return
	timer.stop()
	busy = false
	if scene_file_path == LOGIN:
		go(LOBBY)
	else:
		if is_instance_valid(toast):
			toast.free()
		build()
		if not opening:
			notice("已保存" if cmd == Cmd.CMD_SET_FORMATION_RESP else "已更新")
		opening = false

func _timeout() -> void:
	net.logout()
	_failure(PB.ErrorCode.ERR_HEARTBEAT_TIMEOUT)

func _kick(_reason: int) -> void:
	_failure(PB.ErrorCode.ERR_DUPLICATE_LOGIN)

func _failure(code: int) -> void:
	busy = false
	timer.stop()
	waiting.clear()
	if scene_file_path == LOGIN:
		notice(_message(code))
	else:
		go(LOGIN)

func _message(code: int) -> String:
	return {2:"请检查输入和服务器地址",4:"账号无效",5:"密码错误",6:"登录凭证无效",7:"凭证已过期",9:"连接已断开",10:"请求超时，请重新登录",12:"服务器响应无效",13:"无法连接服务器",15:"货币不足",31:"关卡尚未解锁",32:"对手不可用",38:"已经领取",39:"今日挑战次数已用完",41:"已达限购次数",42:"月卡未生效",43:"等级不足",44:"请先解锁进阶",45:"已经解锁",46:"未获得称号",47:"称号已过期",48:"上周暂无可领取奖励",49:"周次已更新，请刷新",21:"碎片不足",26:"请至少选择一位武将",28:"武将不能重复",35:"已达最高品质",36:"已达最高星级",40:"专属武器不匹配"}.get(code,"操作失败  ·  %d" % code)

func notice(message: String) -> void:
	if is_instance_valid(toast):
		toast.free()
	toast = label(self,message,0,0,410,52,20,PAPER)
	toast.add_theme_stylebox_override("normal",box(DARK,GOLD))
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	toast.position.y += 230
	toast.z_index = 15
	var tween: Tween = toast.create_tween()
	tween.tween_interval(1.45)
	tween.tween_property(toast,"modulate:a",0.0,0.28)
	tween.tween_callback(toast.queue_free)

func box(color: Color, edge: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	return style

func icon(parent: Control, key: String, folder: String, fallback: String, x: float, y: float, w: float, h: float) -> Icon:
	var node: Icon = Icon.new()
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
	parent.add_child(node)
	node.bind(key,"res://assets/art/%s/%s.png" % [folder,key],fallback)
	return node

func gear_icon(parent: Control, spec: Dictionary, x: int, y: int, side: int, preferred: Array[String] = []) -> Icon:
	var frame: Panel = Panel.new()
	frame.theme_type_variation = "SlotFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = Vector2(x,y)
	frame.size = Vector2(side,side)
	parent.add_child(frame)
	var item: Icon = Icon.new()
	item.name = "GearArt"
	var pad: int = maxi(4,roundi(side*0.105))
	item.position = Vector2(pad,pad)
	item.size = Vector2.ONE*(side-2*pad)
	frame.add_child(item)
	item.bind_gear(spec,preferred)
	return item

func panel(parent: Control,x: float,y: float,w: float,h: float,fill: Color = Color("12161aef"),edge: Color = Color("86744b")) -> Panel:
	var p: Panel = Panel.new()
	p.position = Vector2(x,y)
	p.size = Vector2(w,h)
	if edge==Color.TRANSPARENT or h<140 or (parent!=page and parent!=modal):
		p.add_theme_stylebox_override("panel",box(fill,edge))
	parent.add_child(p)
	return p

func label(parent: Control,caption: String,x: float,y: float,w: float,h: float,px: int = 18,tint: Color = Color.WHITE,left: bool = false) -> Label:
	var l: Label = Label.new()
	l.text = caption
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",tint)
	l.clip_text = true
	l.position = Vector2(x,y)
	l.size = Vector2(w,h)
	parent.add_child(l)
	return l

func button(parent: Control,caption: String,x: float,y: float,w: float,h: float,action: Callable,primary: bool = false,px: int = 18,battle: bool = false) -> Button:
	var b: Button = Button.new()
	b.text = caption
	b.add_theme_font_size_override("font_size",px)
	if battle:
		b.theme_type_variation = "BattleButton"
	elif primary:
		b.theme_type_variation = "GoldButton"
	b.clip_text = true
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func close_modal() -> void:
	if is_instance_valid(modal):
		modal.hide()
		modal.queue_free()
		modal = null

func dialog(title: String, w: int, h: int, dismiss: Callable = Callable()) -> Panel:
	close_modal()
	modal = panel(self,0,0,size.x,size.y,Color("03080bcf"),Color.TRANSPARENT)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p: Panel = panel(modal,0,0,w,h,DARK,GOLD)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	label(p,title,20,10,w-90,48,24,PAPER,true)
	button(p,"×",w-62,10,50,48,dismiss if dismiss.is_valid() else close_modal,false,26)
	return p

func header(title: String,back: Callable) -> void:
	panel(page,16,12,1248,68,Color("12161aee"))
	button(page,title,26,21,142,50,back)
	label(page,state.player.nickname,185,20,160,50,21,PAPER,true)
	if state.player.get("equipped_title_id",0) and state.badge()!="未佩戴称号":
		badge_icon = icon(page,"title_%d" % state.player.equipped_title_id,"titles","称",332,28,35,35)
	badge_label = label(page,state.badge(),370,20,217,50,16,MINT)
	label(page,"战力   %d" % state.power(),576,20,210,50,20,PAPER)
	label(page,"金币   %d" % state.player.gold,780,20,246,50,20,GOLD)
	label(page,"钻石   %d" % state.player.diamond,1032,20,205,50,20,MINT)
