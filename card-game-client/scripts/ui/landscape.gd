extends Control

@export var asset_key: String = "ui_battle"
var background: Texture2D

func _ready() -> void:
	var manager: Node = get_node("/root/AssetManager")
	manager.asset_updated.connect(_update)
	_update(asset_key)
	resized.connect(queue_redraw)

func _update(key: String) -> void:
	if key == asset_key:
		background = get_node("/root/AssetManager").get_texture(key,"res://assets/art/env/bg_login.jpg" if key=="bg_login" else "res://assets/art/ui/%s.png" % key)
		queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("102125"))
	if background and not background.has_meta("placeholder"):
		var dim: Vector2 = background.get_size()
		var factor: float = maxf(size.x/dim.x,size.y/dim.y)
		draw_texture_rect(background,Rect2((size-dim*factor)/2,dim*factor),false)
