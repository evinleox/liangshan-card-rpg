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
	var top: Panel = card(page,40,109,1200,124,true)
	var limit: int = int(spec.exp_per_level)
	var value: int = limit if track.level>=spec.levels.size() else track.exp%limit
	brush(top,tr("TXT_SEASON_D_LV_D_OF_D") % [track.season_id,track.level,spec.levels.size()],115,23,276,76,26)
	icon(top,"icon_pass_token","ui","EXP",29,16,93,93)
	progress(top,423,45,430,value,limit)
	label(top,tr("TXT_EXP_D_OF_D") % [value,limit],389,66,500,36,18,MINT)
	var unlock: Button = button(top,tr("TXT_PREMIUM_UNLOCKED") if track.premium else tr("F17_UNLOCK"),905,31,254,62,_unlock,true,24,true)
	unlock.disabled = track.premium
	brush(page,tr("F17_FREE"),190,241,460,54,26,MINT)
	brush(page,tr("F17_PREMIUM"),695,241,460,54,26)
	var list: VBoxContainer = list_area(page,40,302,1200,390)
	for i: int in spec.levels.size():
		var row: Panel = row_panel(list,91)
		label(row,tr("TXT_LV_02D") % (i+1),12,10,128,66,19,GOLD)
		for j: int in 2:
			var x: int = 153+j*505
			var key: String = "premium" if j else "free"
			var reward: Dictionary = spec.levels[i][key]
			reward_icon(row,reward,x,13,60)
			label(row,reward_text(reward),x+75,12,193,61,17,PAPER,true)
			var reason: String = ""
			if i+1 in track[key+"_claimed"]:
				reason = tr("UI_CLAIMED")
			elif j and not track.premium:
				reason = tr("TXT_LOCKED")
			elif track.level<i+1:
				reason = tr("TXT_INCOMPLETE")
			else:
				pulse(haze(row,Rect2(x+304,1,198,89),Color("ffcc5cd9")),0.38,1,0.94)
			if j and not track.premium:
				var seal: Label = brush(row,tr("F17_LOCK"),x+272,24,51,42,20)
				seal.add_theme_stylebox_override("normal",painted_box("ui_card_crimson",11,11))
			var claim: Button = button(row,reason if reason else tr("UI_CLAIM"),x+338,16,130,53,action.bind(C.CMD_BATTLE_PASS_CLAIM_REQ,{"premium":j==1,"level":i+1}),reason=="")
			claim.disabled = not reason.is_empty()
			if claim.disabled:
				framed(claim,false,12)

func _unlock() -> void:
	var p: Panel = dialog(tr("TXT_PREMIUM_PASS"),520,260)
	label(p,tr("TXT_SIMULATED_UNLOCK_FOR_THIS_SEASON_NO_CHARGE"),0,76,520,52,20,PAPER)
	button(p,tr("TXT_UNLOCK"),134,166,252,58,action.bind(C.CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ),true)
