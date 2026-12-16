extends "res://scripts/modules/gameplay.gd"

const Seasons = preload("res://assets/configs/battlepass.json")

func _init() -> void:
	title = "TXT_BATTLE_PASS_ALT"
	queries = {C.CMD_BATTLE_PASS_INFO_REQ:{}}

func draw_panel() -> void:
	var track: Dictionary = info[C.CMD_BATTLE_PASS_INFO_RESP].state
	var spec: Dictionary = Data.find(Seasons.data,track.season_id)
	if spec.is_empty():
		notice(tr("TXT_SEASON_UPDATE_REQUIRED"))
		return
	var top: Panel = panel(page,40,159,1200,101)
	var limit: int = int(spec.exp_per_level)
	var value: int = limit if track.level>=spec.levels.size() else track.exp%limit
	label(top,tr("TXT_SEASON_D_LV_D_OF_D") % [track.season_id,track.level,spec.levels.size()],22,12,295,76,21,PAPER)
	icon(top,"icon_pass_token","ui","EXP",314,18,66,66)
	progress(top,392,33,449,value,limit)
	label(top,tr("TXT_EXP_D_OF_D") % [value,limit],342,53,500,36,16,MINT)
	var unlock: Button = button(top,tr("TXT_PREMIUM_UNLOCKED") if track.premium else tr("TXT_UNLOCK_PREMIUM"),923,21,232,59,_unlock,not track.premium)
	unlock.disabled = track.premium
	var list: VBoxContainer = list_area(page,40,278,1200,409)
	for i: int in spec.levels.size():
		var row: Panel = row_panel(list,86)
		label(row,tr("TXT_LV_02D") % (i+1),12,10,128,66,19,GOLD)
		for j: int in 2:
			var x: int = 153+j*505
			var key: String = "premium" if j else "free"
			var reward: Dictionary = spec.levels[i][key]
			reward_icon(row,reward,x,13,60)
			label(row,(tr("TXT_PREMIUM") if j else tr("TXT_FREE"))+reward_text(reward),x+75,12,252,61,17,PAPER,true)
			var reason: String = ""
			if i+1 in track[key+"_claimed"]:
				reason = tr("UI_CLAIMED")
			elif track.level<i+1:
				reason = tr("TXT_INCOMPLETE")
			elif j and not track.premium:
				reason = tr("TXT_LOCKED")
			var claim: Button = button(row,reason if reason else tr("UI_CLAIM"),x+338,16,130,53,action.bind(C.CMD_BATTLE_PASS_CLAIM_REQ,{"premium":j==1,"level":i+1}),reason=="")
			claim.disabled = not reason.is_empty()

func _unlock() -> void:
	var p: Panel = dialog(tr("TXT_PREMIUM_PASS"),520,260)
	label(p,tr("TXT_SIMULATED_UNLOCK_FOR_THIS_SEASON_NO_CHARGE"),0,76,520,52,20,PAPER)
	button(p,tr("TXT_UNLOCK"),134,166,252,58,action.bind(C.CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ),true)
