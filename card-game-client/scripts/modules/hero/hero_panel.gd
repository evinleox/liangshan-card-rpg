extends "res://scripts/ui/page.gd"

const Portrait = preload("res://scripts/modules/hero/portrait.gd")
var portrait: Portrait
var equipped: Dictionary = {}
var counts: Dictionary = {}
var active_styles: Array[StyleBoxFlat] = []
var phase: float = 0.0
var draft: Array[int] = []
var picked: int = -1
var formation_open: bool = false
var slots: Array[Button] = []

func build() -> void:
	clear_page()
	slots.clear()
	active_styles.clear()
	equipped.clear()
	header(tr("TXT_TOWN_ALT"),go.bind(LOBBY))
	button(page,tr("UI_FORMATION"),1091,95,164,52,_formation,true)
	_roster()
	var id: int = state.selected
	var spec: Dictionary = Data.hero(id)
	var h: Dictionary = state.hero(id)
	var owned: bool = not h.is_empty()
	if not owned:
		h = {"rarity":"R","star":1,"attr":spec.base,"power":0}
	counts = Data.set_counts(state.equips,id)
	for e: Dictionary in state.equips:
		if e.owner_hero_id == id:
			equipped[e.slot] = e
	var center: Panel = panel(page,254,95,618,610,Color("101a1cdc"))
	label(center,"%s   ·   %s" % [tr("HERO_%d_TITLE" % id),tr("HERO_%d_NAME" % id)],0,8,618,50,30,PAPER)
	label(center,"%s     %s    %s" % [lang.content(spec.role),h.rarity,"★".repeat(h.star)+"☆".repeat(5-h.star)],0,55,618,30,19,GOLD)
	portrait = Portrait.new()
	portrait.position = Vector2(145,94)
	portrait.size = Vector2(328,327)
	center.add_child(portrait)
	portrait.setup(id)
	for slot: int in 10:
		_slot(center,slot,owned)
	label(center,tr("TXT_POWER_D") % h.power if owned else tr("TXT_NOT_OWNED_PREVIEW"),150,427,318,39,23,PAPER)
	var i: int = 0
	for stat: String in Data.STATS:
		label(center,tr(Data.STATS[stat])+"  "+str(int(h.attr[stat])),9+150*i,473,148,40,18,MINT)
		i += 1
	if owned:
		_sets(center)
	else:
		var amount: int = state.fragments(int(spec.fragment_id))
		button(center,tr("TXT_RECRUIT_D_OF_D") % [amount,spec.need_fragments],152,531,314,56,_synthesize,true)
	_skills(h,owned)
	if formation_open:
		_formation()

func _roster() -> void:
	var left: Panel = panel(page,16,95,225,610)
	label(left,tr("TXT_HEROES_D_OF_D") % [state.heroes.size(),Data.HEROES.data.size()],0,7,225,50,22,PAPER)
	var i: int = 0
	for spec: Dictionary in Data.HEROES.data:
		var id: int = int(spec.id)
		var h: Dictionary = state.hero(id)
		var text: String = "%d/%d" % [state.fragments(int(spec.fragment_id)),spec.need_fragments] if h.is_empty() else tr("TXT_S_D") % [h.rarity,h.star]
		var b: Button = button(left,tr("HERO_%d_NAME" % id)+"    "+text,12,60+i*54,201,49,_select.bind(id),id==state.selected)
		if h.is_empty() and id != state.selected:
			b.modulate = Color("8c979f")
		i += 1

func _select(id: int) -> void:
	if busy:
		return
	state.selected = id
	build()

