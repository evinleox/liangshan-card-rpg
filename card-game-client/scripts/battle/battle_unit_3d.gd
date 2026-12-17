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
const CLIPS: Array[String] = ["idle","run","attack","skill","hit","die"]
var model: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D
var body: Sprite3D
var facing: float
var paints: Dictionary[StandardMaterial3D,Color] = {}
var halo: MeshInstance3D
var nametag: Label3D
var status: Label3D
var bars: Sprite3D
var team: Color
var role: Color
var fall: float = -1.0
var flash: float = 0.0

func _load_model(key: String) -> bool:
	var path: String = "res://assets/models/heroes/%s.glb" % key
	if not ResourceLoader.exists(path):
		return false
	var scene: PackedScene = load(path) as PackedScene
	if not scene:
		return false
	var node: Node3D = scene.instantiate() as Node3D
	var players: Array[Node] = node.find_children("*","AnimationPlayer",true,false)
	var rigs: Array[Node] = node.find_children("*","Skeleton3D",true,false)
	if players.is_empty() or rigs.is_empty():
		node.free()
		return false
	var anim: AnimationPlayer = players[0] as AnimationPlayer
	for clip: String in CLIPS:
		if not anim.has_animation(clip):
			node.free()
			return false
	model = node
	player = anim
	skeleton = rigs[0] as Skeleton3D
	model.scale = Vector3.ONE*(0.84 if key=="boss_cross_1" else 0.68)
	add_child(model)
	face(Vector3.RIGHT*facing)
	# Each unit owns its flash and death tint, including repeated soldier instances.
	var copies: Dictionary = {}
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i: int in part.mesh.get_surface_count():
			var source: StandardMaterial3D = part.get_active_material(i) as StandardMaterial3D
			if source:
				if not copies.has(source):
					var local: StandardMaterial3D = source.duplicate() as StandardMaterial3D
					copies[source] = local
					paints[local] = local.albedo_color
				part.set_surface_override_material(i,copies[source])
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.playback_default_blend_time = 0.15
	for clip: String in CLIPS:
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if clip in ["idle","run"] else Animation.LOOP_NONE
	player.animation_finished.connect(_finished)
	motion("idle")
	player.advance(0)
	return true

func face(direction: Vector3) -> void:
	if model:
		model.rotation.y = atan2(-direction.x,-direction.z)
	elif body:
		body.flip_h = direction.x<0

func motion(clip: StringName) -> void:
	if player and fall<0 and player.current_animation!=clip:
		player.play(clip)

func _finished(clip: StringName) -> void:
	if clip=="hit":
		motion("idle")

func reset_pose() -> void:
	position = home
	face(Vector3.RIGHT*facing)
	if fall<0:
		motion("idle")

func update_art(art: Texture2D) -> void:
	if not body:
		return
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

func setup(id: int, data: Dictionary, font: Font, art: Texture2D, model_key: String = "") -> void:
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
	facing = 1.0 if ally else -1.0
	if model_key.is_empty():
		model_key = "hero_%d" % data.hero if ally else ("boss_cross_1" if data.hero==9001 else "enemy_soldier")
	if not _load_model(model_key):
		body = _sprite(0.69,0.0066)
		update_art(art)
		body.flip_h = not ally
		body.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var top: float = 2.24 if model_key=="boss_cross_1" else 1.65
	nametag = _label(font,top+0.25)
	nametag.text = title
	nametag.modulate = Color("fff1cc") if ally else Color("ffcab9")
	status = _label(font,top-0.06)
	status.position.x = -0.56 if ally else 0.56
	status.modulate = Color("ffe06f")
	bars = _sprite(top, 0.011)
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
		flash = 0
		if player:
			player.play("die")
		nametag.hide()
		status.hide()
		bars.hide()
		halo.hide()

func _tint(value: float) -> void:
	for paint: StandardMaterial3D in paints:
		var base: Color = paints[paint]
		paint.albedo_color = Color(base.r*value,base.g*value,base.b*value,base.a)
	if body:
		body.modulate = Color(value,value,value)

func settle() -> void:
	reset_pose()
	if player:
		player.clear_queue()
		player.stop(true)
		player.play("die" if fall>=0 else "idle",0)
		player.seek(player.current_animation_length if fall>=0 else 0.0,true)
		if fall>=0:
			player.pause()
	flash = 0
	if fall>=0:
		fall = 1
	_tint(0.58 if fall>=0 else 1.0)
	tick(0,false)

func tick(dt: float, active: bool) -> void:
	if player and dt>0 and player.is_playing():
		# Keep the first blend sample short even after a hitch or a 2x frame.
		var steps: int = maxi(1,ceili(dt*30.0))
		for i: int in steps:
			player.advance(dt/(steps*player.speed_scale))
	if flash>0:
		flash = maxf(0,flash-dt)
		_tint(1.8 if flash>0 else 1.0)
	halo.scale = Vector3.ONE * (1.22 if active else 1.0)
	halo.material_override.albedo_color = Color("ffdc63") if active else team
	if fall>=0:
		fall = minf(1.0,fall+dt)
		_tint(1.0-0.42*smoothstep(0.5,1.0,fall))
		if body:
			body.rotation.z = fall*1.5
			body.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			body.position.y = 0.69-fall*0.52
