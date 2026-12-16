extends Node3D

var flames: Array[MeshInstance3D] = []
var clock: float = 0.0

func _mesh(shape: PrimitiveMesh, at: Vector3, color: String, glow: bool = false) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = shape
	node.position = at
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = mat
	add_child(node)
	return node

func _box(at: Vector3, size: Vector3, paint: String) -> MeshInstance3D:
	var shape: BoxMesh = BoxMesh.new()
	shape.size = size
	return _mesh(shape, at, paint)

func _ready() -> void:
	_box(Vector3(0,-0.45,0.4), Vector3(16.8,0.65,11.4), "301e28")
	var planks: Array[String] = ["46383b","503e3c","423438","4a383a","56413e"]
	for row: int in 24:
		var z: float = -5.05 + row * 0.47
		for col: int in 4:
			_box(Vector3(-6.3 + col * 4.2,-0.08,z), Vector3(4.183,0.16,0.458), planks[(row * 3 + col * 7) % 5])
	for side: int in [-1,1]:
		for x: float in [6.73,6.86]:
			_box(Vector3(x * side,0.008,0),Vector3(0.04,0.015,10.3),"ce9557")
		for z: float in [-4.22,4.22]:
			_box(Vector3(3.35 * side,0.008,z),Vector3(6.72,0.015,0.037),"daaa64")
		for z: float in [-4.8,4.88]:
			_box(Vector3(4 * side,0.06,z),Vector3(8,0.16,0.38),"803d28")
		_box(Vector3(side * 7.25,0.35,0.0),Vector3(0.16,0.17,10.4),"873c26")
		for z: float in [-4.7,-1.6,1.6,4.7]:
			_box(Vector3(side * 7.25,0.32,z),Vector3(0.32,0.82,0.32),"502a26")
			_box(Vector3(side * 7.25,0.77,z),Vector3(0.38,0.11,0.38),"db9945")
		for x: float in [1.65,6.35]:
			_torch(Vector3(side * x,0,-4.7))
		_torch(Vector3(side * 5.85,0,4.52))
		for i: int in 2:
			var p: Vector3 = Vector3(side*(4.7+i*2.8),0,-5.35)
			_box(p+Vector3.UP*1.55,Vector3(0.09,3.1,0.09),"472931")
			_box(p+Vector3.UP*3,Vector3(1.06,0.07,0.08),"d19f59")
			_box(p+Vector3.UP*2,Vector3(0.87,1.96,0.05),"1c5863" if side<0 else "8d2025")
			_box(p+Vector3(0,2.13,0.04),Vector3(0.5,0.5,0.025),"ebb95e").rotation.z = PI/4
			_box(p+Vector3(0,2.13,0.06),Vector3(0.34,0.34,0.025),"692635").rotation.z = PI/4
	# Small hammered studs along the outer timbers.
	for x: int in range(-7,8):
		for z: float in [-4.8,4.88]:
			_box(Vector3(x,0.16,z),Vector3(0.085,0.04,0.085),"dfac62").rotation.y = PI/4
	# Brass bagua inlay between the two formations.
	for radius: float in [1.04,1.14,1.86]:
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = radius - 0.022
		ring.outer_radius = radius + 0.022
		_mesh(ring,Vector3(0,0.003,0),"c58b4b")
	for i: int in 8:
		var angle: float = i * TAU / 8
		for j: int in 3:
			var split: bool = (i & (1 << j)) != 0
			for k: int in ([-1,1] if split else [0]):
				var point: Vector3 = Vector3(k * 0.215,0.009,1.33 + j * 0.155).rotated(Vector3.UP,angle)
				_box(point,Vector3(0.34 if split else 0.77,0.015,0.085),"be8849").rotation.y = angle

	# Inset taiji motif. All surfaces sit below the moving skill rings.
	_disc(0,0,0.017,0.96,"302333")
	_disc(0,0,0.023,0.95,"c48c4b",true)
	_disc(0,0.475,0.029,0.476,"c48c4b")
	_disc(0,-0.475,0.035,0.476,"302333")
	_disc(0,0.475,0.041,0.136,"302333")
	_disc(0,-0.475,0.041,0.136,"c48c4b")

func _disc(x: float,z: float,y: float,radius: float,paint: String,half: bool = false) -> void:
	var face: ImmediateMesh = ImmediateMesh.new()
	face.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in (32 if half else 64):
		face.surface_add_vertex(Vector3.ZERO)
		for angle: float in [i * TAU/64, (i+1)*TAU/64]:
			face.surface_add_vertex(Vector3(sin(angle),0,cos(angle)) * radius)
	face.surface_end()
	var disc: MeshInstance3D = MeshInstance3D.new()
	disc.mesh = face
	disc.position = Vector3(x,y,z)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(paint)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	disc.material_override = mat
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)

func _torch(at: Vector3) -> void:
	_box(at+Vector3.UP*0.52,Vector3(0.18,1.04,0.18),"371c1c")
	_box(at+Vector3.UP*1.02,Vector3(0.44,0.25,0.44),"5c3730")
	for i: int in 3:
		var fire: PrismMesh = PrismMesh.new()
		fire.size = Vector3(0.26,0.56-i*0.09,0.22)
		var tip: MeshInstance3D = _mesh(fire,at+Vector3((i-1)*0.1,1.35,0.07*i),["ff7229","ffb12d","fff396"][i],true)
		flames.append(tip)
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at+Vector3.UP*1.5
	light.light_color = Color("ff883e")
	light.light_energy = 4.2
	light.omni_range = 4.6
	add_child(light)

func _process(delta: float) -> void:
	clock += delta
	for i: int in flames.size():
		flames[i].scale.y = 1.0 + sin(clock * 15 + i * 7) * 0.25
		flames[i].rotation.z = 0.21 * cos(clock * 8 + i * 3)
