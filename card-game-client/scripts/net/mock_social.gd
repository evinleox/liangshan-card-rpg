extends RefCounted

const PB = preload("res://scripts/net/pb_messages.gd")
const C = PB.CmdID
const E = PB.ErrorCode
const Data = preload("res://scripts/hero_data.gd")
const Daily = preload("res://assets/configs/quests.json")
const EVENTS: Dictionary = {C.CMD_PVE_CHALLENGE_REQ:"campaign",C.CMD_ARENA_CHALLENGE_REQ:"arena",
	C.CMD_CROSS_BOSS_CHALLENGE_REQ:"cross_boss",C.CMD_SYNTHESIZE_HERO_REQ:"gacha",C.CMD_UPGRADE_HERO_RARITY_REQ:"gacha",C.CMD_UPGRADE_HERO_STAR_REQ:"gacha",C.CMD_GACHA_DRAW_REQ:"gacha",C.CMD_SHOP_BUY_REQ:"shop"}
const WEEK: int = 604800
var owner_ref: WeakRef
var game: RefCounted:
	get: return owner_ref.get_ref()
var tasks: Array = []
var activity: int
var claimed: Array = []
var mails: Array = []
var history: Array = []
var pushes: Array[Dictionary] = []
var reports: Dictionary = {}
var serial: int = 0
var message_id: int = 0
var last_send: int = -2000

func _init(session: RefCounted) -> void:
	owner_ref = weakref(session)
	deliver("F21_WELCOME","F21_LETTER",Daily.data[0].welcome,false)
	for i: int in 4:
		_message("world","F21_CHAT_%d" % i, [1001,1007,1008,1005][i], "",false)
	var key: String = _archive(game._report("full1"),"STAGE_1_NAME")
	_message("world","",1002,key,false)
	_message("system","F21_NOTICE",0,"",true)

func reset_day() -> void:
	tasks.clear()
	activity = 0
	claimed.clear()
	for q: Dictionary in Daily.data[0].quests:
		tasks.append({"quest_id":int(q.id),"target":int(q.target),"progress":int(q.event=="login"),"claimed":false})

func record(cmd: int,q: Dictionary,result: Dictionary) -> void:
	if cmd not in EVENTS:
		return
	for spec: Dictionary in Daily.data[0].quests:
		if spec.event==EVENTS[cmd]:
			var entry: Dictionary = Data.find(tasks,int(spec.id),"quest_id")
			entry.progress = mini(entry.target,entry.progress+int(q.get("count",1)))
	if result.has("report"):
		var place: String = "CITY_"+str(EVENTS[cmd]).to_upper()
		if cmd==C.CMD_PVE_CHALLENGE_REQ:
			place = "STAGE_%d_NAME" % q.stage_id
		result.replay_id = _archive(result.report,place)
	if result.get("rank",0)==1 and cmd==C.CMD_ARENA_CHALLENGE_REQ and result.report.attacker_won:
		_message("system","F21_LEADER",0)

func _archive(report: Dictionary,place: String) -> String:
	serial += 1
	var key: String = "demo-%d" % serial
	if reports.size()>=200:
		reports.erase(reports.keys()[0])
	var summary: String = ("F21_WIN" if report.attacker_won else "F21_FIGHT")+"|"+place
	reports[key] = {"report":report.duplicate(true),"summary":summary,"replay_id":key,"expires":Time.get_unix_time_from_system()+WEEK}
	return key

func _quest(cmd: int,q: Dictionary) -> Dictionary:
	if cmd==C.CMD_QUEST_LIST_REQ:
		return {"day_key":Time.get_date_string_from_unix_time(game.day*86400),"activity":activity,"quests":tasks,"claimed_chests":claimed}
	if cmd==C.CMD_QUEST_CLAIM_REQ:
		var item: Dictionary = Data.find(tasks,q.quest_id,"quest_id")
		if item.is_empty():
			return {"code":E.ERR_CONFIG_NOT_FOUND}
		if item.claimed:
			return {"code":E.ERR_ALREADY_CLAIMED}
		if item.progress<item.target:
			return {"code":E.ERR_QUEST_INCOMPLETE}
		var spec: Dictionary = Data.find(Daily.data[0].quests,q.quest_id)
		item.claimed = true
		activity += int(spec.activity)
		return {"activity":activity,"rewards":game._grant(spec.rewards)}
	var chest: Dictionary = Data.find(Daily.data[0].chests,q.threshold,"threshold")
	if chest.is_empty():
		return {"code":E.ERR_CONFIG_NOT_FOUND}
	if q.threshold in claimed:
		return {"code":E.ERR_ALREADY_CLAIMED}
	if activity<q.threshold:
		return {"code":E.ERR_QUEST_INCOMPLETE}
	claimed.append(q.threshold)
	return {"rewards":game._grant(chest.rewards)}