func _slot(parent: Panel,slot: int,owned: bool) -> void:
	var e: Dictionary = equipped.get(slot,{})
	var b: Button = button(parent,"",14 if slot < 5 else 477,93+slot%5*74,127,66,_gear.bind(slot),false,15)
	b.disabled = not owned and slot != 0
	slots.append(b)
	if e.is_empty():
		var frame: Panel = Panel.new()
		frame.theme_type_variation = "SlotFrame"
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(frame)
		frame.position = Vector2(3,3)
		frame.size = Vector2(60,60)
		label(frame,"＋",0,0,60,60,23,GOLD)
	else:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
		var art: Icon = gear_icon(b,spec,3,3,60)
		art.caption.text = tr("TXT_WORN")
		art.caption.add_theme_font_size_override("font_size",12)
		b.tooltip_text = gear_name(spec)
	label(b,tr(Data.SLOTS[slot]).replace(" ","\n"),61,3,65,60,17,PAPER)
	if counts.get(e.get("set_id",0),0) >= 3:
		var style: StyleBoxFlat = box(Color("27322c"),GOLD)
		style.set_border_width_all(2)
		b.add_theme_stylebox_override("normal",style)
		active_styles.append(style)

func _process(delta: float) -> void:
	phase += delta
	for i: int in active_styles.size():
		active_styles[i].border_color = Color("996c22").lerp(Color("ffea92"),0.5+0.5*sin(phase*3.2-i*0.68))

func _sets(parent: Panel) -> void:
	var lines: PackedStringArray = []
	for sid: int in counts:
		var spec: Dictionary = Data.find(Data.SETS.data,sid)
		var count: int = counts[sid]
		var parts: PackedStringArray = []
		for bonus: Dictionary in spec.bonuses:
			if count >= bonus.pieces:
				parts.append(tr("TXT_D_PC_S_S") % [bonus.pieces,Data.attributes(bonus),lang.content(bonus.get("skill",""))])
		lines.append("%s %d/%d   %s" % [tr("SET_%d_NAME" % spec.id),count,spec.bonuses.back().pieces,"  ".join(parts)])
	if lines.is_empty():
		lines.append(tr("TXT_EQUIP_3_OR_6_PIECES_OF_A_SET_FOR_BONUSES"))
	button(parent,"\n".join(lines),14,517,590,80,_set_details,false,15 if lines.size() <= 3 else 13)

func _set_details() -> void:
	var p: Panel = dialog(tr("TXT_GEAR_SETS"),670,545)
	var y: int = 68
	for spec: Dictionary in Data.SETS.data:
		var count: int = counts.get(int(spec.id),0)
		label(p,tr("TXT_S_D_EQUIPPED") % [tr("SET_%d_NAME" % spec.id),count],30,y,610,31,18,PAPER,true)
		y += 33
		for bonus: Dictionary in spec.bonuses:
			var text: String = tr("TXT_D_PC_S_S_ALT") % [bonus.pieces,Data.attributes(bonus),lang.content(bonus.get("skill",""))]
			if bonus.has("rage"):
				text += tr("TXT_INITIAL_RAGE_D") % bonus.rage
			if bonus.has("buff"):
				text += tr("TXT_OPENING_ATK_S_D_TURNS") % [Data.percent(int(bonus.buff.value)),bonus.buff.duration]
			label(p,text,43,y,600,30,17,MINT if count>=bonus.pieces else MUTED,true)
			y += 33
		y += 21

func _skills(h: Dictionary,owned: bool) -> void:
	var side: Panel = panel(page,885,158,379,547)
	button(page,tr("TXT_INVENTORY"),886,95,193,52,_bag)
	for i: int in 4:
		var skill: Dictionary = Data.find(Data.SKILLS.data,state.selected*10+i+1)
		var card: Panel = panel(side,12,12+i*100,355,94,Color("1c3031"),GOLD if i==3 else Color("405450"))
		label(card,(tr("TXT_ULTIMATE_ALT") if i==3 else tr("TXT_SKILL")+str(i+1))+"    "+tr("SKILL_%d" % skill.id),15,4,331,31,19,PAPER,true)
		label(card,Data.skill_text(skill,h),15,34,334,56,16,MINT,true)
	var count: int = state.fragments(int(Data.hero(state.selected).fragment_id))
	label(side,tr("TXT_HERO_SHARDS_D") % count,10,412,359,49,18,MUTED)
	for i: int in 2:
		var full: bool = Data.cost(h,i==1).is_empty()
		var b: Button = button(side,[tr("UI_UPGRADE_RARITY"),tr("UI_UPGRADE_STAR")][i]+(tr("TXT_MAX") if full else ""),13+i*181,471,172,59,_upgrade.bind(i==1),true,21)
		b.disabled = full or not owned
		if b.disabled:
			b.modulate.a = 0.5

