extends "res://scripts/ui/jade_page.gd"

const InkTheme = preload("res://scripts/ui/ink_theme.gd")
const Art = preload("res://scripts/battle/battle_art.gd")
const Focus = preload("res://scripts/shaders/hero_stage_bg.gdshader")
const C = PB.CmdID
var info: Dictionary = {}
var queries: Dictionary = {}
var pending: Dictionary = {}
var last_action: Dictionary = {}
var last_payload: Dictionary = {}
var first_clear: bool = false
var title: String
var blocked: bool = false

var backdrop: TextureRect
var background_key: String
var heading: Label

func _background() -> Control:
	background_key = "ui_"+scene_file_path.get_base_dir().get_file()
	backdrop = TextureRect.new()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var focus: ShaderMaterial = ShaderMaterial.new()
	focus.shader = Focus
	focus.set_shader_parameter("softness",1.55 if background_key=="ui_campaign" else 2.1)
	backdrop.material = focus
	get_node("/root/AssetManager").asset_updated.connect(_art_changed)
	_art_changed(background_key)
	return backdrop

func _art_changed(key: String) -> void:
	if key==background_key:
		var scene: String = "bg_login"
		if key in ["ui_crossboss","ui_arena"]:
			scene = "battle_arena_stage_25d"
		elif key in ["ui_shop","ui_battlepass"]:
			scene = "town_panorama_25d"
		backdrop.texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/env/%s.jpg" % scene)

func card(parent: Control,x: int,y: int,w: int,h: int,red: bool = false) -> Panel:
	var box_node: Panel = Panel.new()
	box_node.position = Vector2(x,y)
	box_node.size = Vector2(w,h)
	box_node.add_theme_stylebox_override("panel",painted_box("ui_card_crimson" if red else "ui_card_ink",mini(85,w/2-1),mini(55,h/2-1)))
	parent.add_child(box_node)
	return box_node

func brush(parent: Control,caption: String,x: int,y: int,w: int,h: int,px: int = 28,tint: Color = PAPER) -> Label:
	var node: Label = label(parent,caption,x,y,w,h,px,tint)
	node.add_theme_font_override("font",InkTheme.brush_font())
	node.add_theme_constant_override("outline_size",4)
	node.add_theme_color_override("font_outline_color",Color("160e09"))
	return node

func strip(parent: Control,caption: String,x: int,y: int,w: int,h: int,px: int = 18) -> Label:
	var node: Label = label(parent,caption,x,y,w,h,_fit(caption,w-55,px),PAPER)
	node.add_theme_stylebox_override("normal",painted_box("ui_bar_scroll",32,mini(16,h/2)))
	return node

func plaque(parent: Control,caption: String,x: int,y: int,w: int,h: int,px: int) -> Label:
	var art: TextureRect = TextureRect.new()
	art.texture = Art.frame(get_node("/root/AssetManager"),"battle_round_banner")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.position = Vector2(x,y)
	art.size = Vector2(w,h)
	parent.add_child(art)
	return brush(art,caption,w/6,0,w*2/3,h,px)

func button(parent: Control,caption: String,x: float,y: float,w: float,h: float,action_fn: Callable,primary: bool = false,px: int = 18,battle: bool = false) -> Button:
	var b: Button = super(parent,caption,x,y,w,h,action_fn,primary,px,battle)
	b.add_theme_font_override("font",InkTheme.brush_font())
	b.add_theme_font_size_override("font_size",_fit(caption,maxf(w-34,30),maxi(px,22)))
	b.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	return b

func dialog(caption: String,w: int,h: int,dismiss: Callable = Callable()) -> Panel:
	close_modal()
	var veil: ColorRect = ColorRect.new()
	veil.color = Color("03080bbf")
	modal = veil
	overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p: Panel = Panel.new()
	p.size = Vector2(w,h)
	veil.add_child(p)
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	brush(p,caption,69,13,w-138,54,31)
	button(p,"×",w-69,16,49,49,dismiss if dismiss.is_valid() else close_modal)
	return p

