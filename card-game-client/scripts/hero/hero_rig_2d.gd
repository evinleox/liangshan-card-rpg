class_name HeroRig2D
extends Node2D

const COLS: int = 16
const ROWS: int = 22
const HEIGHT: float = 400.0
# Head, active hand, opposite hand and feet in the untrimmed source canvas.
# Weapon arms can be on either side of the picture.
const GUIDES: Dictionary = {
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

func setup(id: int,art: Texture2D) -> void:
	name = "HeroRig2D"
	skeleton.name = "Skeleton2D"
	mesh.name = "Skin"
	player.name = "AnimationPlayer"
	add_child(skeleton)
	add_child(mesh)
	add_child(player)
	region = _bounds(art)
	dimensions = region.size*HEIGHT/region.size.y
	_build_skeleton(GUIDES.get(id,GUIDES[1002]),art.get_size())
	_build_skin(art)
	_animations()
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
		else:
			value = bone.rest.origin+Vector2.DOWN*float(value)
		clip.track_insert_key(track,clip.length*i/(values.size()-1),value)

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
	# Key the rest pose for channels absent in a clip so no walking offsets survive a blend.
	for anim: StringName in lib.get_animation_list():
		var clip: Animation = lib.get_animation(anim)
		for key: String in bones:
			if key=="Root":
				continue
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
