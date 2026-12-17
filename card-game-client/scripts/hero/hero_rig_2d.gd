class_name HeroRig2D
extends Node2D

const COLS: int = 16
const ROWS: int = 22
const HEIGHT: float = 400.0
# Head, active hand, opposite hand and feet in the untrimmed source canvas.
# Weapon arms can be on either side of the picture.
const LEFT_FACING: Array[String] = ["hero_1002","enemy_shield","enemy_archer","enemy_captain","boss_cross_1"]
const GUIDES: Dictionary = {
	"enemy_shield":[Vector2(.51,.22),Vector2(.77,.55),Vector2(.32,.46),Vector2(.35,.87),Vector2(.8,.89)],
	"enemy_archer":[Vector2(.52,.24),Vector2(.19,.36),Vector2(.52,.33),Vector2(.31,.89),Vector2(.76,.85)],
	"enemy_captain":[Vector2(.47,.24),Vector2(.2,.36),Vector2(.7,.54),Vector2(.24,.87),Vector2(.72,.89)],
	"boss_cross_1":[Vector2(.51,.21),Vector2(.72,.51),Vector2(.23,.37),Vector2(.3,.87),Vector2(.77,.91)],
	1001:[Vector2(.52,.31),Vector2(.25,.34),Vector2(.62,.57),Vector2(.44,.94),Vector2(.66,.98)],
	1002:[Vector2(.52,.18),Vector2(.25,.30),Vector2(.68,.55),Vector2(.38,.92),Vector2(.71,.95)],
	1003:[Vector2(.57,.19),Vector2(.73,.54),Vector2(.39,.53),Vector2(.39,.98),Vector2(.72,.93)],
	1004:[Vector2(.51,.15),Vector2(.53,.38),Vector2(.61,.44),Vector2(.43,.97),Vector2(.63,.95)],
	1005:[Vector2(.54,.16),Vector2(.29,.53),Vector2(.64,.32),Vector2(.39,.96),Vector2(.64,.92)],
	1006:[Vector2(.52,.21),Vector2(.67,.40),Vector2(.59,.45),Vector2(.35,.97),Vector2(.68,.94)],
	1007:[Vector2(.52,.21),Vector2(.70,.30),Vector2(.35,.49),Vector2(.27,.92),Vector2(.75,.95)],
	1008:[Vector2(.49,.24),Vector2(.79,.35),Vector2(.26,.30),Vector2(.27,.92),Vector2(.73,.97)],
	1009:[Vector2(.55,.17),Vector2(.21,.48),Vector2(.70,.48),Vector2(.20,.95),Vector2(.79,.86)],
	1010:[Vector2(.53,.28),Vector2(.23,.27),Vector2(.72,.51),Vector2(.21,.94),Vector2(.84,.92)]
}

var skeleton: Skeleton2D = Skeleton2D.new()
var mesh: Polygon2D = Polygon2D.new()
var player: AnimationPlayer = AnimationPlayer.new()
var bones: Dictionary = {}
var segments: Array[Vector4] = []
var region: Rect2
var dimensions: Vector2
var arm_sign: float
var walking: bool = false

var forward: float = 1.0
var flash: float = 0.0:
	set(value):
		flash = value
		if mesh.material:
			(mesh.material as ShaderMaterial).set_shader_parameter("flash",value)

func setup(id: int,art: Texture2D,art_key: String = "") -> void:
	name = "HeroRig2D"
	skeleton.name = "Skeleton2D"
	mesh.name = "Skin"
	player.name = "AnimationPlayer"
	add_child(skeleton)
	add_child(mesh)
	add_child(player)
	region = _bounds(art)
	dimensions = region.size*HEIGHT/region.size.y
	forward = -1.0 if art_key in LEFT_FACING else 1.0
	_build_skeleton(GUIDES.get(art_key,GUIDES.get(id,GUIDES[1002])),art.get_size())
	_build_skin(art)
	_animations()
	if not art_key.is_empty():
		var feedback: ShaderMaterial = ShaderMaterial.new()
		feedback.shader = preload("res://scripts/shaders/rig_feedback.gdshader")
		mesh.material = feedback
		player.playback_default_blend_time = 0.15
	player.animation_finished.connect(_finished)
	player.play("idle")
	player.advance(0)

func _bounds(art: Texture2D) -> Rect2:
	if not art.has_meta("portrait_bounds"):
		var rect: Rect2 = Rect2(Vector2.ZERO,art.get_size())
		var img: Image = art.get_image()
		if img and not img.is_empty():
			if img.is_compressed():
				img.decompress()
			var used: Rect2i = img.get_used_rect()
			if used.has_area():
				rect = Rect2(used)
		art.set_meta("portrait_bounds",rect)
	return art.get_meta("portrait_bounds")

