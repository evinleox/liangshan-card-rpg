extends Control

signal toggled(expanded: bool)

const Host = preload("res://scripts/ui/jade_page.gd")
const Fonts = preload("res://scripts/ui/ink_theme.gd")
const Gate = preload("res://scripts/lobby/feature_gate.gd")
const C = Host.Cmd
var ui: Host
var drawer: Panel
var preview: Button
var lines: Array[Label] = []
var tabs: Array[Button] = []
var scroll: ScrollContainer
var rows: VBoxContainer
var edit: LineEdit
var send_button: Button
var selected: int = 0
var send_seq: int = 0
var replay_seq: int = 0

func setup(host: Host) -> void:
	ui = host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview = ui.button(self,"",14,size.y-110,406,99,open)
	preview.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT,Control.PRESET_MODE_KEEP_SIZE)
	preview.position = Vector2(14,size.y-110)
	ui.framed(preview)
	for i: int in 2:
		lines.append(ui.label(preview,"",18,9+i*39,370,40,17,ui.PAPER,true))
	drawer = Panel.new()
	drawer.size = Vector2(542,690)
	drawer.position = Vector2(13,15)
	drawer.add_theme_stylebox_override("panel",ui.painted_box("ui_silk_card",24,20,Color(1.04,0.99,0.93,1)))
	add_child(drawer)
	var lining: ColorRect = ColorRect.new()
	lining.color = Color("241a14e3")
	lining.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawer.add_child(lining)
	lining.position = Vector2(5,5)
	lining.size = drawer.size-Vector2(10,10)
	var title: Label = ui.label(drawer,tr("F21_CHAT"),26,13,370,57,33,ui.PAPER,true)
	title.add_theme_font_override("font",Fonts.brush_font())
	_button("×",460,17,57,close)
	for i: int in 3:
		tabs.append(_button(tr(["F21_WORLD","F21_SYSTEM","F21_REPORTS"][i]),23+i*168,78,158,_filter.bind(i)))
	scroll = ScrollContainer.new()
	scroll.position = Vector2(24,141)
	scroll.size = Vector2(494,450)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	drawer.add_child(scroll)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation",10)
	scroll.add_child(rows)
	edit = LineEdit.new()
	edit.position = Vector2(23,614)
	edit.size = Vector2(365,53)
	edit.max_length = 120
	edit.placeholder_text = tr("F21_INPUT")
	edit.add_theme_font_override("font",Fonts.body_font())
	for mode: String in ["normal","focus","read_only"]:
		var field: StyleBoxTexture = ui.painted_box("ui_silk_card",18,14)
		field.content_margin_left = 14
		field.content_margin_right = 14
		edit.add_theme_stylebox_override(mode,field)
	edit.add_theme_color_override("font_color",ui.PAPER)
	drawer.add_child(edit)
	edit.text_submitted.connect(_send)
	send_button = _button(tr("F21_SEND"),397,614,120,_submit)
	ui.net.response.connect(_response)
	close()
	refresh()

func _button(caption: String,x: int,y: int,w: int,action: Callable) -> Button:
	var b: Button = ui.button(drawer,caption,x,y,w,52,action,true,21)
	b.add_theme_font_override("font",Fonts.brush_font())
	return b

func _allowed() -> bool:
	return Gate.allow(ui.state.modules,"chat",get_node("/root/UIManager"))

func open() -> void:
	if not _allowed():
		return
	preview.hide()
	drawer.show()
	toggled.emit(true)
	drawer.position.x = -drawer.size.x
	drawer.create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT).tween_property(drawer,"position:x",13.0,0.26)
	_filter(0)
	ui.net.request(C.CMD_CHAT_HISTORY_REQ,{"limit":50})

func close() -> void:
	edit.release_focus()
	drawer.hide()
	toggled.emit(false)
	preview.show()

func _filter(index: int) -> void:
	selected = index
	for i: int in tabs.size():
		ui.framed(tabs[i],i==selected,12 if i==selected else 18)
		tabs[i].modulate = Color.WHITE if i==selected else Color("c4b49c")
	refresh()

func _copy(row: Dictionary,field: String) -> String:
	var value: String = row[field]
	if ui.net.mode==Host.Network.Mode.MOCK and row.sender_uid<=0 and (value.begins_with("F21_") or value.begins_with("HERO_")):
		return tr(value)
	return value

