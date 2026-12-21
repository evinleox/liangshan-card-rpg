extends "res://scripts/modules/gameplay.gd"

const Floors = preload("res://assets/configs/tower.json")
var selected: int = 0
var ranking_open: bool = false
var steps: Array[Button] = []
var challenge: Button
var sweep: Button
var rank_tab: Button
var dashboard: Panel
var tower: Dictionary
var current: int

func _init() -> void:
	title = "F22_TITLE"
	queries = {C.CMD_TOWER_INFO_REQ:{},C.CMD_TOWER_RANK_REQ:{"limit":50}}

func _background() -> Control:
	background_key = "bg_tower_pagoda"
	backdrop = TextureRect.new()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	get_node("/root/AssetManager").asset_updated.connect(_art_changed)
	_art_changed(background_key)
	return backdrop

func _art_changed(key: String) -> void:
	if key==background_key:
		backdrop.texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/env/bg_tower_pagoda.jpg")

func _paper(x: int,w: int) -> Panel:
	var sheet: Panel = panel(page,x,111,w,581)
	sheet.add_theme_stylebox_override("panel",painted_box("ui_silk_card",26,22))
	return sheet

func draw_panel() -> void:
	tower = info[C.CMD_TOWER_INFO_RESP]
	current = mini(tower.max_floor+1,tower.total_floors)
	var left: Panel = _paper(29,348)
	brush(left,tr("F22_NOW") % [current,tower.total_floors],15,9,318,58,30)
	var list: VBoxContainer = list_area(left,15,77,318,451)
	steps.clear()
	for n: int in range(1,tower.total_floors+1):
		var row: Dictionary = _spec(n)
		var b: Button = button(list,"",0,0,297,67,_select.bind(n))
		b.custom_minimum_size = b.size
		steps.append(b)
		brush(b,tr("F22_FLOOR") % n,7,7,116,53,22)
		if row.is_boss:
			icon(b,"avatar_%d" % row.boss_hero_id,"avatars","",125,6,54,54)
			label(b,tr("F22_BOSS"),180,8,110,51,16,Color("ffcf72"))
		elif n<=tower.max_floor:
			label(b,tr("F22_CLEAR"),135,8,148,51,17,PAPER)
		else:
			label(b,str(int(row.recommend_power)),130,8,152,51,18,PAPER)
	label(left,tr("F22_TIP"),15,536,318,32,16,PAPER)
	list.get_parent().set_deferred("scroll_vertical",maxi(0,(current-3)*74))
	dashboard = _paper(836,415)
	_select(current)

func _spec(n: int) -> Dictionary:
	if n==tower.max_floor+1 and tower.has("next_floor"):
		return tower.next_floor
	return Floors.data[n-1]

func _select(n: int) -> void:
	selected = n
	ranking_open = false
	for i: int in steps.size():
		framed(steps[i],i+1==n,12 if i+1==n else 16)
		steps[i].modulate = Color.WHITE if i+1 in [n,current] else Color("e1cdb3")
	_display()

func _tab(ranks: bool) -> void:
	ranking_open = ranks
	_display()

func _display() -> void:
	for child: Node in dashboard.get_children():
		dashboard.remove_child(child)
		child.queue_free()
	for i: int in 2:
		var tab: Button = button(dashboard,tr("F22_VIEW" if not i else "F22_RANK"),17+193*i,16,188,54,_tab.bind(i==1),false,22)
		tab.add_theme_font_override("font",InkTheme.brush_font())
		framed(tab,ranking_open==(i==1),12)
		if i:
			rank_tab = tab
	if ranking_open:
		_ranks()
		return
	var row: Dictionary = _spec(selected)
	var name_text: String = tr("F22_FLOOR") % selected
	if row.is_boss:
		name_text += "   ·   "+tr("HERO_%d_NAME" % row.boss_hero_id)
	brush(dashboard,name_text,12,85,391,56,32)
	label(dashboard,tr("F22_POWER")+"   %d" % row.recommend_power,23,145,369,36,20,Color("ffcf78"))
	brush(dashboard,tr("F22_FIRST"),25,187,365,41,23)
	var count: int = row.first_rewards.size()
	for i: int in count:
		var x: int = 208-63*count+i*126
		var reward: Dictionary = row.first_rewards[i]
		reward_icon(dashboard,reward,x+23,239,80)
		label(dashboard,reward_name(reward),x,322,126,30,16,PAPER)
		label(dashboard,"×%d" % reward.count,x,352,126,27,17,Color("ffd181"))
	var cleared: bool = tower.max_floor>=tower.total_floors
	challenge = button(dashboard,tr("F22_TOP" if cleared else "F22_CHALLENGE"),41,397,333,65,action.bind(C.CMD_TOWER_CHALLENGE_REQ,{"floor":current}),true,25)
	challenge.add_theme_font_override("font",InkTheme.brush_font())
	challenge.disabled = cleared
	sweep = button(dashboard,tr("F22_SWEPT" if tower.swept_today else "F22_SWEEP"),41,474,333,56,action.bind(C.CMD_TOWER_SWEEP_REQ,{}),false,21)
	framed(sweep)
	sweep.disabled = tower.swept_today or not tower.max_floor
	var rewards: PackedStringArray = []
	for r: Dictionary in tower.sweep_preview:
		rewards.append(reward_text(r))
	sweep.tooltip_text = "\n".join(rewards)
	label(dashboard,tr("F22_ZERO") if not tower.max_floor else tr("F22_SWEEP_REWARD")+"   "+"   ".join(rewards),19,535,377,32,16,PAPER)

func _ranks() -> void:
	var data: Dictionary = info[C.CMD_TOWER_RANK_RESP]
	brush(dashboard,tr("F22_ME")+"   "+(str(data.my_rank) if data.my_rank else "—"),16,81,383,53)
	var rows: VBoxContainer = list_area(dashboard,24,154,367,397)
	if data.entries.is_empty():
		label(rows,tr("TXT_NO_ENTRIES"),0,0,355,60,19,PAPER).custom_minimum_size = Vector2(355,60)
	for r: Dictionary in data.entries:
		var entry: Control = Control.new()
		entry.custom_minimum_size = Vector2(347,55)
		rows.add_child(entry)
		var tint: Color = [Color("ffce69"),Color("eee3cd"),Color("da955c")][r.rank-1] if r.rank in [1,2,3] else PAPER
		brush(entry,str(r.rank),0,0,50,52,25,tint)
		label(entry,r.nickname,58,0,163,52,18,tint,true)
		label(entry,tr("F22_FLOOR") % r.score,223,0,122,52,18,tint)
