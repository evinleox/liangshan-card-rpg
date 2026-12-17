extends Node3D

const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const Director = preload("res://scripts/battle/battle_director.gd")
var actor: Unit
var targets: Array[Unit] = []
var template: String
var key: String
var shake: float
var camera: Camera3D
var cast: Node3D
var trails: Array[Sprite3D] = []
var sprites: Array[Sprite3D] = []

func _ready() -> void:
	get_node("/root/AssetManager").asset_updated.connect(_refresh_art)

func _refresh_art(updated: String) -> void:
	if not cast or updated != "vfx_"+key:
		return
	var art: Texture2D = get_node("/root/AssetManager").get_texture(updated,"res://assets/art/vfx/%s.png" % updated)
	for sprite: Sprite3D in sprites+trails:
		sprite.texture = art
		sprite.pixel_size = (0.5 if art.has_meta("placeholder") else 2.5)/maxi(art.get_width(),art.get_height())

func clear() -> void:
	if actor != null:
		actor.reset_pose()
	actor = null
	if camera != null:
		camera.h_offset = 0
		camera.v_offset = 0
	if cast != null:
		cast.hide()
		cast.queue_free()
		cast = null
	targets.clear()
	sprites.clear()
	trails.clear()

static func art_key(cfg: Dictionary) -> String:
	match cfg.vfx_key:
		"seal": return "pillar"
		"cyclone": return "whirlwind"
		"thunder","rain": return "lightning"
		_: return "slash"

func begin(event: Dictionary, units: Dictionary, cfg: Dictionary) -> void:
	clear()
	if cfg.is_empty():
		return
	actor = units[Director.key(event.actor)]
	template = cfg.anim_type
	key = art_key(cfg)
	shake = cfg.camera_shake
	cast = Node3D.new()
	add_child(cast)
	for effect: Dictionary in event.effects:
		if effect.kind == "RAGE":
			continue
		var target: Unit = units[Director.key(effect.target)]
		if target in targets:
			continue
		targets.append(target)
		var sprite: Sprite3D = Sprite3D.new()
		sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sprite.transparent = true
		sprite.no_depth_test = true
		sprite.render_priority = 4
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cast.add_child(sprite)
		sprites.append(sprite)
		if key=="slash" and template=="melee_dash":
			var trail: Sprite3D = sprite.duplicate() as Sprite3D
			cast.add_child(trail)
			trails.append(trail)
	_refresh_art("vfx_"+key)
	update_cast(0.0)

func sample(clock: Director, ultimate: bool) -> void:
	if not actor:
		return
	var now: float = clock.elapsed
	if clock.dash>0 and not targets.is_empty():
		var dest: Vector3 = targets[0].home+Vector3.RIGHT*signf(actor.home.x)*1.05
		var back: bool = now>=clock.recovery
		var path: Vector3 = dest-actor.home
		if back or now<clock.strike:
			var t: float = (now-(clock.recovery if back else clock.intro))/clock.dash
			actor.face(-path if back else path)
			actor.motion("run")
			actor.position = actor.home.lerp(dest,1.0-t if back else t)
			update_cast(1 if back else 0)
			return
		actor.position = dest
		actor.face(targets[0].home-dest)
	if ultimate:
		shake = maxf(0.075,shake)
	actor.motion("skill" if ultimate else "attack")
	var progress: float = 0.5*inverse_lerp(clock.strike,clock.impact,now) if now<clock.impact else 0.5+0.5*inverse_lerp(clock.impact,clock.recovery,now)
	update_cast(progress)

func update_cast(t: float) -> void:
	if actor == null or targets.is_empty():
		return
	var wind: float = clampf((t - 0.13) / 0.37, 0, 1)
	var hit: float = clampf((t - 0.5) / 0.42, 0, 1)
	var source: Vector3 = actor.home + Vector3.UP * 0.86
	var sign_x: float = -signf(source.x)
	if hit > 0.0:
		var force: float = shake * maxf(0,1-hit*2)
		camera.h_offset = force * sin(hit * 51)
		camera.v_offset = force * cos(hit * 37)
	for i: int in targets.size():
		var base: Vector3 = targets[i].home
		var aim: Vector3 = base + Vector3.UP * 0.77
		var sprite: Sprite3D = sprites[i]
		# Sample the report clock so speed changes and skip never leave an independent tween running.
		var bloom: float = Tween.interpolate_value(0.0,1.0,hit,1.0,Tween.TRANS_QUAD,Tween.EASE_OUT)
		var fade: float = Tween.interpolate_value(1.0,-1.0,hit,1.0,Tween.TRANS_QUAD,Tween.EASE_IN)
		var size_factor: float = 0.65 + bloom*0.6
		var opacity: float = smoothstep(0.34,0.49,t)*fade
		sprite.position = aim
		sprite.flip_h = sign_x < 0 and key=="slash"
		match template:
			"ranged_proj":
				sprite.position = source.lerp(aim,wind)+Vector3.UP*sin(wind*PI)*0.65
				size_factor = 0.45+0.64*bloom
				opacity = wind*fade
			"aoe_sky":
				if key=="lightning":
					sprite.position.y = 1.65+(1.0-wind)*2.4
					size_factor = 1.55+0.3*bloom
				elif key=="whirlwind":
					sprite.position.y += bloom*0.6
					opacity *= 0.85
			"ally_aura":
				sprite.position.y = 1.0+bloom*0.5
				opacity = wind*fade
		if i<trails.size():
			var trail: Sprite3D = trails[i]
			trail.flip_h = sprite.flip_h
			trail.position = aim+Vector3(-sign_x*0.28,0.24,0)
			trail.rotation.z = sign_x*0.26
			trail.scale = Vector3.ONE*size_factor*0.88
			trail.modulate.a = opacity*0.45
		sprite.scale = Vector3.ONE*size_factor
		sprite.modulate.a = opacity