func _build_skeleton(guide: Array,source: Vector2) -> void:
	var points: Array[Vector2] = []
	var origin: Vector2 = region.position+region.size*Vector2(0.5,1)
	for uv: Vector2 in guide:
		points.append((uv*source-origin)*HEIGHT/region.size.y)
	var head: Vector2 = points[0]
	var hand: Vector2 = points[1]
	var hip: Vector2 = Vector2(head.x*0.65,-HEIGHT*0.43)
	var neck: Vector2 = head+Vector2.DOWN*HEIGHT*0.083
	var shoulder: Vector2 = neck.lerp(hip,0.16)
	arm_sign = 1.0 if hand.x>head.x else -1.0
	var side: Vector2 = Vector2.RIGHT*arm_sign*HEIGHT*0.087
	var wrist: Vector2 = (shoulder+side).lerp(hand,0.78)
	_bone("Root","",Vector2.ZERO,Vector2.UP*8)
	_bone("Pelvis","Root",hip,hip+Vector2.UP*HEIGHT*0.08)
	_bone("Torso","Pelvis",hip+Vector2.UP*HEIGHT*0.08,neck)
	_bone("Head","Torso",neck,head+Vector2.UP*HEIGHT*0.055)
	_bone("ArmL","Torso",shoulder-side,points[2])
	_bone("ArmR","Torso",shoulder+side,wrist)
	_bone("HandR","ArmR",wrist,hand)
	_bone("LegL","Pelvis",hip-Vector2.RIGHT*HEIGHT*.055,points[3])
	_bone("LegR","Pelvis",hip+Vector2.RIGHT*HEIGHT*.055,points[4])

func _bone(key: String,parent_key: String,a: Vector2,b: Vector2) -> void:
	var parent: Node2D = bones.get(parent_key,skeleton)
	var bone: Bone2D = Bone2D.new()
	bone.name = key
	bone.set_autocalculate_length_and_angle(false)
	bone.length = maxf(1.0,a.distance_to(b))
	bone.bone_angle = (b-a).angle()
	bone.position = a if parent==skeleton else a-(parent as Bone2D).get_skeleton_rest().origin
	bone.rest = bone.transform
	parent.add_child(bone)
	bones[key] = bone
	segments.append(Vector4(a.x,a.y,b.x,b.y))

func _weights(point: Vector2,weights: Array[PackedFloat32Array],vertex: int) -> void:
	# Keep exactly the four strongest influences used by the canvas renderer.
	var indices: Array[int] = []
	var scores: Array[float] = []
	for i: int in segments.size():
		var line: Vector4 = segments[i]
		var near: Vector2 = Geometry2D.get_closest_point_to_segment(point,Vector2(line.x,line.y),Vector2(line.z,line.w))
		var distance_sq: float = point.distance_squared_to(near)
		var score: float = exp(-distance_sq/(2.0*pow(HEIGHT*0.083,2)))
		if i==0:
			score *= 0.17
		if point.y>-HEIGHT*0.24 and i in [2,3,4,5,6]:
			score = 0
		var rank: int = 0
		while rank<scores.size() and scores[rank]>=score:
			rank += 1
		if rank<4:
			scores.insert(rank,score)
			indices.insert(rank,i)
			if scores.size()>4:
				scores.pop_back()
				indices.pop_back()
	var total: float = scores[0]+scores[1]+scores[2]+scores[3]
	for i: int in 4:
		weights[indices[i]][vertex] = scores[i]/total

func _build_skin(art: Texture2D) -> void:
	var vertices: PackedVector2Array = PackedVector2Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var faces: Array[PackedInt32Array] = []
	var weights: Array[PackedFloat32Array] = []
	for i: int in bones.size():
		var values: PackedFloat32Array = PackedFloat32Array()
		values.resize((COLS+1)*(ROWS+1))
		weights.append(values)
	for y: int in ROWS+1:
		for x: int in COLS+1:
			var st: Vector2 = Vector2(float(x)/COLS,float(y)/ROWS)
			var point: Vector2 = (st-Vector2(0.5,1))*dimensions
			var index: int = vertices.size()
			vertices.append(point)
			uv.append(region.position+st*region.size)
			_weights(point,weights,index)
			if y<ROWS and x<COLS:
				var below: int = index+COLS+1
				faces.append(PackedInt32Array([index,index+1,below]))
				faces.append(PackedInt32Array([index+1,below+1,below]))
	mesh.texture = art
	mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mesh.polygon = vertices
	mesh.uv = uv
	mesh.polygons = faces
	mesh.skeleton = mesh.get_path_to(skeleton)
	var slot: int = 0
	for bone: Bone2D in bones.values():
		mesh.add_bone(skeleton.get_path_to(bone),weights[slot])
		slot += 1

