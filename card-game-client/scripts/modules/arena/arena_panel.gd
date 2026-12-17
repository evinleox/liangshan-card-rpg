extends "res://scripts/modules/gameplay.gd"

func _init() -> void:
	title = "TXT_SERVER_ARENA"
	queries = {C.CMD_ARENA_LIST_OPPONENTS_REQ:{},C.CMD_ARENA_RANK_REQ:{"limit":50}}

func draw_panel() -> void:
	var opponents: Array = info[C.CMD_ARENA_LIST_OPPONENTS_RESP].opponents
	var entries: Array = info[C.CMD_ARENA_RANK_RESP].entries
	var mine: Dictionary = Data.find(entries,state.player.uid,"uid")
	strip(page,tr("TXT_SCORE_D_RANK_S") % [mine.get("score",state.player.pvp_score),str(mine.get("rank",tr("TXT_UNRANKED")))],369,108,542,58,21)
	brush(page,tr("TXT_OPPONENTS"),28,184,644,55,29)
	var list: VBoxContainer = list_area(page,34,250,636,442)
	for opponent: Dictionary in opponents:
		var row: Panel = row_panel(list,104)
		brush(row,lang.content(opponent.nickname) if opponent.uid<0 else opponent.nickname,36,12,350,40,24,PAPER)
		label(row,tr("TXT_POWER_D_SCORE_D") % [opponent.power,opponent.score],36,54,352,36,17,MINT,true)
		button(row,tr("UI_CHALLENGE"),427,22,158,61,action.bind(C.CMD_ARENA_CHALLENGE_REQ,{"target_uid":opponent.uid}),true,24,true)
	var board: Panel = card(page,691,185,557,511)
	ranking(board,entries,false)

func after_battle(data: Dictionary) -> void:
	notice(tr("TXT_SCORE_D_RANK_D") % [data.score,data.rank])
