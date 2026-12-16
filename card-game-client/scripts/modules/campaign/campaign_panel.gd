extends "res://scripts/modules/gameplay.gd"

const Stages = preload("res://assets/configs/stages.json")

func _init() -> void:
	title = "TXT_CHAPTER_1_THE_GATHERING"

func draw_panel() -> void:
	var highest: int = state.player.max_stage_id
	label(page,tr("TXT_CLEARED_D_OF_5") % clampi(highest-1,0,5),768,95,300,52,21,MINT)
	for stage: Dictionary in Stages.data:
		var id: int = int(stage.id)
		var locked: bool = id>highest
		var done: bool = id<highest
		var p: Panel = panel(page,22+(id-1)*249,179+(id%2)*34,238,424)
		label(p,"1 - %d" % id,0,10,238,47,25,GOLD)
		label(p,tr("STAGE_%d_NAME" % id).split(" ",true,1)[-1],0,56,238,48,22,PAPER)
		label(p,tr("TXT_CLEARED") if done else (tr("TXT_LOCKED_ALT") if locked else tr("TXT_CURRENT_STAGE")),0,108,238,38,18,MINT)
		label(p,tr("TXT_REPEAT_DROPS") if done else tr("TXT_FIRST_CLEAR"),0,167,238,35,17,MUTED)
		var drops: Array = stage.normal_rewards if done else stage.first_rewards
		for i: int in drops.size():
			reward_icon(p,drops[i],12,210+i*55,46)
			label(p,reward_text(drops[i]),67,210+i*55,168,46,15,PAPER,true)
		var b: Button = button(p,tr("TXT_LOCKED") if locked else (tr("TXT_RETRY") if done else tr("UI_CHALLENGE")),18,345,202,57,_challenge.bind(id),id==highest,18,not locked)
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
	rewards_popup(tr("TXT_FIRST_CLEAR_HEROES_WEAPONS") if debut and data.request.stage_id<5 else (tr("TXT_FIRST_CLEAR_BONUS") if debut else tr("TXT_STAGE_REWARDS")),data.rewards)
