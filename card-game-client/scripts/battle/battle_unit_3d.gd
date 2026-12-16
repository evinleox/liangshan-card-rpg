extends Node3D

# Name, role colour, weapon, headgear, beard. Art faces right before mirroring.
const HEROES: Dictionary = {
	1001: ["HERO_1001_NAME", "2fada0", "flag", "cap", true],
	1002: ["HERO_1002_NAME", "f19b34", "staff", "monk", true],
	1003: ["HERO_1003_NAME", "6ba7ed", "rod", "helm", true],
	1004: ["HERO_1004_NAME", "31c6a3", "fan", "cap", true],
	1005: ["HERO_1005_NAME", "ac8df4", "sword", "tao", true],
	1006: ["HERO_1006_NAME", "eda434", "blade", "wrap", true],
	1007: ["HERO_1007_NAME", "75bafa", "spear", "helm", false],
	1008: ["HERO_1008_NAME", "98cc54", "bow", "wrap", false],
	1009: ["HERO_1009_NAME", "ed6b50", "knives", "wrap", false],
	1010: ["HERO_1010_NAME", "e8663c", "axes", "monk", true]
}
const ICONS: Dictionary = {"STUN":"TXT_STUN_ALT", "POISON":"TXT_POISON_ALT", "ATK_UP":"↑"}
var home: Vector3
var title: String
var body: Sprite3D
var halo: MeshInstance3D
var nametag: Label3D
var status: Label3D
var bars: Sprite3D
var team: Color
var role: Color
var fall: float = -1.0
var flash: float = 0.0

func update_art(art: Texture2D) -> void:
	body.texture = art
	body.pixel_size = 1.45 / maxf(art.get_width(),art.get_height())

func _sprite(y: float, pixels: float) -> Sprite3D:
	var node: Sprite3D = Sprite3D.new()
	node.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	node.position.y = y
	node.pixel_size = pixels
	node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(node)
	return node

func _label(font: Font, y: float) -> Label3D:
	var node: Label3D = Label3D.new()
	node.font = font
	node.font_size = 42
	node.outline_size = 12
	node.pixel_size = 0.0052
	node.position.y = y
	node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.no_depth_test = true
	node.render_priority = 5
	add_child(node)
	return node

func setup(id: int, data: Dictionary, font: Font, art: Texture2D) -> void:
	var pos: int = absi(id)
	var ally: bool = id > 0
	if ally:
		home = Vector3(-2.2, 0, (pos - 1.5) * 3.0) if pos <= 2 else Vector3(-4.2, 0, (pos - 4) * 2.95)
	else:
		home = Vector3(2.2 + 1.6 * floori((pos - 1) / 3.0), 0, [-3.35, -0.09, 3.02][(pos - 1) % 3])
	position = home
	var spec: Array = HEROES.get(data.hero, [tr("TXT_LORD_FANG_LA") if data.hero == 9001 else tr("TXT_GUARD"), "d96c4c"])
	title = tr(spec[0]) if ally else tr("TXT_FOE")+tr(spec[0])
	role = Color(spec[1])
	team = Color("5dd9fe") if ally else Color("ff6651")
	halo = MeshInstance3D.new()
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 0.53
	ring.outer_radius = 0.585
	ring.rings = 32
	ring.ring_segments = 6
	halo.mesh = ring
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = team
	halo.material_override = mat
	halo.position.y = 0.045
	add_child(halo)
	var shadow: MeshInstance3D = MeshInstance3D.new()
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = 0.53
	disc.bottom_radius = 0.53
	disc.height = 0.015
	shadow.mesh = disc
	var shade: StandardMaterial3D = StandardMaterial3D.new()
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0.02,0.01,0.045,0.66)
	shadow.material_override = shade
	shadow.position.y = 0.017
	add_child(shadow)
	body = _sprite(0.69, 0.0066)
	update_art(art)
	body.flip_h = not ally
	body.transparent = true
	body.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	body.alpha_scissor_threshold = 0.23
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	nametag = _label(font, 1.78)
	nametag.text = title
	nametag.modulate = Color("fff1cc") if ally else Color("ffcab9")
	status = _label(font, 1.47)
	status.position.x = -0.56 if ally else 0.56
	status.modulate = Color("ffe06f")
	bars = _sprite(1.53, 0.011)
	bars.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bars.no_depth_test = true
	bars.render_priority = 4
	sync(data)

func sync(data: Dictionary) -> void:
	var img: Image = Image.create(88, 13, false, Image.FORMAT_RGBA8)
	img.fill(Color("151829"))
	img.fill_rect(Rect2i(2,2,6,9), role)
	img.fill_rect(Rect2i(10,2,roundi(76.0 * data.hp / data.max_hp),5), Color("55e7a2") if home.x < 0 else team)
	img.fill_rect(Rect2i(10,8,roundi(76.0 * data.rage / 100),3), Color("ffca4d"))
	bars.texture = ImageTexture.create_from_image(img)
	status.text = ""
	for buff: String in data.buffs:
		status.text += tr(ICONS.get(buff, ""))
	if data.dead and fall < 0.0:
		fall = 0.0
		body.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		nametag.hide()
		status.hide()
		bars.hide()
		halo.hide()

func tick(dt: float, active: bool) -> void:
	flash = maxf(0, flash - dt)
	body.modulate = Color(3,3,3,1) if flash > 0 else Color.WHITE
	halo.scale = Vector3.ONE * (1.22 if active else 1.0)
	halo.material_override.albedo_color = Color("ffdc63") if active else team
	if fall >= 0:
		fall = minf(1.0, fall + dt * 2.7)
		body.rotation.z = fall * 1.5
		body.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		body.position.y = 0.69 - fall * 0.52
		body.modulate.a = 1.0 - fall
		visible = fall < 1.0
