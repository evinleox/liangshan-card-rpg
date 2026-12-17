extends Label

const GOLD = preload("res://scripts/shaders/gold_calligraphy.gdshader")
const COLORS: Dictionary = {"normal":"fff1ce","ultimate":"ffffff","heal":"73ffb6","shield":"93e0ff","poison":"c284fa","status":"ffd47e"}
var kind: String
var origin: Vector2
var direction: float
var age: float
var duration: float

func setup(face: Font,value: String,category: String,at: Vector2,side: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	text = value
	kind = category
	direction = side
	var heavy: bool = kind=="ultimate"
	duration = 1.02 if heavy else 0.84
	add_theme_font_override("font",face)
	add_theme_font_size_override("font_size",52 if heavy else (20 if kind=="status" else 30))
	add_theme_color_override("font_color",Color(COLORS[kind]))
	add_theme_color_override("font_outline_color",Color("1e0d18"))
	add_theme_constant_override("outline_size",10 if heavy else 6)
	reset_size()
	pivot_offset = size/2
	origin = at-pivot_offset
	if heavy:
		var gold: ShaderMaterial = ShaderMaterial.new()
		gold.shader = GOLD
		gold.set_shader_parameter("extent",size)
		gold.set_shader_parameter("crimson",true)
		material = gold
	tick(0)

func tick(dt: float) -> bool:
	age += dt
	var t: float = minf(1,age/duration)
	var heavy: bool = kind=="ultimate"
	position = origin+Vector2(direction*49*t,-62*t-34*4*t*(1-t))
	if kind in ["heal","shield","status"]:
		position = origin-Vector2(0,82*t)
	if heavy:
		(material as ShaderMaterial).set_shader_parameter("sweep",t*1.9)
		scale = Vector2.ONE*Tween.interpolate_value(1.85,-0.85,minf(1,t*2),1.0,Tween.TRANS_BOUNCE,Tween.EASE_OUT)
	else:
		scale = Vector2.ONE*(1.0+0.2*sin(PI*minf(1,t*4)))
	modulate.a = 1-smoothstep(0.62,1,t)
	return t>=1
