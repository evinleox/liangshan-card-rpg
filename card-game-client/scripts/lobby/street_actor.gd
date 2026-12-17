extends Node2D

const Portrait = preload("res://scripts/modules/hero/portrait.gd")
const Shadow = preload("res://scripts/shaders/contact.gdshader")
var portrait: Portrait = Portrait.new()
var plate: Label
var foot: Vector2
var module: String
var hero_id: int

func setup(id: int,at: Vector2,route: String = "") -> void:
	hero_id = id
	module = route
	foot = at
	var contact: ColorRect = ColorRect.new()
	contact.size = Vector2(112,23)
	contact.position = Vector2(-56,-12)
	contact.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade: ShaderMaterial = ShaderMaterial.new()
	shade.shader = Shadow
	contact.material = shade
	add_child(contact)
	portrait.size = Vector2(118,142)
	portrait.position = Vector2(-59,-142)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait)
	portrait.setup(id)
	portrait.face(at.x>0.5)
	if not route.is_empty():
		plate = Label.new()
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.theme = get_node("/root/UIManager").shared
		plate.add_theme_color_override("font_color",Color("ffe3a6"))
		plate.add_theme_color_override("font_outline_color",Color("130d06"))
		plate.add_theme_constant_override("outline_size",3)
		plate.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
		get_node("/root/AssetManager").asset_updated.connect(_skin)
		_skin("ui_bar_scroll")
		add_child(plate)

func _skin(key: String) -> void:
	if key!="ui_bar_scroll":
		return
	var jade: StyleBoxTexture = StyleBoxTexture.new()
	jade.texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/ui/ui_bar_scroll.png")
	for side: int in 4:
		jade.set_texture_margin(side,28 if side%2==0 else 14)
		jade.set_content_margin(side,0)
	plate.add_theme_stylebox_override("normal",jade)

func place(screen: Vector2,ratio: float,clock: float) -> void:
	position = screen
	z_index = roundi(foot.y*1000)
	var perspective: float = lerpf(0.63,1.14,inverse_lerp(0.64,0.88,foot.y))
	scale = Vector2.ONE*perspective*ratio
	if plate:
		plate.position = Vector2(-plate.size.x/2,-152-plate.size.y+2*sin(clock*1.7+hero_id))

func nameplate(value: String) -> void:
	plate.text = value
	var px: int = 24
	var font: Font = plate.get_theme_font("font")
	var width: float = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	plate.add_theme_font_size_override("font_size",mini(px,floori(px*140/maxf(1,width))))
	plate.size = Vector2(minf(140,width)+48,50)

func contains(point: Vector2) -> bool:
	var local: Vector2 = to_local(point)
	if plate and plate.get_rect().has_point(local):
		return true
	var half: float = maxf(24/scale.x,portrait.rig.dimensions.x*absf(portrait.rig.scale.x)*0.46)
	return absf(local.x)<=half and local.y>=-144 and local.y<=6
