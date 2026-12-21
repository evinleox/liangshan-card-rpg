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
const Languages = preload("res://scripts/autoload/i18n.gd")
@onready var lang: Languages = get_node("/root/I18n")
var selector: OptionButton
@onready var state: State = get_node("/root/GameState")
@onready var net: Network = get_node("/root/NetClient")
var overlay: Control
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
	lang.language_changed.connect(_language_changed)
	theme = get_node("/root/UIManager").shared
	overlay = get_node_or_null("HUD/Overlay") as Control
	if overlay == null:
		overlay = self
		var background: Control = _background()
		add_child(background)
		background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		overlay.theme = theme
	page = Control.new()
	overlay.add_child(page)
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

func _background() -> Control:
	var ink: Ink = Ink.new()
	ink.asset_key = "bg_login" if scene_file_path==LOGIN else "ui_"+scene_file_path.get_file().get_basename().trim_suffix("_scene").trim_suffix("_panel")
	return ink

func _language_changed() -> void:
	if not is_inside_tree():
		return
	if is_instance_valid(toast):
		toast.free()
	if scene_file_path==LOGIN or not state.player.is_empty():
		build()

func language_picker(x: int,y: int) -> void:
	selector = OptionButton.new()
	selector.name = "Language"
	selector.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	selector.position = Vector2(x,y)
	selector.size = Vector2(143,50)
	selector.fit_to_longest_item = false
	selector.alignment = HORIZONTAL_ALIGNMENT_CENTER
	selector.add_theme_font_size_override("font_size",18)
	selector.tooltip_text = tr("UI_LANGUAGE")
	for key: String in ["UI_LANG_ZH","UI_LANG_EN","UI_LANG_JA"]:
		selector.add_item(tr(key))
	selector.select(Languages.Catalog.LOCALES.find(lang.locale))
	selector.get_popup().add_theme_constant_override("v_separation",30)
	selector.item_selected.connect(_choose_language)
	page.add_child(selector)

func _choose_language(index: int) -> void:
	if not lang.set_language(Languages.Catalog.LOCALES[index]):
		selector.select(Languages.Catalog.LOCALES.find(lang.locale))
		notice(tr("ERR_SETTINGS_SAVE"))

func _update_badge() -> void:
	if is_instance_valid(badge_label):
		badge_label.text = state.badge()
		if is_instance_valid(badge_icon):
			badge_icon.visible = badge_label.text!=tr("TXT_NO_TITLE")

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
		notice(tr("TXT_ENTER_ACCOUNT"))
		return
	busy = true
	opening = true
	timer.start(25)
	notice(tr("TXT_CONNECTING"))
	net.mode = Network.Mode.REAL if real else Network.Mode.MOCK
	net.login(account.strip_edges(),password,address.strip_edges())

func _retry(attempt: int) -> void:
	busy = true
	timer.start(50)
	notice(tr("TXT_RECONNECTING_TRY_D") % attempt)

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
		notice(tr("TXT_NOT_CONNECTED"))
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
			notice(tr("TXT_SAVED") if cmd == Cmd.CMD_SET_FORMATION_RESP else tr("TXT_UPDATED"))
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
	return {
		2:tr("TXT_CHECK_INPUT_AND_SERVER_URL"),
		4:tr("TXT_INVALID_ACCOUNT"),
		5:tr("TXT_INCORRECT_PASSWORD"),
		6:tr("TXT_INVALID_TOKEN"),
		7:tr("TXT_TOKEN_EXPIRED"),
		9:tr("TXT_DISCONNECTED"),
		10:tr("TXT_TIMED_OUT_SIGN_IN_AGAIN"),
		12:tr("TXT_INVALID_RESPONSE"),
		13:tr("TXT_CANNOT_CONNECT"),
		15:tr("ERR_CURRENCY_NOT_ENOUGH"),
		20:tr("ERR_HERO_ALREADY_OWNED"),
		31:tr("ERR_STAGE_LOCKED"),
		32:tr("TXT_OPPONENT_UNAVAILABLE"),
		38:tr("ERR_ALREADY_CLAIMED"),
		39:tr("ERR_DAILY_LIMIT_REACHED"),
		41:tr("TXT_PURCHASE_LIMIT_REACHED"),
		42:tr("TXT_CARD_INACTIVE"),
		43:tr("TXT_LEVEL_TOO_LOW"),
		44:tr("TXT_UNLOCK_PREMIUM_FIRST"),
		45:tr("TXT_ALREADY_UNLOCKED"),
		46:tr("TXT_TITLE_NOT_OWNED"),
		47:tr("TXT_TITLE_EXPIRED"),
		48:tr("TXT_NO_REWARD_LAST_WEEK"),
		49:tr("TXT_NEW_WEEK_REFRESH"),
		50:tr("F21_INCOMPLETE"),51:tr("F21_MISSING"),52:tr("F21_UNCLAIMED"),
		53:tr("F21_WAIT"),54:tr("F21_EXPIRED"),
		55:tr("F22_CAP"),56:tr("F22_NONE"),57:tr("F22_LOCKED"),
		58:tr("F22_SWEPT"),59:tr("F22_ZERO"),
		21:tr("ERR_FRAGMENT_NOT_ENOUGH"),
		26:tr("TXT_SELECT_AT_LEAST_ONE_HERO"),
		28:tr("TXT_DUPLICATE_HERO"),
		35:tr("ERR_HERO_MAX_RARITY"),
		36:tr("ERR_HERO_MAX_STAR"),
		40:tr("ERR_EQUIP_HERO_MISMATCH")
	}.get(code,tr("TXT_ACTION_FAILED_D") % code)

