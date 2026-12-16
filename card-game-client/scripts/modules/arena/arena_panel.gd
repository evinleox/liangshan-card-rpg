extends "res://scripts/modules/gameplay.gd"

func _init() -> void:
	title = "本服竞技场"
	queries = {C.CMD_ARENA_LIST_OPPONENTS_REQ:{},C.CMD_ARENA_RANK_REQ:{"limit":50}}

func draw_panel() -> void:
	var opponents: Array = info[C.CMD_ARENA_LIST_OPPONENTS_RESP].opponents
	var entries: Array = info[C.CMD_ARENA_RANK_RESP].entries
	var mine: Dictionary = Data.find(entries,state.player.uid,"uid")
	label(page,"我的积分  %d    排名  %s" % [mine.get("score",state.player.pvp_score),str(mine.get("rank","未上榜"))],550,97,492,48,20,MINT)
	var left: Panel = panel(page,25,164,674,523)
	label(left,"匹配对手",18,7,630,50,22,PAPER,true)
	var list: VBoxContainer = list_area(left,14,64,646,440)
	for opponent: Dictionary in opponents:
		var row: Panel = row_panel(list,98)
		label(row,opponent.nickname,21,6,405,39,21,PAPER,true)
		label(row,"战力 %d    ·    积分 %d" % [opponent.power,opponent.score],21,47,385,37,17,MUTED,true)
		button(row,"挑战",449,22,157,54,action.bind(C.CMD_ARENA_CHALLENGE_REQ,{"target_uid":opponent.uid}),true,18,true)
	var board: Panel = panel(page,718,164,537,523)
	label(board,"积分榜   ·   前 50 名",0,8,537,49,21,GOLD)
	ranking(board,entries,false)

func after_battle(data: Dictionary) -> void:
	notice("积分 %d    ·    排名 %d" % [data.score,data.rank])
