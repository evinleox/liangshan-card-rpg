extends RefCounted

const PB = preload("res://scripts/net/pb_messages.gd")
const C = PB.CmdID
const E = PB.ErrorCode
const Data = preload("res://scripts/hero_data.gd")
const Stages = preload("res://assets/configs/stages.json")
const Pools = preload("res://assets/configs/gacha.json")
const Shop = preload("res://assets/configs/shop.json")
const Cards = preload("res://assets/configs/monthlycard.json")
const Pass = preload("res://assets/configs/battlepass.json")
const Arena = preload("res://assets/configs/arena.json")
const Boss = preload("res://assets/configs/cross_boss.json")
const Reports = preload("res://assets/configs/demo_reports.json")
const Social = preload("res://scripts/net/mock_social.gd")
const Tower = preload("res://scripts/net/mock_tower.gd")
var tower: Tower = Tower.new()
var social: Social
var owner_ref: WeakRef
var player: RefCounted:
	get: return owner_ref.get_ref()
var diamond: int = 30000
var arena_coin: int = 800
var boss_coin: int = 600
var stage: int = 1
var score: int = 0
var pity: Dictionary = {}
var purchases: Dictionary = {}
var cards: Dictionary = {}
var pass_state: Dictionary = {"exp":0,"level":0,"premium":false,"free_claimed":[],"premium_claimed":[]}
var titles: Array = []
var worn: int = 0
var week: int = 0
var day: int = 0
var damage: int = 0
var attempts: int = 0
var last_claim: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _init(session: RefCounted, starter: bool) -> void:
	owner_ref = weakref(session)
	social = Social.new(self)
	if starter:
		diamond = int(Data.GROWTH.data.diamond)
	else:
		titles.append({"title_id":99,"name":"梁山豪杰","expire_at":session.expiry})
		worn = 99
		pass_state.exp = 200
	pass_state.season_id = int(Pass.data[0].id)
	for spec: Dictionary in Cards.data:
		cards[int(spec.id)] = {"card_id":int(spec.id),"expire_at":0,"claimed_today":false}
	_rollover()

func _rollover() -> void:
	var today: int = (int(Time.get_unix_time_from_system())+28800)/86400
	if day != today:
		day = today
		social.reset_day()
		tower.swept = false
		attempts = 0
		for row: Dictionary in Shop.data:
			if row.limit_type == "daily":
				purchases[int(row.id)] = 0
		for card: Dictionary in cards.values():
			card.claimed_today = false
	var monday: int = (today-(today+3)%7)*86400-28800
	if monday != week:
		week = monday
		damage = 0

func player_info() -> Dictionary:
	return {"uid":10001,"nickname":player.nickname,"gold":player.gold,"diamond":diamond,
		"arena_coin":arena_coin,"boss_coin":boss_coin,
		"max_stage_id":stage,"pvp_score":score,"titles":titles,"equipped_title_id":worn,
		"formations":player.formations.values()}

func _grant(rewards: Array) -> Array:
	var result: Array = []
	for row: Dictionary in rewards:
		var r: Dictionary = row.duplicate()
		var id: int = int(r.get("id",0))
		var count: int = int(r.count)
		match r.kind:
			"pass_exp": pass_state.exp += count
			"gold": player.gold += count
			"diamond": diamond += count
			"arena_coin": arena_coin += count
			"boss_coin": boss_coin += count
			"hero":
				if player.heroes.has(id):
					var h: Dictionary = Data.hero(id)
					r = {"kind":"fragment","id":int(h.fragment_id),"count":int(h.need_fragments)}
					player.items[r.id].count += r.count
				else:
					player._grant(id)
					for f: Dictionary in player.formations.values():
						if f.members.size() < 5:
							var pos: int = int(Data.hero(id).guide_pos)
							while not Data.find(f.members,pos,"pos").is_empty():
								pos = pos%5+1
							f.members.append({"pos":pos,"hero_id":id})
			"equip":
				for i: int in count:
					var e: Dictionary = player._equip_instance(Data.find(Data.EQUIPS.data,id))
					var owner: Dictionary = player.heroes.get(e.exclusive_hero_id,{})
					if not owner.is_empty() and not owner.equip_uids[0]:
						player._wear(e.exclusive_hero_id,e.equip_uid)
			"fragment","item":
				if not player.items.has(id):
					player.items[id] = {"item_id":id,"count":0}
				player.items[id].count += count
		result.append(r)
	return result