func notice(message: String) -> void:
	super(message)
	toast.add_theme_stylebox_override("normal",painted_box("ui_bar_scroll",35,16))
	toast.add_theme_font_size_override("font_size",_fit(message,342,18))

var exchange_balance: Label

func _exchange(kind: String,x: int,y: int) -> void:
	var bar: Label = strip(page,"",x,y,250,54)
	bar.name = "Exchange"
	haze(bar,Rect2(8,0,230,54),Color("ffce6438"))
	var emblem: Icon = icon(bar,"icon_"+kind,"ui",tr("UI_"+kind.to_upper()),39,-1,56,56)
	emblem.self_modulate = Color(1.45,1.45,1.45)
	exchange_balance = label(bar,tr("UI_"+kind.to_upper())+"  "+str(state.balance(kind)),96,0,118,54,19,Color("ffdf88"))

func _top() -> void:
	var special: bool = background_key in ["ui_arena","ui_crossboss"]
	framed(button(page,tr("TXT_TOWN_ALT"),23,21,124 if special else 150,54,go.bind(LOBBY)))
	heading = plaque(page,tr(title),504 if special else 426,0,353 if special else 428,98,35)
	for i: int in 2:
		var currency: String = "diamond" if i else "gold"
		var x: int = (156+i*173) if special else (911 if i else 197)
		strip(page,"",x,25,172,46)
		icon(page,"icon_"+currency,"ui","",x+22,27,43,43)
		label(page,str(state.player[currency]),x+57,25,92,46,18,Color("ffe19b") if i else PAPER)
	framed(button(page,tr("TXT_REFRESH"),1127 if special else 1107,21,130 if special else 150,54,refresh_panel))
	if special:
		_exchange("arena_coin" if background_key=="ui_arena" else "boss_coin",868,21)

func _language_changed() -> void:
	# A partial response may lack data needed for draw_panel. The final reply rebuilds the page.
	if not busy:
		super._language_changed()

func build() -> void:
	clear_page()
	_top()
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
		"pass_exp": return tr("F21_EXP")
		"diamond": return tr("UI_DIAMOND")
		"gold": return tr("UI_GOLD")
		"arena_coin": return tr("UI_ARENA_COIN")
		"boss_coin": return tr("UI_BOSS_COIN")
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
	if r.kind=="pass_exp":
		key = "icon_mod_battlepass"
		folder = "ui"
	elif r.kind in State.CURRENCIES:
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
	var frame: Panel = Panel.new()
	frame.theme_type_variation = "SlotFrame"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = Vector2(x,y)
	frame.size = Vector2.ONE*side
	parent.add_child(frame)
	var item: Icon = Icon.new()
	item.position = Vector2.ONE*side*0.1
	item.size = Vector2.ONE*side*0.8
	frame.add_child(item)
	if goods_id:
		item.choices[preferred[0]] = "res://assets/art/shop/%s.png" % preferred[0]
	if r.kind=="fragment":
		var hero: Dictionary = Data.find(Data.HEROES.data,id,"fragment_id")
		if not hero.is_empty():
			item.choices[key] = "res://assets/art/items/%s.png" % key
			key = "hero_%d" % hero.id
			folder = "heroes"
	item.bind(key,"res://assets/art/%s/%s.png" % [folder,key],str(id) if id else reward_name(r))
	item.caption.add_theme_font_size_override("font_size",_fit(item.caption.text,item.size.x-4,18))

