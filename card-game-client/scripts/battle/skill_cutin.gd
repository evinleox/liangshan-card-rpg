class_name SkillCutin
extends CanvasLayer

const INK = preload("res://scripts/shaders/cutin.gdshader")
var screen: Control
var portrait: TextureRect
var title: Label
var strip: ColorRect
var ink: ShaderMaterial
var ultimate: bool
var side: float
var phase: float
var key: String
var typeface: SystemFont = SystemFont.new()

func _ready() -> void:
	name = "SkillCutin"
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip = ColorRect.new()
	ink = ShaderMaterial.new()
	ink.shader = INK
	strip.material = ink
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title = Label.new()
	typeface.font_names = PackedStringArray(["KaiTi","STKaiti","Yu Mincho","Noto Serif CJK SC","Droid Sans Fallback"])
	typeface.font_weight = 900
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font",typeface)
	title.add_theme_color_override("font_color",Color("ffdc7c"))
	title.add_theme_color_override("font_outline_color",Color("110e0b"))
	title.add_theme_color_override("font_shadow_color",Color("bc2610"))
	for control: Control in [strip,portrait,title]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(control)
	screen.resized.connect(_layout)
	clear()

func clear() -> void:
	hide()
	portrait.texture = null
	title.text = ""
	key = ""

func begin(caption: String,art_key: String,art: Texture2D,ally: bool) -> void:
	ultimate = art!=null
	key = art_key
	side = 1 if ally else -1
	portrait.texture = art
	portrait.visible = ultimate
	portrait.flip_h = not ally
	phase = 0
	title.text = caption
	title.rotation = -0.048 if ultimate else 0.0
	title.add_theme_constant_override("outline_size",16 if ultimate else 5)
	title.add_theme_constant_override("shadow_outline_size",17 if ultimate else 4)
	title.add_theme_constant_override("shadow_offset_x",5 if ultimate else 1)
	title.add_theme_constant_override("shadow_offset_y",9 if ultimate else 2)
	ink.set_shader_parameter("side",side)
	ink.set_shader_parameter("shade",0.6 if ultimate else 0.0)
	show()
	_layout()

func _layout() -> void:
	if not visible:
		return
	var span: Vector2 = screen.size
	var h: float = span.y
	var px: int = roundi(h*0.16) if ultimate else 30
	var limit: float = span.x*(0.74 if ultimate else 0.44)
	var measured: float = typeface.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = mini(px,floori(px*limit/maxf(1,measured)))
	title.add_theme_font_size_override("font_size",px)
	title.size = Vector2(limit+40,px*1.7)
	title.pivot_offset = title.size/2
	portrait.size = Vector2.ONE*h*1.32
	portrait.pivot_offset = portrait.size*0.5
	strip.size = span if ultimate else Vector2(clampf(measured+100,300,limit+100),106)
	ink.set_shader_parameter("aspect",strip.size.aspect())
	sample(phase)

# Sample the battle clock, including speed changes in the middle of the slam.
func sample(t: float) -> void:
	phase = t
	if t>=1.0:
		clear()
		return
	var span: Vector2 = screen.size
	var center: Vector2 = span/2 if ultimate else Vector2(span.x/2,118)
	var enter: float = 1.0-smoothstep(0,0.29,t)
	var exit: float = smoothstep(0.84,1,t)
	var slam: float = clampf((t-0.17)/0.23,0,1)
	var shock: float = smoothstep(0.32,0.39,t)*(1.0-smoothstep(0.39,0.61,t))
	var jitter: Vector2 = Vector2(sin(t*153),cos(t*116))*shock*6.0 if ultimate else Vector2.ZERO
	screen.modulate.a = smoothstep(0,0.07,t)*(1-exit)
	ink.set_shader_parameter("phase",t)
	strip.position = center-strip.size/2+jitter
	portrait.position = center-portrait.pivot_offset+Vector2(side*span.x*(exit*0.32-enter*0.98),span.y*0.21)+jitter
	portrait.scale = Vector2.ONE*(1.0+0.12*t+0.08*shock-0.4*enter)
	title.position = center-title.pivot_offset+jitter
	if ultimate:
		title.position.y += span.y*0.225
		title.scale = Vector2.ONE*Tween.interpolate_value(2.1,-1.1,slam,1.0,Tween.TRANS_BACK,Tween.EASE_OUT)
		title.modulate.a = smoothstep(0,0.55,slam)
		title.add_theme_color_override("font_color",Color("ffcf59").lerp(Color("fffad6"),shock))
	else:
		title.scale = Vector2.ONE
		title.position.y -= 10*(enter+exit)
		title.modulate.a = 1
		title.add_theme_color_override("font_color",Color("ffe2a0"))