func _report(key: String) -> Dictionary:
	return PB.decode("BattleReport",Marshalls.base64_to_raw(Reports.data[key]))

func _campaign(id: int) -> Dictionary:
	var spec: Dictionary = Data.find(Stages.data,id)
	if spec.is_empty():
		return {"code":E.ERR_STAGE_NOT_FOUND}
	if id>stage:
		return {"code":E.ERR_STAGE_LOCKED}
	var report: Dictionary = _report(("full" if player.heroes.size()>=5 else "stage")+str(id))
	var rewards: Array = []
	if report.attacker_won:
		rewards = _grant(spec.first_rewards if id==stage else spec.normal_rewards)
		if id==stage:
			stage += 1
		pass_state.exp += int(Pass.data[0].campaign)
	return {"report":report,"max_stage_id":stage,"rewards":rewards}

func _draw(pool_id: int,count: int) -> Dictionary:
	var pool: Dictionary = Data.find(Pools.data,pool_id)
	if pool.is_empty():
		return {"code":E.ERR_GACHA_POOL_NOT_FOUND}
	if count not in [1,10]:
		return {"code":E.ERR_INVALID_DRAW_COUNT}
	var cost: int = int(pool.single_cost if count==1 else pool.ten_cost)
	if diamond < cost:
		return {"code":E.ERR_CURRENCY_NOT_ENOUGH}
	diamond -= cost
	var drops: Array = []
	var n: int = pity.get(pool_id,0)
	for i: int in count:
		var total: int = 0
		for d: Dictionary in pool.drops:
			if d.pity_target or n < pool.pity-1:
				total += int(d.weight)
		var roll: int = rng.randi_range(0,total-1)
		for d: Dictionary in pool.drops:
			if not d.pity_target and n>=pool.pity-1:
				continue
			roll -= int(d.weight)
			if roll < 0:
				n = 0 if d.pity_target else n+1
				var fid: int = int(d.fragment_id)
				player.items[fid].count += int(d.count)
				drops.append({"item_id":fid,"count":int(d.count)})
				break
	pity[pool_id] = n
	pass_state.exp += count*int(Pass.data[0].gacha)
	return {"drops":drops,"pity_count":n,"balance":diamond}

func _shop(q: Dictionary) -> Dictionary:
	var tab: String = q.get("tab","")
	if tab not in ["","general","arena","crossboss"]:
		return {"code":E.ERR_INVALID_ARGUMENT}
	var goods: Array = []
	for row: Dictionary in Shop.data:
		if not tab.is_empty() and row.get("tab","general")!=tab:
			continue
		var item: Dictionary = row.duplicate(true)
		item.goods_id = int(row.id)
		item.purchased = purchases.get(item.goods_id,0)
		goods.append(item)
	if not q.has("goods_id"):
		return {"goods":goods}
	var g: Dictionary = Data.find(goods,q.goods_id)
	if g.is_empty() or q.count<=0 or q.count>1000:
		return {"code":E.ERR_INVALID_ARGUMENT}
	if g.limit_type!="none" and g.purchased+q.count>g.limit:
		return {"code":E.ERR_PURCHASE_LIMIT_REACHED}
	if g.currency not in ["gold","diamond","arena_coin","boss_coin"]:
		return {"code":E.ERR_INVALID_ARGUMENT}
	var wallet: RefCounted = player if g.currency=="gold" else self
	var balance: int = int(wallet.get(g.currency))-q.count*int(g.price)
	if balance<0:
		return {"code":E.ERR_CURRENCY_NOT_ENOUGH}
	wallet.set(g.currency,balance)
	purchases[q.goods_id] = g.purchased+q.count
	g.reward.count *= q.count
	return {"balance":balance,"purchased":purchases[q.goods_id],"rewards":_grant([g.reward])}

