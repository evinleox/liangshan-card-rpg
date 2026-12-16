extends RefCounted

const Codec = preload("res://scripts/net/codec.gd")
const PB = preload("res://scripts/net/pb_messages.gd")
const Cmd = PB.CmdID
const UID: int = 10001
const TOKEN: String = "offline"
const Gameplay = preload("res://scripts/net/mock_gameplay.gd")
var gameplay: Gameplay
var nickname: String
var authenticated: bool = false

func exchange(frame: PackedByteArray) -> PackedByteArray:
	var packets: Array[Dictionary] = Codec.new().feed(frame)
	if packets.size() != 1:
		return PackedByteArray()
	var packet: Dictionary = packets[0]
	var cmd: int = packet.cmd
	if not PB.REPLIES.has(cmd):
		return PackedByteArray()
	var reply_id: int = PB.REPLIES[cmd]
	var data: Dictionary = PB.decode(PB.COMMANDS[cmd], packet.payload)
	var reply: Dictionary = _reply(cmd, data)
	return Codec.encode(reply_id, packet.seq, PB.encode(PB.COMMANDS[reply_id], reply))

func _reply(cmd: int, data: Dictionary) -> Dictionary:
	if data.has("_error"):
		return {"code": PB.ErrorCode.ERR_INVALID_PACKET}
	if cmd == Cmd.CMD_AUTH_REQ:
		authenticated = data.uid == UID and data.token == TOKEN
		return {"code": 0 if authenticated else PB.ErrorCode.ERR_TOKEN_INVALID}
	if not authenticated:
		return {"code": PB.ErrorCode.ERR_AUTH_REQUIRED}
	match cmd:
		Cmd.CMD_HEARTBEAT_REQ:
			return {"server_time": int(Time.get_unix_time_from_system())}
		Cmd.CMD_PLAYER_INFO_REQ:
			return gameplay.player_info()
		Cmd.CMD_HERO_LIST_REQ:
			return {"heroes":heroes.values()}
		Cmd.CMD_BAG_LIST_REQ:
			return {"items":items.values(),"equips":gear.values()}
		Cmd.CMD_SYNTHESIZE_HERO_REQ:
			var spec: Dictionary = Data.hero(data.hero_id)
			if spec.is_empty():
				return {"code":Code.ERR_HERO_NOT_FOUND}
			if heroes.has(data.hero_id):
				return {"code":Code.ERR_HERO_ALREADY_OWNED}
			var item: Dictionary = items[int(spec.fragment_id)]
			if item.count < spec.need_fragments:
				return {"code":Code.ERR_FRAGMENT_NOT_ENOUGH}
			item.count -= int(spec.need_fragments)
			return {"hero":_grant(data.hero_id),"remaining":item}
		Cmd.CMD_SYNTHESIZE_WEAPON_REQ:
			var spec: Dictionary = Data.find(Data.EQUIPS.data,data.equip_cfg_id)
			if not spec.has("exclusive_hero_id"):
				return {"code":Code.ERR_CONFIG_NOT_FOUND}
			var item: Dictionary = items[int(spec.fragment_id)]
			if item.count < spec.need_fragments:
				return {"code":Code.ERR_FRAGMENT_NOT_ENOUGH}
			item.count -= int(spec.need_fragments)
			return {"equip":_equip_instance(spec),"remaining":item}
		Cmd.CMD_SET_FORMATION_REQ:
			var f: Dictionary = data.get("formation",{})
			if f.get("type") not in [1,2]:
				return {"code":Code.ERR_INVALID_FORMATION}
			var error: int = Data.formation_error(f.members,heroes.values())
			if error != 0:
				return {"code":error}
			formations[f.type] = f
			return {"formation":f}
		Cmd.CMD_UPGRADE_HERO_STAR_REQ, Cmd.CMD_UPGRADE_HERO_RARITY_REQ:
			return _upgrade(data.hero_id,cmd == Cmd.CMD_UPGRADE_HERO_STAR_REQ)
		Cmd.CMD_EQUIP_ITEM_REQ:
			return _wear(data.hero_id,data.equip_uid)
		Cmd.CMD_UNEQUIP_ITEM_REQ:
			if not heroes.has(data.hero_id):
				return {"code":Code.ERR_HERO_NOT_OWNED}
			if data.slot < 0 or data.slot >= 10:
				return {"code":Code.ERR_INVALID_SLOT}
			var h: Dictionary = heroes[data.hero_id]
			var uid: int = h.equip_uids[data.slot]
			if not uid:
				return {"code":Code.ERR_SLOT_EMPTY}
			gear[uid].owner_hero_id = 0
			h.equip_uids[data.slot] = 0
			_recalc(h)
			return {"hero":h,"equip":gear[uid]}
	return gameplay.handle(cmd,data)

const Data = preload("res://scripts/hero_data.gd")
const Code = PB.ErrorCode
var heroes: Dictionary = {}
var gear: Dictionary = {}
var items: Dictionary = {}
var formations: Dictionary = {}
var gold: int = 120000
var expiry: int = int(Time.get_unix_time_from_system()) + 7*86400

