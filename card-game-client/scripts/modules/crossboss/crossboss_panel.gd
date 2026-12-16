extends "res://scripts/modules/gameplay.gd"

var clock_label: Label
var end_at: int
var last_second: int = -1

func _init() -> void:
	title = "跨服讨伐"
	queries = {C.CMD_CROSS_BOSS_INFO_REQ:{},C.CMD_CROSS_BOSS_RANK_REQ:{"limit":50}}

func draw_panel() -> void:
	var detail: Dictionary = info[C.CMD_CROSS_BOSS_INFO_RESP]
	var board: Dictionary = info[C.CMD_CROSS_BOSS_RANK_RESP]
	if detail.week_id != board.week_id:
		notice("周次已变更，请刷新")
		return
	end_at = detail.week_id+604800
	last_second = -1
	clock_label = label(page,"",440,95,610,49,20,PAPER)
	var p: Panel = panel(page,24,163,681,528)
	icon(p,"boss_%d" % detail.boss_id,"bosses",detail.name,18,32,300,320)
	label(p,detail.name,320,32,345,61,29,PAPER)
	label(p,"生命   %d" % detail.hp,320,105,345,45,18,MUTED)
	label(p,"本周伤害   %d" % detail.weekly_damage,320,160,345,45,19,MINT)
	label(p,"我的排名   %s" % (str(detail.rank) if detail.rank else "未上榜"),320,210,345,42,19,MINT)
	label(p,"今日剩余   %d 次" % detail.remaining,320,261,345,47,20,GOLD)
	var ready: bool = state.formation(1).size()==5
	var fight: Button = button(p,"发起挑战" if ready else "前往布满五将",354,328,278,58,action.bind(C.CMD_CROSS_BOSS_CHALLENGE_REQ) if ready else go.bind(HERO),true,18,ready)
	fight.disabled = detail.remaining<=0
	var claim: Button = button(p,"领取上周奖励" if detail.claimable_week_id else "暂无周奖",23,435,300,61,action.bind(C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ,{"week_id":detail.claimable_week_id}))
	claim.disabled = detail.claimable_week_id==0
	button(p,"称号管理",347,435,310,61,_titles)
	var right: Panel = panel(page,724,163,530,528)
	label(right,"本周跨服伤害榜   ·   前 50 名",0,8,530,49,21,GOLD)
	ranking(right,board.entries,true)

func _process(_delta: float) -> void:
	if not is_instance_valid(clock_label):
		return
	var remaining: int = maxi(0,end_at-int(Time.get_unix_time_from_system()))
	if remaining == last_second:
		return
	last_second = remaining
	clock_label.text = "本周剩余   %d 天  %02d : %02d : %02d" % [remaining/86400,remaining/3600%24,remaining/60%60,remaining%60]
	if not remaining and not busy:
		refresh_panel()

func _titles() -> void:
	var p: Panel = dialog("限时称号  ·  结算起 7 天有效",730,526)
	var list: VBoxContainer = list_area(p,20,75,690,418)
	if state.player.titles.is_empty():
		label(p,"暂无称号",0,170,730,70,21,MUTED)
	for t: Dictionary in state.player.titles:
		var row: Panel = row_panel(list,84)
		var left: int = t.expire_at-int(Time.get_unix_time_from_system())
		var worn: bool = state.player.equipped_title_id==t.title_id
		icon(row,"title_%d" % t.title_id,"titles","称号",11,10,64,64)
		label(row,t.name,94,6,233,70,19,PAPER,true)
		label(row,"剩余 %d 天" % ceili(left/86400.0) if left>0 else "已过期",314,6,155,70,18,MINT)
		var b: Button = button(row,"卸下" if worn else "佩戴",494,15,145,53,action.bind(C.CMD_EQUIP_TITLE_REQ,{"title_id":0 if worn else t.title_id}),not worn)
		b.disabled = left<=0 and not worn

func after_action(data: Dictionary) -> void:
	if data.has("rewards"):
		var reward: String = data.get("title",{}).get("name","")
		rewards_popup("上周第 %d 名   ·   %s" % [data.rank,reward],data.rewards)
	else:
		_titles()

func after_battle(data: Dictionary) -> void:
	rewards_popup("本次伤害 %d   ·   周累计 %d   ·   第 %d 名" % [data.damage,data.weekly_damage,data.rank],data.rewards)
