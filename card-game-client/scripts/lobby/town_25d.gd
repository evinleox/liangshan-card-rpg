extends Control

signal selected(module: String)
signal spoken(hero: Actor)
const Actor = preload("res://scripts/lobby/street_actor.gd")
const Board = preload("res://scripts/lobby/arena_board.gd")
const Atmosphere = preload("res://scripts/ui/atmosphere.gd")
const Street = preload("res://scripts/shaders/street.gdshader")
const NPCS: Dictionary = {
	"Pass":["pass","NPC_PASS",1010,Vector2(0.166,0.752)],
	"Shop":["shop","NPC_SHOP",1005,Vector2(0.254,0.717)],
	"Campaign":["campaign","NPC_CAMPAIGN",1006,Vector2(0.448,0.68)],
	"CrossBoss":["cross_boss","NPC_CROSSBOSS",1009,Vector2(0.578,0.709)],
	"Gacha":["gacha","NPC_GACHA",1004,Vector2(0.687,0.723)],
	"ArenaNPC":["arena","NPC_ARENA",1003,Vector2(0.832,0.744)]
}
const BOARD_CENTER: Vector2 = Vector2(0.929,0.582)
var panorama: TextureRect = TextureRect.new()
var street: ShaderMaterial = ShaderMaterial.new()
var board: Board = Board.new()
var npcs: Dictionary = {}
var plates: Dictionary = {}
var walkers: Array[Actor] = []
var pan: float = 1.0
var target_pan: float = 1.0
var zoom: float = 1.12
var stretch: float
var elapsed: float = 0
var pointers: Dictionary = {}
var origin: Vector2
var dragged: bool = false
@onready var assets: Node = get_node("/root/AssetManager")

func _ready() -> void:
	panorama.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panorama.mouse_filter = Control.MOUSE_FILTER_IGNORE
	street.shader = Street
	panorama.material = street
	add_child(panorama)
	panorama.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assets.asset_updated.connect(_art)
	_art("town_panorama_25d")
	for key: String in NPCS:
		var spec: Array = NPCS[key]
		var npc: Actor = Actor.new()
		add_child(npc)
		npc.setup(spec[2],spec[3],spec[0])
		npcs[key] = npc
		plates[key] = npc.plate
	add_child(board)
	board.z_index = 500
	var leaves: CPUParticles2D = Atmosphere.motes(self,Vector2(1280,720),true)
	leaves.z_index = 950
	leaves.name = "Leaves"
	resized.connect(_layout)
	get_node("/root/I18n").language_changed.connect(_names)
	_names()
	_layout()

func _art(key: String) -> void:
	if key=="town_panorama_25d":
		panorama.texture = assets.get_texture(key,"res://assets/art/env/town_panorama_25d.jpg")

func _names() -> void:
	for key: String in npcs:
		npcs[key].nameplate(tr(NPCS[key][1]))

func roster(heroes: Array) -> void:
	var ids: Array[int] = []
	for row: Dictionary in heroes:
		if row.hero_id not in ids:
			ids.append(row.hero_id)
		if ids.size()==5:
			break
	var existing: Array[int] = []
	for actor: Actor in walkers:
		existing.append(actor.hero_id)
	if ids==existing:
		return
	for actor: Actor in walkers:
		actor.queue_free()
	walkers.clear()
	for i: int in ids.size():
		var hero: Actor = Actor.new()
		add_child(hero)
		hero.setup(ids[i],Vector2(0.5+(i-(ids.size()-1)*0.5)*0.148,0.804+0.024*(i%2)))
		walkers.append(hero)
	_layout()

# Inverse of street.gdshader on the ground plane. The horizon stays at 68%.
func project(foot: Vector2) -> Vector2:
	return Vector2(foot.x*stretch-pan*(stretch-1),0.68+(foot.y-0.68)*(1+(zoom-1)*0.58))*size

func _layout() -> void:
	if size.y<=0:
		return
	stretch = zoom*maxf(1,1.64/size.aspect())
	street.set_shader_parameter("stretch",stretch)
	street.set_shader_parameter("pan",pan)
	street.set_shader_parameter("zoom",zoom)
	var leaves: CPUParticles2D = $Leaves
	leaves.position.x = size.x*(0.5+(0.5-pan)*0.1)
	leaves.scale = size/Vector2(1280,720)
	var ratio: float = size.y/720*zoom/1.12
	board.size = Vector2(size.x*stretch*0.115,size.y*0.137*(1+(zoom-1)*0.58))
	board.position = project(BOARD_CENTER)-board.size/2
	for key: String in npcs:
		var actor: Actor = npcs[key]
		actor.place(project(actor.foot),ratio,elapsed)
	for hero: Actor in walkers:
		hero.place(project(hero.foot),ratio,elapsed)

func _process(delta: float) -> void:
	elapsed += delta
	pan = lerpf(pan,target_pan,1-exp(-delta*15))
	for hero: Actor in walkers:
		hero.advance(delta,walkers)
	_layout()

func pick(point: Vector2) -> Node:
	if board.get_rect().has_point(point):
		return board
	for key: String in npcs:
		var npc: Actor = npcs[key]
		if npc.plate.get_rect().has_point(npc.to_local(point)):
			return npc
	var hit: Actor
	for actor: Actor in walkers + npcs.values():
		if actor.contains(point) and (not hit or actor.z_index>=hit.z_index):
			hit = actor
	return hit

func _tap(point: Vector2) -> void:
	var hit: Node = pick(point)
	if hit==board:
		selected.emit("arena")
	elif hit is Actor:
		if hit.module.is_empty():
			spoken.emit(hit)
		else:
			selected.emit(hit.module)

func handle_input(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			_contact(-1,event.position,event.pressed,event.canceled)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(1.05 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 0.95)
	elif event is InputEventMouseMotion:
		_move(-1,event.position)
	elif event is InputEventScreenTouch:
		_contact(event.index,event.position,event.pressed,event.canceled)
	elif event is InputEventScreenDrag:
		_move(event.index,event.position)

func _zoom(factor: float) -> void:
	zoom = clampf(zoom*factor,1.04,1.23)
	_layout()

func _contact(index: int,point: Vector2,pressed: bool,canceled: bool) -> void:
	if pressed:
		dragged = not pointers.is_empty()
		origin = point
		pointers[index] = point
	elif pointers.has(index):
		pointers.erase(index)
		if not canceled and not dragged and pointers.is_empty() and point.distance_to(origin)<10:
			_tap(point)

func _move(index: int,point: Vector2) -> void:
	if not pointers.has(index):
		return
	var last: Vector2 = pointers[index]
	pointers[index] = point
	if pointers.size()==2:
		var other: Vector2 = pointers[pointers.keys()[1] if pointers.keys()[0]==index else pointers.keys()[0]]
		_zoom(maxf(1,point.distance_to(other))/maxf(1,last.distance_to(other)))
	elif pointers.size()==1 and (dragged or point.distance_to(origin)>=10):
		var delta_x: float = point.x-(last.x if dragged else origin.x)
		target_pan = clampf(target_pan-delta_x/(size.x*(stretch-1)),0,1)
		dragged = true
