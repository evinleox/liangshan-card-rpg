extends Node3D

signal selected(module: String)
const Board = preload("res://scripts/lobby/arena_board.gd")
const NPCS: Dictionary = {
	"Shop":["shop","NPC_SHOP",1004],
	"Gacha":["gacha","NPC_GACHA",1005],
	"Campaign":["campaign","NPC_CAMPAIGN",1001],
	"Hero":["hero","NPC_HERO",1002],
	"ArenaNPC":["arena","NPC_ARENA",1007],
	"CrossBoss":["cross_boss","NPC_CROSSBOSS",1009],
	"Pass":["pass","NPC_PASS",1008]
}
const PICK_LAYER: int = 128
const OVERVIEW: float = 19.5
var camera: Camera3D = Camera3D.new()
var board: Board = Board.new()
var zones: Dictionary = {}
var portraits: Dictionary = {}
var plates: Dictionary = {}
var focus: Vector3 = Vector3(0,0,-1.3)
var pointers: Dictionary = {}
var origin: Vector2
var dragged: bool = false
var pending: Array[Vector2] = []
var elapsed: float = 0
var animating: bool = false
@onready var model: Node3D = $SongTown
@onready var assets: Node = get_node("/root/AssetManager")

func _ready() -> void:
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.rotation_degrees.x = -50
	camera.current = true
	_view(OVERVIEW)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-36,0)
	sun.light_color = Color("ffdbaf")
	sun.light_energy = 1.12
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	add_child(sun)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("243033")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe4c7")
	env.ambient_light_energy = 0.58
	camera.environment = env
	for side: int in [-1,1]:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(3.3*side,2.2,0.9)
		lamp.light_color = Color("ff9e43")
		lamp.omni_range = 5
		lamp.light_energy = 2.5
		add_child(lamp)
	for id: String in NPCS:
		_spawn(id,NPCS[id])
	var anchor: Node3D = model.find_child("Anchor_ArenaBoard",true,false) as Node3D
	anchor.add_child(board)
	board.position.z = 0.10
	board.rotation_degrees.x = -18
	board.no_depth_test = true
	_zone(board,"ArenaBoard","arena",Vector3(3.2,1.95,0.1))
	assets.asset_updated.connect(_art)
	get_viewport().size_changed.connect(_resize)
	get_node("/root/I18n").language_changed.connect(_names)
	_names()

func _names() -> void:
	for id: String in plates:
		var plate: Label3D = plates[id]
		plate.text = tr(NPCS[id][1])
		var width: float = plate.font.get_string_size(plate.text,HORIZONTAL_ALIGNMENT_LEFT,-1,48).x
		plate.pixel_size = minf(0.0082,2.07/maxf(1,width))

func _zone(parent: Node3D,id: String,module: String,extent: Vector3) -> Area3D:
	var area: Area3D = Area3D.new()
	area.name = id
	area.collision_layer = PICK_LAYER
	area.collision_mask = 0
	area.set_meta("module",module)
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = extent
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.shape = shape
	area.add_child(collider)
	parent.add_child(area)
	zones[id] = area
	return area

func _spawn(id: String,spec: Array) -> void:
	var anchor: Node3D = model.find_child("Anchor_"+id,true,false) as Node3D
	var area: Area3D = _zone(anchor,id,spec[0],Vector3(1.65,2.58,0.24))
	area.global_basis = camera.global_basis
	area.global_position = anchor.global_position+camera.global_basis.y*1.29
	var sprite: Sprite3D = Sprite3D.new()
	sprite.no_depth_test = true
	sprite.render_priority = 2
	sprite.position.y = -0.36
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	area.add_child(sprite)
	portraits[id] = sprite
	_art("hero_%d" % spec[2])
	var plate: Label3D = Label3D.new()
	plate.text = tr(spec[1])
	plate.font = get_node("/root/UIManager").shared.default_font
	plate.font_size = 48
	plate.pixel_size = 0.0082
	plate.modulate = Color("ffdf8c")
	plate.outline_modulate = Color("08201e")
	plate.outline_size = 22
	plate.no_depth_test = true
	plate.render_priority = 5
	plate.outline_render_priority = 4
	area.add_child(plate)
	plates[id] = plate

