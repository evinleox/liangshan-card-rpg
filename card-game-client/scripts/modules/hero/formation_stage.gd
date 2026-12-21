extends Control

signal placed(index: int,id: int)
signal slot_pressed(index: int)
signal card_pressed(id: int)

const Host = preload("res://scripts/modules/hero/hero_bag.gd")
const Portrait = preload("res://scripts/modules/hero/portrait.gd")
const Fonts = preload("res://scripts/ui/ink_theme.gd")
const FEET: Array[Vector2] = [Vector2(431,396),Vector2(849,396),Vector2(208,498),Vector2(640,498),Vector2(1072,498)]
const NONE: int = -2
var badges: Array[Button] = []
var bonds: Array[Dictionary] = []
var total: int
var hint: Label
var bench: ScrollContainer
var cards: Dictionary[int,Control] = {}
var targets: Array[Rect2] = []
var team: Array[int]
var ghost: Host.Bust
var pointer: int = NONE
var origin: Vector2
var source: int = -1
var hero: int
var scrolling: bool
var offset: int
var hovered: int = -1
var seals: Array[Host.Icon] = []

func render(ui: Host,draft: Array[int],selected: int,scroll_x: int) -> void:
	team = draft.duplicate()
	for i: int in FEET.size():
		var foot: Vector2 = FEET[i]
		var side: float = 245 if i<2 else 286
		targets.append(Rect2(foot-Vector2(100,side-22),Vector2(200,side+31)))
		var seal: Host.Icon = ui.icon(self,"aura_active","vfx","",foot.x-114,foot.y-48,228,96)
		seals.append(seal)
		seal.modulate = Color(1.3,1.13,0.84) if selected==i else Color(1.0,0.85,0.66)
		seal.stretch_mode = TextureRect.STRETCH_SCALE
		seal.pivot_offset = seal.size/2
		seal.scale = Vector2.ONE*(1.15 if selected==i else 1.0)
		ui.pulse(seal,0.78 if selected==i else 0.46,1.0 if selected==i else 0.78,1.1)
		if team[i]:
			var actor: Portrait = Portrait.new()
			actor.mouse_filter = Control.MOUSE_FILTER_IGNORE
			actor.size = Vector2.ONE*side
			actor.position = foot-Vector2(side/2,side)
			add_child(actor)
			actor.setup(team[i])
			actor.face((foot.x>640)!=("hero_%d" % team[i] in Portrait.Rig.LEFT_FACING))
		var caption: String = tr("HERO_%d_NAME" % team[i]) if team[i] else tr("TXT_EMPTY")
		var plate: Label = ui.label(self,"%d  ·  %s" % [i+1,caption],foot.x-90,foot.y+12,180,42,21,ui.PAPER)
		plate.add_theme_stylebox_override("normal",ui.painted_box("ui_bar_scroll" if selected==i else "ui_silk_card",29,14))
		plate.add_theme_font_override("font",Fonts.brush_font())
	var tray: Panel = ui.panel(self,17,560,1246,156)
	tray.add_theme_stylebox_override("panel",ui.painted_box("ui_silk_card",22,20,Color("e8e2d4")))
	bench = ScrollContainer.new()
	bench.position = Vector2(28,12)
	bench.size = Vector2(1190,132)
	bench.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tray.add_child(bench)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",18)
	bench.add_child(row)
	for h: Dictionary in ui.state.heroes:
		var id: int = h.hero_id
		var card: Control = Control.new()
		card.custom_minimum_size = Vector2(129,117)
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(card)
		cards[id] = card
		ui._bust(card,id,Vector2(17,0),95)
		var nameplate: Label = ui.label(card,tr("HERO_%d_NAME" % id),0,91,129,27,20,ui.PAPER)
		nameplate.add_theme_font_override("font",Fonts.brush_font())
		if id in team:
			var badge: Label = ui.label(card,tr("F19_DEPLOY"),20,65,89,28,15,Color.WHITE)
			badge.add_theme_constant_override("outline_size",3)
			badge.add_theme_stylebox_override("normal",ui.painted_box("ui_bar_scroll",19,11))
	bench.set_deferred("scroll_horizontal",scroll_x)

