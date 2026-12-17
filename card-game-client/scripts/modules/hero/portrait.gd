extends Control

const Assets = preload("res://scripts/autoload/asset_manager.gd")
var manager: Assets
var art: Texture2D
var automatic: float = 0.0
const Live = preload("res://scripts/shaders/hero_live2d.gdshader")
var action: float = 1.0
var pulses: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var hero_id: int

var body: TextureRect = TextureRect.new()
var live: ShaderMaterial = ShaderMaterial.new()
var spark: CPUParticles2D = CPUParticles2D.new()
var idle: bool = true
var bounds: Rect2

func _update(key: String) -> void:
	if key != "hero_%d" % hero_id:
		return
	art = manager.get_texture(key,"res://assets/art/heroes/%s.png" % key)
	body.texture = art
	# Share the trimmed UV region across the roster and the street. Keep the original alpha.
	if not art.has_meta("portrait_bounds"):
		var region: Rect2 = Rect2(Vector2.ZERO,art.get_size())
		var img: Image = art.get_image()
		if img and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			var used: Rect2i = img.get_used_rect()
			if used.has_area():
				region = Rect2(used)
		art.set_meta("portrait_bounds",region)
	bounds = art.get_meta("portrait_bounds")
	var origin: Vector2 = bounds.position/art.get_size()
	var extent: Vector2 = bounds.size/art.get_size()
	live.set_shader_parameter("crop",Vector4(origin.x,origin.y,extent.x,extent.y))
	_layout()

func _layout() -> void:
	if not bounds.has_area():
		return
	body.size = bounds.size*minf(size.x/bounds.size.x,size.y/bounds.size.y)
	body.position = Vector2((size.x-body.size.x)/2,size.y-body.size.y)
	spark.position = size*0.5
	spark.emission_sphere_radius = size.y*0.42
	spark.radial_accel_min = -size.y*0.92
	spark.radial_accel_max = -size.y*0.65

func setup(id: int, source: Assets = null) -> void:
	hero_id = id
	manager = source if source else get_node("/root/AssetManager")
	manager.asset_updated.connect(_update)
	live.shader = Live
	live.set_shader_parameter("phase",rng.randf()*TAU)
	body.material = live
	body.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(body)
	spark.emitting = false
	spark.one_shot = true
	spark.amount = 24
	spark.explosiveness = 0.83
	spark.lifetime = 0.92
	spark.gravity = Vector2.ZERO
	spark.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	spark.color = Color("ffd168")
	spark.scale_amount_min = 1.5
	spark.scale_amount_max = 3.5
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE,Color.TRANSPARENT])
	spark.color_ramp = fade
	add_child(spark)
	resized.connect(_layout)
	_update("hero_%d" % id)
	automatic = rng.randf_range(3.5,5.5)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("TXT_TAP_FOR_ACTION")

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		trigger()
		accept_event()

func trigger() -> void:
	pulses += 1
	action = 0.0
	automatic = rng.randf_range(3.5,5.5)
	live.set_shader_parameter("sweep",action)
	spark.restart()
	spark.emitting = true

func _process(delta: float) -> void:
	if action<1.0:
		action = minf(1,action+delta/0.92)
		live.set_shader_parameter("sweep",action)
	if idle:
		automatic -= delta
		if automatic<=0:
			trigger()
