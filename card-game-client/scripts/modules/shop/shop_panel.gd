extends "res://scripts/modules/gameplay.gd"

const TABS: Array[String] = ["general","arena","crossboss"]
var selected: String = "general"
var tabs: Array[Button] = []
var shelf: GridContainer

func _init() -> void:
	title = "F17_SHOP"
	queries = {C.CMD_SHOP_LIST_REQ:{}}

func _select(tab: String) -> void:
	if not busy and tab in TABS and tab!=selected:
		selected = tab
		build()

func draw_panel() -> void:
	tabs.clear()
	for i: int in TABS.size():
		var key: String = TABS[i]
		var tab: Button = button(page,tr("SHOP_"+key.to_upper()),312+i*222,104,210,56,_select.bind(key),false,24)
		framed(tab,key==selected,12)
		tabs.append(tab)
	if selected!="general":
		_exchange("arena_coin" if selected=="arena" else "boss_coin",978,105)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(49,178)
	scroll.size = Vector2(1200,524)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	shelf = GridContainer.new()
	shelf.columns = 3
	shelf.add_theme_constant_override("h_separation",18)
	shelf.add_theme_constant_override("v_separation",19)
	scroll.add_child(shelf)
	for g: Dictionary in info[C.CMD_SHOP_LIST_RESP].goods:
		if g.tab!=selected and not (g.tab.is_empty() and selected=="general"):
			continue
		var tile: Panel = card(shelf,0,0,380,248)
		tile.custom_minimum_size = Vector2(380,248)
		brush(tile,reward_text(g.reward),23,12,334,51,26)
		reward_icon(tile,g.reward,31,75,148,g.goods_id)
		var limit: String = {"daily":tr("TXT_DAILY"),"lifetime":tr("TXT_LIFETIME")}.get(g.limit_type,tr("TXT_UNLIMITED"))
		if g.limit_type!="none":
			limit += tr("TXT_LIMIT_D_OF_D") % [g.purchased,g.limit]
		var badge: Label = label(tile,limit,189,70,164,30,_fit(limit,156,16),Color("e8c47a") if g.limit_type!="none" else MUTED)
		badge.add_theme_constant_override("outline_size",2)
		var coin: Icon = icon(tile,"icon_"+str(g.currency),"ui","",208,112,42,42)
		coin.self_modulate = Color(1.22,1.22,1.22)
		var price_lbl: Label = label(tile,str(g.price),254,110,88,46,24,Color("ffe7a8"),true)
		price_lbl.add_theme_constant_override("outline_size",3)
		var sold: bool = g.limit_type!="none" and g.purchased>=g.limit
		var b: Button = button(tile,tr("TXT_SOLD_OUT") if sold else tr("UI_BUY"),189,168,164,56,_confirm.bind(g),true,24)
		b.disabled = sold
		if sold:
			framed(b,false,12)
			var gray: ShaderMaterial = ShaderMaterial.new()
			gray.shader = preload("res://scripts/shaders/battle_portrait.gdshader")
			gray.set_shader_parameter("fallen",true)
			b.material = gray
			b.add_theme_color_override("font_disabled_color",Color.WHITE)

	if shelf.get_child_count()==0:
		label(page,tr("TXT_NO_ENTRIES"),365,348,550,64,23,PAPER)

func _price(g: Dictionary) -> String:
	return "%d %s" % [g.price,tr("UI_"+str(g.currency).to_upper())]

func _confirm(g: Dictionary) -> void:
	var p: Panel = dialog(tr("TXT_CONFIRM_PURCHASE"),550,310)
	reward_icon(p,g.reward,48,78,96,g.goods_id)
	brush(p,reward_text(g.reward),146,68,370,60,24,PAPER)
	label(p,tr("TXT_COST")+_price(g),146,132,370,48,21,MINT)
	button(p,tr("TXT_CONFIRM_PURCHASE"),147,216,256,60,action.bind(C.CMD_SHOP_BUY_REQ,{"goods_id":g.goods_id,"count":1}),true)
