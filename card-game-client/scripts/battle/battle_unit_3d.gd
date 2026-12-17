extends Node3D

# Stagger rows over the stone apron, keeping the front rank above the cards.
const ALLIES: Array[Vector3] = [
	Vector3(-3.45,0,-2.85), Vector3(-1.46,0,-0.12),
	Vector3(-7.38,0,-3.32), Vector3(-4.84,0,-1.3), Vector3(-7.32,0,0.55)
]
const ENEMIES: Array[Vector3] = [Vector3(1.1,0,-3.66),Vector3(1.95,0,-1.26),Vector3(2.75,0,0.52)]
const SPACING: Array[float] = [3.35,2.92,2.57]
const Meter = preload("res://scripts/battle/battle_meter.gd")
var home: Vector3
var title: String
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const CONTACT = preload("res://scripts/shaders/contact_shadow.gdshader")
const FOOT: Vector2 = Vector2(288,340)
const SCALE_2D: float = 0.61
var art_key: String
var hero_id: int
var rig: Rig
var viewport: SubViewport
var player: AnimationPlayer
var body: Sprite3D
var facing: float
var halo: MeshInstance3D
var bars: Meter
var top: float
var aura: StandardMaterial3D = StandardMaterial3D.new()
var base_key: String
var aura_key: String
var phase: float = 0.0
var fall: float = -1.0
var flash: float = 0.0:
	set(value):
		flash = value
		if rig:
			rig.flash = 0.82*smoothstep(0.0,0.14,value)

func face(direction: Vector3) -> void:
	body.flip_h = direction.x*rig.forward<0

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
	# Swap the skin on a hot update without restarting the report clock.
	var clip: StringName = &"idle"
	var time: float = 0
	var speed: float = 1
	if rig:
		clip = player.assigned_animation
		time = player.current_animation_position if player.is_playing() else 0.0
		speed = player.speed_scale
		rig.free()
	rig = Rig.new()
	viewport.add_child(rig)
	rig.setup(hero_id,art,art_key)
	rig.flash = 0.82*smoothstep(0.0,0.14,flash)
	rig.scale = Vector2.ONE*SCALE_2D
	rig.position = FOOT
	player = rig.player
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.animation_finished.connect(_finished)
	player.speed_scale = speed
	player.play(clip,0)
	player.seek(time,true)
	if fall>=1:
		settle()

func _sprite(y: float, pixels: float) -> Sprite3D:
	var node: Sprite3D = Sprite3D.new()
	node.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	node.position.y = y
	node.pixel_size = pixels
	node.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(node)
	return node

func setup(id: int, data: Dictionary, font: Font, art: Texture2D, key: String = "") -> void:
	var pos: int = absi(id)
	var ally: bool = id > 0
	# Offset successive ranks in screen space so the meters fall between silhouettes.
	if ally:
		home = ALLIES[pos-1]
	elif key=="boss_cross_1" or data.hero==9001:
		home = Vector3(4.1,0,-1.26)
	elif key.begins_with("hero_") and pos<=5:
		home = ALLIES[pos-1]*Vector3(-1,1,1)
	else:
		var rank: int = (pos-1)%3
		var column: int = floori((pos-1)/3.0)
		home = ENEMIES[rank]+Vector3.RIGHT*SPACING[rank]*column
	position = home
	base_key = "aura_ally" if ally else "aura_enemy"
	aura_key = base_key
	halo = MeshInstance3D.new()
	var seal: PlaneMesh = PlaneMesh.new()
	seal.size = Vector2.ONE*1.82
	halo.mesh = seal
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura.render_priority = 1
	halo.material_override = aura
	get_node("/root/AssetManager").asset_updated.connect(_seal)
	_seal(aura_key)
	halo.position.y = 0.045
	add_child(halo)
	var shadow: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(1.52,0.71)
	shadow.mesh = plane
	var contact: ShaderMaterial = ShaderMaterial.new()
	contact.shader = CONTACT
	shadow.material_override = contact
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.name = "ContactShadow"
	shadow.position.y = 0.02
	add_child(shadow)
	hero_id = data.hero
	art_key = key if not key.is_empty() else ("boss_cross_1" if hero_id==9001 else "hero_%d" % hero_id)
	facing = 1.0 if ally else -1.0
	viewport = SubViewport.new()
	viewport.name = "Portrait"
	viewport.size = Vector2i(576,448)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var height: float = 2.62 if art_key=="boss_cross_1" else (1.75 if art_key.begins_with("enemy_") else 1.98)
	body = _sprite(0,height/(Rig.HEIGHT*SCALE_2D))
	body.texture = viewport.get_texture()
	body.offset.y = FOOT.y-viewport.size.y*0.5
	body.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	body.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	update_art(art)
	face(Vector3.RIGHT*facing)
	top = height+0.04
	bars = Meter.new()
	add_child(bars)
	bars.setup(font,ally)
	sync(data)
	project()

func _seal(key: String) -> void:
	if key==aura_key:
		aura.albedo_texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/vfx/%s.png" % key)

func project() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera and bars.visible:
		bars.position = (camera.unproject_position(global_position+Vector3.UP*top)-Vector2(46,16)).round()

func sync(data: Dictionary) -> void:
	bars.sync(data)
	if data.dead and fall < 0.0:
		fall = 0.0
		flash = 0
		if player:
			player.play("die")
		bars.hide()
		halo.hide()

func _tint(value: float) -> void:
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
	bars.tick(dt)
	if player and dt>0 and player.is_playing():
		# Keep the first blend sample short even after a hitch or a 2x frame.
		var steps: int = maxi(1,ceili(dt*30.0))
		for i: int in steps:
			player.advance(dt/(steps*player.speed_scale))
	if flash>0:
		flash = maxf(0,flash-dt)
	phase += dt
	halo.rotation.y = phase*0.32*facing
	var key: String = "aura_active" if active else base_key
	if key!=aura_key:
		aura_key = key
		_seal(key)
	halo.scale = Vector3.ONE*(1.25+0.11*sin(phase*8) if active else 1.0)
	aura.albedo_color.a = 1.0 if active else 0.84
	if fall>=0:
		fall = minf(1.0,fall+dt)
		_tint(1.0-0.42*smoothstep(0.5,1.0,fall))
