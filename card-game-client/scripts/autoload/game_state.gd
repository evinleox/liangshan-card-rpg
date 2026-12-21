extends Node

signal changed(cmd: int)
const Data = preload("res://scripts/hero_data.gd")
const Modules = preload("res://assets/configs/modules.json")
var modules: Dictionary = Modules.data.duplicate()
var settlement: Dictionary = {}
var pending_battle: Dictionary = {}
var battle_return: String = ""
var pity: Dictionary = {}
var open_bag: bool = false
var selected: int = 1002
var formation_type: int = 1

const Cmd = preload("res://scripts/net/pb_messages.gd").CmdID
const Daily = preload("res://assets/configs/quests.json")
var bonds: Array = []
var daily: Dictionary = {}
var mails: Array = []
var unread: int = 0
var messages: Array = []
var announcements: Array[String] = []
var arena_top: Array = []
const CURRENCIES: Array[String] = ["gold","diamond","arena_coin","boss_coin"]
var player: Dictionary = {}
var heroes: Array = []
var equips: Array = []
var items: Array = []

func reset() -> void:
	bonds.clear()
	daily.clear()
	mails.clear()
	messages.clear()
	announcements.clear()
	unread = 0
	open_bag = false
	arena_top.clear()
	settlement = {}
	pending_battle = {}
	battle_return = ""
	pity.clear()
	selected = 1002
	formation_type = 1
	modules = Modules.data.duplicate()
	player = {}
	heroes = []
	equips = []
	items = []

func balance(kind: String) -> int:
	return player.get(kind,0) if kind in CURRENCIES else 0

func claimable() -> bool:
	if daily.is_empty():
		return false
	for q: Dictionary in daily.quests:
		if not q.claimed and q.progress>=q.target:
			return true
	for chest: Dictionary in Daily.data[0].chests:
		if daily.activity>=chest.threshold and int(chest.threshold) not in daily.claimed_chests:
			return true
	return false

func _chat(message: Dictionary,notify: bool) -> void:
	if message.is_empty() or not message.msg_id:
		return
	for prior: Dictionary in messages:
		if prior.msg_id==message.msg_id:
			return
	messages.append(message.duplicate(true))
	messages.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.msg_id<b.msg_id)
	if messages.size()>50:
		messages.pop_front()
	if notify and message.channel=="system":
		announcements.append(message.content)
		if announcements.size()>10:
			announcements.pop_front()

func apply_response(cmd: int, data: Dictionary) -> void:
	match cmd:
		Cmd.CMD_BOND_LIST_RESP:
			bonds = data.bonds.duplicate(true)
		Cmd.CMD_EQUIP_ENHANCE_RESP,Cmd.CMD_EQUIP_REFORGE_RESP:
			_merge(equips,data.equip,"equip_uid")
			if data.get("hero",{}).get("hero_id",0):
				_merge(heroes,data.hero,"hero_id")
			player.gold = data.gold
			if data.has("diamond"):
				player.diamond = data.diamond
		Cmd.CMD_QUEST_LIST_RESP:
			daily = data.duplicate(true)
		Cmd.CMD_MAIL_LIST_RESP:
			mails = data.mails.duplicate(true)
			unread = data.unread_count
		Cmd.CMD_MAIL_NOTIFY:
			unread = data.unread_count
			if data.has("latest") and data.latest.get("mail_id",0):
				_merge(mails,data.latest,"mail_id")
				mails.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.mail_id>b.mail_id)
		Cmd.CMD_CHAT_HISTORY_RESP:
			for row: Dictionary in data.messages:
				_chat(row,false)
		Cmd.CMD_CHAT_NOTIFY,Cmd.CMD_CHAT_SEND_RESP:
			if data.has("message"):
				_chat(data.message,cmd==Cmd.CMD_CHAT_NOTIFY)
		Cmd.CMD_ARENA_RANK_RESP:
			arena_top = data.entries.slice(0,3,1,true)
		Cmd.CMD_ARENA_CHALLENGE_RESP:
			player.pvp_score = data.score
			arena_top.clear()
		Cmd.CMD_PLAYER_INFO_RESP:
			player = data.duplicate(true)
			player.merge({"arena_coin":0,"boss_coin":0})
		Cmd.CMD_HERO_LIST_RESP:
			heroes = data.heroes.duplicate(true)
		Cmd.CMD_BAG_LIST_RESP:
			equips = data.equips.duplicate(true)
			items = data.items.duplicate(true)
		Cmd.CMD_EQUIP_ITEM_RESP:
			for h: Dictionary in data.heroes:
				_merge(heroes,h,"hero_id")
			for e: Dictionary in data.equips:
				_merge(equips,e,"equip_uid")
		Cmd.CMD_UNEQUIP_ITEM_RESP:
			_merge(heroes,data.hero,"hero_id")
			_merge(equips,data.equip,"equip_uid")
		Cmd.CMD_SET_FORMATION_RESP:
			_merge(player.formations,data.formation,"type")
		Cmd.CMD_SYNTHESIZE_WEAPON_RESP:
			_merge(equips,data.equip,"equip_uid")
			_merge(items,data.remaining,"item_id")
		Cmd.CMD_SYNTHESIZE_HERO_RESP, Cmd.CMD_UPGRADE_HERO_RARITY_RESP, Cmd.CMD_UPGRADE_HERO_STAR_RESP:
			_merge(heroes,data.hero,"hero_id")
			_merge(items,data.remaining,"item_id")
			if data.has("gold"):
				player.gold = data.gold
		_:
			return
	changed.emit(cmd)

func _merge(rows: Array, row: Dictionary, key: String) -> void:
	for i: int in rows.size():
		if rows[i][key] == row[key]:
			rows[i] = row.duplicate(true)
			return
	rows.append(row.duplicate(true))

func hero(id: int) -> Dictionary:
	return Data.find(heroes,id,"hero_id")

func fragments(id: int) -> int:
	return Data.find(items,id,"item_id").get("count",0)

func formation(kind: int) -> Array:
	return Data.find(player.get("formations",[]),kind,"type").get("members",[])

func lead_hero() -> int:
	for member: Dictionary in formation(1):
		if member.pos==1 and not hero(member.hero_id).is_empty():
			return member.hero_id
	return heroes[0].hero_id if not heroes.is_empty() else 0

func power() -> int:
	var total: int = 0
	for member: Dictionary in formation(1):
		total += hero(member.hero_id).get("power",0)
	return total

func badge() -> String:
	for title: Dictionary in player.get("titles",[]):
		var left: int = title.expire_at-int(Time.get_unix_time_from_system())
		if title.title_id == player.equipped_title_id and left > 0:
			return tr("TXT_S_DD") % [tr("TITLE_%d" % title.title_id),ceili(left/86400.0)]
	return tr("TXT_NO_TITLE")
