extends "res://scripts/modules/hero/hero_bag.gd"

const Portrait = preload("res://scripts/modules/hero/portrait.gd")
var portrait: Portrait
var equipped: Dictionary = {}
var counts: Dictionary = {}
var active_styles: Array[StyleBoxTexture] = []
var phase: float = 0.0
var draft: Array[int] = []
var picked: int = -1
var formation_open: bool = false
var slots: Array[Button] = []

const Fonts = preload("res://scripts/ui/ink_theme.gd")
const Formation = preload("res://scripts/modules/hero/formation_stage.gd")
var field: Formation
var directory: ScrollContainer
var roster: Array[Button] = []
var skills: Array[Panel] = []
var upgrades: Array[Button] = []
var hall: TextureRect

func _background() -> Control:
	hall = TextureRect.new()
	hall.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hall.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var focus: ShaderMaterial = ShaderMaterial.new()
	focus.shader = preload("res://scripts/shaders/hero_stage_bg.gdshader")
	hall.material = focus
	get_node("/root/AssetManager").asset_updated.connect(_hall_art)
	_hall_art("hero_hall_bg")
	return hall

func _hall_art(key: String) -> void:
	if key=="hero_hall_bg":
		hall.texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/env/battle_arena_stage_25d.jpg")

func build() -> void:
	clear_page()
	slots.clear()
	roster.clear()
	skills.clear()
	upgrades.clear()
	active_styles.clear()
	equipped.clear()
	framed(button(page,tr("TXT_TOWN_ALT"),21,17,121,50,go.bind(LOBBY)))
	for i: int in 2:
		var x: int = 903+181*i
		var nav: Button = button(page,tr("F16_BAG" if i==0 else "UI_FORMATION"),x,17,170,50,_bag if i==0 else _formation,false,21)
		framed(nav)
		nav.add_theme_font_override("font",Fonts.brush_font())
	icon(page,"icon_gold","ui","",159,20,44,44)
	label(page,str(state.player.gold),205,18,116,48,19,PAPER,true)
	icon(page,"icon_diamond","ui","",734,20,44,44)
	label(page,str(state.player.diamond),779,18,112,48,19,PAPER,true)
	_roster()
	var id: int = state.selected
	var spec: Dictionary = Data.hero(id)
	var h: Dictionary = state.hero(id)
	var owned: bool = not h.is_empty()
	if not owned:
		h = {"rarity":spec.rarity,"star":1,"attr":spec.base,"power":0}
	counts = Data.set_counts(state.equips,id)
	for e: Dictionary in state.equips:
		if e.owner_hero_id == id:
			equipped[e.slot] = e
	var center: Control = Control.new()
	center.position = Vector2(262,0)
	center.size = Vector2(623,720)
	page.add_child(center)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nameplate: Label = label(center,"%s  ·  %s" % [tr("HERO_%d_TITLE" % id),tr("HERO_%d_NAME" % id)],78,10,467,58,40,PAPER)
	nameplate.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	nameplate.add_theme_constant_override("outline_size",5)
	haze(center,Rect2(148,465,327,65),Color("060b10ed"))
	portrait = Portrait.new()
	portrait.position = Vector2(94,57)
	portrait.size = Vector2(435,441)
	center.add_child(portrait)
	portrait.setup(id)
	_badge(center,lang.content(spec.role),"SSR",117,66,132)
	_badge(center,h.rarity,h.rarity,255,66,92)
	label(center,"★".repeat(h.star)+"☆".repeat(5-h.star),352,66,147,36,20,Color("ffce72"))
	for slot: int in 10:
		_slot(center,slot,owned)
	var plate: TextureRect = TextureRect.new()
	plate.texture = Bust.Art.frame(get_node("/root/AssetManager"),"battle_round_banner")
	plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	plate.position = Vector2(164,496)
	plate.size = Vector2(295,79)
	center.add_child(plate)
	var pwr: Label = label(plate,tr("TXT_POWER_D") % h.power if owned else tr("TXT_NOT_OWNED_PREVIEW"),40,0,215,79,26,PAPER)
	pwr.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	var i: int = 0
	for stat: String in Data.STATS:
		var cell: Label = label(center,tr(Data.STATS[stat])+"  "+str(int(h.attr[stat])),6+154*i,577,145,42,17,PAPER)
		cell.add_theme_stylebox_override("normal",painted_box("ui_ink_ribbon",18,8,Color("f0eadc")))
		cell.add_theme_constant_override("outline_size",3)
		i += 1
	if owned:
		_sets(center)
	else:
		var amount: int = state.fragments(int(spec.fragment_id))
		button(center,tr("TXT_RECRUIT_D_OF_D") % [amount,spec.need_fragments],155,639,314,56,_synthesize,true)
	_skills(h,owned)
	if state.open_bag:
		state.open_bag = false
		_bag()
	elif formation_open:
		_formation()