func _track(clip: Animation,key: String,property: String,values: Array) -> void:
	var bone: Bone2D = bones[key]
	var track: int = clip.add_track(Animation.TYPE_VALUE)
	clip.track_set_path(track,NodePath(str(get_path_to(bone))+":"+property))
	clip.track_set_interpolation_type(track,Animation.INTERPOLATION_CUBIC)
	for i: int in values.size():
		var value: Variant = values[i]
		if property=="rotation":
			value = deg_to_rad(float(value))
		elif property=="position":
			value = bone.rest.origin+(value if value is Vector2 else Vector2.DOWN*float(value))
		clip.track_insert_key(track,clip.length*i/(values.size()-1),value)

func _combat(lib: AnimationLibrary) -> void:
	var f: float = forward
	var a: float = arm_sign
	var run: Animation = Animation.new()
	run.length = 0.4
	run.loop_mode = Animation.LOOP_LINEAR
	_track(run,"Pelvis","position",[0,-9,0,-9,0])
	_track(run,"Torso","rotation",[8*f,12*f,8*f,12*f,8*f])
	_track(run,"Head","rotation",[-4*f,-6*f,-4*f,-6*f,-4*f])
	_track(run,"LegL","rotation",[-14,0,14,0,-14])
	_track(run,"LegR","rotation",[14,0,-14,0,14])
	_track(run,"LegL","position",[0,-21,0,8,0])
	_track(run,"LegR","position",[0,8,0,-21,0])
	_track(run,"ArmL","rotation",[10,0,-10,0,10])
	_track(run,"ArmR","rotation",[-8,1,8,1,-8])
	_track(run,"HandR","rotation",[-6*a,-9*a,-6*a,-4*a,-6*a])
	lib.add_animation("run",run)

	# The fourth key is the contact frame at 50% of the attack.
	var attack: Animation = Animation.new()
	attack.length = 26.0/24.0
	_track(attack,"Pelvis","position",[0,6,15,Vector2(26*f,3),Vector2(19*f,8),2,0])
	_track(attack,"Torso","rotation",[0,-11*f,-19*f,25*f,16*f,3*f,0])
	_track(attack,"Head","rotation",[0,2*f,6*f,-6*f,-3*f,0,0])
	_track(attack,"ArmR","position",[0,-9,Vector2(-14*f,-22),Vector2(30*f,-3),Vector2(12*f,6),2,0])
	_track(attack,"ArmR","rotation",[0,-19*a,-38*a,29*a,34*a,9*a,0])
	_track(attack,"HandR","rotation",[0,-7*a,-14*a,17*a,9*a,2*a,0])
	_track(attack,"ArmL","rotation",[0,4*f,9*f,-9*f,-6*f,-2*f,0])
	_track(attack,"LegL","rotation",[0,2,4,-4,-3,0,0])
	_track(attack,"LegR","rotation",[0,-2,-4,4,3,0,0])
	_track(attack,"Torso","scale",[Vector2.ONE,Vector2(1.02,0.98),Vector2(1.06,0.92),Vector2(0.96,1.09),Vector2(1.02,0.99),Vector2.ONE,Vector2.ONE])
	lib.add_animation("attack",attack)

	# Crouch, lift, then drive forward at 60% of the skill.
	var skill: Animation = Animation.new()
	skill.length = 1.5
	_track(skill,"Pelvis","position",[0,16,32,10,-9,-11,6,21,8,2,0])
	_track(skill,"Torso","rotation",[0,5*f,9*f,0,-10*f,-17*f,23*f,15*f,6*f,2*f,0])
	_track(skill,"Root","position",[0,0,0,-10,-48,-72,-38,0,0,0,0])
	_track(skill,"Head","rotation",[0,3*f,6*f,-3*f,-7*f,-6*f,4*f,3*f,0,0,0])
	_track(skill,"ArmR","position",[0,6,8,-12,-25,-27,Vector2(28*f,-6),6,4,0,0])
	_track(skill,"ArmR","rotation",[0,6*a,9*a,-10*a,-31*a,-38*a,23*a,19*a,5*a,1*a,0])
	_track(skill,"ArmL","rotation",[0,-3*a,-6*a,5*a,12*a,13*a,-7*a,-8*a,-3*a,0,0])
	_track(skill,"HandR","rotation",[0,3*a,5*a,-4*a,-8*a,-9*a,7*a,9*a,3*a,0,0])
	for leg: String in ["LegL","LegR"]:
		var sign_leg: float = 1 if leg=="LegL" else -1
		_track(skill,leg,"rotation",[0,7*sign_leg,0,4*sign_leg,2*sign_leg,0])
		_track(skill,leg,"position",[0,-18,6,-5,-5,0])
	lib.add_animation("skill",skill)

	var hit: Animation = Animation.new()
	hit.length = 0.52
	_track(hit,"Pelvis","position",[0,4,7,3,0])
	_track(hit,"Torso","rotation",[0,-30*f,-17*f,-5*f,0])
	_track(hit,"Root","position",[0,Vector2(-52*f,-9),Vector2(-38*f,1),Vector2(-10*f,2),0])
	_track(hit,"Head","rotation",[0,-9*f,-5*f,2*f,0])
	_track(hit,"ArmL","rotation",[0,-8*f,-5*f,0,0])
	_track(hit,"ArmR","rotation",[0,10*f,5*f,0,0])
	lib.add_animation("hit",hit)

	var die: Animation = Animation.new()
	die.length = 1.0
	_track(die,"Root","rotation",[0,-4*f,-13*f,-39*f,-72*f,-68*f,-71*f])
	_track(die,"Root","position",[0,0,-4,-27,-53,-56,-54])
	_track(die,"Pelvis","position",[0,11,36,48,57,54,55])
	_track(die,"Torso","rotation",[0,8*f,16*f,4*f,-8*f,-4*f,-6*f])
	_track(die,"Head","rotation",[0,8*f,15*f,13*f,8*f,11*f,10*f])
	_track(die,"ArmR","rotation",[0,3*a,8*a,12*a,18*a,15*a,17*a])
	_track(die,"ArmL","rotation",[0,-3*a,-6*a,-9*a,-11*a,-8*a,-10*a])
	_track(die,"LegL","rotation",[0,6,13,17,12,9,10])
	_track(die,"LegR","rotation",[0,-5,-11,-15,-10,-7,-8])
	lib.add_animation("die",die)

