extends RefCounted

const Login = preload("res://scripts/login.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Actor = preload("res://scripts/lobby/street_actor.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")

func run(tree: SceneTree,check: Callable) -> void:
	var local: Assets = Assets.new()
	var paths: Array[String] = ["env/town_panorama_25d.jpg","ui/logo_title.png"]
	for key: String in ["hero","campaign","arena","gacha","shop","monthlycard","battlepass","crossboss"]:
		paths.append("ui/icon_mod_"+key+".png")
	for path: String in paths:
		var art: Texture2D = local.get_texture(path.get_file().get_basename(),"res://assets/art/"+path)
		check.call(not art.has_meta("placeholder") and art.get_width()>0,path)
	local.free()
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
	check.call(town.npcs.size()==6 and town.get_children().filter(func(n: Node) -> bool: return n is Actor).size()==6,"only shop NPCs")
	check.call(lobby.shortcuts.size()==12 and lobby.shortcuts.campaign.size.x>lobby.shortcuts.hero.size.x,"twelve circular shortcuts")
	lobby.set_alert("hero",true)
	check.call(lobby.shortcuts.hero.get_node("Alert").visible,"notification dot")
	var valid: bool = true
	for hero: Actor in town.npcs.values():
		var body: Rig = hero.portrait.rig
		check.call(body.mesh.texture==hero.portrait.art,"portrait mesh texture")
		check.call(is_equal_approx(body.position.y,hero.portrait.size.y),"portrait bottom pivot")
	for i: int in 480:
		if i%80==0:
			town._zoom(2.0 if i%160==0 else 0.5)
			town.target_pan = 1.0-town.target_pan
		town._process(0.1)
		for actor: Actor in town.npcs.values():
			var y: float = actor.position.y/town.size.y
			valid = valid and y>=0.64 and y<=0.88 and actor.z_index==roundi(actor.foot.y*1000)
	check.call(valid,"NPC feet on street after pan")
	tree.root.get_node("NetClient").logout()
	tree.unload_current_scene()
	await tree.process_frame
	print("F9: login, ten assets, street limits, rig and HUD checked")
