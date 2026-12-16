extends "res://scripts/modules/gameplay.gd"

const Seasons = preload("res://assets/configs/battlepass.json")

func _init() -> void:
	title = "聚义通行证"
	queries = {C.CMD_BATTLE_PASS_INFO_REQ:{}}

func draw_panel() -> void:
	var track: Dictionary = info[C.CMD_BATTLE_PASS_INFO_RESP].state
	var spec: Dictionary = Data.find(Seasons.data,track.season_id)
	if spec.is_empty():
		notice("赛季配置需要更新")
		return
	var top: Panel = panel(page,40,159,1200,101)
	var limit: int = int(spec.exp_per_level)
	var value: int = limit if track.level>=spec.levels.size() else track.exp%limit
	label(top,"第 %d 期    等级 %d / %d" % [track.season_id,track.level,spec.levels.size()],22,12,295,76,21,PAPER)
	progress(top,341,33,500,value,limit)
	label(top,"经验   %d / %d" % [value,limit],342,53,500,36,16,MINT)
	var unlock: Button = button(top,"进阶已解锁" if track.premium else "解锁进阶",923,21,232,59,_unlock,not track.premium)
	unlock.disabled = track.premium
	var list: VBoxContainer = list_area(page,40,278,1200,409)
	for i: int in spec.levels.size():
		var row: Panel = row_panel(list,86)
		label(row,"等级 %02d" % (i+1),12,10,128,66,19,GOLD)
		for j: int in 2:
			var x: int = 153+j*505
			var key: String = "premium" if j else "free"
			var reward: Dictionary = spec.levels[i][key]
			reward_icon(row,reward,x,13,60)
			label(row,("进阶    " if j else "免费    ")+reward_text(reward),x+75,12,252,61,17,PAPER,true)
			var reason: String = ""
			if i+1 in track[key+"_claimed"]:
				reason = "已领取"
			elif track.level<i+1:
				reason = "未达成"
			elif j and not track.premium:
				reason = "未解锁"
			var claim: Button = button(row,reason if reason else "领取",x+338,16,130,53,action.bind(C.CMD_BATTLE_PASS_CLAIM_REQ,{"premium":j==1,"level":i+1}),reason=="")
			claim.disabled = not reason.is_empty()

func _unlock() -> void:
	var p: Panel = dialog("进阶通行证",520,260)
	label(p,"本赛季模拟解锁，无实际扣款",0,76,520,52,20,PAPER)
	button(p,"确认解锁",134,166,252,58,action.bind(C.CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ),true)
