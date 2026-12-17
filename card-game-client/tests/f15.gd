extends RefCounted

const Scene = preload("res://scenes/battle/battle_25d.tscn")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const Stage = preload("res://scripts/battle/stage.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")

const Cases = preload("res://tests/f11.gd")

func _environment(b: Battle,stage: Stage,check: Callable) -> void:
	var env: Environment = b.get_node("WorldEnvironment").environment
	check.call(env.background_mode==Environment.BG_CANVAS and env.background_canvas_max_layer==-1,"canvas behind characters")
	check.call(not b.find_child("Arena3D",true,false) and stage.find_children("*","MeshInstance3D",true,false).is_empty(),"no modeled scenery")
	var art: TextureRect = stage.arena
	check.call(art.get_parent().layer==-1 and art.expand_mode==TextureRect.EXPAND_IGNORE_SIZE and art.stretch_mode==TextureRect.STRETCH_KEEP_ASPECT_COVERED,"covered backdrop")
	var camera: Camera3D = stage.camera
	camera.h_offset = 0.15
	camera.v_offset = -0.12
	var initial: float = stage.halos[0].modulate.a
	stage._process(0.24)
	check.call(art.position.length()>0 and art.get_global_rect().encloses(b.get_viewport().get_visible_rect()),"shake overscan")
	check.call(stage.fires.size()==4 and stage.halos.size()==4 and stage.halos[0].modulate.a!=initial,"four breathing fires")
	for i: int in stage.fires.size():
		var origin: Vector2 = camera.unproject_position(stage.fires[i].global_position)
		check.call(stage.fires[i].emitting and origin.distance_to(stage.halos[i].get_global_rect().get_center())<1,"aligned sparks %d" % i)
	camera.h_offset = 0
	camera.v_offset = 0
	stage._process(0)

func _layout(b: Battle,check: Callable) -> void:
	var camera: Camera3D = b.get_node("Camera3D")
	var screen: Rect2 = b.get_viewport().get_visible_rect()
	var meters: Array[Rect2] = []
	check.call(b.units.size()==14,"5v9 composition")
	for slot: int in b.units:
		var unit: Battle.Unit = b.units[slot]
		var shadow: MeshInstance3D = unit.get_node("ContactShadow")
		var feet: Vector2 = camera.unproject_position(unit.home)
		check.call(is_equal_approx(shadow.global_position.y,0.02) and is_zero_approx(unit.home.y),"grounded shadow %d" % slot)
		var uv: Vector2 = feet/screen.size
		check.call(uv.x>0.06 and uv.x<0.94 and uv.y>=0.66 and uv.y<0.85 and feet.y<screen.end.y-104,"stone apron %d" % slot)
		var bar: Rect2 = Rect2(unit.bars.position-Vector2(0,17),Vector2(92,39))
		var clear: bool = screen.encloses(bar) and bar.position.y>102
		for other: Rect2 in meters:
			clear = clear and not bar.intersects(other)
		check.call(clear,"separate visible meter %d" % slot)
		meters.append(bar)

func _art(stage: Stage,check: Callable) -> void:
	var manager: Assets = stage.assets
	var local: Texture2D = stage.arena.texture
	check.call(not local.has_meta("placeholder") and local.resource_path=="res://assets/art/env/battle_arena_stage_25d.jpg","local painted arena")
	# Feed a verified cached generation through the same publication path as a download.
	var fixture: String = "res://assets/art/textures/song_wall.jpg"
	var digest: String = FileAccess.get_sha256(fixture)
	var file: String = digest+".img"
	DirAccess.make_dir_recursive_absolute(manager.cache_dir)
	check.call(manager._write(file,FileAccess.get_file_as_bytes(fixture)),"isolated cache fixture")
	var manifest: Dictionary = {"version":1,"overrides":{"battle_arena_stage_25d":{"sha256":digest,"url":"floor.jpg"}}}
	check.call(await manager._install(manifest,""),"install cached override")
	var changed: Texture2D = stage.arena.texture
	check.call(changed!=local and changed==manager.get_texture("battle_arena_stage_25d") and not changed.has_meta("placeholder"),"live backdrop replacement")
	check.call(await manager._install({"version":2,"overrides":{}},""),"withdraw override")
	check.call(stage.arena.texture==local,"restore backdrop")
	DirAccess.remove_absolute(manager.cache_dir.path_join(file))
	DirAccess.remove_absolute(manager.cache_dir.path_join("index.json"))
	DirAccess.remove_absolute(manager.cache_dir)

