extends "res://scripts/ui/jade_page.gd"

const Bust = preload("res://scripts/modules/hero/bust.gd")
const CATEGORIES: Array[String] = ["F16_ALL","F16_WEAPON","F16_ARMOR","F16_TRINKET","F16_SHARDS"]
enum Category { ALL, WEAPON, ARMOR, TRINKET, SHARDS }
var tabs: Array[Button] = []
var entries: Array[Dictionary] = []
var inventory: GridContainer
var detail: Panel
var action_button: Button
var choice: int = -1
var category: int
var scroll_area: ScrollContainer

func _bust(parent: Control,id: int,at: Vector2,side: float,locked: bool = false) -> Bust:
	var image: Bust = Bust.new()
	image.position = at
	image.size = Vector2.ONE*side
	parent.add_child(image)
	image.setup(id,locked)
	return image

# Gear instances expose rolled affixes and exclusivity, not a rarity tier.
func _quality(e: Dictionary) -> Color:
	if e.exclusive_hero_id:
		return Color("ffce64")
	return Color("cd9af5") if e.affixes.size()>=2 else PAPER

func _bag() -> void:
	var p: Panel = dialog("",1110,660)
	var btitle: Label = label(p,tr("F16_BAG"),355,8,400,53,32,PAPER)
	btitle.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	tabs.clear()
	for i: int in CATEGORIES.size():
		tabs.append(button(p,tr(CATEGORIES[i]),38+i*208,67,201,50,_filter.bind(i)))
	scroll_area = ScrollContainer.new()
	scroll_area.position = Vector2(38,140)
	scroll_area.size = Vector2(546,486)
	scroll_area.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(scroll_area)
	inventory = GridContainer.new()
	inventory.columns = 4
	inventory.add_theme_constant_override("h_separation",11)
	inventory.add_theme_constant_override("v_separation",11)
	scroll_area.add_child(inventory)
	detail = panel(p,601,139,469,488)
	detail.add_theme_stylebox_override("panel",painted_box("ui_silk_card",34,34,Color("e4dbc9")))
	_filter(Category.ALL)

func _filter(index: int) -> void:
	category = index
	for i: int in tabs.size():
		framed(tabs[i],index==i,12)
	entries.clear()
	choice = -1
	for child: Node in inventory.get_children():
		child.free()
	scroll_area.scroll_vertical = 0
	for e: Dictionary in state.equips:
		var kind: int = Category.WEAPON if e.slot==0 else (Category.ARMOR if e.slot<=6 else Category.TRINKET)
		if index in [Category.ALL,kind]:
			entries.append({"spec":Data.find(Data.EQUIPS.data,e.cfg_id),"gear":e,"shard":false,"hero":false})
	if index in [Category.ALL,Category.SHARDS]:
		for hero: Dictionary in Data.HEROES.data:
			for spec: Dictionary in [hero,Data.weapon(int(hero.id))]:
				var held: int = state.fragments(int(spec.fragment_id))
				if held>0:
					entries.append({"spec":spec,"held":held,"shard":true,"hero":spec.has("base")})
	for i: int in entries.size():
		var item: Dictionary = entries[i]
		var b: Button = button(inventory,"",0,0,121,112,_inspect.bind(i))
		b.custom_minimum_size = Vector2(121,112)
		framed(b,false,9)
		_item_image(b,item,Vector2(16,1),89,false)
		var tag: String
		if item.shard:
			tag = "×%d" % item.held
			var badge: Label = label(b,tr("F16_SHARDS"),0,2,50,22,13,PAPER)
			badge.add_theme_stylebox_override("normal",box(Color("76391d"),BRASS))
		else:
			if item.gear.level>0:
				label(b,"+%d" % item.gear.level,3,1,46,25,16,PAPER).add_theme_constant_override("outline_size",4)
			var owner: int = item.gear.owner_hero_id
			tag = tr("HERO_%d_NAME" % owner) if owner else "×1"
		var corner: Label = label(b,tag,48,85,71,25,15,PAPER if item.shard else PAPER)
		corner.add_theme_stylebox_override("normal",box(Color("332116e8"),Color("625535")))
		b.tooltip_text = _item_name(item)
	_inspect(0)