func _badge(parent: Control,caption: String,tier: String,x: int,y: int,w: int) -> void:
	var tint: Color = {"SSR":Color("ffda83"),"SR":Color("e1b0ff"),"R":Color("e9a47a")}[tier]
	var compact: bool = w <= 96
	var tag: Label = label(parent,caption,x,y,52 if compact else w,46 if compact else 38,20,tint)
	tag.add_theme_font_override("font",Fonts.brush_font())
	if compact:
		tag.add_theme_stylebox_override("normal",painted_box("ui_jade_tag",8,8,tint.lerp(Color.WHITE,0.35)))
	else:
		tag.add_theme_stylebox_override("normal",painted_box("ui_ink_ribbon",16,6,Color("f2ead8")))
	tag.add_theme_constant_override("outline_size",3)
	tag.add_theme_font_size_override("font_size",_fit(caption,(40 if compact else w-24),20))

func _roster() -> void:
	label(page,tr("F16_ROSTER")+"   %d / %d" % [state.heroes.size(),Data.HEROES.data.size()],13,77,235,38,20,PAPER)
	var offset: int = directory.scroll_vertical if is_instance_valid(directory) else 0
	directory = ScrollContainer.new()
	directory.position = Vector2(12,120)
	directory.size = Vector2(250,580)
	directory.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(directory)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation",6)
	directory.add_child(column)
	directory.set_deferred("scroll_vertical",offset)
	for i: int in Data.HEROES.data.size():
		var spec: Dictionary = Data.HEROES.data[i]
		var id: int = int(spec.id)
		var h: Dictionary = state.hero(id)
		var tier: String = h.get("rarity",spec.rarity)
		var b: Button = button(column,"",0,0,231,109,_select.bind(id))
		b.custom_minimum_size = b.size
		roster.append(b)
		var style: StyleBoxTexture = framed(b,id==state.selected,9)
		_bust(b,id,Vector2(10,11),86,h.is_empty())
		_badge(b,tier,tier,111,10,98)
		var title: Label = label(b,tr("HERO_%d_NAME" % id),96,46,126,30,24,PAPER)
		title.add_theme_font_override("font",Fonts.brush_font())
		if h.is_empty():
			var held: int = state.fragments(int(spec.fragment_id))
			progress(b,106,91,104,held,int(spec.need_fragments))
			label(b,"%d/%d" % [held,spec.need_fragments],104,74,110,18,14).add_theme_constant_override("outline_size",4)
			if held>=spec.need_fragments:
				var gleam: Tween = b.create_tween().set_loops()
				gleam.tween_property(style,"modulate_color",Color("fff1be"),0.8)
				gleam.tween_property(style,"modulate_color",Color("c8b99e"),0.8)
		else:
			label(b,"★".repeat(h.star),99,77,119,20,16,GOLD)

func _select(id: int) -> void:
	if busy:
		return
	state.selected = id
	build()

