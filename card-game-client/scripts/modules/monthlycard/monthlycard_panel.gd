extends "res://scripts/modules/gameplay.gd"

const Cards = preload("res://assets/configs/monthlycard.json")

func _init() -> void:
	title = "月卡权益"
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
		icon(p,"monthlycard_%d" % id,"monthlycard",["普通","至尊"][i],185,24,146,146)
		label(p,spec.name,0,185,516,50,27,PAPER)
		label(p,"激活 %d 天   ·   立得 %d 钻石" % [spec.days,spec.instant],0,247,516,37,19,MINT)
		label(p,"每日领取 %d 钻石" % spec.daily,0,285,516,40,19,MINT)
		label(p,"剩余 %d 天" % days if days else "未激活",0,344,516,48,20,GOLD)
		button(p,"续期" if days else "激活",34,420,208,60,_confirm.bind(spec),true)
		var take: Button = button(p,"今日已领" if claimed else "每日领取",270,420,208,60,action.bind(C.CMD_MONTHLY_CARD_CLAIM_REQ,{"card_id":id}))
		take.disabled = days==0 or claimed

func _confirm(spec: Dictionary) -> void:
	var p: Panel = dialog("模拟激活",520,260)
	label(p,"%s   +%d 天，无实际扣款" % [spec.name,spec.days],0,74,520,55,19,PAPER)
	button(p,"确认激活",132,164,256,58,action.bind(C.CMD_MONTHLY_CARD_ACTIVATE_REQ,{"card_id":int(spec.id)}),true)

func after_action(data: Dictionary) -> void:
	notice("已到账    ·    钻石余额 %d" % data.diamond)
