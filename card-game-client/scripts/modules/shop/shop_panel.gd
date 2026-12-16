extends "res://scripts/modules/gameplay.gd"

func _init() -> void:
	title = "梁山集市"
	queries = {C.CMD_SHOP_LIST_REQ:{}}

func draw_panel() -> void:
	var rows: VBoxContainer = list_area(page,48,167,1184,520)
	for g: Dictionary in info[C.CMD_SHOP_LIST_RESP].goods:
		var row: Panel = row_panel(rows,120)
		icon(row,"shop_goods_%d" % g.goods_id,"shop",reward_name(g.reward).left(3),22,12,96,96)
		label(row,reward_text(g.reward),150,10,350,100,21,PAPER,true)
		var limit: String = {"daily":"每日","lifetime":"终身"}.get(g.limit_type,"不限购")
		if g.limit_type!="none":
			limit += "限购  %d/%d" % [g.purchased,g.limit]
		label(row,limit,501,10,240,100,17,MUTED)
		label(row,_price(g),727,10,203,100,20,MINT)
		var sold: bool = g.limit_type!="none" and g.purchased>=g.limit
		var b: Button = button(row,"售罄" if sold else "购买",954,32,174,56,_confirm.bind(g),not sold)
		b.disabled = sold

func _price(g: Dictionary) -> String:
	return "%d %s" % [g.price,"钻石" if g.currency=="diamond" else "金币"]

func _confirm(g: Dictionary) -> void:
	var p: Panel = dialog("确认购买",550,310)
	label(p,reward_text(g.reward),20,68,510,60,24,PAPER)
	label(p,"消耗  "+_price(g),20,132,510,48,21,MINT)
	button(p,"确认购买",147,216,256,60,action.bind(C.CMD_SHOP_BUY_REQ,{"goods_id":g.goods_id,"count":1}),true)
