extends RefCounted

const HEROES = preload("res://assets/configs/heroes.json")
const SKILLS = preload("res://assets/configs/skills.json")
const EQUIPS = preload("res://assets/configs/equips.json")
const SETS = preload("res://assets/configs/sets.json")
const GROWTH = preload("res://assets/configs/growth.json")
const TIERS = preload("res://assets/configs/rarities.json")
const SLOTS: Array[String] = ["SLOT_0","SLOT_1","SLOT_2","SLOT_3","SLOT_4","SLOT_5","SLOT_6","SLOT_7","SLOT_8","SLOT_9"]
const STATS: Dictionary = {"hp":"UI_HP","atk":"UI_ATK","def":"UI_DEF","spd":"UI_SPD"}
const GRADES: Array[String] = ["R","SR","SSR"]

static func translate_key(key: String) -> String:
	return TranslationServer.translate(key)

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
		return {"target":str(h.star+1)+translate_key("TXT_STARS"),"gold":int(GROWTH.data.star_gold)*h.star,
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
	var target: String = {"TARGET_FRONT_SINGLE":translate_key("TXT_FRONT"),"TARGET_LOWEST_HP":translate_key("TXT_LOW_HP"),"TARGET_ALLY_ALL":translate_key("TXT_ALL_ALLIES"),"TARGET_ENEMY_ALL":translate_key("TXT_ALL_FOES")}.get(skill.target,"")
	var text: String = target + (translate_key("TXT_DMG") + percent(s.ratio) if s.ratio else "")
	if skill.has("buff"):
		var b: Dictionary = skill.buff
		var kind: String = {"STUN":translate_key("TXT_STUN"),"ATK_UP":translate_key("TXT_ATK_UP"),"POISON":translate_key("TXT_POISON")}[b.type]
		text += translate_key("TXT_ONE_TURN" if b.duration==1 else "TXT_N_S_S_S_D_TURNS") % [kind,percent(s.value) if s.value else "",percent(s.prob),b.duration]
	return text

static func attributes(row: Dictionary) -> String:
	var parts: PackedStringArray = []
	for kind: String in ["flat","pct"]:
		for stat: String in STATS:
			var n: int = int(row.get(kind,{}).get(stat,0))
			if n:
				parts.append(str(translate_key(STATS[stat]))+" +"+(percent(n) if kind == "pct" else str(n)))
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

const FORGE = preload("res://assets/configs/forge.json")
const BONDS = preload("res://assets/configs/bonds.json")

static func main_stats(e: Dictionary,level: int) -> Dictionary:
	var spec: Dictionary = find(EQUIPS.data,e.cfg_id)
	var result: Dictionary = {"flat":{},"pct":{}}
	for kind: String in result:
		for stat: String in spec.get(kind,{}):
			result[kind][stat] = int(spec[kind][stat])*(10000+level*int(GROWTH.data.enhance_pct))/10000
	return result

static func evaluate(team: Array,definitions: Array) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for spec: Dictionary in definitions:
		var bond: Dictionary = spec.duplicate(true)
		bond.bond_id = int(spec.get("bond_id",spec.get("id",0)))
		bond.progress = 0
		for id: Variant in spec.hero_ids:
			if int(id) in team:
				bond.progress += 1
		bond.active = bond.progress==spec.hero_ids.size()
		rows.append(bond)
	return rows

static func team_power(team: Array,heroes: Array,bonds: Array) -> int:
	var weights: Dictionary = {"hp":1,"atk":10,"def":8,"spd":5}
	var total: int = 0
	for id: int in team:
		if not id:
			continue
		var h: Dictionary = find(heroes,id,"hero_id")
		if h.is_empty():
			continue
		for stat: String in weights:
			var pct: int = 10000
			for bond: Dictionary in bonds:
				if bond.active:
					pct += int(bond.get("pct",{}).get(stat,0))
			total += (int(h.attr[stat])*pct/10000)*int(weights[stat])
	return total
