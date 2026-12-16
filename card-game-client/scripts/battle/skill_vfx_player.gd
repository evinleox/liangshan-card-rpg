extends Node3D

const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const Director = preload("res://scripts/battle/battle_director.gd")
var actor: Unit
var targets: Array[Unit] = []
var template: String
var key: String
var color: Color
var shake: float
var camera: Camera3D
var cast: Node3D
var bolts: Array[MeshInstance3D] = []
var sparks: Array[MeshInstance3D] = []
var rings: Array[MeshInstance3D] = []

func _ready() -> void:
	get_node("/root/AssetManager").asset_updated.connect(_refresh_art)

func _refresh_art(updated: String) -> void:
	if not cast or updated!="vfx_"+key:
		return
	var art: Texture2D = get_node("/root/AssetManager").get_texture(updated,"res://assets/art/vfx/%s.png" % updated)
	for bolt: MeshInstance3D in bolts:
		bolt.material_override.albedo_texture = null if art.has_meta("placeholder") else art

func clear() -> void:
	if actor != null:
		actor.position = actor.home
		actor.body.scale = Vector3.ONE
	actor = null
	if camera != null:
		camera.h_offset = 0
		camera.v_offset = 0
	if cast != null:
		cast.hide()
		cast.queue_free()
		cast = null
	targets.clear()
	bolts.clear()
	sparks.clear()
	rings.clear()

func _mesh(mesh: PrimitiveMesh, tint: Color) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = tint
	mat.no_depth_test = true
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cast.add_child(node)
	return node

func _ray(tint: Color) -> MeshInstance3D:
	var shape: SphereMesh = SphereMesh.new()
	shape.radial_segments = 8
	shape.rings = 4
	return _mesh(shape, tint)

func begin(event: Dictionary, units: Dictionary, cfg: Dictionary) -> void:
	clear()
	if cfg.is_empty():
		return
	actor = units[Director.key(event.actor)]
	template = cfg.anim_type
	key = cfg.vfx_key
	color = Color(cfg.color)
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
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 0.87
		ring.outer_radius = 1.0
		ring.rings = 8 if template == "ally_aura" else 24
		ring.ring_segments = 6
		rings.append(_mesh(ring, color))
		for j: int in 7:
			sparks.append(_ray(color if j % 2 else Color("ffedb5")))
		for j: int in 5:
			bolts.append(_ray(color.lerp(Color.WHITE, j * 0.08)))
	_refresh_art("vfx_"+key)
	update_cast(0.0)

func update_cast(t: float) -> void:
	if actor == null or targets.is_empty():
		return
	var wind: float = clampf((t - 0.13) / 0.37, 0, 1)
	var hit: float = clampf((t - 0.5) / 0.42, 0, 1)
	var source: Vector3 = actor.home + Vector3.UP * 0.86
	var sign_x: float = -signf(source.x)
	actor.body.scale = Vector3.ONE * (1 + sin(t * PI) * 0.12)
	if template == "melee_dash":
		var dest: Vector3 = targets[0].home - Vector3.RIGHT * sign_x * 0.96
		var travel: float = ease(wind, 2.2) - smoothstep(0.63,0.96,t)
		actor.position = actor.home.lerp(dest, travel) + Vector3.UP * 0.52 * sin(travel * PI)
	if hit > 0.0:
		var force: float = shake * maxf(0,1-hit*2)
		camera.h_offset = force * sin(hit * 51)
		camera.v_offset = force * cos(hit * 37)
	for i: int in targets.size():
		var base: Vector3 = targets[i].home
		var aim: Vector3 = base + Vector3.UP * 0.77
		var ring: MeshInstance3D = rings[i]
		ring.position = base + Vector3.UP * 0.09
		if template == "ally_aura":
			ring.rotation.y = t * PI
		ring.scale = Vector3.ONE * (0.1 + 0.8 * wind + hit * 0.35)
		ring.transparency = 1.0 - wind * (1.0 - hit)
		for j: int in 7:
			var spark: MeshInstance3D = sparks[i*7+j]
			var angle: float = j * TAU / 7 + i
			var dir: Vector3 = Vector3(cos(angle),sin(angle),0.2)
			spark.visible = hit > 0 and hit < 1
			spark.position = aim + dir * sqrt(hit) * 1.04 - Vector3.UP * hit * hit * 0.52
			spark.rotation.z = angle - PI/2
			spark.scale = Vector3(0.085,0.23,0.085) * (1.01-hit)
		for j: int in 5:
			var bolt: MeshInstance3D = bolts[i*5+j]
			bolt.visible = hit < 0.78
			bolt.transparency = minf(1,hit*1.28)
			match template:
				"melee_dash":
					bolt.visible = t > 0.42 and hit < 0.55
					bolt.position = aim + Vector3((j-2)*0.13,0,0.05)
					bolt.rotation.z = sign_x * (0.58 + j*0.11 - hit)
					bolt.scale = Vector3(0.085,0.88,0.06)
				"ranged_proj":
					var u: float = clampf(wind - j*0.032,0,1)
					bolt.position = source.lerp(aim,u) + Vector3.UP * sin(u*PI) * 1.05
					bolt.rotation.z = PI/2 - sign_x * (0.36-u*0.72)
					bolt.scale = Vector3(0.16,0.31,0.12) * (1.0-j*0.13)
				"ally_aura":
					var radius: float = 0.38
					var a: float = j * TAU/5 + t * 4
					bolt.position = base + Vector3(cos(a)*radius,wind,sin(a)*radius)
					bolt.scale = Vector3(0.21, maxf(0.01,wind*1.5),0.21)
					bolt.transparency = 0.44 + 0.56 * hit
				"aoe_sky":
					var height: float = (1.0-wind)*5
					bolt.visible = t > 0.19 and hit < 0.55
					if key == "cyclone":
						var a: float = t * 27 + j * TAU/5
						bolt.position = aim + Vector3(cos(a)*0.67,height+j*0.17-0.36,sin(a)*0.67)
						bolt.rotation.z = PI*0.42
						bolt.scale = Vector3(0.14,0.85,0.12)
					elif key == "thunder":
						bolt.position = aim + Vector3(0,height+j*0.59-0.29,0)
						bolt.rotation.z = 0.46 if j%2 else -0.46
						bolt.scale = Vector3(0.15,0.42,0.14)
					else:
						bolt.position = aim + Vector3((j-2)*0.22+height*0.24,height+j*0.24-0.6,0)
						bolt.rotation.z = -0.24
						bolt.scale = Vector3(0.055,0.58,0.055)
