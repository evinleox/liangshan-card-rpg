extends "res://scripts/modules/gameplay.gd"

const Cards = preload("res://assets/configs/monthlycard.json")

func _init() -> void:
	title = "TXT_MONTHLY_BENEFITS"
	queries = {C.CMD_MONTHLY_CARD_INFO_REQ:{}}

func draw_panel() -> void:
	var cards: Array = info[C.CMD_MONTHLY_CARD_INFO_RESP].cards
	for i: int in Cards.data.size():
		var spec: Dictionary = Cards.data[i]
		var id: int = int(spec.id)
		var card: Dictionary = Data.find(cards,id,"card_id")
		var days: int = maxi(0,ceili((card.get("expire_at",0)-Time.get_unix_time_from_system())/86400.0))
		var claimed: bool = card.get("claimed_today",false)
		var p: Panel = panel(page,104+555*i,162,516,515)
		icon(p,"monthlycard_%d" % id,"monthlycard",[tr("TXT_STANDARD"),tr("TXT_DELUXE")][i],185,24,146,146)
		label(p,lang.content(spec.name),0,185,516,50,27,PAPER)
		label(p,tr("TXT_ACTIVATE_D_DAYS_GET_D_DIAMONDS") % [spec.days,spec.instant],0,247,516,37,19,MINT)
		icon(p,"icon_diamond","ui",tr("UI_DIAMOND"),96,286,48,48)
		label(p,tr("TXT_CLAIM_D_DIAMONDS_DAILY") % spec.daily,144,288,258,44,19,MINT)
		label(p,tr("TXT_D_DAYS_LEFT") % days if days else tr("TXT_INACTIVE"),0,344,516,48,20,GOLD)
		button(p,tr("TXT_RENEW") if days else tr("UI_ACTIVATE"),34,420,208,60,_confirm.bind(spec),true)
		var take: Button = button(p,tr("TXT_CLAIMED_TODAY") if claimed else tr("TXT_DAILY_CLAIM"),270,420,208,60,action.bind(C.CMD_MONTHLY_CARD_CLAIM_REQ,{"card_id":id}))
		take.disabled = days==0 or claimed

func _confirm(spec: Dictionary) -> void:
	var p: Panel = dialog(tr("TXT_SIMULATE_ACTIVATION"),520,260)
	label(p,tr("TXT_S_D_DAYS_NO_CHARGE") % [lang.content(spec.name),spec.days],0,74,520,55,19,PAPER)
	button(p,tr("TXT_ACTIVATE"),132,164,256,58,action.bind(C.CMD_MONTHLY_CARD_ACTIVATE_REQ,{"card_id":int(spec.id)}),true)

func after_action(data: Dictionary) -> void:
	notice(tr("TXT_DIAMOND_BALANCE_D") % data.diamond)
