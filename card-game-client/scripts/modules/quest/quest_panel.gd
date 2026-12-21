extends "res://scripts/modules/gameplay.gd"

const Gate = preload("res://scripts/lobby/feature_gate.gd")
const Daily = preload("res://assets/configs/quests.json")
var chests: Dictionary[int,Button] = {}
var tasks: Dictionary[int,Button] = {}
var meter: ProgressBar

func _init() -> void:
	title = "F21_QUEST"
	queries = {C.CMD_QUEST_LIST_REQ:{}}

func draw_panel() -> void:
	var daily: Dictionary = info[C.CMD_QUEST_LIST_RESP]
	chests.clear()
	tasks.clear()
	var header: Panel = panel(page,48,108,1184,120)
	header.add_theme_stylebox_override("panel",painted_box("ui_silk_card",24,20))
	brush(header,tr("F21_ACTIVITY"),18,15,182,42,26)
	label(header,"%d / 100" % daily.activity,18,54,182,56,31,Color("ffda88"))
	meter = progress(header,219,60,873,daily.activity,100)
	for spec: Dictionary in Daily.data[0].chests:
		var limit: int = int(spec.threshold)
		var ready: bool = limit<=daily.activity and limit not in daily.claimed_chests
		var x: int = roundi(219+873*limit/100.0)
		var box: Button = button(header,"",x-56,5,112,108,action.bind(C.CMD_QUEST_CHEST_CLAIM_REQ,{"threshold":limit}))
		box.flat = true
		for mode: String in ["normal","hover","pressed","disabled"]:
			box.add_theme_stylebox_override(mode,StyleBoxEmpty.new())
		chests[limit] = box
		box.disabled = not ready
		var rewards: PackedStringArray = []
		for r: Dictionary in spec.rewards:
			rewards.append(reward_text(r))
		box.tooltip_text = "\n".join(rewards)
		if ready:
			pulse(haze(box,Rect2(-19,-8,150,100),Color("ffb337da")),0.38,1.0,0.7)
		var prize: Icon = Icon.new()
		box.add_child(prize)
		prize.size = Vector2(82,73)
		prize.position = Vector2(15,0)
		prize.choices["chest_%d" % limit] = "res://assets/art/ui/chest_%d.png" % limit
		prize.bind("icon_diamond","res://assets/art/ui/icon_diamond.png","")
		if not ready:
			prize.modulate = Color("998975")
		var tag: String = str(limit)+"  "+(tr("F21_RECEIVED") if limit in daily.claimed_chests else tr("F21_BOX"))
		label(box,tag,4,71,104,34,17,PAPER)
		box.accessibility_name = tr("F21_CHEST")+" "+str(limit)
	var index: int = 0
	for task: Dictionary in daily.quests:
		var spec: Dictionary = Data.find(Daily.data[0].quests,task.quest_id)
		if spec.is_empty():
			continue
		var row: Panel = panel(page,48,242+index*77,1184,71)
		row.add_theme_stylebox_override("panel",painted_box("ui_silk_card",18,16))
		index += 1
		var mark: String = "icon_mod_"+spec.event.replace("_","")
		if spec.event=="login":
			mark = "icon_mod_quest"
		icon(row,mark,"ui","",21,5,60,60)
		brush(row,tr("F21_"+spec.event.to_upper()),89,8,200,55,24)
		progress(row,312,29,193,task.progress,task.target)
		label(row,"%d / %d" % [task.progress,task.target],516,9,89,52,19,PAPER)
		label(row,tr("F21_POINTS") % int(spec.activity),618,9,155,52,19,Color("ffda88"))
		for j: int in spec.rewards.size():
			var r: Dictionary = spec.rewards[j]
			icon(row,"icon_"+r.kind,"ui","",806+j*100,10,51,51)
			label(row,str(int(r.count)),860+j*100,8,104,54,20,PAPER,true)
		var done: bool = task.progress>=task.target
		var cmd: Callable = action.bind(C.CMD_QUEST_CLAIM_REQ,{"quest_id":task.quest_id}) if done else _visit.bind(spec.event)
		var caption: String = "F21_DONE" if task.claimed else ("F21_GET" if done else "F21_GO")
		var take: Button = button(row,tr(caption),995,9,163,53,cmd,done)
		take.disabled = task.claimed
		if not done or task.claimed:
			framed(take)
		else:
			pulse(take,0.78,1,0.85)
		tasks[task.quest_id] = take

func _visit(event: String) -> void:
	if event=="login":
		go(LOBBY)
	elif not busy and Gate.allow(state.modules,event,get_node("/root/UIManager")):
		var folder: String = event.replace("_","")
		go("res://scenes/modules/%s/%s_panel.tscn" % [folder,folder])
