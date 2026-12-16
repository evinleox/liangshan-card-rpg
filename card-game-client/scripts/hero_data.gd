extends RefCounted

const HEROES = preload("res://assets/configs/heroes.json")
const SKILLS = preload("res://assets/configs/skills.json")
const EQUIPS = preload("res://assets/configs/equips.json")
const SETS = preload("res://assets/configs/sets.json")
const GROWTH = preload("res://assets/configs/growth.json")
const TIERS = preload("res://assets/configs/rarities.json")
const SLOTS: Array[String] = ["专武","头盔","盔甲","护腕","护裆","护腿","鞋","戒指","项链","手镯"]
const STATS: Dictionary = {"hp":"生命","atk":"攻击","def":"防御","spd":"速度"}
const GRADES: Array[String] = ["R","SR","SSR"]

static func find(rows: Array, id: int, field: String = "id") -> Dictionary:
	for row: Dictionary in rows:
		if int(row.get(field,0)) == id:
			return row
	return {}

static func hero(id: int) -> Dictionary:
	return find(HEROES.data,id)

static func weapon(id: int) -> Dictionary:
	return find(EQUIPS.data,id,"exclusive_hero_id")

static func cost(h: Dictionary, star: bool) -> Dictionary:
	if star:
		if h.star >= 5:
			return {}
		return {"target":str(h.star+1)+" 星","gold":int(GROWTH.data.star_gold)*h.star,
			"fragments":int(GROWTH.data.star_fragments)*h.star}
	var next: int = GRADES.find(h.rarity)+1
	if next >= GRADES.size():
		return {}
	var tier: Dictionary = TIERS.data[next]
	return {"target":tier.name,"gold":int(tier.gold),"fragments":int(tier.fragments)}

static func scaled(skill: Dictionary, rarity: String, stars: int) -> Dictionary:
	var tier: int = GRADES.find(rarity)
	var scale: int = 10000 + [0,1500,3500][tier] + (stars-1)*500
	var buff: Dictionary = skill.get("buff",{})
	var prob: int = int(buff.get("prob",0))
	if buff.get("type") in ["POISON","STUN"] and prob != 10000:
		prob = mini(8000,prob + [0,500,1000][tier] + (stars-1)*200)
	return {"ratio":int(skill.ratio)*scale/10000, "prob":prob,
		"value":int(buff.get("value",0))*scale/10000}

static func percent(value: int) -> String:
	return String.num(value/100.0,2).trim_suffix(".0") + "%"

static func skill_text(skill: Dictionary, h: Dictionary) -> String:
	var s: Dictionary = scaled(skill,h.rarity,h.star)
	var target: String = {"TARGET_FRONT_SINGLE":"前排","TARGET_LOWEST_HP":"残血","TARGET_ALLY_ALL":"全队","TARGET_ENEMY_ALL":"全敌"}.get(skill.target,"")
	var text: String = target + ("  伤害 " + percent(s.ratio) if s.ratio else "")
	if skill.has("buff"):
		var b: Dictionary = skill.buff
		var kind: String = {"STUN":"眩晕","ATK_UP":"加攻","POISON":"中毒"}[b.type]
		text += "\n%s%s · %s · %d回合" % [kind,percent(s.value) if s.value else "",percent(s.prob),b.duration]
	return text

static func attributes(row: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: String in ["flat","pct"]:
		for stat: String in STATS:
			var n: int = int(row.get(kind,{}).get(stat,0))
			if n:
				parts.append(STATS[stat]+" +"+(percent(n) if kind == "pct" else str(n)))
	return "   ".join(parts)

static func set_counts(gear: Array, id: int) -> Dictionary:
	var counts: Dictionary = {}
	for e: Dictionary in gear:
		if e.owner_hero_id == id and e.set_id > 0:
			counts[e.set_id] = counts.get(e.set_id,0)+1
	return counts

static func formation_error(members: Array, owned: Array) -> int:
	const Code = preload("res://scripts/net/pb_messages.gd").ErrorCode
	if members.is_empty() or members.size() > 5:
		return Code.ERR_INVALID_FORMATION
	var ids: Array[int] = []
	var positions: Array[int] = []
	for m: Dictionary in members:
		if m.pos < 1 or m.pos > 5 or m.pos in positions:
			return Code.ERR_INVALID_POSITION
		if m.hero_id in ids:
			return Code.ERR_DUPLICATE_HERO
		if find(owned,m.hero_id,"hero_id").is_empty():
			return Code.ERR_HERO_NOT_OWNED
		positions.append(m.pos)
		ids.append(m.hero_id)
	return 0
