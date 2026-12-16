extends "res://scripts/ui/page.gd"

const C = PB.CmdID
var info: Dictionary = {}
var queries: Dictionary = {}
var pending: Dictionary = {}
var last_action: Dictionary = {}
var last_payload: Dictionary = {}
var first_clear: bool = false
var title: String
var blocked: bool = false

func _language_changed() -> void:
	# A partial response may lack data needed for draw_panel. The final reply rebuilds the page.
	if not busy:
		super._language_changed()

func build() -> void:
	clear_page()
	header(tr("TXT_TOWN_ALT"),go.bind(LOBBY))
	label(page,tr(title),34,92,520,56,29,PAPER,true)
	button(page,tr("TXT_REFRESH"),1114,96,140,49,refresh_panel)
	if blocked:
		label(page,tr("ERR_MODULE_DISABLED"),240,300,800,80,30,PAPER)
		return
	if not queries.is_empty() and info.is_empty():
		label(page,tr("TXT_LOADING"),240,300,800,80,22,PAPER)
		if not busy:
			_query(queries)
		return
	draw_panel()
	if not last_action.is_empty():
		var result: Dictionary = last_action
		last_action = {}
		after_action(result)
	if state.battle_return==scene_file_path and not state.settlement.is_empty():
		var result: Dictionary = state.settlement
		state.settlement = {}
		state.battle_return = ""
		after_battle(result)

func draw_panel() -> void:
	pass

func after_action(data: Dictionary) -> void:
	if data.has("rewards"):
		rewards_popup(tr("TXT_REWARDS"),data.rewards)
	else:
		notice(tr("TXT_UPDATED"))

func after_battle(data: Dictionary) -> void:
	if not data.get("rewards",[]).is_empty():
		rewards_popup(tr("TXT_BATTLE_REWARDS"),data.rewards)

func refresh_panel() -> void:
	if not busy:
		blocked = false
		info.clear()
		_refresh()

func _refresh() -> void:
	pending.clear()
	info.clear()
	super._refresh()

func action(cmd: int, payload: Dictionary = {}) -> void:
	if busy:
		return
	last_payload = payload
	first_clear = cmd==C.CMD_PVE_CHALLENGE_REQ and payload.stage_id==state.player.max_stage_id
	close_modal()
	_query({cmd:payload},true)

func _query(requests: Dictionary, mutation: bool = false) -> void:
	busy = true
	timer.start(15)
	for cmd: int in requests:
		var seq: int = net.request(cmd,requests[cmd])
		if not seq:
			pending.clear()
			busy = false
			timer.stop()
			notice(tr("TXT_CONNECTION_UNAVAILABLE_REFRESH_LATER"))
			return
		pending[seq] = mutation

func _response(cmd: int, seq: int, data: Dictionary) -> void:
	if not pending.has(seq):
		super._response(cmd,seq,data)
		return
	var mutation: bool = pending[seq]
	pending.erase(seq)
	if data.code:
		busy = false
		pending.clear()
		timer.stop()
		if data.code == PB.ErrorCode.ERR_MODULE_DISABLED:
			blocked = true
			build()
		else:
			notice(_message(data.code))
		return
	if mutation:
		last_action = data
	elif cmd not in [C.CMD_PLAYER_INFO_RESP,C.CMD_HERO_LIST_RESP,C.CMD_BAG_LIST_RESP]:
		info[cmd] = data
	if not pending.is_empty():
		return
	busy = false
	timer.stop()
	if mutation:
		var reloads: Dictionary = queries.duplicate()
		reloads[C.CMD_PLAYER_INFO_REQ] = {}
		reloads[C.CMD_HERO_LIST_REQ] = {}
		reloads[C.CMD_BAG_LIST_REQ] = {}
		_query(reloads)
		return
	if last_action.has("report"):
		state.pending_battle = last_action
		state.settlement = last_action.duplicate()
		state.settlement.erase("report")
		state.settlement.request = last_payload
		state.settlement.first_clear = first_clear
		state.battle_return = scene_file_path
		go("res://scenes/battle/battle_25d.tscn")
		return
	build()