func _item_name(item: Dictionary) -> String:
	var title: String = tr("HERO_%d_NAME" % item.spec.id) if item.hero else gear_name(item.spec)
	return title+tr("TXT_SHARDS") if item.shard else title

func _item_image(parent: Control,item: Dictionary,at: Vector2,side: int,large: bool) -> void:
	if item.hero:
		var frame: Panel = Panel.new()
		frame.theme_type_variation = "SlotFrame"
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.position = at
		frame.size = Vector2.ONE*side
		parent.add_child(frame)
		_bust(frame,int(item.spec.id),Vector2.ONE*side*0.09,side*0.82)
	else:
		var art: Icon = gear_icon(parent,item.spec,at.x,at.y,side)
		if large or item.shard:
			art.name = "Preview" if large else "ShardArt"

func _inspect(index: int) -> void:
	for child: Node in detail.get_children():
		child.free()
	action_button = null
	if entries.is_empty():
		label(detail,tr("F16_NONE"),0,185,469,80,21,Color("d4bfa0"))
		return
	if choice>=0:
		framed(inventory.get_child(choice) as Button,false,9)
	choice = index
	framed(inventory.get_child(index) as Button,true,9)
	var item: Dictionary = entries[index]
	_item_image(detail,item,Vector2(165,12),138,true)
	var ititle: Label = label(detail,_item_name(item),14,152,441,44,30,PAPER)
	ititle.name = "ItemTitle"
	ititle.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	if item.shard:
		_shard_detail(item)
	else:
		_gear_detail(item.gear)

func _train(id: int) -> void:
	state.selected = id
	build()

func _shard_detail(item: Dictionary) -> void:
	var spec: Dictionary = item.spec
	var id: int = int(spec.id if item.hero else spec.exclusive_hero_id)
	var need: int = int(spec.need_fragments)
	label(detail,tr("F16_FOR")+"    "+tr("HERO_%d_NAME" % id),12,199,445,36,18,PAPER)
	label(detail,lang.content(spec.role) if item.hero else Data.attributes(spec),20,245,429,34,18,PAPER)
	label(detail,"%s    %d / %d" % [tr("F16_HELD"),item.held,need],15,305,439,36,21)
	progress(detail,59,351,350,item.held,need)
	var train: bool = item.hero and not state.hero(id).is_empty()
	var cmd: int = Cmd.CMD_SYNTHESIZE_HERO_REQ if item.hero else Cmd.CMD_SYNTHESIZE_WEAPON_REQ
	var args: Dictionary = {"hero_id":id} if item.hero else {"equip_cfg_id":int(spec.id)}
	action_button = button(detail,tr("F16_TRAIN" if train else "F16_MAKE"),225,399,218,65,_train.bind(id) if train else send.bind(cmd,args),true,23)
	action_button.disabled = not train and item.held<need