func rewards_popup(caption: String,rows: Array) -> void:
	var p: Panel = dialog(caption,980,566)
	var columns: int = clampi(rows.size(),1,5)
	var start: int = (980-180*columns)/2
	var tiles: Control = p
	if rows.size()>10:
		var scroll: ScrollContainer = ScrollContainer.new()
		scroll.position = Vector2(0,75)
		scroll.size = Vector2(980,383)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		p.add_child(scroll)
		tiles = Control.new()
		tiles.custom_minimum_size = Vector2(950,ceili(rows.size()/5.0)*190)
		scroll.add_child(tiles)
	for i: int in rows.size():
		var x: int = start+(i%columns)*180
		var y: int = (167 if rows.size()<=5 else 75)+floori(i/5.0)*190
		var tile: Panel = card(tiles,x+5,y if tiles==p else y-75,170,180)
		reward_icon(tile,rows[i],36,12,98)
		brush(tile,reward_name(rows[i]),9,110,152,36,22)
		label(tile,"× %d" % rows[i].count,12,144,146,27,17,PAPER)
		tile.pivot_offset = tile.size/2
		tile.scale = Vector2.ONE*0.78
		tile.modulate.a = 0
		var shine: TextureRect = haze(tile,Rect2(-12,-12,194,204),Color("ffd472c9"))
		var reveal: Tween = tile.create_tween()
		reveal.tween_interval(mini(i,9)*0.065)
		reveal.tween_property(tile,"modulate:a",1.0,0.17)
		reveal.parallel().tween_property(tile,"scale",Vector2.ONE,0.29).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		reveal.parallel().tween_property(shine,"modulate:a",0,0.5)
	button(p,tr("TXT_COLLECT"),357,476,266,62,close_modal,true,25)

func progress(parent: Control,x: int,y: int,w: int,held: int,need: int) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.position = Vector2(x,y)
	bar.show_percentage = false
	bar.add_theme_font_size_override("font_size",1)
	bar.max_value = maxi(1,need)
	bar.value = held
	bar.add_theme_stylebox_override("background",painted_box("ui_bar_scroll",30,7))
	var fill: StyleBoxTexture = painted_box("ui_bar_scroll",1,1,Color(1.45,1.25,1.0))
	var dim: Vector2 = fill.texture.get_size()
	fill.region_rect = Rect2(dim*Vector2(0.36,0.035),dim*Vector2(0.28,0.065))
	for side: int in [SIDE_TOP,SIDE_BOTTOM]:
		fill.set_expand_margin(side,-4)
	bar.add_theme_stylebox_override("fill",fill)
	parent.add_child(bar)
	bar.size = Vector2(w,15)
	return bar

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

func row_panel(parent: VBoxContainer,h: int,red: bool = false) -> Panel:
	var row: Panel = card(parent,0,0,220,h,red)
	row.custom_minimum_size.y = h
	return row

func ranking(parent: Control,rows: Array,boss: bool) -> void:
	var width: int = int(parent.size.x)
	brush(parent,tr("TXT_WEEKLY_DAMAGE_TOP_50" if boss else "TXT_TOP_50_BY_SCORE"),26,12,width-52,52,26)
	var list: VBoxContainer = list_area(parent,21,78,width-42,int(parent.size.y)-104)
	var medals: Array[Color] = [Color("ffcf66"),Color("cfe6fb"),Color("e69c68")]
	if rows.is_empty():
		var empty: Label = label(list,tr("TXT_NO_ENTRIES"),0,0,250,50,18,MUTED)
		empty.custom_minimum_size.y = 50
	for item: Dictionary in rows.slice(0,50):
		var mine: bool = item.uid==state.player.uid
		var row: Panel = row_panel(list,73,mine)
		var who: String = tr("TXT_PLAYER_D") % item.uid if boss else (lang.content(item.nickname) if item.uid<0 else item.nickname)
		if mine:
			who = tr("TXT_ME")+state.player.nickname
		var rank: int = item.rank
		if rank>=1 and rank<=3:
			var tint: Color = medals[rank-1]
			haze(row,Rect2(-36,0,width-100,73),Color(tint,0.26))
			var medal: TextureRect = TextureRect.new()
			medal.texture = Art.frame(get_node("/root/AssetManager"),"battle_ctrl_btn")
			medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			medal.position = Vector2(19,10)
			medal.size = Vector2(53,53)
			medal.self_modulate = tint
			row.add_child(medal)
			label(medal,str(rank),0,0,53,53,23,tint)
		else:
			label(row,"%02d" % rank,19,0,53,73,19,GOLD)
		label(row,who,87,0,width-294,73,18,PAPER,true)
		label(row,str(item.damage if boss else item.score),width-201,0,114,73,20,MINT)