func _slot(parent: Control,slot: int,owned: bool) -> void:
	var e: Dictionary = equipped.get(slot,{})
	var b: Button = button(parent,"",20 if slot<5 else 524,99+slot%5*94,80,80,_gear.bind(slot))
	b.disabled = not owned and slot!=0
	slots.append(b)
	var style: StyleBoxTexture = framed(b,false,9)
	var active: bool = counts.get(e.get("set_id",0),0)>=3
	if e.is_empty():
		var art: Icon = gear_icon(b,Data.weapon(state.selected) if slot==0 else Data.find(Data.EQUIPS.data,slot,"slot"),2,2,76)
		art.modulate.a = 0.29
		b.tooltip_text = tr(Data.SLOTS[slot])
	else:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
		var art: Icon = gear_icon(b,spec,2,2,76)
		style.modulate_color = _quality(e).lerp(Color.WHITE,0.55)
		b.tooltip_text = gear_name(spec)
		if e.level>0:
			label(b,"+%d" % e.level,36,1,44,25,16,Color("ffcf75")).add_theme_constant_override("outline_size",4)
		if active:
			var glint: ShaderMaterial = ShaderMaterial.new()
			glint.shader = preload("res://scripts/shaders/slot_glint.gdshader")
			art.get_parent().material = glint
			active_styles.append(style)
	label(b,tr(Data.SLOTS[slot]),0,65,80,22,14,PAPER).add_theme_constant_override("outline_size",4)

func _process(delta: float) -> void:
	phase += delta
	for i: int in active_styles.size():
		active_styles[i].modulate_color = Color("c9b183").lerp(Color("fff2be"),0.5+0.5*sin(phase*3.2-i*0.68))

func _sets(parent: Control) -> void:
	var tags: PackedStringArray = []
	for sid: int in counts:
		var spec: Dictionary = Data.find(Data.SETS.data,sid)
		tags.append("%s  %d/%d" % [tr("SET_%d_NAME" % sid),counts[sid],spec.bonuses.back().pieces])
	var text: String = "     ·     ".join(tags) if tags else tr("TXT_EQUIP_3_OR_6_PIECES_OF_A_SET_FOR_BONUSES")
	var set_btn: Button = button(parent,text+"   ▸",44,640,535,52,_set_details)
	var rib: StyleBoxTexture = painted_box("ui_ink_ribbon",28,8,Color("f2ead8"))
	for mode: String in ["normal","hover","pressed","focus","disabled"]:
		var st: StyleBoxTexture = rib.duplicate() as StyleBoxTexture
		if mode=="hover": st.modulate_color = Color("fff6df")
		elif mode=="pressed": st.modulate_color = Color("d0c6b2")
		set_btn.add_theme_stylebox_override(mode,st)
	set_btn.add_theme_color_override("font_color",PAPER)
	set_btn.add_theme_constant_override("outline_size",3)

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
			label(p,text,43,y,600,30,17,PAPER if count>=bonus.pieces else Color("d6bf9e"),true)
			y += 33
		y += 21

func _skills(h: Dictionary,owned: bool) -> void:
	var side: Panel = panel(page,899,85,363,618)
	side.add_theme_stylebox_override("panel",painted_box("ui_card_ink",34,34,Color("dfd6c6")))
	var stitle: Label = label(side,tr("F16_SKILLS"),0,10,363,36,26,PAPER)
	stitle.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	for i: int in 4:
		var skill: Dictionary = Data.find(Data.SKILLS.data,state.selected*10+i+1)
		var ult: bool = i==3
		var card: Panel = panel(side,14,50+i*102,335,94)
		card.add_theme_stylebox_override("panel",painted_box("ui_silk_card",18,16,Color("f5dfa8") if ult else Color("d8d4ca")))
		skills.append(card)
		var stamp: Label = label(card,tr("F16_SEAL") if ult else "0"+str(i+1),10,12,48,48,17,Color("ffdf96") if ult else PAPER)
		stamp.add_theme_stylebox_override("normal",painted_box("ui_jade_tag",10,10,Color("d86e56") if ult else Color("dfc8a1")))
		label(card,tr("SKILL_%d" % skill.id),66,4,265,35,20,PAPER,true)
		var lines: PackedStringArray = Data.skill_text(skill,h).split("\n")
		for j: int in lines.size():
			var parts: PackedStringArray = lines[j].rsplit(" ",true,1)
			if j==0 and lines[j].ends_with("%") and parts.size()==2:
				label(card,parts[0],66,37,162,28,16,PAPER,true)
				label(card,parts[1],228,33,99,33,23,Color("ffce68"))
			else:
				label(card,lines[j],66,37+j*25,260,25,16,Color("ffce68") if lines[j].contains("%") else PAPER,true)
	var held: int = state.fragments(int(Data.hero(state.selected).fragment_id))
	for i: int in 2:
		var cost: Dictionary = Data.cost(h,i==1)
		var x: int = 12+i*175
		var need: int = cost.get("fragments",0)
		var price: int = cost.get("gold",0)
		var ready_now: bool = owned and need>0 and held>=need and state.player.gold>=price
		label(side,tr("TXT_HERO_SHARDS_D_OF_D") % [held,need] if need else tr("TXT_MAX"),x,461,163,29,16,PAPER)
		progress(side,x+9,495,145,held,need)
		if need:
			icon(side,"icon_gold","ui","",x+30,508,30,30)
			label(side,str(price),x+62,505,95,35,17,PAPER if state.player.gold>=price else Color.SALMON,true)
		if ready_now:
			pulse(haze(side,Rect2(x-13,523,189,97),Color("ffbb44ed")),0.26,1,0.85)
		var b: Button = button(side,tr("UI_UPGRADE_STAR" if i==1 else "UI_UPGRADE_RARITY"),x,543,163,60,_upgrade.bind(i==1),true,21)
		upgrades.append(b)
		b.disabled = cost.is_empty() or not owned