func _card(cmd: int,id: int) -> Dictionary:
	if not cards.has(id):
		return {"code":E.ERR_CONFIG_NOT_FOUND}
	var card: Dictionary = cards[id]
	var cfg: Dictionary = Data.find(Cards.data,id)
	var now: int = int(Time.get_unix_time_from_system())
	if cmd==C.CMD_MONTHLY_CARD_ACTIVATE_REQ:
		card.expire_at = maxi(now,card.expire_at)+int(cfg.days)*86400
		diamond += int(cfg.instant)
	elif now>=card.expire_at:
		return {"code":E.ERR_CARD_INACTIVE}
	elif card.claimed_today:
		return {"code":E.ERR_ALREADY_CLAIMED}
	else:
		card.claimed_today = true
		diamond += int(cfg.daily)
	return {"card":card,"diamond":diamond}

func _pass(cmd: int,q: Dictionary) -> Dictionary:
	var cfg: Dictionary = Pass.data[0]
	pass_state.level = mini(pass_state.exp/int(cfg.exp_per_level),cfg.levels.size())
	if cmd==C.CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ:
		if pass_state.premium:
			return {"code":E.ERR_ALREADY_UNLOCKED}
		pass_state.premium = true
	if cmd==C.CMD_BATTLE_PASS_CLAIM_REQ:
		if q.level<1 or q.level>pass_state.level:
			return {"code":E.ERR_LEVEL_LOCKED}
		if q.premium and not pass_state.premium:
			return {"code":E.ERR_PREMIUM_LOCKED}
		var track: String = "premium" if q.premium else "free"
		var claimed: Array = pass_state[track+"_claimed"]
		if q.level in claimed:
			return {"code":E.ERR_ALREADY_CLAIMED}
		claimed.append(q.level)
		return {"state":pass_state,"rewards":_grant([cfg.levels[q.level-1][track]])}
	return {"state":pass_state}

func _arena(cmd: int,q: Dictionary) -> Dictionary:
	var rows: Array = []
	for bot: Dictionary in Arena.data[0].bots:
		rows.append({"uid":int(bot.uid),"nickname":bot.name,"power":int(bot.scale)*5,"score":int(bot.scale)/100})
	if cmd==C.CMD_ARENA_LIST_OPPONENTS_REQ:
		return {"opponents":rows}
	var report: Dictionary = {}
	if cmd==C.CMD_ARENA_CHALLENGE_REQ:
		if Data.find(rows,q.target_uid,"uid").is_empty():
			return {"code":E.ERR_OPPONENT_NOT_FOUND}
		report = _report("arena"+str(q.target_uid))
		score = maxi(0,score+(int(Arena.data[0].win) if report.attacker_won else -int(Arena.data[0].loss)))
		pass_state.exp += int(Pass.data[0].arena)
	var power: int = 0
	for member: Dictionary in player.formations[2].members:
		power += player.heroes[member.hero_id].power
	var mine: Dictionary = {"uid":10001,"nickname":player.nickname,"score":score,"power":power}
	rows.append(mine)
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.score>b.score)
	for i: int in rows.size():
		rows[i].rank = i+1
	if not report.is_empty():
		var reward: Dictionary = Arena.data[0]["win_reward" if report.attacker_won else "loss_reward"]
		return {"report":report,"score":score,"rank":mine.rank,"rewards":_grant([reward])}
	return {"entries":rows.slice(0,q.limit)}