func _gear_detail(e: Dictionary) -> void:
	var target: int = e.exclusive_hero_id if e.exclusive_hero_id else state.selected
	var owner: int = e.owner_hero_id
	var wearer: String = tr("HERO_%d_NAME" % owner) if owner else tr("TXT_UNUSED")
	label(detail,tr("F16_WEARER")+"  "+wearer+"     ·     "+tr("F16_FOR")+"  "+tr("HERO_%d_NAME" % target),10,191,449,32,17,Color("d4bfa0"))
	label(detail,tr("TXT_STATS")+Data.attributes(e),20,229,429,32,19,PAPER)
	var rolls: PackedStringArray = []
	for a: Dictionary in e.affixes:
		rolls.append(Data.attributes(a))
	label(detail,tr("TXT_BONUSES")+("    ".join(rolls) if rolls else tr("TXT_NONE")),14,264,441,31,17,PAPER)
	if e.set_id:
		var spec: Dictionary = Data.find(Data.SETS.data,e.set_id)
		var count: int = Data.set_counts(state.equips,owner if owner else target).get(e.set_id,0)
		label(detail,tr("SET_%d_NAME" % e.set_id),10,300,449,30,18,PAPER)
		var y: int = 330
		for bonus: Dictionary in spec.bonuses:
			var text: String = "%d / %d     %s   %s" % [mini(count,int(bonus.pieces)),bonus.pieces,Data.attributes(bonus),lang.content(bonus.get("skill",""))]
			label(detail,text,10,y,449,28,16,GOLD if count>=bonus.pieces else Color("d4bfa0"))
			y += 28
	else:
		label(detail,tr("F16_WEAPON")+"   ·   "+tr("HERO_%d_NAME" % target),10,315,449,36,20,GOLD)
	framed(button(detail,tr("F22_ENTER")+"  +%d" % e.level,23,399,188,65,_forge.bind(e.equip_uid,true),false,21))
	var hero: Dictionary = state.hero(target)
	if owner==target:
		action_button = button(detail,tr("UI_UNEQUIP"),225,399,218,65,send.bind(Cmd.CMD_UNEQUIP_ITEM_REQ,{"hero_id":target,"slot":e.slot}),true,23)
	elif hero.is_empty():
		action_button = button(detail,tr("F16_TRAIN"),225,399,218,65,_train.bind(target),true,23)
	else:
		var swap: bool = owner!=0 or hero.equip_uids[e.slot]!=0
		action_button = button(detail,tr("F16_SWAP" if swap else "UI_EQUIP"),225,399,218,65,send.bind(Cmd.CMD_EQUIP_ITEM_REQ,{"hero_id":target,"equip_uid":e.equip_uid}),true,23)

const Typeface = preload("res://scripts/ui/ink_theme.gd")
var forge_uid: int
var from_bag: bool
var locks: Array[int] = []
var stamps: Array[Button] = []
var enhance: Button
var reforge: Button
var forge_seq: int

func _forge(uid: int,bag: bool) -> void:
	forge_uid = uid
	from_bag = bag
	locks.clear()
	_workshop()

func _forge_back() -> void:
	if busy:
		return
	if from_bag:
		var tab: int = category
		var idx: int = choice
		_bag()
		_filter(tab)
		_inspect(idx)
		scroll_area.set_deferred("scroll_vertical",idx/4*123)
	else:
		_gear(Data.find(state.equips,forge_uid,"equip_uid").slot)

func _gear(_slot_id: int) -> void:
	pass

func _forge_title(p: Panel,caption: String,x: int,y: int,w: int,px: int = 26) -> void:
	var l: Label = label(p,caption,x,y,w,47,px,PAPER)
	l.add_theme_font_override("font",Typeface.brush_font())