func _art(key: String) -> void:
	for id: String in portraits:
		if key=="hero_%d" % NPCS[id][2]:
			var sprite: Sprite3D = portraits[id]
			sprite.texture = assets.get_texture(key,"res://assets/art/heroes/%s.png" % key)
			sprite.pixel_size = 2.02/sprite.texture.get_height()

func _process(delta: float) -> void:
	elapsed += delta
	var i: int = 0
	for id: String in portraits:
		var t: float = elapsed+i*0.58
		var pulse: float = sin(PI*minf(1.0,fmod(t,4.0)/0.48))
		var sprite: Sprite3D = portraits[id]
		sprite.position.y = -0.36+0.12*pulse
		sprite.scale.y = 1.0+0.031*sin(t*2.8)
		sprite.rotation.z = pulse*0.06
		plates[id].position.y = 0.93+0.045*sin(t*2)
		i += 1

func _resize() -> void:
	_view(camera.size)

func _view(height: float) -> void:
	camera.size = clampf(height,7.0,OVERVIEW)
	var visible_size: Vector2 = get_viewport().get_visible_rect().size
	var half_w: float = camera.size*0.5*visible_size.aspect()
	var half_d: float = camera.size*0.5/sin(deg_to_rad(50))
	var limit: Vector3 = Vector3(maxf(1.75,13-half_w),0,maxf(2.25,10-half_d))
	focus = focus.clamp(-limit,limit)
	camera.position = focus+camera.basis.z*32

func _pan(delta: Vector2) -> void:
	var unit: float = camera.size/get_viewport().get_visible_rect().size.y
	focus += Vector3(-delta.x,0,-delta.y/sin(deg_to_rad(50)))*unit
	_view(camera.size)

func handle_input(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION or animating:
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT:
			_contact(-1,event.position,event.pressed,event.canceled)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			_view(camera.size*(0.89 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/0.89))
	elif event is InputEventMouseMotion:
		_move(-1,event.position)
	elif event is InputEventScreenTouch:
		_contact(event.index,event.position,event.pressed,event.canceled)
	elif event is InputEventScreenDrag:
		_move(event.index,event.position)

func _contact(index: int,point: Vector2,pressed: bool,canceled: bool) -> void:
	if pressed:
		dragged = not pointers.is_empty()
		origin = point
		pointers[index] = point
	elif pointers.has(index):
		pointers.erase(index)
		if not canceled and not dragged and pointers.is_empty() and point.distance_to(origin)<10:
			pending.append(point)

func _move(index: int,point: Vector2) -> void:
	if not pointers.has(index):
		return
	var last: Vector2 = pointers[index]
	pointers[index] = point
	if pointers.size()==2:
		var other: Vector2 = pointers[pointers.keys()[1] if pointers.keys()[0]==index else pointers.keys()[0]]
		_view(camera.size*maxf(1,last.distance_to(other))/maxf(1,point.distance_to(other)))
	elif pointers.size()==1 and (dragged or point.distance_to(origin)>=10):
		_pan(point-(last if dragged else origin))
		dragged = true

func pick(point: Vector2) -> Area3D:
	var start: Vector3 = camera.project_ray_origin(point)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(start,start+camera.project_ray_normal(point)*80,PICK_LAYER)
	ray.collide_with_areas = true
	ray.collide_with_bodies = false
	return get_world_3d().direct_space_state.intersect_ray(ray).get("collider") as Area3D

func _physics_process(_delta: float) -> void:
	if pending.is_empty():
		return
	var hit: Area3D = pick(pending[0])
	pending.clear()
	if not hit or animating:
		return
	animating = true
	var target: Node3D = portraits.get(str(hit.name),board)
	var tween: Tween = create_tween()
	tween.tween_property(target,"scale:x",1.12,0.055)
	tween.tween_property(target,"scale:x",1.0,0.075)
	tween.tween_callback(_open.bind(hit.get_meta("module")))

func _open(module: String) -> void:
	animating = false
	selected.emit(module)