func _upgrade(star: bool) -> void:
	var h: Dictionary = state.hero(state.selected)
	var cost: Dictionary = Data.cost(h,star)
	if cost.is_empty():
		return
	var p: Panel = dialog(tr("UI_UPGRADE_STAR") if star else tr("UI_UPGRADE_RARITY"),510,330)
	var held: int = state.fragments(int(Data.hero(state.selected).fragment_id))
	label(p,"%s   →   %s" % [str(h.star)+tr("TXT_STARS") if star else h.rarity,cost.target],0,67,510,55,28,PAPER)
	label(p,tr("TXT_HERO_SHARDS_D_OF_D") % [held,cost.fragments],0,126,510,42,19,PAPER if held>=cost.fragments else Color.SALMON)
	label(p,tr("TXT_GOLD_D_OF_D") % [state.player.gold,cost.gold],0,170,510,42,19,PAPER if state.player.gold>=cost.gold else Color.SALMON)
	var cmd: int = Cmd.CMD_UPGRADE_HERO_STAR_REQ if star else Cmd.CMD_UPGRADE_HERO_RARITY_REQ
	button(p,tr("TXT_CONFIRM_STAR_UP") if star else tr("TXT_CONFIRM_ASCENT"),120,242,270,59,send.bind(cmd,{"hero_id":state.selected}),true)

func _synthesize() -> void:
	send(Cmd.CMD_SYNTHESIZE_HERO_REQ,{"hero_id":state.selected})

func _gear(slot: int) -> void:
	var p: Panel = dialog(tr(Data.SLOTS[slot])+tr("TXT_GEAR_DETAILS"),720,590)
	p.add_theme_stylebox_override("panel",painted_box("ui_silk_card",24,20))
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
		var empty: Label = label(rows,tr("TXT_NO_ELIGIBLE_GEAR"),0,0,650,100,20,Color("d6bf9e"))
		empty.custom_minimum_size = Vector2(650,100)
	for e: Dictionary in candidates:
		var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
		var row: Panel = panel(rows,0,0,650,149)
		row.add_theme_stylebox_override("panel",painted_box("ui_silk_card",18,16))
		row.custom_minimum_size = Vector2(650,149)
		var owner: String = lang.content(Data.hero(e.owner_hero_id).get("name",tr("TXT_BAG")))
		gear_icon(row,spec,10,27,94)
		label(row,"%s   ·   %s    #%d" % [gear_name(spec),owner,e.equip_uid],113,6,372,36,20,PAPER,true)
		label(row,tr("TXT_STATS")+Data.attributes(e),113,45,372,32,17,PAPER,true)
		var affixes: PackedStringArray = []
		for a: Dictionary in e.affixes:
			affixes.append(Data.attributes(a))
		label(row,tr("TXT_BONUSES")+("    ".join(affixes) if not affixes.is_empty() else tr("TXT_NONE")),113,81,372,46,16,Color.WHITE,true)
		framed(button(row,tr("F22_ENTER")+"  +%d" % e.level,492,79,134,54,_forge.bind(e.equip_uid,false)))
		if e.owner_hero_id == state.selected:
			button(row,tr("UI_UNEQUIP"),492,13,134,54,send.bind(Cmd.CMD_UNEQUIP_ITEM_REQ,{"hero_id":state.selected,"slot":slot}))
		elif not state.hero(state.selected).is_empty():
			button(row,tr("TXT_TRANSFER") if e.owner_hero_id else tr("UI_EQUIP"),492,13,134,54,send.bind(Cmd.CMD_EQUIP_ITEM_REQ,{"hero_id":state.selected,"equip_uid":e.equip_uid}),true)
	if slot == 0:
		var spec: Dictionary = Data.weapon(state.selected)
		var count: int = state.fragments(int(spec.fragment_id))
		gear_icon(p,spec,24,481,78)
		label(p,tr("TXT_S_SHARDS_D_OF_D") % [gear_name(spec),count,spec.need_fragments],106,490,350,59,19,PAPER)
		button(p,tr("TXT_FORGE_WEAPON"),467,490,211,59,send.bind(Cmd.CMD_SYNTHESIZE_WEAPON_REQ,{"equip_cfg_id":int(spec.id)}),true)