func _workshop() -> void:
	var e: Dictionary = Data.find(state.equips,forge_uid,"equip_uid")
	var cfg: Dictionary = Data.GROWTH.data
	var p: Panel = dialog("",940,544,_forge_back)
	modal.add_theme_stylebox_override("panel",box(Color("170e09de"),Color.TRANSPARENT))
	p.add_theme_stylebox_override("panel",painted_box("ui_silk_card",25,20))
	_forge_title(p,tr("F22_FORGE"),220,13,500,34)
	var spec: Dictionary = Data.find(Data.EQUIPS.data,e.cfg_id)
	haze(p,Rect2(0,25,440,210),Color("ffbd5624"))
	gear_icon(p,spec,36,77,124)
	_forge_title(p,gear_name(spec)+"   +%d" % e.level,161,81,287)
	if e.owner_hero_id:
		label(p,tr("HERO_%d_NAME" % e.owner_hero_id)+"   ·   "+tr("TXT_POWER_D") % state.hero(e.owner_hero_id).power,156,136,301,42,19,PAPER)
	var cap: bool = e.level>=Data.FORGE.data.max_level
	_forge_title(p,tr("F22_MAIN"),35,208,402,24)
	label(p,"+%d     %s" % [e.level,Data.attributes(e)],29,260,423,38,19,PAPER)
	if not cap:
		label(p,"↑   +%d     %s" % [e.level+1,Data.attributes(Data.main_stats(e,e.level+1))],29,310,423,40,20,Color("ffcf6c"))
		icon(p,"icon_gold","ui","",111,380,46,46)
		label(p,"%d  /  %d" % [int(cfg.enhance_step)*(e.level+1),state.player.gold],155,380,214,46,19,PAPER)
	enhance = button(p,tr("F22_CAP" if cap else "F22_UP"),85,445,313,65,_smith.bind(false),true,25)
	enhance.disabled = cap
	_forge_title(p,tr("F22_AFFIX"),483,82,413)
	stamps.clear()
	for i: int in e.affixes.size():
		var y: int = 155+72*i
		label(p,Data.attributes(e.affixes[i]),500,y,205,54,21,PAPER,true)
		var stamp: Button = button(p,tr("F22_FREE" if i in locks else "F22_LOCK"),708,y,173,54,_toggle_lock.bind(i))
		framed(stamp,i in locks,12 if i in locks else 24)
		stamps.append(stamp)
	if stamps.is_empty():
		label(p,tr("F22_NONE"),480,190,415,72,20,PAPER)
	else:
		icon(p,"icon_gold","ui","",485,380,45,45)
		label(p,str(int(cfg.reforge_gold)),530,380,108,46,19,PAPER)
		icon(p,"icon_diamond","ui","",644,380,45,45)
		label(p,"%d  /  %d" % [int(cfg.lock_diamond)*locks.size(),state.player.diamond],685,380,204,46,19,PAPER)
	reforge = button(p,tr("F22_ROLL"),539,445,313,65,_smith.bind(true),true,25)
	reforge.disabled = locks.size()==stamps.size()
	for b: Button in [enhance,reforge]:
		b.add_theme_font_override("font",Typeface.brush_font())

func _toggle_lock(i: int) -> void:
	if busy:
		return
	if i in locks:
		locks.erase(i)
	else:
		locks.append(i)
	_workshop()

func _smith(roll: bool) -> void:
	if busy:
		return
	var payload: Dictionary = {"equip_uid":forge_uid}
	if roll:
		payload.lock_indices = locks.duplicate()
	forge_seq = net.request(Cmd.CMD_EQUIP_REFORGE_REQ if roll else Cmd.CMD_EQUIP_ENHANCE_REQ,payload)
	if not forge_seq:
		notice(tr("TXT_NOT_CONNECTED"))
		return
	busy = true
	timer.start(12)

func _response(cmd: int,seq: int,data: Dictionary) -> void:
	if not forge_seq or seq!=forge_seq:
		super._response(cmd,seq,data)
		return
	timer.stop()
	busy = false
	forge_seq = 0
	if data.code:
		notice(_message(data.code))
		return
	get_node("/root/AudioManager").play_sfx("sfx_buff")
	build()
	_workshop()

func dialog(title: String,w: int,h: int,dismiss: Callable = Callable()) -> Panel:
	var sheet: Panel = super.dialog(title,w,h,dismiss)
	page.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	return sheet

func close_modal() -> void:
	super.close_modal()
	if is_instance_valid(page):
		page.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED

func progress(parent: Control,x: int,y: int,w: int,held: int,need: int) -> ProgressBar:
	var bar: ProgressBar = super.progress(parent,x,y,w,held,need)
	bar.add_theme_stylebox_override("background",box(Color("301e12"),Color("856438")))
	var shade: Color = Color("ffd68a") if held>=need else Color("bd884a")
	bar.add_theme_stylebox_override("fill",box(shade,shade))
	return bar