func notice(message: String) -> void:
	if is_instance_valid(toast):
		toast.free()
	toast = label(overlay,message,0,0,410,52,20,PAPER)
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

func _fit(caption: String,w: float,px: int) -> int:
	var longest: float = 1.0
	for line: String in caption.split("\n"):
		longest = maxf(longest,theme.default_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)
	return clampi(floori(px*w/longest),mini(11,px),px)

func label(parent: Control,caption: String,x: float,y: float,w: float,h: float,px: int = 18,tint: Color = Color.WHITE,left: bool = false) -> Label:
	var l: Label = Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = caption
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size",_fit(caption,w-4,px))
	l.add_theme_color_override("font_color",tint)
	l.clip_text = true
	l.position = Vector2(x,y)
	l.size = Vector2(w,h)
	parent.add_child(l)
	return l

func button(parent: Control,caption: String,x: float,y: float,w: float,h: float,action: Callable,primary: bool = false,px: int = 18,battle: bool = false) -> Button:
	var b: Button = Button.new()
	b.text = caption
	b.add_theme_font_size_override("font_size",_fit(caption,w-18,px))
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
	modal = panel(overlay,0,0,size.x,size.y,Color("03080bcf"),Color.TRANSPARENT)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p: Panel = panel(modal,0,0,w,h,DARK,GOLD)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	label(p,title,20,10,w-90,48,24,PAPER,true)
	button(p,"×",w-62,10,50,48,dismiss if dismiss.is_valid() else close_modal,false,26)
	return p

func header(title: String,back: Callable) -> void:
	panel(page,16,12,1248,68,Color("12161aee"))
	button(page,title,24,21,134,50,back)
	label(page,state.player.nickname,165,20,136,50,20,PAPER,true)
	if state.player.get("equipped_title_id",0) and state.badge()!=tr("TXT_NO_TITLE"):
		badge_icon = icon(page,"title_plaque_gold","ui",tr("TXT_T"),297,6,93,80)
	badge_label = label(page,state.badge(),382,20,200,50,16,MINT)
	label(page,tr("UI_POWER")+" "+str(state.power()),586,20,156,50,18,PAPER)
	icon(page,"icon_gold","ui",tr("UI_GOLD"),746,21,48,48)
	label(page,str(state.player.gold),796,20,118,50,20,GOLD,true)
	icon(page,"icon_diamond","ui",tr("UI_DIAMOND"),916,21,48,48)
	label(page,str(state.player.diamond),968,20,122,50,20,MINT,true)
	if scene_file_path==LOBBY:
		language_picker(1107,21)

func gear_name(spec: Dictionary) -> String:
	if spec.is_empty():
		return tr("TXT_GEAR")
	if int(spec.slot)==0:
		return tr("WEAPON_%d" % spec.exclusive_hero_id)
	if lang.locale=="zh_CN":
		return spec.name
	return tr("SET_%d_NAME" % spec.set_id)+" · "+tr("SLOT_%d" % spec.slot)