func _summary(value: String) -> String:
	if ui.net.mode==Host.Network.Mode.MOCK:
		var parts: PackedStringArray = value.split("|",false,1)
		return tr(parts[0]) % tr(parts[1]) if parts.size()==2 else value
	var labels: Dictionary = {"天罡演武塔":"CITY_TOWER","演武塔":"CITY_TOWER","主线":"CITY_CAMPAIGN","演武":"CITY_ARENA","跨服讨伐":"CITY_CROSS_BOSS"}
	var outcomes: Dictionary = {"获胜":"UI_VICTORY","败北":"UI_DEFEAT","超时":"F21_TIMEOUT"}
	var fields: PackedStringArray = value.split(" · ")
	if fields.size()==3 and labels.has(fields[0]) and outcomes.has(fields[1]):
		return tr(labels[fields[0]])+" · "+tr(outcomes[fields[1]])+" · "+tr("F21_ROUNDS") % int(fields[2])
	return value

func refresh() -> void:
	var recent: Array = []
	for item: Dictionary in ui.state.messages:
		if item.channel=="world":
			recent.append(item)
	for i: int in 2:
		var idx: int = recent.size()-2+i
		var caption: String = tr("F21_CHAT")+"  ▸" if i==0 else tr("F21_SILENT")
		if idx>=0:
			var row: Dictionary = recent[idx]
			caption = _copy(row,"sender_name")+"   "+(_copy(row,"content") if row.replay_id=="" else tr("F21_WATCH")+"  "+_summary(row.replay_summary))
		lines[i].text = caption.replace("\n"," ")
		lines[i].text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not drawer.visible:
		return
	for child: Node in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	for row: Dictionary in ui.state.messages:
		if (selected==0 and row.channel=="world") or (selected==1 and row.channel=="system") or (selected==2 and row.replay_id!=""):
			_row(row)
	if not rows.get_child_count():
		ui.label(rows,tr("F21_SILENT"),0,0,470,64,19,ui.PAPER).custom_minimum_size = Vector2(470,64)
	_show_latest.call_deferred()

func _show_latest() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if is_inside_tree() and drawer.visible:
		scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)

func _row(row: Dictionary) -> void:
	var item: Control = Control.new()
	rows.add_child(item)
	var system: bool = row.channel=="system"
	var avatar: String = "avatar_%d" % row.sender_avatar
	if system or row.sender_avatar<1001 or row.sender_avatar>1010:
		ui.icon(item,"icon_mod_mail" if system else "icon_mod_hero","ui","",3,5,54,54)
	else:
		ui.icon(item,avatar,"avatars","",3,5,54,54)
	var nick: String = tr("F21_SYSTEM") if system else _copy(row,"sender_name")
	ui.label(item,nick,73,0,314,30,18,Color("ffcc7e"),true).add_theme_font_override("font",Fonts.brush_font())
	ui.label(item,Time.get_time_string_from_unix_time(row.sent_at+28800).left(5),390,0,77,30,14,Color("cfb490"))
	var y: float = 33
	if row.content!="":
		var body: Label = ui.label(item,_copy(row,"content"),73,y,394,1,17,Color("fff1db"),true)
		body.add_theme_font_size_override("font_size",17)
		body.clip_text = false
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.size = Vector2(394,1)
		y += body.get_line_count()*body.get_line_height()+10
	if row.replay_id!="":
		var link: Button = ui.button(item,"",70,y,398,65,watch.bind(row.replay_id))
		link.name = "Watch"
		ui.framed(link,true)
		var description: Label = ui.label(link,_summary(row.replay_summary),9,6,263,53,16,ui.PAPER)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ui.label(link,tr("F21_WATCH"),274,6,112,53,17,Color("ffcf75"))
		y += 71
	item.custom_minimum_size = Vector2(473,maxf(72,y))

func _submit() -> void:
	_send(edit.text)

func _send(value: String) -> void:
	if send_seq or value.strip_edges().is_empty() or not _allowed():
		return
	send_seq = ui.net.request(C.CMD_CHAT_SEND_REQ,{"content":value.strip_edges()})
	send_button.disabled = send_seq!=0
	if send_seq:
		edit.editable = false

func watch(key: String) -> void:
	if not replay_seq and not ui.busy and _allowed():
		replay_seq = ui.net.request(C.CMD_REPLAY_GET_REQ,{"replay_id":key})

func _response(cmd: int,seq: int,data: Dictionary) -> void:
	if seq==send_seq and cmd==C.CMD_CHAT_SEND_RESP:
		send_seq = 0
		edit.editable = true
		send_button.disabled = false
		if not data.code:
			edit.clear()
			_filter(0)
	elif seq==replay_seq and cmd==C.CMD_REPLAY_GET_RESP:
		replay_seq = 0
		if not data.code and data.get("report",{}).has("rounds"):
			ui.state.pending_battle = {"report":data.report,"view_only":true,"summary":data.summary}
			ui.go("res://scenes/battle/battle_25d.tscn")
	else:
		return
	if data.code:
		ui.notice(ui._message(data.code))