# Advanced demo save, isolated from real accounts. All changes live for one session.
func _init(starter: bool = false) -> void:
	gameplay = Gameplay.new(self,starter)
	if starter:
		gold = int(Data.GROWTH.data.gold)
	var lineup: Array = []
	for id: int in ([1002] if starter else [1002,1007,1001,1008,1005]):
		_grant(id)
		lineup.append({"pos":lineup.size()+1,"hero_id":id})
	for kind: int in [1,2]:
		formations[kind] = {"type":kind,"members":lineup.duplicate(true)}
	for spec: Dictionary in Data.HEROES.data:
		var fid: int = int(spec.fragment_id)
		items[fid] = {"item_id":fid,"count":0 if starter else 400 if heroes.has(int(spec.id)) else (30 if int(spec.id)%2 else 20)}
	for spec: Dictionary in Data.EQUIPS.data:
		if spec.slot == 0:
			var fid: int = int(spec.fragment_id)
			items[fid] = {"item_id":fid,"count":0 if starter else 30}
			if heroes.has(int(spec.exclusive_hero_id)):
				_wear(int(spec.exclusive_hero_id),_equip_instance(spec).equip_uid)
		elif not starter:
			var e: Dictionary = _equip_instance(spec)
			if e.set_id in [1,3]:
				_wear(1002,e.equip_uid)

func _grant(id: int) -> Dictionary:
	var h: Dictionary = {"hero_id":id,"level":1,"star":1,"rarity":"R","equip_uids":[0,0,0,0,0,0,0,0,0,0]}
	heroes[id] = h
	_recalc(h)
	return h

func _equip_instance(spec: Dictionary) -> Dictionary:
	var uid: int = gear.size()+1
	var e: Dictionary = spec.duplicate(true)
	e.merge({"cfg_id":int(spec.id),"equip_uid":uid,"level":1,"owner_hero_id":0})
	for field: String in ["slot","set_id","exclusive_hero_id"]:
		e[field] = int(spec.get(field,0))
	gear[uid] = e
	return e

func _upgrade(id: int, star: bool) -> Dictionary:
	if not heroes.has(id):
		return {"code":Code.ERR_HERO_NOT_OWNED}
	var h: Dictionary = heroes[id]
	var cost: Dictionary = Data.cost(h,star)
	if cost.is_empty():
		return {"code":Code.ERR_HERO_MAX_STAR if star else Code.ERR_HERO_MAX_RARITY}
	var item: Dictionary = items[int(Data.hero(id).fragment_id)]
	if item.count < cost.fragments:
		return {"code":Code.ERR_FRAGMENT_NOT_ENOUGH}
	if gold < cost.gold:
		return {"code":Code.ERR_CURRENCY_NOT_ENOUGH}
	item.count -= cost.fragments
	gold -= cost.gold
	if star:
		h.star += 1
	else:
		h.rarity = cost.target
	_recalc(h)
	return {"hero":h,"remaining":item,"gold":gold}

func _wear(id: int, uid: int) -> Dictionary:
	if not heroes.has(id):
		return {"code":Code.ERR_HERO_NOT_OWNED}
	if not gear.has(uid):
		return {"code":Code.ERR_EQUIP_NOT_FOUND}
	var e: Dictionary = gear[uid]
	if e.exclusive_hero_id not in [0,id]:
		return {"code":Code.ERR_EQUIP_HERO_MISMATCH}
	var h: Dictionary = heroes[id]
	var affected: Array = [h]
	var changed: Array = [e]
	var previous: int = h.equip_uids[e.slot]
	if previous != uid:
		if e.owner_hero_id:
			var other: Dictionary = heroes[e.owner_hero_id]
			other.equip_uids[e.slot] = 0
			affected.append(other)
		if previous:
			gear[previous].owner_hero_id = 0
			changed.append(gear[previous])
		e.owner_hero_id = id
		h.equip_uids[e.slot] = uid
		for hero: Dictionary in affected:
			_recalc(hero)
	return {"heroes":affected,"equips":changed}

func _recalc(h: Dictionary) -> void:
	var tier: Dictionary = Data.TIERS.data[Data.GRADES.find(h.rarity)]
	var base: Dictionary = Data.hero(h.hero_id).base
	var scale: int = int(tier.scale)*(10000+(h.star-1)*int(Data.GROWTH.data.star_bonus))
	var sources: Array = []
	for uid: int in h.equip_uids:
		if uid:
			sources.append(gear[uid])
			sources.append_array(gear[uid].get("affixes",[]))
	var counts: Dictionary = Data.set_counts(gear.values(),h.hero_id)
	for sid: int in counts:
		for bonus: Dictionary in Data.find(Data.SETS.data,sid).bonuses:
			if bonus.pieces <= counts[sid]:
				sources.append(bonus)
	var a: Dictionary = {}
	for stat: String in Data.STATS:
		var raw: int = int(base[stat])*scale/100000000
		var pct: int = 10000
		for source: Dictionary in sources:
			raw += int(source.get("flat",{}).get(stat,0))
			pct += int(source.get("pct",{}).get(stat,0))
		a[stat] = raw*pct/10000
	h.attr = a
	h.power = a.hp+10*a.atk+8*a.def+5*a.spd
