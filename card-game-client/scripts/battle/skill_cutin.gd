class_name SkillCutin
extends CanvasLayer

const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const Art = preload("res://scripts/battle/battle_art.gd")
const GOLD = preload("res://scripts/shaders/gold_calligraphy.gdshader")
var banner: TextureRect
var vignette: ColorRect
var seal: Label
var metal: ShaderMaterial = ShaderMaterial.new()
var anchor: Vector2

var screen: Control
var portrait: TextureRect
var title: Label
var strip: TextureRect
var ultimate: bool
var side: float
var phase: float
var key: String
var typeface: SystemFont = SystemFont.new()

func _ready() -> void:
	name = "SkillCutin"
	layer = 1
	metal.shader = GOLD
	vignette = ColorRect.new()
	var shade: ShaderMaterial = ShaderMaterial.new()
	shade.shader = preload("res://scripts/shaders/battle_vignette.gdshader")
	vignette.material = shade
	strip = TextureRect.new()
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art("battle_bar_frame")
	banner = TextureRect.new()
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	get_node("/root/AssetManager").asset_updated.connect(_art)
	_art("cutin_banner_bg")
	screen = Control.new()
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait = TextureRect.new()
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title = Label.new()
	typeface.font_names = PackedStringArray(["KaiTi","STKaiti","Yu Mincho","Noto Serif CJK SC","Droid Sans Fallback"])
	typeface.font_weight = 900
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var calligraphy: FontVariation = FontVariation.new()
	calligraphy.base_font = typeface
	calligraphy.variation_embolden = 0.85
	title.add_theme_font_override("font",calligraphy)
	title.add_theme_color_override("font_color",Color("ffdc7c"))
	title.add_theme_color_override("font_outline_color",Color("110e0b"))
	title.add_theme_color_override("font_shadow_color",Color("881607"))
	seal = Label.new()
	seal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_theme_font_override("font",typeface)
	seal.add_theme_color_override("font_color",Color("ffedcc"))
	var stamp: StyleBoxFlat = StyleBoxFlat.new()
	stamp.bg_color = Color("b42512")
	stamp.border_color = Color("ffba87")
	stamp.set_border_width_all(2)
	stamp.set_corner_radius_all(5)
	stamp.shadow_color = Color("380a06")
	stamp.shadow_size = 4
	seal.add_theme_stylebox_override("normal",stamp)
	seal.rotation = 0.085
	for control: Control in [vignette,banner,strip,portrait,title,seal]:
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		screen.add_child(control)
	screen.resized.connect(_layout)
	clear()

func _art(updated: String) -> void:
	if updated=="battle_bar_frame":
		strip.texture = Art.frame(get_node("/root/AssetManager"),updated)
	if updated=="cutin_banner_bg":
		banner.texture = Art.frame(get_node("/root/AssetManager"),updated)

func clear() -> void:
	hide()
	portrait.texture = null
	title.text = ""
	key = ""

func begin(caption: String,art_key: String,art: Texture2D,ally: bool) -> void:
	ultimate = art!=null
	banner.visible = ultimate
	seal.visible = ultimate
	vignette.visible = ultimate
	strip.visible = not ultimate
	title.material = metal if ultimate else null
	key = art_key
	side = 1 if ally else -1
	portrait.texture = art
	portrait.visible = ultimate
	portrait.flip_h = (not ally)!=(key in Rig.LEFT_FACING)
	phase = 0
	title.text = caption
	title.rotation = -0.048 if ultimate else 0.0
	title.add_theme_constant_override("outline_size",16 if ultimate else 5)
	title.add_theme_constant_override("shadow_outline_size",17 if ultimate else 4)
	title.add_theme_constant_override("shadow_offset_x",5 if ultimate else 1)
	title.add_theme_constant_override("shadow_offset_y",9 if ultimate else 2)
	show()
	_layout()

func _layout() -> void:
	if not visible:
		return
	var span: Vector2 = screen.size
	var h: float = span.y
	var px: int = roundi(h*0.17) if ultimate else 19
	var limit: float = span.x*(0.70 if ultimate else 0.16)
	var measured: float = typeface.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = mini(px,floori(px*limit/maxf(1,measured)))
	title.add_theme_font_size_override("font_size",px)
	var width: float = typeface.get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	title.size = Vector2(width+32,px*1.7)
	metal.set_shader_parameter("extent",title.size)
	seal.text = tr("BATTLE_SEAL")
	seal.add_theme_font_size_override("font_size",22 if seal.text.length()==2 else 17)
	seal.size = Vector2(60,56)
	seal.pivot_offset = seal.size/2
	vignette.size = span
	banner.size = Vector2(span.x*1.06,h*0.71)
	title.pivot_offset = title.size/2
	portrait.size = Vector2.ONE*h*1.32
	portrait.pivot_offset = portrait.size*0.5
	strip.size = span if ultimate else Vector2(clampf(width*1.45+42,168,limit*1.45+42),74)
	sample(phase)

# Sample the battle clock, including speed changes in the middle of the slam.
func sample(t: float) -> void:
	phase = t
	if t>=1.0:
		clear()
		return
	var span: Vector2 = screen.size
	var center: Vector2 = span/2 if ultimate else anchor.clamp(strip.size*0.5+Vector2(4,5),span-strip.size*0.5-Vector2(4,5))
	var enter: float = 1.0-smoothstep(0,0.29,t)
	var exit: float = smoothstep(0.84,1,t)
	var slam: float = clampf((t-0.17)/0.23,0,1)
	var shock: float = smoothstep(0.32,0.39,t)*(1.0-smoothstep(0.39,0.61,t))
	var jitter: Vector2 = Vector2(sin(t*153),cos(t*116))*shock*6.0 if ultimate else Vector2.ZERO
	screen.modulate.a = smoothstep(0,0.07,t)*(1-exit)
	banner.position = center-banner.size/2+jitter+Vector2(0,-18)
	banner.scale.y = smoothstep(0,0.16,t)
	banner.pivot_offset = banner.size/2
	strip.position = center-strip.size/2+jitter
	portrait.position = center-portrait.pivot_offset+Vector2(side*span.x*(exit*0.32-enter*0.98),span.y*0.21)+jitter
	portrait.scale = Vector2.ONE*(1.0+0.12*t+0.08*shock-0.4*enter)
	title.position = center-title.pivot_offset+jitter
	if ultimate:
		title.position += Vector2(-33,span.y*0.19)
		title.scale = Vector2.ONE*Tween.interpolate_value(2.1,-1.1,slam,1.0,Tween.TRANS_BACK,Tween.EASE_OUT)
		title.modulate.a = smoothstep(0,0.55,slam)
		title.add_theme_color_override("font_color",Color.WHITE)
		metal.set_shader_parameter("sweep",lerpf(-0.1,1.25,smoothstep(0.29,0.85,t)))
		seal.position = title.position+title.pivot_offset+Vector2(title.size.x/2+32,-12)-seal.pivot_offset
		seal.scale = title.scale
		seal.modulate.a = smoothstep(0.28,0.46,t)
	else:
		title.scale = Vector2.ONE
		title.position.y -= 1
		title.modulate.a = 1
		title.add_theme_color_override("font_color",Color("ffe2a0"))