func _upgrade(star: bool) -> void:
	var h: Dictionary = state.hero(state.selected)
	var cost: Dictionary = Data.cost(h,star)
	if cost.is_empty():
		return
	var p: Panel = dialog(tr("UI_UPGRADE_STAR") if star else tr("UI_UPGRADE_RARITY"),510,330)
	var held: int = state.fragments(int(Data.hero(state.selected).fragment_id))
	label(p,"%s   →   %s" % [str(h.star)+tr("TXT_STARS") if star else h.rarity,cost.target],0,67,510,55,28,PAPER)
	label(p,tr("TXT_HERO_SHARDS_D_OF_D") % [held,cost.fragments],0,126,510,42,19,MINT if held>=cost.fragments else Color.SALMON)
	label(p,tr("TXT_GOLD_D_OF_D") % [state.player.gold,cost.gold],0,170,510,42,19,MINT if state.player.gold>=cost.gold else Color.SALMON)
	var cmd: int = Cmd.CMD_UPGRADE_HERO_STAR_REQ if star else Cmd.CMD_UPGRADE_HERO_RARITY_REQ
	button(p,tr("TXT_CONFIRM_STAR_UP") if star else tr("TXT_CONFIRM_ASCENT"),120,242,270,59,send.bind(cmd,{"hero_id":state.selected}),true)

func _synthesize() -> void:
	send(Cmd.CMD_SYNTHESIZE_HERO_REQ,{"hero_id":state.selected})

func _bag() -> void:
	var p: Panel = dialog(tr("TXT_INVENTORY"),790,590)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(30,77)
	scroll.size = Vector2(735,480)
	p.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	scroll.add_child(grid)
	for e: Dictionary in state.equips:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
		var item: Button = button(grid,"",0,0,138,154,_inspect.bind(e))
		item.custom_minimum_size = Vector2(138,154)
		gear_icon(item,spec,24,5,90)
		label(item,gear_name(spec),2,94,134,28,16,PAPER)
		label(item,lang.content(Data.hero(e.owner_hero_id).get("name",tr("TXT_UNUSED"))),2,119,134,28,14,MINT)
	if state.equips.is_empty():
		label(p,tr("TXT_NO_GEAR"),0,240,790,80,22,MUTED)

func _inspect(e: Dictionary) -> void:
	if e.exclusive_hero_id and e.exclusive_hero_id != state.selected:
		_select(e.exclusive_hero_id)
	_gear(e.slot)

func _gear(slot: int) -> void:
	var p: Panel = dialog(tr(Data.SLOTS[slot])+tr("TXT_GEAR_DETAILS"),720,590)
	var candidates: Array[Dictionary] = []
	for e: Dictionary in state.equips:
		if e.slot == slot and e.exclusive_hero_id in [0,state.selected]:
			candidates.append(e)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(18,75)
	scroll.size = Vector2(684,390 if slot == 0 else 482)
	p.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	scroll.add_child(rows)
	if candidates.is_empty():
		var empty: Label = label(rows,tr("TXT_NO_ELIGIBLE_GEAR"),0,0,650,100,20,MUTED)
		empty.custom_minimum_size = Vector2(650,100)
	for e: Dictionary in candidates:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
		var row: Panel = panel(rows,0,0,650,149,JADE)
		row.custom_minimum_size = Vector2(650,149)
		var owner: String = lang.content(Data.hero(e.owner_hero_id).get("name",tr("TXT_BAG")))
		gear_icon(row,spec,10,27,94)
		label(row,"%s   ·   %s    #%d" % [gear_name(spec),owner,e.equip_uid],113,6,372,36,20,PAPER,true)
		label(row,tr("TXT_STATS")+Data.attributes(e),113,45,372,32,17,MINT,true)
		var affixes: PackedStringArray = []
		for a: Dictionary in e.affixes:
			affixes.append(Data.attributes(a))
		label(row,tr("TXT_BONUSES")+("    ".join(affixes) if not affixes.is_empty() else tr("TXT_NONE")),113,81,372,46,16,Color.WHITE,true)
		if e.owner_hero_id == state.selected:
			button(row,tr("UI_UNEQUIP"),492,44,134,57,send.bind(Cmd.CMD_UNEQUIP_ITEM_REQ,{"hero_id":state.selected,"slot":slot}))
		elif not state.hero(state.selected).is_empty():
			button(row,tr("TXT_TRANSFER") if e.owner_hero_id else tr("UI_EQUIP"),492,44,134,57,send.bind(Cmd.CMD_EQUIP_ITEM_REQ,{"hero_id":state.selected,"equip_uid":e.equip_uid}),true)
	if slot == 0:
		var spec: Dictionary = Data.weapon(state.selected)
		var count: int = state.fragments(int(spec.fragment_id))
		gear_icon(p,spec,24,481,78)
		label(p,tr("TXT_S_SHARDS_D_OF_D") % [gear_name(spec),count,spec.need_fragments],106,490,350,59,19,PAPER)
		button(p,tr("TXT_FORGE_WEAPON"),467,490,211,59,send.bind(Cmd.CMD_SYNTHESIZE_WEAPON_REQ,{"equip_cfg_id":int(spec.id)}),true)

