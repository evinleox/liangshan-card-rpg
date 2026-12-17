extends Node3D

const Assets = preload("res://scripts/autoload/asset_manager.gd")
const KEY: String = "battle_arena_stage_25d"
const PATH: String = "res://assets/art/env/battle_arena_stage_25d.jpg"
# Flame centers measured on the uncropped artwork in 1280 x 720 design units.
const FLAMES: Array[float] = [275,463,817,1004]
var assets: Assets
@onready var arena: TextureRect = $"../Backdrop/Arena"
@onready var camera: Camera3D = $"../Camera3D"
var halos: Array[TextureRect] = []
var fires: Array[CPUParticles3D] = []
var clock: float = 0.0

func _ready() -> void:
	if not assets:
		assets = get_node("/root/AssetManager")
	assets.asset_updated.connect(_refresh_art)
	var light: GradientTexture2D = GradientTexture2D.new()
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5,0.5)
	light.fill_to = Vector2(1,0.5)
	light.gradient = Gradient.new()
	light.gradient.offsets = PackedFloat32Array([0,0.38,1])
	light.gradient.colors = PackedColorArray([Color("ffac43bb"),Color("ff711754"),Color("ff610000")])
	var glow: CanvasItemMaterial = CanvasItemMaterial.new()
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for i: int in FLAMES.size():
		var halo: TextureRect = TextureRect.new()
		halo.texture = light
		halo.material = glow
		halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		arena.add_child(halo)
		halos.append(halo)
		_embers()
	_refresh_art(KEY)
	arena.resized.connect(_layout)

func _refresh_art(key: String) -> void:
	if key==KEY:
		arena.texture = assets.get_texture(KEY,PATH)
		_layout()

func _layout() -> void:
	var view: Vector2 = arena.size
	if view.y<=0 or view.x<=0:
		return
	# Preserve the 16:9 formation width on narrower tablets.
	var extra: float = maxf(1.0,view.y*16.0/(view.x*9.0))
	camera.fov = rad_to_deg(2*atan(tan(deg_to_rad(25.5))*extra))
	camera.rotation_degrees.x = -14.5+minf(5,9*(extra-1))
	var source: Vector2 = arena.texture.get_size()
	var cover: Vector2 = source*maxf(view.x/source.x,view.y/source.y)
	arena.pivot_offset = view*0.5
	arena.scale = Vector2.ONE*1.04
	var offset: Vector2 = (view-cover)*0.5
	for i: int in halos.size():
		var halo: TextureRect = halos[i]
		halo.size = Vector2.ONE*cover.x*0.104
		halo.position = offset+cover*Vector2(FLAMES[i]/1280.0,367.0/720.0)-halo.size*0.5
	_process(0)

func _process(delta: float) -> void:
	clock += delta
	var margin: Vector2 = arena.size*0.018
	var shift: Vector2 = Vector2(-camera.h_offset,camera.v_offset)*arena.size.y*0.055
	arena.position = shift.clamp(-margin,margin)
	for i: int in halos.size():
		var halo: TextureRect = halos[i]
		halo.modulate.a = 0.69+0.16*sin(clock*3.8+i*2)+0.07*sin(clock*10.7+i)
		var point: Vector2 = halo.get_global_rect().get_center()
		fires[i].global_position = camera.project_position(point,16.0)

func _embers() -> void:
	var sparks: CPUParticles3D = CPUParticles3D.new()
	sparks.local_coords = true
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	sparks.emission_box_extents = Vector3(0.28,0.06,0.04)
	sparks.amount = 14
	sparks.lifetime = 2.6
	sparks.preprocess = 2
	sparks.direction = Vector3.UP
	sparks.gravity = Vector3(0.035,0.04,0)
	sparks.initial_velocity_min = 0.22
	sparks.initial_velocity_max = 0.78
	sparks.scale_amount_min = 0.35
	var ember: QuadMesh = QuadMesh.new()
	ember.size = Vector2(0.027,0.043)
	var gold: StandardMaterial3D = StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gold.albedo_color = Color("ffc686")
	ember.material = gold
	gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fade: Gradient = Gradient.new()
	fade.offsets = PackedFloat32Array([0,0.15,0.62,1])
	fade.colors = PackedColorArray([Color.TRANSPARENT,Color.WHITE,Color("ffd282b0"),Color.TRANSPARENT])
	sparks.color_ramp = fade
	gold.vertex_color_use_as_albedo = true
	sparks.mesh = ember
	add_child(sparks)
	fires.append(sparks)