func _boss(cmd: int,q: Dictionary) -> Dictionary:
	var cfg: Dictionary = Boss.data[0]
	var limit: int = int(cfg.daily_limit)
	var rows: Array = [{"uid":20201,"damage":60000},{"uid":20202,"damage":25000}]
	if cmd==C.CMD_CROSS_BOSS_CHALLENGE_REQ:
		if player.formations[1].members.size()!=5:
			return {"code":E.ERR_INVALID_FORMATION}
		if attempts>=limit:
			return {"code":E.ERR_DAILY_LIMIT_REACHED}
		attempts += 1
		var report: Dictionary = _report("boss")
		damage += report.total_damage
		var rewards: Array = cfg.participation.duplicate(true)
		var bonus: int = 0
		for tier: Dictionary in cfg.damage_bonus:
			if report.total_damage>=tier.min_damage:
				bonus = maxi(bonus,int(tier.bonus))
		for reward: Dictionary in rewards:
			if reward.kind=="boss_coin":
				reward.count += bonus
		return {"week_id":week,"damage":report.total_damage,"weekly_damage":damage,"remaining":limit-attempts,
			"report":report,"rank":_boss_rank(rows),"rewards":_grant(rewards)}
	var rank: int = _boss_rank(rows)
	if cmd==C.CMD_CROSS_BOSS_RANK_REQ:
		return {"week_id":week,"entries":rows.slice(0,q.limit)}
	if cmd==C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ:
		if last_claim==week or q.week_id not in [0,week-604800]:
			return {"code":E.ERR_NO_WEEKLY_REWARD}
		last_claim = week
		var tier: Dictionary = cfg.weekly[0]
		var title: Dictionary = {"title_id":int(tier.title_id),"name":tier.title,"expire_at":week+int(cfg.title_days)*86400}
		titles.append(title)
		return {"week_id":week-604800,"rank":1,"title":title,"settle_time":week,"rewards":_grant(tier.rewards)}
	return {"boss_id":int(cfg.id),"name":cfg.name,"hp":int(cfg.base.hp),"week_id":week,
		"remaining":limit-attempts,"weekly_damage":damage,"rank":rank,"claimable_week_id":0 if last_claim==week else week-604800}

func _boss_rank(rows: Array) -> int:
	if damage>0:
		rows.append({"uid":10001,"damage":damage})
	rows.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.damage>b.damage)
	var rank: int = 0
	for i: int in rows.size():
		rows[i].rank = i+1
		if rows[i].uid==10001:
			rank = i+1
	return rank

func handle(cmd: int,q: Dictionary) -> Dictionary:
	_rollover()
	if cmd>=C.CMD_TOWER_INFO_REQ and cmd<=C.CMD_TOWER_RANK_REQ:
		return tower.handle(self,cmd,q)
	if cmd>=C.CMD_QUEST_LIST_REQ:
		return social.handle(cmd,q)
	var result: Dictionary = _dispatch(cmd,q)
	if not result.get("code",0):
		social.record(cmd,q,result)
	return result

func _dispatch(cmd: int,q: Dictionary) -> Dictionary:
	match cmd:
		C.CMD_PVE_CHALLENGE_REQ: return _campaign(q.stage_id)
		C.CMD_GACHA_DRAW_REQ: return _draw(q.pool_id,q.count)
		C.CMD_SHOP_LIST_REQ,C.CMD_SHOP_BUY_REQ: return _shop(q)
		C.CMD_MONTHLY_CARD_INFO_REQ: return {"cards":cards.values()}
		C.CMD_MONTHLY_CARD_ACTIVATE_REQ,C.CMD_MONTHLY_CARD_CLAIM_REQ: return _card(cmd,q.card_id)
		C.CMD_BATTLE_PASS_INFO_REQ,C.CMD_BATTLE_PASS_CLAIM_REQ,C.CMD_BATTLE_PASS_UNLOCK_PREMIUM_REQ: return _pass(cmd,q)
		C.CMD_ARENA_LIST_OPPONENTS_REQ,C.CMD_ARENA_CHALLENGE_REQ,C.CMD_ARENA_RANK_REQ: return _arena(cmd,q)
		C.CMD_CROSS_BOSS_INFO_REQ,C.CMD_CROSS_BOSS_CHALLENGE_REQ,C.CMD_CROSS_BOSS_RANK_REQ,C.CMD_CROSS_BOSS_CLAIM_WEEKLY_REWARD_REQ:
			return _boss(cmd,q)
		C.CMD_EQUIP_TITLE_REQ:
			if q.title_id:
				var title: Dictionary = Data.find(titles,q.title_id,"title_id")
				if title.is_empty():
					return {"code":E.ERR_TITLE_NOT_OWNED}
				if title.expire_at<=Time.get_unix_time_from_system():
					return {"code":E.ERR_TITLE_EXPIRED}
			worn = q.title_id
			return {"equipped_title_id":worn}
	return {"code":E.ERR_MODULE_DISABLED}
