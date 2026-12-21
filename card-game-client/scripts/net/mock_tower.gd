extends RefCounted

const PB = preload("res://scripts/net/pb_messages.gd")
const C = PB.CmdID
const E = PB.ErrorCode
const FLOORS = preload("res://assets/configs/tower.json")
const REPORTS = preload("res://assets/configs/tower_reports.json")
var cleared: int = 0
var swept: bool = false

func _loot() -> Array:
	var sums: Dictionary = {}
	for i: int in cleared:
		for r: Dictionary in FLOORS.data[i].sweep_rewards:
			var key: String = r.kind+str(int(r.get("id",0)))
			if not sums.has(key):
				sums[key] = {"kind":r.kind,"id":int(r.get("id",0)),"count":0}
			sums[key].count += int(r.count)
	return sums.values()

func handle(game: RefCounted,cmd: int,q: Dictionary) -> Dictionary:
	var rank: int = int(cleared>0)
	match cmd:
		C.CMD_TOWER_INFO_REQ:
			var info: Dictionary = {"max_floor":cleared,"total_floors":FLOORS.data.size(),"swept_today":swept,"sweep_preview":_loot(),"my_rank":rank}
			if cleared<FLOORS.data.size():
				info.next_floor = FLOORS.data[cleared]
			return info
		C.CMD_TOWER_RANK_REQ:
			var entries: Array = []
			if cleared:
				entries.append({"uid":10001,"nickname":game.player.nickname,"score":cleared,"rank":rank})
			return {"entries":entries,"my_rank":rank}
		C.CMD_TOWER_SWEEP_REQ:
			if not cleared:
				return {"code":E.ERR_TOWER_NO_CLEAR_FLOOR}
			if swept:
				return {"code":E.ERR_TOWER_ALREADY_SWEPT}
			swept = true
			return {"swept_floors":cleared,"swept_today":true,"rewards":game._grant(_loot())}
		C.CMD_TOWER_CHALLENGE_REQ:
			if q.floor!=cleared+1 or cleared>=FLOORS.data.size():
				return {"code":E.ERR_TOWER_FLOOR_LOCKED}
			var report: Dictionary = PB.decode("BattleReport",Marshalls.base64_to_raw(REPORTS.data[str(q.floor)]))
			var rewards: Array = []
			if report.attacker_won:
				rewards = game._grant(FLOORS.data[cleared].first_rewards)
				cleared += 1
			return {"report":report,"rewards":rewards,"max_floor":cleared,"replay_id":game.social._archive(report,"CITY_TOWER")}
	return {"code":E.ERR_UNKNOWN_CMD}