func unread() -> int:
	var count: int = 0
	for mail: Dictionary in mails:
		if not mail.read:
			count += 1
	return count

func deliver(title: String,body: String,items: Array,notify: bool = true) -> void:
	var now: int = int(Time.get_unix_time_from_system())
	serial += 1
	var mail: Dictionary = {"mail_id":serial,"title":title,"content":body,"sender":"F21_SENDER","created_at":now,
		"expire_at":now+WEEK,"read":false,"claimed":false,"attachments":items.duplicate(true)}
	mails.push_front(mail)
	if notify:
		pushes.append({"cmd":C.CMD_MAIL_NOTIFY,"data":{"unread_count":unread(),"latest":mail.duplicate(true)}})

func _mail(cmd: int,q: Dictionary) -> Dictionary:
	var now: int = int(Time.get_unix_time_from_system())
	mails = mails.filter(func(m: Dictionary) -> bool: return m.expire_at>now)
	if cmd==C.CMD_MAIL_LIST_REQ:
		return {"mails":mails,"unread_count":unread()}
	var ids: Array = []
	var rewards: Array = []
	for mail: Dictionary in mails:
		if q.mail_id and q.mail_id!=mail.mail_id:
			continue
		if cmd==C.CMD_MAIL_CLAIM_REQ:
			if mail.claimed:
				if q.mail_id:
					return {"code":E.ERR_ALREADY_CLAIMED}
				continue
			mail.read = true
			mail.claimed = true
			rewards.append_array(mail.attachments)
		else:
			if not mail.claimed and not mail.attachments.is_empty():
				if q.mail_id:
					return {"code":E.ERR_MAIL_UNCLAIMED}
				continue
			if not q.mail_id and not mail.read:
				continue
		ids.append(mail.mail_id)
	if q.mail_id and ids.is_empty():
		return {"code":E.ERR_MAIL_NOT_FOUND}
	if cmd==C.CMD_MAIL_CLAIM_REQ:
		return {"claimed_ids":ids,"rewards":game._grant(rewards)}
	mails = mails.filter(func(m: Dictionary) -> bool: return not m.mail_id in ids)
	return {"deleted_ids":ids}

func _message(channel: String,content: String,avatar: int,key: String = "",notify: bool = true) -> Dictionary:
	message_id += 1
	var nick: String = "HERO_%d_NAME" % avatar if avatar else "F21_SYSTEM"
	var message: Dictionary = {"msg_id":message_id,"channel":channel,"sender_uid":-avatar,"sender_name":nick,
		"sender_avatar":avatar,"content":content,"sent_at":int(Time.get_unix_time_from_system()),
		"replay_id":key,"replay_summary":reports.get(key,{}).get("summary","")}
	if notify and channel=="world":
		message.sender_uid = 10001
		message.sender_name = game.player.nickname
		message.sender_title_id = game.worn
	history.append(message)
	if history.size()>50:
		history.pop_front()
	if notify:
		pushes.append({"cmd":C.CMD_CHAT_NOTIFY,"data":{"message":message}})
	return message

func handle(cmd: int,q: Dictionary) -> Dictionary:
	match cmd:
		C.CMD_QUEST_LIST_REQ,C.CMD_QUEST_CLAIM_REQ,C.CMD_QUEST_CHEST_CLAIM_REQ:
			return _quest(cmd,q)
		C.CMD_MAIL_LIST_REQ,C.CMD_MAIL_CLAIM_REQ,C.CMD_MAIL_DELETE_REQ:
			return _mail(cmd,q)
		C.CMD_CHAT_HISTORY_REQ:
			return {"messages":history.slice(-clampi(q.limit if q.limit else 50,1,50))}
		C.CMD_CHAT_SEND_REQ,C.CMD_REPLAY_GET_REQ:
			var key: String = q.replay_id
			if (cmd==C.CMD_REPLAY_GET_REQ or key!="") and (not reports.has(key) or reports[key].expires<=Time.get_unix_time_from_system()):
				return {"code":E.ERR_REPLAY_NOT_FOUND}
			if cmd==C.CMD_REPLAY_GET_REQ:
				return reports[key].duplicate(true)
			var content: String = q.content.strip_edges()
			if content.length()>120 or (content.is_empty() and key.is_empty()):
				return {"code":E.ERR_INVALID_ARGUMENT}
			if Time.get_ticks_msec()-last_send<2000:
				return {"code":E.ERR_CHAT_COOLDOWN}
			last_send = Time.get_ticks_msec()
			return {"message":_message("world",content,1002,key)}
	return {"code":E.ERR_UNKNOWN_CMD}