func bond_bar(ui: Host,draft: Array[int]) -> void:
	var definitions: Array = ui.state.bonds if not ui.state.bonds.is_empty() else Host.Data.BONDS.data
	bonds = Host.Data.evaluate(draft,definitions)
	total = Host.Data.team_power(draft,ui.state.heroes,bonds)
	var title: Label = ui.label(self,tr("F22_BONDS"),16,83,132,52,24,ui.PAPER)
	title.add_theme_font_override("font",Fonts.brush_font())
	title.add_theme_constant_override("outline_size",5)
	hint = ui.label(self,tr("F19_TIP"),70,139,1140,34,17,ui.PAPER)
	hint.add_theme_font_override("font",Fonts.body_font())
	hint.add_theme_constant_override("outline_size",5)
	var width: int = 1110/maxi(1,bonds.size())
	for i: int in bonds.size():
		var bond: Dictionary = bonds[i]
		var members: PackedStringArray = []
		for id: Variant in bond.hero_ids:
			members.append(tr("HERO_%d_NAME" % int(id)))
		var details: String = " · ".join(members)+"     "+tr("F22_TEAM")+"   "+Host.Data.attributes(bond)
		if bond.start_rage:
			details += "   "+tr("F22_RAGE")+" +%d" % bond.start_rage
		var caption: String = tr("F22_B%d" % bond.bond_id)
		caption += "  "+(tr("F22_ON") if bond.active else "%d/%d" % [bond.progress,bond.hero_ids.size()])
		var x: int = 150+i*width
		if bond.active:
			ui.pulse(ui.haze(self,Rect2(x-18,70,width+36,78),Color("ffb044dd")),0.48,1,1)
		var b: Button = ui.button(self,caption,x,83,width-6,52,_describe.bind(details),false,19)
		ui.framed(b,bond.active,12 if bond.active else 14)
		b.add_theme_font_override("font",Fonts.brush_font())
		if not bond.active:
			b.modulate = Color("d3b78bde")
		b.mouse_entered.connect(_describe.bind(details))
		badges.append(b)

func _describe(value: String) -> void:
	hint.add_theme_font_size_override("font_size",mini(18,int(1120.0/maxi(value.length(),1))))
	hint.text = value

func _slot(point: Vector2) -> int:
	for i: int in targets.size():
		if targets[i].has_point(point):
			return i
	return -1

func _start(index: int,point: Vector2) -> void:
	source = _slot(point)
	hero = team[source] if source>=0 else 0
	if source<0:
		if not bench.get_global_rect().has_point(to_global_point(point)):
			return
		for id: int in cards:
			if cards[id].get_global_rect().has_point(to_global_point(point)):
				hero = id
				break
		if not hero:
			return
	offset = bench.scroll_horizontal
	pointer = index
	origin = point
	scrolling = false

func to_global_point(point: Vector2) -> Vector2:
	return get_global_transform()*point

func _motion(point: Vector2) -> void:
	var delta: Vector2 = point-origin
	if not ghost and not scrolling and delta.length()>=10:
		if source<0 and absf(delta.x)>absf(delta.y) and bench.get_h_scroll_bar().visible:
			scrolling = true
		elif hero:
			ghost = Host.Bust.new()
			add_child(ghost)
			ghost.size = Vector2.ONE*103
			ghost.setup(hero,false)
			ghost.modulate.a = 0.87
	if scrolling:
		bench.scroll_horizontal = offset-roundi(delta.x)
	elif ghost:
		ghost.position = point-Vector2(52,95)
		_highlight(_slot(point))

func _highlight(index: int) -> void:
	if index==hovered:
		return
	if hovered>=0:
		seals[hovered].self_modulate = Color.WHITE
	hovered = index
	if hovered>=0:
		seals[hovered].self_modulate = Color(2.4,2.1,1.4)

func _end(point: Vector2,cancel: bool) -> void:
	pointer = NONE
	if ghost:
		_highlight(-1)
		ghost.queue_free()
		ghost = null
	if cancel or scrolling:
		return
	var target: int = _slot(point)
	if origin.distance_to(point)<10:
		if source>=0:
			slot_pressed.emit(source)
		else:
			card_pressed.emit(hero)
	elif hero and target>=0 and target!=source:
		placed.emit(target,hero)
	elif source>=0 and point.y>=560:
		placed.emit(source,0)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	var index: int = -1
	var down: bool = false
	var up: bool = false
	var canceled: bool = false
	var screen: Vector2
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		index = event.index
		screen = event.position
		if event is InputEventScreenTouch:
			down = event.pressed
			up = not down
			canceled = event.canceled
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		screen = event.position
		if event is InputEventMouseButton:
			if event.button_index!=MOUSE_BUTTON_LEFT:
				return
			down = event.pressed
			up = not down
			canceled = event.canceled
	else:
		return
	var point: Vector2 = get_global_transform_with_canvas().affine_inverse()*screen
	if down and pointer==NONE:
		_start(index,point)
	if pointer!=index:
		return
	get_viewport().set_input_as_handled()
	if up:
		_end(point,canceled)
	elif not down:
		_motion(point)
