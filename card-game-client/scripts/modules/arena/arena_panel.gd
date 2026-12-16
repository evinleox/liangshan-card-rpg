extends "res://scripts/modules/gameplay.gd"

func _init() -> void:
	title = "TXT_SERVER_ARENA"
	queries = {C.CMD_ARENA_LIST_OPPONENTS_REQ:{},C.CMD_ARENA_RANK_REQ:{"limit":50}}

func draw_panel() -> void:
	var opponents: Array = info[C.CMD_ARENA_LIST_OPPONENTS_RESP].opponents
	var entries: Array = info[C.CMD_ARENA_RANK_RESP].entries
	var mine: Dictionary = Data.find(entries,state.player.uid,"uid")
	label(page,tr("TXT_SCORE_D_RANK_S") % [mine.get("score",state.player.pvp_score),str(mine.get("rank",tr("TXT_UNRANKED")))],550,97,492,48,20,MINT)
	var left: Panel = panel(page,25,164,674,523)
	label(left,tr("TXT_OPPONENTS"),18,7,630,50,22,PAPER,true)
	var list: VBoxContainer = list_area(left,14,64,646,440)
	for opponent: Dictionary in opponents:
		var row: Panel = row_panel(list,98)
		label(row,lang.content(opponent.nickname) if opponent.uid<0 else opponent.nickname,21,6,405,39,21,PAPER,true)
		label(row,tr("TXT_POWER_D_SCORE_D") % [opponent.power,opponent.score],21,47,385,37,17,MUTED,true)
		button(row,tr("UI_CHALLENGE"),449,22,157,54,action.bind(C.CMD_ARENA_CHALLENGE_REQ,{"target_uid":opponent.uid}),true,18,true)
	var board: Panel = panel(page,718,164,537,523)
	label(board,tr("TXT_TOP_50_BY_SCORE"),0,8,537,49,21,GOLD)
	ranking(board,entries,false)

func after_battle(data: Dictionary) -> void:
	notice(tr("TXT_SCORE_D_RANK_D") % [data.score,data.rank])