func _formation() -> void:
	formation_open = true
	net.request(Cmd.CMD_BOND_LIST_REQ)
	draft.assign([0,0,0,0,0])
	for member: Dictionary in state.formation(state.formation_type):
		draft[member.pos-1] = member.hero_id
	picked = -1
	_draw_formation()

func _response(cmd: int,seq: int,data: Dictionary) -> void:
	if cmd==Cmd.CMD_BOND_LIST_RESP and formation_open and is_instance_valid(field) and not data.code:
		if field.pointer==Formation.NONE:
			_draw_formation()
		return
	super._response(cmd,seq,data)

func _close_formation() -> void:
	formation_open = false
	close_modal()

func _switch(kind: int) -> void:
	state.formation_type = kind
	_formation()

func _draw_formation() -> void:
	var scroll_x: int = field.bench.scroll_horizontal if is_instance_valid(field) else 0
	close_modal()
	modal = Control.new()
	overlay.add_child(modal)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop: Icon = Icon.new()
	modal.add_child(backdrop)
	backdrop.bind("battle_arena_stage_25d","res://assets/art/env/battle_arena_stage_25d.jpg","")
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field = Formation.new()
	modal.add_child(field)
	field.size = Vector2(1280,720)
	field.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	field.placed.connect(_place)
	field.slot_pressed.connect(_pick)
	field.card_pressed.connect(_quick)
	field.bond_bar(self,draft)
	framed(button(field,"‹ "+tr("CITY_HERO"),20,16,140,57,_close_formation))
	for i: int in 2:
		var active: bool = state.formation_type==i+1
		var tab: Button = button(field,tr("F19_PVE" if i==0 else "F19_PVP"),174+i*175,16,168,57,_switch.bind(i+1),false,21)
		framed(tab,active,12)
		tab.add_theme_font_override("font",Fonts.brush_font())
	var power: Label = label(field,tr("TXT_POWER_D") % field.total,536,9,325,72,29,PAPER)
	power.add_theme_stylebox_override("normal",painted_box("ui_bar_scroll",45,22))
	power.add_theme_font_override("font",Fonts.brush_font())
	framed(button(field,tr("TXT_RESET"),897,16,128,57,_formation))
	button(field,tr("TXT_SAVE_FORMATION"),1037,12,220,65,_save,true,24).add_theme_font_override("font",Fonts.brush_font())
	field.render(self,draft,picked,scroll_x)

func _place(index: int,id: int) -> void:
	picked = index
	_assign(id)

func _quick(id: int) -> void:
	if picked>=0:
		_assign(id)
	elif draft.has(id):
		_place(draft.find(id),0)
	elif draft.has(0):
		_place(draft.find(0),id)
	else:
		notice(tr("TXT_SELECT_A_SLOT_FIRST"))

func _pick(index: int) -> void:
	if picked==index:
		_assign(0)
		return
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