func _wings(b: Battle,check: Callable) -> void:
	var code: String = FileAccess.get_file_as_string("res://scripts/battle/battle_hud.gd")
	check.call(not code.is_empty() and not code.contains("_dots") and not code.contains("draw_circle"),"no dot indicators")
	check.call(b.hud.allies.alive==5 and b.hud.enemies.alive==9,"initial counts")
	for ally: bool in [false,true]:
		var side: Battle.HUD.Wing = b.hud.allies if ally else b.hud.enemies
		var total: int = 0
		for slot: int in b.director.units:
			if (slot>0)==ally:
				total += b.director.units[slot].max_hp
		check.call(side.maximum==total and side.hp==total and side.ratio==1,"full team total")
	b.director.speed = 2
	var seen: Dictionary = {}
	while not b.director.done and seen.size()<2:
		b._process(0.025)
		for ally: bool in [true,false]:
			var side: Battle.HUD.Wing = b.hud.allies if ally else b.hud.enemies
			if ally in seen or side.ratio>=1:
				continue
			var sum: int = 0
			for slot: int in b.director.units:
				if (slot>0)==ally:
					sum += b.director.units[slot].hp
			check.call(side.hp==sum and is_equal_approx(side.ratio,float(sum)/side.maximum) and side.trail==1,"impact and white trail")
			seen[ally] = true
	check.call(seen.size()==2,"both teams took damage")
	b.director.skip()
	check.call(b.director.done and b.hud.enemies.alive==0 and b.hud.enemies.trail==0 and b.hud.allies.trail==b.hud.allies.ratio,"skip settles totals")
	b.play_response(Cases.new()._report("NORMAL",10021))
	b._process(b.director.impact+0.25)
	check.call(b.hud.enemies.hp==123 and b.hud.enemies.trail==1,"replay and delay")
	b._process(0.18)
	check.call(b.hud.enemies.trail<1 and b.hud.enemies.trail>b.hud.enemies.ratio,"smooth loss")

func _formations(b: Battle,check: Callable) -> void:
	var camera: Camera3D = b.get_node("Camera3D")
	var size: Vector2 = b.get_viewport().get_visible_rect().size
	for n: int in range(1,9):
		var data: Dictionary = Battle.Demo.load_response()
		data.report.defender.units.resize(n)
		data.report.rounds = Cases.new()._report("NORMAL",10021).report.rounds
		b.play_response(data)
		var safe: bool = b.units.size()==5+n
		for unit: Battle.Unit in b.units.values():
			var feet: Vector2 = camera.unproject_position(unit.home)/size
			safe = safe and Rect2(0.06,0.66,0.88,0.19).has_point(feet)
		check.call(safe,"5v%d on stone" % n)
	b.play_response(Cases.new()._report("NORMAL",10021,true))
	var boss: Vector2 = camera.unproject_position(b.units[-1].home)/size
	check.call(b.hud.enemies.count==1 and boss.y>0.66 and boss.y<0.85,"boss position and total")

func run(tree: SceneTree,check: Callable) -> void:
	var b: Battle = Scene.instantiate()
	var stage: Stage = b.get_node("Stage")
	var manager: Assets = Assets.new()
	manager.cache_dir = "user://f15_test_%d" % Time.get_ticks_usec()
	stage.assets = manager
	tree.root.add_child(b)
	b.set_process(false)
	_environment(b,stage,check)
	_layout(b,check)
	await _art(stage,check)
	_wings(b,check)
	_formations(b,check)
	b.free()
	manager.free()
	print("F15: painted arena, live replacement, fires, 5v9 projection and team HP checked")
