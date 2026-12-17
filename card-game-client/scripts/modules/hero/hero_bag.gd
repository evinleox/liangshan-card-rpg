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
	return Color("cd9af5") if e.affixes.size()>=2 else MINT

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
	detail.add_theme_stylebox_override("panel",painted_box("ui_card_ink",34,34,Color("e4dbc9")))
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
			var owner: int = item.gear.owner_hero_id
			tag = tr("HERO_%d_NAME" % owner) if owner else "×1"
		var corner: Label = label(b,tag,48,85,71,25,15,PAPER if item.shard else MINT)
		corner.add_theme_stylebox_override("normal",box(Color("051516e8"),Color("625535")))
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
		label(detail,tr("F16_NONE"),0,185,469,80,21,MUTED)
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
	label(detail,tr("F16_FOR")+"    "+tr("HERO_%d_NAME" % id),12,199,445,36,18,MINT)
	label(detail,lang.content(spec.role) if item.hero else Data.attributes(spec),20,245,429,34,18,PAPER)
	label(detail,"%s    %d / %d" % [tr("F16_HELD"),item.held,need],15,305,439,36,21)
	progress(detail,59,351,350,item.held,need)
	var train: bool = item.hero and not state.hero(id).is_empty()
	var cmd: int = Cmd.CMD_SYNTHESIZE_HERO_REQ if item.hero else Cmd.CMD_SYNTHESIZE_WEAPON_REQ
	var args: Dictionary = {"hero_id":id} if item.hero else {"equip_cfg_id":int(spec.id)}
	action_button = button(detail,tr("F16_TRAIN" if train else "F16_MAKE"),85,399,299,65,_train.bind(id) if train else send.bind(cmd,args),true,23)
	action_button.disabled = not train and item.held<need

func _gear_detail(e: Dictionary) -> void:
	var target: int = e.exclusive_hero_id if e.exclusive_hero_id else state.selected
	var owner: int = e.owner_hero_id
	var wearer: String = tr("HERO_%d_NAME" % owner) if owner else tr("TXT_UNUSED")
	label(detail,tr("F16_WEARER")+"  "+wearer+"     ·     "+tr("F16_FOR")+"  "+tr("HERO_%d_NAME" % target),10,191,449,32,17,MUTED)
	label(detail,tr("TXT_STATS")+Data.attributes(e),20,229,429,32,19,PAPER)
	var rolls: PackedStringArray = []
	for a: Dictionary in e.affixes:
		rolls.append(Data.attributes(a))
	label(detail,tr("TXT_BONUSES")+("    ".join(rolls) if rolls else tr("TXT_NONE")),14,264,441,31,17,MINT)
	if e.set_id:
		var spec: Dictionary = Data.find(Data.SETS.data,e.set_id)
		var count: int = Data.set_counts(state.equips,owner if owner else target).get(e.set_id,0)
		label(detail,tr("SET_%d_NAME" % e.set_id),10,300,449,30,18,PAPER)
		var y: int = 330
		for bonus: Dictionary in spec.bonuses:
			var text: String = "%d / %d     %s   %s" % [mini(count,int(bonus.pieces)),bonus.pieces,Data.attributes(bonus),lang.content(bonus.get("skill",""))]
			label(detail,text,10,y,449,28,16,GOLD if count>=bonus.pieces else MUTED)
			y += 28
	else:
		label(detail,tr("F16_WEAPON")+"   ·   "+tr("HERO_%d_NAME" % target),10,315,449,36,20,GOLD)
	var hero: Dictionary = state.hero(target)
	if owner==target:
		action_button = button(detail,tr("UI_UNEQUIP"),85,399,299,65,send.bind(Cmd.CMD_UNEQUIP_ITEM_REQ,{"hero_id":target,"slot":e.slot}),true,23)
	elif hero.is_empty():
		action_button = button(detail,tr("F16_TRAIN"),85,399,299,65,_train.bind(target),true,23)
	else:
		var swap: bool = owner!=0 or hero.equip_uids[e.slot]!=0
		action_button = button(detail,tr("F16_SWAP" if swap else "UI_EQUIP"),85,399,299,65,send.bind(Cmd.CMD_EQUIP_ITEM_REQ,{"hero_id":target,"equip_uid":e.equip_uid}),true,23)
