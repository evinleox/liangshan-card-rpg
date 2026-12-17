extends RefCounted

const Login = preload("res://scripts/login.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Actor = preload("res://scripts/lobby/street_actor.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")
const Live = preload("res://scripts/shaders/hero_live2d.gdshader")

func run(tree: SceneTree,check: Callable) -> void:
	var local: Assets = Assets.new()
	var paths: Array[String] = ["env/town_panorama_25d.jpg","ui/logo_title.png"]
	for key: String in ["hero","campaign","arena","gacha","shop","monthlycard","battlepass","crossboss"]:
		paths.append("ui/icon_mod_"+key+".png")
	for path: String in paths:
		var art: Texture2D = local.get_texture(path.get_file().get_basename(),"res://assets/art/"+path)
		check.call(not art.has_meta("placeholder") and art.get_width()>0,path)
	local.free()
	check.call(Live.get_mode()==Shader.MODE_CANVAS_ITEM and Live.get_rid().is_valid(),"canvas shader resource")
	tree.change_scene_to_file(Login.LOGIN)
	await tree.scene_changed
	var login: Login = tree.current_scene as Login
	check.call(login.logo.key=="logo_title" and not login.logo.texture.has_meta("placeholder"),"calligraphy logo")
	check.call(login.find_children("*","LineEdit",true,false).all(func(field: Node) -> bool: return not (field as LineEdit).is_visible_in_tree()) and login.submit.theme_type_variation=="BattleButton","clean login screen")
	login.realm.pressed.emit()
	check.call(not login.address.is_visible_in_tree() and not login.online,"developer address collapsed")
	login._expand()
	check.call(login.address.is_visible_in_tree(),"developer address shown on demand")
	login._select_realm(true)
	check.call(login.online and login.realm.text.contains(tr("REALM_TWO")),"local server")
	login._select_realm(false)
	login.submit.pressed.emit()
	await tree.scene_changed
	var lobby: Lobby = tree.current_scene as Lobby
	var town: Lobby.Town = lobby.town
	town.set_process(false)
	check.call(town.npcs.size()==6 and town.walkers.size()==5,"six shops and five owned heroes")
	check.call(lobby.shortcuts.size()==8 and lobby.shortcuts.campaign.size.x>lobby.shortcuts.hero.size.x,"eight circular shortcuts")
	lobby.set_alert("hero",true)
	check.call(lobby.shortcuts.hero.get_node("Alert").visible,"notification dot")
	var valid: bool = true
	var walked: bool = false
	var rested: bool = false
	for hero: Actor in town.walkers:
		check.call(not lobby.state.hero(hero.hero_id).is_empty() and hero.portrait.live.shader==Live,"owned live hero")
		var body: TextureRect = hero.portrait.body
		check.call(is_equal_approx(body.position.y+body.size.y,hero.portrait.size.y),"portrait bottom pivot")
	for i: int in 480:
		if i%80==0:
			town._zoom(2.0 if i%160==0 else 0.5)
			town.target_pan = 1.0-town.target_pan
		town._process(0.1)
		for actor: Actor in town.walkers+town.npcs.values():
			var y: float = actor.position.y/town.size.y
			valid = valid and y>=0.64 and y<=0.88 and actor.z_index==roundi(actor.foot.y*1000)
			if actor.walking:
				walked = true
			elif walked and actor.module.is_empty() and actor.rest>2.5:
				rested = true
	check.call(valid,"all feet on street through patrol and pan")
	check.call(walked and rested,"patrol and idle intervals")
	town.zoom = 1.12
	town.pan = 1.0
	town._layout()
	var point: Vector2 = town.walkers[0].position-Vector2(0,56)
	var first: Actor = town.pick(point) as Actor
	var id: int = first.hero_id
	for down: bool in [true,false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = point
		touch.pressed = down
		tree.root.push_input(touch,true)
	check.call(is_instance_valid(lobby.bubble) and lobby.bubble.visible and first.speaking,"hero quote")
	lobby._visit()
	for frame: int in 5:
		await tree.process_frame
	check.call(tree.current_scene.scene_file_path==Lobby.HERO and lobby_id(tree)==id,"hero shortcut selects speaker")
	tree.root.get_node("NetClient").logout()
	tree.unload_current_scene()
	await tree.process_frame
	print("F9: login, ten assets, street limits, shader, patrol and HUD checked")

func lobby_id(tree: SceneTree) -> int:
	return tree.root.get_node("GameState").selected
