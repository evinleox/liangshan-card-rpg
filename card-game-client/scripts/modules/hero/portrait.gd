extends Control

const Assets = preload("res://scripts/autoload/asset_manager.gd")
var manager: Assets
var art: Texture2D
var automatic: float = 0.0
var elapsed: float = 0.0
var action: float = 1.0
var pulses: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var hero_id: int

func _update(key: String) -> void:
	if key == "hero_%d" % hero_id:
		art = manager.get_texture(key,"res://assets/art/heroes/%s.png" % key)
		queue_redraw()

func setup(id: int, source: Assets = null) -> void:
	hero_id = id
	manager = source if source else get_node("/root/AssetManager")
	manager.asset_updated.connect(_update)
	_update("hero_%d" % id)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	automatic = rng.randf_range(3.5,5.5)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("TXT_TAP_FOR_ACTION")

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		trigger()
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		trigger()
		accept_event()

func trigger() -> void:
	pulses += 1
	action = 0.0
	automatic = rng.randf_range(3.5,5.5)
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	automatic -= delta
	action = minf(1,action+delta/0.85)
	if automatic <= 0:
		trigger()
	queue_redraw()

func _draw() -> void:
	if art == null:
		return
	var mid: Vector2 = size/2
	var pulse: float = sin(action*PI)
	var breath: float = sin(elapsed*2.4)
	var radius: float = minf(mid.x,mid.y)*0.91
	for i: int in 12:
		draw_circle(mid,radius-i*8,Color(0.3,0.87,0.78,0.032+pulse*0.045))
	draw_arc(mid,radius,0,TAU,96,Color("cba556"),1.5,true)
	for i: int in 20:
		var a: float = TAU*i/20 + elapsed*0.06
		draw_arc(mid,radius-6,a,a+0.22,12,Color("aa995f"),3,true)
	var dim: Vector2 = art.get_size()
	dim *= minf(size.x/dim.x,(size.y-24)/dim.y)
	var anchor: Vector2 = Vector2(mid.x,size.y-7)
	var tilt: float = 0.018*breath
	var tint: Color = Color("ffd068")
	match hero_id:
		1001,1004,1005:
			anchor.y -= 14*pulse
			tint = Color("76fff4")
		1007,1008,1009:
			anchor.x += 13*sin(action*TAU)*pulse
			anchor.y -= 21*pulse
			tilt += sin(action*TAU)*0.1*pulse
			tint = Color("a2dbff")
		_:
			anchor.y -= 19*pulse
			tilt += sin(action*TAU)*0.08*pulse
	draw_set_transform(anchor,tilt,Vector2(1.0-0.008*breath,1.0+0.018*breath))
	draw_texture_rect(art,Rect2(Vector2(-dim.x/2,-dim.y),dim),false)
	if art.has_meta("placeholder"):
		draw_string(get_theme_default_font(),Vector2(-dim.x/2,-dim.y*0.47),tr("TXT_HERO_D") % hero_id,HORIZONTAL_ALIGNMENT_CENTER,dim.x,22,Color.WHITE)
	draw_set_transform(Vector2.ZERO,0)
	if action < 1.0:
		var glint: Vector2 = mid+Vector2(dim.x*0.29,dim.y*(0.15-0.64*action))
		for i: int in 8:
			draw_line(glint,glint+Vector2.from_angle(i*PI/4+action)*pulse*(44 if i%2==0 else 16),Color(1,0.93,0.65,pulse),3,true)
		for i: int in 26:
			var p: Vector2 = Vector2(mid.x+sin(i*74.2+action*1.4)*radius,size.y*(1.0-fmod(action+i*0.37,1.0)))
			draw_circle(p,2+i%3,Color(tint,pulse))
		draw_arc(mid,radius*(0.64+action*0.5),action*TAU,action*TAU+4.6,72,Color(tint,pulse),4,true)
