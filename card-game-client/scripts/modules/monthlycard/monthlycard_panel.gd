extends "res://scripts/modules/gameplay.gd"

const Cards = preload("res://assets/configs/monthlycard.json")

func _init() -> void:
	title = "TXT_MONTHLY_BENEFITS"
	queries = {C.CMD_MONTHLY_CARD_INFO_REQ:{}}

func _card_name(id: int) -> String:
	return tr("F17_MONTH" if id==1 else "F17_VIP")

func draw_panel() -> void:
	var cards: Array = info[C.CMD_MONTHLY_CARD_INFO_RESP].cards
	for i: int in Cards.data.size():
		var spec: Dictionary = Cards.data[i]
		var id: int = int(spec.id)
		var card: Dictionary = Data.find(cards,id,"card_id")
		var days: int = maxi(0,ceili((card.get("expire_at",0)-Time.get_unix_time_from_system())/86400.0))
		var claimed: bool = card.get("claimed_today",false)
		var p: Panel = card(page,101+559*i,122,519,560,i==1)
		brush(p,_card_name(id),31,20,457,61,38)
		pulse(haze(p,Rect2(100,58,319,225),Color("e8ae4599")),0.56,1,1.7)
		var emblem: Icon = Icon.new()
		emblem.position = Vector2(172,83)
		emblem.size = Vector2(175,175)
		p.add_child(emblem)
		var key: String = "monthlycard_%d" % id
		emblem.choices[key] = "res://assets/art/monthlycard/%s.png" % key
		var fallback: String = "icon_diamond" if i==0 else "icon_pass_token"
		emblem.bind(fallback,"res://assets/art/ui/%s.png" % fallback,_card_name(id))
		label(p,tr("TXT_ACTIVATE_D_DAYS_GET_D_DIAMONDS") % [spec.days,spec.instant],28,262,463,47,22,PAPER)
		strip(p,tr("TXT_CLAIM_D_DIAMONDS_DAILY") % spec.daily,82,316,355,54,21)
		plate_days(p,days)
		button(p,tr("TXT_RENEW") if days else tr("UI_ACTIVATE"),37,463,211,64,_confirm.bind(spec),true,24,i==1)
		var take: Button = button(p,tr("TXT_CLAIMED_TODAY") if claimed else tr("F17_CLAIM"),271,463,211,64,action.bind(C.CMD_MONTHLY_CARD_CLAIM_REQ,{"card_id":id}),true,24)
		take.disabled = days==0 or claimed

func plate_days(parent: Control,days: int) -> void:
	plaque(parent,tr("TXT_D_DAYS_LEFT") % days if days else tr("TXT_INACTIVE"),108,378,303,73,23)

func _confirm(spec: Dictionary) -> void:
	var p: Panel = dialog(tr("TXT_SIMULATE_ACTIVATION"),520,260)
	label(p,tr("TXT_S_D_DAYS_NO_CHARGE") % [_card_name(int(spec.id)),spec.days],0,74,520,55,19,PAPER)
	button(p,tr("TXT_ACTIVATE"),132,164,256,58,action.bind(C.CMD_MONTHLY_CARD_ACTIVATE_REQ,{"card_id":int(spec.id)}),true)

func after_action(data: Dictionary) -> void:
	notice(tr("TXT_DIAMOND_BALANCE_D") % data.diamond)
