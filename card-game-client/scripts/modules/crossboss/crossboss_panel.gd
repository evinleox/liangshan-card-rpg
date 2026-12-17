extends "res://scripts/modules/gameplay.gd"

var clock_label: Label
var end_at: int
var last_second: int = -1

func _init() -> void:
	title = "TXT_CROSS_SERVER_BOSS"
	queries = {C.CMD_CROSS_BOSS_INFO_REQ:{},C.CMD_CROSS_BOSS_RANK_REQ:{"limit":50}}

func draw_panel() -> void:
	var detail: Dictionary = info[C.CMD_CROSS_BOSS_INFO_RESP]
	var board: Dictionary = info[C.CMD_CROSS_BOSS_RANK_RESP]
	if detail.week_id != board.week_id:
		notice(tr("TXT_WEEK_CHANGED_REFRESH"))
		return
	end_at = detail.week_id+604800
	last_second = -1
	var p: Panel = card(page,28,116,683,579,true)
	clock_label = strip(p,"",105,24,473,52,19)
	_process(0)
	pulse(haze(p,Rect2(-18,59,402,410),Color("ffae4dc7")),0.65,1,1.6)
	icon(p,"boss_cross_1","enemies",lang.content(detail.name),20,80,327,380)
	brush(p,tr("F17_BOSS") if detail.boss_id==9001 else lang.content(detail.name),329,90,329,58,35)
	label(p,tr("TXT_HP_D") % detail.hp,337,150,314,36,19,PAPER)
	label(p,tr("TXT_WEEKLY_DAMAGE_D") % detail.weekly_damage,337,198,314,38,19,MINT)
	label(p,tr("TXT_MY_RANK_S") % (str(detail.rank) if detail.rank else tr("TXT_UNRANKED")),337,248,314,38,19,MINT)
	label(p,tr("TXT_D_TRIES_LEFT_TODAY") % detail.remaining,337,298,314,40,20,GOLD)
	var ready: bool = state.formation(1).size()==5
	var fight: Button = button(p,tr("F17_FIGHT") if ready else tr("TXT_DEPLOY_FIVE_HEROES"),352,389,282,66,action.bind(C.CMD_CROSS_BOSS_CHALLENGE_REQ) if ready else go.bind(HERO),true,25,ready)
	fight.disabled = detail.remaining<=0
	var claim: Button = button(p,tr("F17_WEEK") if detail.claimable_week_id else tr("TXT_NO_WEEKLY_REWARD"),41,486,287,62,action.bind(C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ,{"week_id":detail.claimable_week_id}),true,23)
	claim.disabled = detail.claimable_week_id==0
	button(p,tr("F17_TITLES"),352,486,287,62,_titles,true,23)
	var right: Panel = card(page,733,116,519,579)
	ranking(right,board.entries,true)

func _process(_delta: float) -> void:
	if not is_instance_valid(clock_label):
		return
	var remaining: int = maxi(0,end_at-int(Time.get_unix_time_from_system()))
	if remaining == last_second:
		return
	last_second = remaining
	clock_label.text = tr("TXT_TIME_LEFT_DD_02D_02D_02D") % [remaining/86400,remaining/3600%24,remaining/60%60,remaining%60]
	if not remaining and not busy:
		refresh_panel()

func _titles() -> void:
	var p: Panel = dialog(tr("TXT_TITLES_LAST_7_DAYS_FROM_SETTLEMENT"),730,526)
	var list: VBoxContainer = list_area(p,20,75,690,418)
	if state.player.titles.is_empty():
		label(p,tr("TXT_NO_TITLES"),0,170,730,70,21,MUTED)
	for t: Dictionary in state.player.titles:
		var row: Panel = row_panel(list,84)
		var left: int = t.expire_at-int(Time.get_unix_time_from_system())
		var worn: bool = state.player.equipped_title_id==t.title_id
		icon(row,"title_plaque_gold","ui",tr("TXT_TITLE"),11,10,64,64)
		brush(row,tr("TITLE_%d" % t.title_id),84,6,230,70,21)
		label(row,tr("TXT_D_DAYS_LEFT") % ceili(left/86400.0) if left>0 else tr("TXT_EXPIRED"),314,6,155,70,18,MINT)
		var b: Button = button(row,tr("UI_UNEQUIP") if worn else tr("TXT_WEAR"),494,15,145,53,action.bind(C.CMD_EQUIP_TITLE_REQ,{"title_id":0 if worn else t.title_id}),not worn)
		b.disabled = left<=0 and not worn

func after_action(data: Dictionary) -> void:
	if data.has("rewards"):
		var reward: String = tr("TITLE_%d" % data.title.title_id) if data.has("title") and data.title.get("title_id",0) else ""
		rewards_popup(tr("TXT_LAST_WEEK_D_S") % [data.rank,reward],data.rewards)
	else:
		_titles()

func after_battle(data: Dictionary) -> void:
	rewards_popup(tr("TXT_DAMAGE_D_WEEK_D_RANK_D") % [data.damage,data.weekly_damage,data.rank],data.rewards)