func reward_name(r: Dictionary) -> String:
	var id: int = int(r.get("id",0))
	match r.kind:
		"diamond": return tr("UI_DIAMOND")
		"gold": return tr("UI_GOLD")
		"hero": return lang.content(Data.hero(id).get("name",tr("TXT_HERO")))
		"equip": return gear_name(Data.find(Data.EQUIPS.data,id))
		"fragment":
			var spec: Dictionary = Data.find(Data.HEROES.data,id,"fragment_id")
			if spec.is_empty():
				spec = Data.find(Data.EQUIPS.data,id,"fragment_id")
			return lang.content(spec.get("name",tr("TXT_ITEM")))+tr("TXT_SHARDS")
	return tr("TXT_ITEM_ALT")+str(id)

func reward_text(r: Dictionary) -> String:
	return "%s × %d" % [reward_name(r),r.count]

func reward_icon(parent: Control,r: Dictionary,x: int,y: int,side: int,goods_id: int = 0) -> void:
	var id: int = int(r.get("id",0))
	var key: String = r.kind if id==0 else "%s_%d" % [r.kind,id]
	var folder: String = {"hero":"heroes","equip":"equips"}.get(r.kind,"items")
	if r.kind in ["gold","diamond"]:
		key = "icon_"+str(r.kind)
		folder = "ui"
	var preferred: Array[String] = []
	if goods_id:
		preferred.append("shop_goods_%d" % goods_id)
	if id and r.kind in ["equip","fragment"]:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,id,"fragment_id" if r.kind=="fragment" else "id")
		if not spec.is_empty():
			if r.kind=="fragment":
				preferred.append(key)
			gear_icon(parent,spec,x,y,side,preferred)
			return
	if goods_id:
		key = preferred[0]
		folder = "shop"
	icon(parent,key,folder,reward_name(r).left(3),x,y,side,side)

func rewards_popup(caption: String, rows: Array) -> void:
	var p: Panel = dialog(caption,780,454)
	var columns: int = clampi(rows.size(),1,5)
	var width: int = 730/columns
	for i: int in rows.size():
		var x: int = 25+(i%columns)*width
		var y: int = 72+floori(i/5.0)*148
		reward_icon(p,rows[i],x+width/2-40,y,80)
		label(p,reward_name(rows[i]),x,y+80,width,32,15,PAPER)
		label(p,"× %d" % rows[i].count,x,y+109,width,24,16,MINT)
	button(p,tr("TXT_COLLECT"),275,382,230,52,close_modal,true)

func progress(parent: Control,x: int,y: int,w: int,value: int,maximum: int) -> void:
	var bar: ProgressBar = ProgressBar.new()
	bar.position = Vector2(x,y)
	bar.size = Vector2(w,14)
	bar.max_value = maximum
	bar.value = value
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background",box(DARK,JADE))
	bar.add_theme_stylebox_override("fill",box(GOLD,PAPER))
	parent.add_child(bar)

func list_area(parent: Control,x: int,y: int,w: int,h: int) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(x,y)
	scroll.size = Vector2(w,h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	scroll.add_child(rows)
	return rows

func row_panel(parent: VBoxContainer,h: int) -> Panel:
	var row: Panel = panel(parent,0,0,1,h,Color("172b2d"),Color("405453"))
	row.custom_minimum_size.y = h
	return row

func ranking(parent: Control,rows: Array,boss: bool) -> void:
	var list: VBoxContainer = list_area(parent,14,65,int(parent.size.x)-28,int(parent.size.y)-82)
	if rows.is_empty():
		var empty: Label = label(list,tr("TXT_NO_ENTRIES"),0,0,250,50,18,MUTED)
		empty.custom_minimum_size.y = 50
	for item: Dictionary in rows:
		var row: Panel = row_panel(list,52)
		var who: String = tr("TXT_PLAYER_D") % item.uid if boss else (lang.content(item.nickname) if item.uid<0 else item.nickname)
		if item.uid == state.player.uid:
			who = tr("TXT_ME")+state.player.nickname
		label(row,"%02d" % item.rank,4,0,52,52,18,GOLD)
		label(row,who,60,0,parent.size.x-255,52,17,PAPER,true)
		label(row,str(item.damage if boss else item.score),parent.size.x-180,0,120,52,17,MINT)
