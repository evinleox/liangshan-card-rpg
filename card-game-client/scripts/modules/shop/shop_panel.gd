extends "res://scripts/modules/gameplay.gd"

func _init() -> void:
	title = "TXT_LIANGSHAN_MARKET"
	queries = {C.CMD_SHOP_LIST_REQ:{}}

func draw_panel() -> void:
	var rows: VBoxContainer = list_area(page,48,167,1184,520)
	for g: Dictionary in info[C.CMD_SHOP_LIST_RESP].goods:
		var row: Panel = row_panel(rows,120)
		reward_icon(row,g.reward,22,12,96,g.goods_id)
		label(row,reward_text(g.reward),150,10,350,100,21,PAPER,true)
		var limit: String = {"daily":tr("TXT_DAILY"),"lifetime":tr("TXT_LIFETIME")}.get(g.limit_type,tr("TXT_UNLIMITED"))
		if g.limit_type!="none":
			limit += tr("TXT_LIMIT_D_OF_D") % [g.purchased,g.limit]
		label(row,limit,501,10,240,100,17,MUTED)
		icon(row,"icon_"+str(g.currency),"ui","",741,36,48,48)
		label(row,str(g.price),796,10,129,100,20,MINT,true)
		var sold: bool = g.limit_type!="none" and g.purchased>=g.limit
		var b: Button = button(row,tr("TXT_SOLD_OUT") if sold else tr("UI_BUY"),954,32,174,56,_confirm.bind(g),not sold)
		b.disabled = sold

func _price(g: Dictionary) -> String:
	return "%d %s" % [g.price,tr("UI_DIAMOND") if g.currency=="diamond" else tr("UI_GOLD")]

func _confirm(g: Dictionary) -> void:
	var p: Panel = dialog(tr("TXT_CONFIRM_PURCHASE"),550,310)
	reward_icon(p,g.reward,48,78,96,g.goods_id)
	label(p,reward_text(g.reward),146,68,370,60,24,PAPER)
	label(p,tr("TXT_COST")+_price(g),146,132,370,48,21,MINT)
	button(p,tr("TXT_CONFIRM_PURCHASE"),147,216,256,60,action.bind(C.CMD_SHOP_BUY_REQ,{"goods_id":g.goods_id,"count":1}),true)
