extends "res://scripts/modules/gameplay.gd"

var selected: int = 0
var letters: VBoxContainer
var details: Control
var claim_all: Button
var clean: Button
var claim: Button
var remove: Button
var list: ScrollContainer

func _init() -> void:
	title = "F21_MAIL"
	queries = {C.CMD_MAIL_LIST_REQ:{}}

func _ready() -> void:
	super._ready()
	state.changed.connect(_updated)

func _updated(cmd: int) -> void:
	if cmd==C.CMD_MAIL_NOTIFY and not busy and not blocked:
		if state.unread>state.mails.size():
			refresh_panel()
		else:
			_render()

func draw_panel() -> void:
	brush(page,tr("F21_INBOX"),38,103,165,48,26)
	list = ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.position = Vector2(42,162)
	list.size = Vector2(371,438)
	page.add_child(list)
	letters = VBoxContainer.new()
	letters.add_theme_constant_override("separation",9)
	list.add_child(letters)
	details = panel(page,433,114,805,576)
	details.add_theme_stylebox_override("panel",painted_box("ui_silk_card",22,20))
	clean = button(page,tr("F21_CLEAN"),42,621,172,59,action.bind(C.CMD_MAIL_DELETE_REQ,{"mail_id":0}))
	framed(clean)
	claim_all = button(page,tr("F21_ALL"),224,621,186,59,action.bind(C.CMD_MAIL_CLAIM_REQ,{"mail_id":0}),true)
	_render()

func _choose(id: int) -> void:
	selected = id
	_render()

func _clear(parent: Control) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _render() -> void:
	if not is_instance_valid(letters):
		return
	var previous: int = list.scroll_vertical
	_clear(letters)
	_clear(details)
	var counter: Label = page.get_node_or_null("Unread") as Label
	if not counter:
		counter = label(page,"",213,103,190,48,19,PAPER)
		counter.name = "Unread"
	counter.text = tr("F21_UNREAD") % state.unread
	claim_all.disabled = true
	clean.disabled = true
	if state.mails.is_empty():
		selected = 0
		brush(details,tr("F21_EMPTY"),90,225,620,97,32)
		return
	if Data.find(state.mails,selected,"mail_id").is_empty():
		selected = state.mails[0].mail_id
	for mail: Dictionary in state.mails:
		var active: bool = mail.mail_id==selected
		var b: Button = button(letters,"",0,0,350,99,_choose.bind(mail.mail_id))
		b.custom_minimum_size = b.size
		framed(b,active)
		var heading_text: String = _copy(mail.title)
		label(b,heading_text,32,8,300,41,21,PAPER,true).add_theme_font_override("font",InkTheme.brush_font())
		if not mail.read:
			label(b,"●",6,15,23,27,16,Color("ff634a"))
		var seconds: float = maxf(0,mail.expire_at-Time.get_unix_time_from_system())
		var expiry: String = tr("F21_EXPIRY") % ceili(seconds/86400) if seconds>86400 else tr("F21_HOURS") % ceili(seconds/3600)
		label(b,expiry,32,50,175,34,16,Color("dab98a"),true)
		if not mail.attachments.is_empty():
			icon(b,"icon_diamond","ui","",176,52,31,31)
			label(b,tr("F21_RECEIVED" if mail.claimed else "F21_ITEMS")+"  ×"+str(mail.attachments.size()),198,50,132,34,16,PAPER)
		if not mail.claimed:
			claim_all.disabled = false
		if mail.read and (mail.claimed or mail.attachments.is_empty()):
			clean.disabled = false
		if active:
			_detail(mail)
	list.set_deferred("scroll_vertical",previous)

func _copy(value: String) -> String:
	if value=="梁山聚义迎新礼":
		return tr("F21_WELCOME")
	if value=="聚义厅":
		return tr("F21_SENDER")
	if value=="好汉远道而来，请收下这份见面礼。":
		return tr("F21_GREETING")
	return tr(value) if net.mode==Network.Mode.MOCK and value.begins_with("F21_") else value

func _detail(mail: Dictionary) -> void:
	brush(details,_copy(mail.title),28,18,749,54,32)
	var stamp: String = Time.get_date_string_from_unix_time(mail.created_at+28800)
	label(details,_copy(mail.sender)+"    ·    "+stamp,40,74,725,34,18,Color("deb983"))
	var region: ScrollContainer = ScrollContainer.new()
	region.position = Vector2(48,116)
	region.size = Vector2(709,194)
	region.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details.add_child(region)
	var body: Label = label(region,_copy(mail.content),0,0,686,1,19,Color("fff0cf"),true)
	body.add_theme_font_size_override("font_size",19)
	body.add_theme_constant_override("line_spacing",2)
	body.clip_text = false
	body.custom_minimum_size.x = 686
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if not mail.attachments.is_empty():
		brush(details,tr("F21_ITEMS"),29,311,146,45,22)
		var area: ScrollContainer = ScrollContainer.new()
		area.position = Vector2(46,356)
		area.size = Vector2(711,126)
		area.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		details.add_child(area)
		var items: HBoxContainer = HBoxContainer.new()
		area.add_child(items)
		for r: Dictionary in mail.attachments:
			var tile: Control = Control.new()
			tile.custom_minimum_size = Vector2(135,107)
			items.add_child(tile)
			reward_icon(tile,r,29,0,76)
			label(tile,reward_text(r),0,74,135,31,16,PAPER)
	remove = button(details,tr("F21_DELETE"),303,490,173,59,action.bind(C.CMD_MAIL_DELETE_REQ,{"mail_id":selected}))
	framed(remove)
	remove.disabled = not mail.claimed and not mail.attachments.is_empty()
	var key: String = "F21_READ" if mail.attachments.is_empty() else "F21_TAKE"
	claim = button(details,tr("F21_RECEIVED" if mail.claimed else key),493,490,260,59,action.bind(C.CMD_MAIL_CLAIM_REQ,{"mail_id":selected}),true)
	claim.disabled = mail.claimed

func after_action(data: Dictionary) -> void:
	if not data.get("rewards",[]).is_empty():
		rewards_popup(tr("TXT_REWARDS"),data.rewards)