func _formation() -> void:
	formation_open = true
	draft.assign([0,0,0,0,0])
	for member: Dictionary in state.formation(state.formation_type):
		draft[member.pos-1] = member.hero_id
	picked = -1
	_draw_formation()

func _close_formation() -> void:
	formation_open = false
	close_modal()

func _switch(kind: int) -> void:
	state.formation_type = kind
	_formation()

func _draw_formation() -> void:
	var p: Panel = dialog(tr("UI_FORMATION"),846,610,_close_formation)
	for i: int in 2:
		button(p,[tr("TXT_CAMPAIGN_ALT"),tr("TXT_ARENA_DEFENSE")][i],180+i*193,12,180,49,_switch.bind(i+1),state.formation_type==i+1)
	label(p,tr("TXT_SELECT_A_SLOT_TO_SWAP_POSITIONS_OR_CHOOSE_A_RESERVE_BELOW"),0,77,846,36,18,MUTED)
	for i: int in 5:
		var x: int = 218+211*i if i < 2 else 112+(i-2)*211
		button(p,"%d  ·  %s\n%s" % [i+1,tr("TXT_FRONT") if i<2 else tr("TXT_BACK"),lang.content(Data.hero(draft[i]).get("name",tr("TXT_EMPTY")))],x,126 if i<2 else 222,195,82,_pick.bind(i),picked==i)
	for i: int in state.heroes.size():
		var id: int = state.heroes[i].hero_id
		var b: Button = button(p,tr("HERO_%d_NAME" % id)+("  ✓" if id in draft else ""),26+i%5*160,337+floori(i/5.0)*62,151,52,_assign.bind(id))
		if id not in draft:
			b.modulate = Color("abdbff")
	button(p,tr("TXT_REMOVE"),133,514,150,57,_assign.bind(0))
	button(p,tr("TXT_RESET"),306,514,150,57,_formation)
	button(p,tr("TXT_SAVE_FORMATION"),480,514,226,57,_save,true)

func _pick(index: int) -> void:
	if picked < 0:
		picked = index
	else:
		var old: int = draft[index]
		draft[index] = draft[picked]
		draft[picked] = old
		picked = -1
	_draw_formation()

func _assign(id: int) -> void:
	if picked < 0:
		notice(tr("TXT_SELECT_A_SLOT_FIRST"))
		return
	var old: int = draft.find(id)
	if old >= 0 and id != 0:
		draft[old] = draft[picked]
	draft[picked] = id
	picked = -1
	_draw_formation()

func _save() -> void:
	var members: Array = []
	for i: int in 5:
		if draft[i]:
			members.append({"pos":i+1,"hero_id":draft[i]})
	var error: int = Data.formation_error(members,state.heroes)
	if error:
		notice(_message(error))
		return
	formation_open = false
	send(Cmd.CMD_SET_FORMATION_REQ,{"formation":{"type":state.formation_type,"members":members}})
