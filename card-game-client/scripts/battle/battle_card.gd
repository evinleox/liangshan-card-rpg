extends Control

const Art = preload("res://scripts/battle/battle_art.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const Meter = preload("res://scripts/battle/battle_meter.gd")
var meter: Meter
var portrait: Texture2D
var frame: AtlasTexture
var hero: int
var dead: bool
var flash: float
var lift: float
var face: Rect2
var tint: ShaderMaterial = ShaderMaterial.new()
var assets: Node
var border: StyleBoxFlat = StyleBoxFlat.new()

func setup(data: Dictionary,font: Font) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.bg_color = Color("a46a28")
	border.set_corner_radius_all(9)
	border.shadow_size = 12
	size = Vector2(92,101)
	hero = data.hero
	tint.shader = preload("res://scripts/shaders/battle_portrait.gdshader")
	material = tint
	assets = get_node("/root/AssetManager")
	assets.asset_updated.connect(_art)
	_art("battle_hero_frame")
	_art("hero_%d" % hero)
	meter = Meter.new()
	add_child(meter)
	meter.setup(font,true,true)
	meter.position.y = 76
	sync(data,true)

func _art(key: String) -> void:
	if key=="battle_hero_frame":
		frame = Art.frame(assets,key)
	elif key=="hero_%d" % hero:
		portrait = assets.get_texture(key,"res://assets/art/heroes/%s.png" % key)
		face = Art.bust(portrait,Rig.GUIDES.get(hero,Rig.GUIDES[1002])[0])
	queue_redraw()

func sync(data: Dictionary,instant: bool = false) -> void:
	dead = data.dead
	tint.set_shader_parameter("fallen",dead)
	meter.sync(data,instant)
	if dead:
		flash = 0
	tick(0)

func tick(dt: float) -> void:
	meter.tick(dt)
	flash = maxf(0,flash-dt)
	var pulse: float = 0.5+0.5*sin(meter.clock*6)
	lift = 5+3*pulse if meter.full else 0
	tint.set_shader_parameter("glow",(0.26*pulse if meter.full else 0.0)+flash*2)
	queue_redraw()

func _draw() -> void:
	var box: Rect2 = Rect2(1,0,90,90)
	if meter.full or flash>0:
		border.shadow_color = Color(1,0.65,0.1,0.45+0.3*sin(meter.clock*6))
		draw_style_box(border,box)
	draw_texture_rect(frame,box,false)
	draw_texture_rect_region(portrait,Rect2(9,8,74,74),face)