func _animations() -> void:
	var lib: AnimationLibrary = AnimationLibrary.new()
	var idle: Animation = Animation.new()
	idle.length = 3.6
	idle.loop_mode = Animation.LOOP_LINEAR
	_track(idle,"Torso","position",[0,-1.4,-3.7,-2.1,0])
	_track(idle,"Head","rotation",[0,1.6,0.4,-1.2,0])
	_track(idle,"ArmL","rotation",[0,1,1.6,0.4,0])
	_track(idle,"ArmR","rotation",[0,-0.7,-1.3,-0.6,0])
	lib.add_animation("idle",idle)
	var walk: Animation = Animation.new()
	walk.length = 0.94
	walk.loop_mode = Animation.LOOP_LINEAR
	_track(walk,"Pelvis","position",[0,-3.4,0,-3.4,0])
	_track(walk,"Torso","rotation",[2.2,3.3,2.2,3.3,2.2])
	_track(walk,"LegL","rotation",[-5,0,5,0,-5])
	_track(walk,"LegR","rotation",[5,0,-5,0,5])
	_track(walk,"LegL","position",[0,0,0,-7,0])
	_track(walk,"LegR","position",[0,-7,0,0,0])
	_track(walk,"ArmL","rotation",[4,0,-4,0,4])
	_track(walk,"ArmR","rotation",[-4,0,4,0,-4])
	lib.add_animation("walk",walk)
	var flourish: Animation = Animation.new()
	flourish.length = 1.44
	_track(flourish,"Torso","position",[0,3,-7,-8,-5,0,0])
	_track(flourish,"Torso","rotation",[0,1,-2,-2.5,-1,0,0])
	_track(flourish,"Head","rotation",[0,2,-5,-4,-2,0,0])
	_track(flourish,"ArmL","rotation",[0,-2,4,5,2,0,0])
	_track(flourish,"ArmR","rotation",[0,3*arm_sign,-11*arm_sign,-14*arm_sign,-8*arm_sign,0,0])
	_track(flourish,"ArmR","position",[0,3,-10,-13,-7,0,0])
	_track(flourish,"HandR","rotation",[0,0,-4*arm_sign,-5*arm_sign,0,0,0])
	lib.add_animation("flourish",flourish)
	_combat(lib)
	# Key the rest pose for channels absent in a clip so no walking offsets survive a blend.
	for anim: StringName in lib.get_animation_list():
		var clip: Animation = lib.get_animation(anim)
		if anim!="attack":
			_track(clip,"Torso","scale",[Vector2.ONE,Vector2.ONE])
		for key: String in bones:
			for property: String in ["rotation","position"]:
				var path: NodePath = NodePath(str(get_path_to(bones[key]))+":"+property)
				if clip.find_track(path,Animation.TYPE_VALUE)<0:
					_track(clip,key,property,[0,0])
	player.playback_default_blend_time = 0.25
	player.add_animation_library("",lib)

func locomotion(moving: bool) -> void:
	walking = moving
	if player.current_animation!="flourish":
		player.play("walk" if moving else "idle")

func flourish() -> void:
	if player.current_animation=="flourish":
		player.seek(0,true)
	else:
		player.play("flourish")

func _finished(clip: StringName) -> void:
	if clip=="flourish":
		player.play("walk" if walking else "idle")
