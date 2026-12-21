extends RefCounted

const Login = preload("res://scripts/login.gd")
const Lobby = preload("res://scripts/lobby.gd")
const Hero = preload("res://scripts/modules/hero/hero_panel.gd")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const Audio = preload("res://scripts/autoload/audio_manager.gd")
var tree: SceneTree
var check: Callable

func _frames() -> void:
	for i: int in 6:
		await tree.process_frame

func _login() -> void:
	tree.change_scene_to_file(Login.LOGIN)
	await tree.scene_changed
	var login: Login = tree.current_scene as Login
	# Install after scene_changed so only the initial deferred call can start playback.
	var fresh: Audio = Audio.new()
	fresh.settings_path = "user://f19_defaults_%d.cfg" % Time.get_ticks_usec()
	tree.root.add_child(fresh)
	await _frames()
	check.call(fresh.current_bgm=="bgm_login" and fresh.bgm_volume>=0.65 and fresh.music[fresh.active].playing,"first login fade")
	fresh.stop_all()
	fresh.queue_free()
	check.call(login.backdrop.scale==Vector2.ONE,"static login backdrop")
	login.submit.pressed.emit()
	await tree.scene_changed
	await _frames()

func _city() -> void:
	var lobby: Lobby = tree.current_scene as Lobby
	var town: Lobby.Town = lobby.town
	var count: int = 0
	for child: Node in town.get_children():
		if child is Lobby.Town.Actor:
			count += 1
			check.call(child.module!="" and child.plate.get_theme_stylebox("normal") is StyleBoxTexture,"painted NPC")
	check.call(count==town.npcs.size() and count==6,"no player on street")
	for child: Node in lobby.page.get_children():
		if child is Panel:
			check.call(child.get_theme_stylebox("panel") is StyleBoxTexture,"profile and currency frames")
	var base: Rect2 = lobby.shortcuts.hero.get_node("Art").get_global_rect()
	var baseline: float = lobby.shortcuts.hero.get_node("Caption").global_position.y
	for key: String in ["hero","bag","gacha","shop","arena","campaign"]:
		var btn: Button = lobby.shortcuts[key]
		var rect: Rect2 = btn.get_node("Art").get_global_rect()
		var caption: Label = btn.get_node("Caption")
		check.call(rect.end.y==base.end.y and caption.global_position.y==baseline and caption.get_theme_font_size("font_size")==lobby.shortcuts.hero.get_node("Caption").get_theme_font_size("font_size"),"baseline "+key)
		check.call(rect.size==base.size if key!="campaign" else rect.size.x>base.size.x,"size "+key)
	town._tap(town.board.get_rect().get_center())
	check.call(lobby.modal!=null and town.board.heading.text==lobby.tr("F19_BOARD"),"rank plaque opens dialog")
	lobby.close_modal()
	lobby.shortcuts.bag.pressed.emit()
	await tree.scene_changed
	await _frames()

func _drag(a: Vector2,b: Vector2,touch: bool) -> void:
	for step: int in 3:
		var point: Vector2 = a.lerp(b,step/2.0)
		if touch and step==1:
			var drag: InputEventScreenDrag = InputEventScreenDrag.new()
			drag.position = point
			tree.root.push_input(drag,true)
		elif touch:
			var finger: InputEventScreenTouch = InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = step==0
			tree.root.push_input(finger,true)
		elif step==1:
			var motion: InputEventMouseMotion = InputEventMouseMotion.new()
			motion.position = point
			tree.root.push_input(motion,true)
		else:
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.position = point
			mouse.pressed = step==0
			tree.root.push_input(mouse,true)
	await _frames()

