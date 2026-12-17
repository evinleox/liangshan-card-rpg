extends Node2D

const Portrait = preload("res://scripts/modules/hero/portrait.gd")
const Shadow = preload("res://scripts/shaders/contact.gdshader")
var portrait: Portrait = Portrait.new()
var plate: Label
var foot: Vector2
var destination: Vector2
var module: String
var hero_id: int
var rest: float
var walking: bool = false
var speaking: bool = false
var pace: float = 0.0
var stride: float = 0.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func setup(id: int,at: Vector2,route: String = "") -> void:
	hero_id = id
	module = route
	foot = at
	destination = at
	rest = rng.randf_range(2.5,5)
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
	portrait.live.set_shader_parameter("facing_left",at.x>0.5)
	if not route.is_empty():
		plate = Label.new()
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.theme = get_node("/root/UIManager").shared
		plate.add_theme_color_override("font_color",Color("ffe3a6"))
		plate.add_theme_color_override("font_outline_color",Color("130d06"))
		plate.add_theme_constant_override("outline_size",3)
		var jade: StyleBoxFlat = StyleBoxFlat.new()
		jade.bg_color = Color("102326dd")
		jade.border_color = Color("d6ae68d0")
		jade.set_border_width_all(1)
		jade.set_corner_radius_all(10)
		plate.add_theme_stylebox_override("normal",jade)
		add_child(plate)

func place(screen: Vector2,ratio: float,clock: float) -> void:
	position = screen
	z_index = roundi(foot.y*1000)
	var perspective: float = lerpf(0.63,1.14,inverse_lerp(0.64,0.88,foot.y))
	scale = Vector2.ONE*perspective*ratio
	if plate:
		plate.position = Vector2(-plate.size.x/2,-152-plate.size.y+2*sin(clock*1.7+hero_id))

func nameplate(value: String) -> void:
	plate.text = value
	var px: int = 21
	var font: Font = plate.get_theme_font("font")
	var width: float = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	plate.add_theme_font_size_override("font_size",mini(px,floori(px*140/maxf(1,width))))
	plate.size = Vector2(minf(140,width)+18,35)

func contains(point: Vector2) -> bool:
	var local: Vector2 = to_local(point)
	if plate and plate.get_rect().has_point(local):
		return true
	var half: float = maxf(24/scale.x,portrait.body.size.x*0.46)
	return absf(local.x)<=half and local.y>=-144 and local.y<=6

func advance(delta: float,heroes: Array) -> void:
	if speaking:
		return
	if not walking:
		rest -= delta
		if rest>0 or portrait.action<1.0:
			return
		for attempt: int in 40:
			var candidate: Vector2 = Vector2(rng.randf_range(0.16,0.83),rng.randf_range(0.796,0.825))
			if absf(candidate.x-foot.x)<0.056:
				continue
			var clear: bool = true
			for other: Node2D in heroes:
				if other!=self and absf(other.destination.x-candidate.x)<0.068:
					clear = false
					break
			if clear:
				destination = candidate
				walking = true
				portrait.live.set_shader_parameter("facing_left",destination.x<foot.x)
				portrait.idle = false
				break
		if not walking:
			rest = 0.65
			return
	pace = move_toward(pace,minf(0.046,foot.distance_to(destination)*4+0.005),delta*0.135)
	foot = foot.move_toward(destination,pace*delta)
	stride += pace*delta*220
	portrait.live.set_shader_parameter("stride",absf(sin(stride))*pace/0.046)
	if foot.is_equal_approx(destination):
		walking = false
		pace = 0
		rest = rng.randf_range(2.5,5)
		portrait.idle = true
		portrait.live.set_shader_parameter("stride",0.0)
