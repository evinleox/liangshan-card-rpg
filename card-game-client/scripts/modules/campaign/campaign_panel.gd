extends "res://scripts/modules/gameplay.gd"

const Stages = preload("res://assets/configs/stages.json")

func _init() -> void:
	title = "第一章  ·  水泊聚义"

func draw_panel() -> void:
	var highest: int = state.player.max_stage_id
	label(page,"首通进度   %d / 5" % clampi(highest-1,0,5),768,95,300,52,21,MINT)
	for stage: Dictionary in Stages.data:
		var id: int = int(stage.id)
		var locked: bool = id>highest
		var done: bool = id<highest
		var p: Panel = panel(page,22+(id-1)*249,179+(id%2)*34,238,424)
		label(p,"1 - %d" % id,0,10,238,47,25,GOLD)
		label(p,stage.name,0,56,238,48,22,PAPER)
		label(p,"已通关" if done else ("尚未解锁" if locked else "当前关卡"),0,108,238,38,18,MINT)
		label(p,"日常掉落" if done else "首次通关",0,167,238,35,17,MUTED)
		var drops: Array = stage.normal_rewards if done else stage.first_rewards
		for i: int in drops.size():
			reward_icon(p,drops[i],12,210+i*55,46)
			label(p,reward_text(drops[i]),67,210+i*55,168,46,15,PAPER,true)
		var b: Button = button(p,"未解锁" if locked else ("再次挑战" if done else "挑战"),18,345,202,57,_challenge.bind(id),id==highest,18,not locked)
		b.disabled = locked
		if locked:
			p.modulate = Color("aaaaaa")

func _challenge(id: int) -> void:
	if not busy:
		action(C.CMD_PVE_CHALLENGE_REQ,{"stage_id":id})

func after_battle(data: Dictionary) -> void:
	if data.rewards.is_empty():
		return
	var debut: bool = data.first_clear
	rewards_popup("首通贺礼 · 好汉与神兵" if debut and data.request.stage_id<5 else ("首通贺礼" if debut else "通关奖励"),data.rewards)