func _heroes() -> void:
	var ui: Hero = tree.current_scene as Hero
	check.call(ui.modal and ui.tabs.size()==5 and ui.inventory.get_child_count()>0,"direct bag")
	ui.close_modal()
	check.call(ui.directory.get_v_scroll_bar().visible and ui.roster.size()==10,"scrolling directory")
	for i: int in ui.roster.size():
		var b: Button = ui.roster[i]
		var portrait: Hero.Bust = b.get_child(0) as Hero.Bust
		check.call(b.get_parent() is VBoxContainer and b.size.x>220 and b.position.x==0 and b.position.y>=i*100,"wide card")
		check.call(portrait.portrait==tree.root.get_node("AssetManager").get_texture("avatar_%d" % portrait.hero,"res://assets/art/avatars/avatar_%d.png" % portrait.hero) and not portrait.portrait.has_meta("placeholder"),"close-up "+str(portrait.hero))
		check.call(b.get_child(1).get_theme_font("font")==Hero.Fonts.brush_font() and b.get_child(1).get_theme_stylebox("normal") is StyleBoxTexture,"brush badge")
	ui._formation()
	await _frames()
	var field: Hero.Formation = ui.field
	check.call(field.cards.size()==ui.state.heroes.size() and field.targets.size()==5 and field.find_children("*","Skeleton2D",true,false).size()==5,"five live slots")
	var a: Vector2 = field.to_global_point(field.FEET[0])
	var b: Vector2 = field.to_global_point(field.FEET[1])
	var first: int = ui.draft[0]
	var second: int = ui.draft[1]
	await _drag(a,b,false)
	check.call(ui.draft[0]==second and ui.draft[1]==first,"mouse swap")
	await _drag(a,Vector2(640,621),true)
	check.call(ui.draft[0]==0 and not second in ui.draft,"touch removal")
	await _drag(ui.field.cards[second].get_global_rect().get_center(),a,true)
	check.call(ui.draft[0]==second and ui.draft.count(second)==1,"touch deploy")
	var saved_power: int = 0
	for id: int in ui.draft:
		var stats: Dictionary = ui.state.hero(id).attr
		saved_power += stats.hp*110/100+stats.atk*112/100*10+stats.def*110/100*8+stats.spd*108/100*5
	var power_ok: bool = false
	for line: Label in ui.field.find_children("*","Label",true,false):
		if line.text==ui.tr("TXT_POWER_D") % saved_power:
			power_ok = true
	check.call(power_ok,"draft power")
	ui._save()
	await _frames()
	check.call(ui.state.lead_hero()==second and not ui.formation_open,"formation saved")
	ui._formation()
	ui._switch(2)
	check.call(ui.state.formation_type==2 and ui.state.lead_hero()==second,"independent PVP")
	ui._close_formation()

func _battle() -> void:
	tree.change_scene_to_file("res://scenes/battle/battle_25d.tscn")
	await tree.scene_changed
	var b: Battle = tree.current_scene as Battle
	b.set_process(false)
	for button: Button in [b.hud.speed_button,b.hud.skip_button,b.hud.sound_button]:
		var style: StyleBoxTexture = button.get_theme_stylebox("normal") as StyleBoxTexture
		check.call(button.alignment==HORIZONTAL_ALIGNMENT_CENTER and button.size==Vector2(74,74) and style.get_minimum_size()==Vector2.ZERO,"centred "+button.text)
	for slot: int in [1,-1]:
		var unit: Battle.Unit = b.units[slot]
		unit.tick(0,false)
		var normal: Texture2D = unit.aura.albedo_texture
		var angle: float = unit.halo.rotation.y
		check.call(unit.aura_key==("aura_ally" if slot>0 else "aura_enemy") and not normal.has_meta("placeholder"),"team seal")
		unit.tick(0.12,true)
		check.call(unit.aura_key=="aura_active" and unit.aura.albedo_texture!=normal and not unit.aura.albedo_texture.has_meta("placeholder") and unit.halo.scale.x>1 and angle!=unit.halo.rotation.y,"active seal")
	var actor: Battle.Unit = b.units[1]
	var bones: Dictionary = actor.rig.bones
	actor.player.play("attack",0)
	var duration: float = actor.player.current_animation_length
	actor.player.seek(duration/3,true)
	var arm: float = bones.ArmR.rotation
	actor.player.seek(duration/2,true)
	check.call(absf(bones.Torso.rotation)>=deg_to_rad(18) and absf(bones.ArmR.rotation-arm)>=deg_to_rad(55) and bones.Torso.scale!=Vector2.ONE,"slash arc")
	actor.player.play("skill",0)
	actor.player.seek(0.75,true)
	check.call(bones.Root.position.y<bones.Root.rest.origin.y-50,"skill leap")
	actor.player.play("hit",0)
	actor.player.seek(0.13,true)
	check.call(absf(bones.Root.position.x-bones.Root.rest.origin.x)>40,"hit recoil")

func run(scene_tree: SceneTree,verify: Callable) -> void:
	tree = scene_tree
	check = verify
	await _login()
	await _city()
	await _heroes()
	await _battle()
	tree.root.get_node("NetClient").logout()
	tree.unload_current_scene()
	await _frames()
	print("F19: first music, city, avatars, touch and mouse formation, combat and seals checked")
