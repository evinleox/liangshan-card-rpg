extends Control

const Art = preload("res://scripts/battle/battle_art.gd")
var hero: int
var frame: AtlasTexture
var portrait: Texture2D
var region: Rect2

func setup(id: int,locked: bool) -> void:
	hero = id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tint: ShaderMaterial = ShaderMaterial.new()
	tint.shader = preload("res://scripts/shaders/battle_portrait.gdshader")
	tint.set_shader_parameter("fallen",locked)
	material = tint
	get_node("/root/AssetManager").asset_updated.connect(_refresh)
	_refresh("battle_hero_frame")
	_refresh("avatar_%d" % id)

func _refresh(key: String) -> void:
	var assets: Node = get_node("/root/AssetManager")
	if key=="battle_hero_frame":
		frame = Art.frame(assets,key)
	elif key=="avatar_%d" % hero:
		portrait = assets.get_texture(key,"res://assets/art/avatars/%s.png" % key)
		region = Rect2(Vector2.ZERO,portrait.get_size())
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(frame,Rect2(Vector2.ZERO,size),false)
	draw_texture_rect_region(portrait,Rect2(size*0.085,size*0.83),region)
