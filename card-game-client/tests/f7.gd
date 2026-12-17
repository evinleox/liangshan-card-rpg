extends RefCounted

const Lobby = preload("res://scripts/lobby.gd")
const C = preload("res://scripts/net/pb_messages.gd").CmdID
const ROUTES: Dictionary = {"Campaign":"campaign","Hero":"hero","Shop":"shop","Gacha":"gacha","ArenaNPC":"arena","ArenaBoard":"arena","CrossBoss":"cross_boss","Pass":"pass"}

func _tap(tree: SceneTree,point: Vector2,touch: bool) -> void:
	for down: bool in [true,false]:
		if touch:
			var finger: InputEventScreenTouch = InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			tree.root.push_input(finger,true)
		else:
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = down
			mouse.position = point
			tree.root.push_input(mouse,true)
	await tree.create_timer(0.35).timeout
	for i: int in 5:
		await tree.process_frame

func run(tree: SceneTree,check: Callable) -> void:
	tree.change_scene_to_file(Lobby.LOBBY)
	await tree.scene_changed
	for i: int in 6:
		await tree.process_frame
	var lobby: Lobby = tree.current_scene as Lobby
	await tree.physics_frame
	await tree.physics_frame
	var town: Lobby.Town = lobby.town
	# Keep checking the original model independently of the panorama scene.
	var model: Node = preload("res://assets/models/song_town.glb").instantiate()
	for id: String in ROUTES:
		check.call(model.find_child("Anchor_"+id,true,false)!=null,"GLB anchor "+id)
		if id=="Hero":
			check.call(lobby.shortcuts.has("hero"),"hero moved to HUD")
		elif id=="ArenaBoard":
			check.call(town.pick(town.board.get_rect().get_center())==town.board,"board hit")
		else:
			var actor: Lobby.Town.Actor = town.npcs[id]
			check.call(actor.module==ROUTES[id],"street binding "+id)
			check.call(town.pick(actor.plate.get_global_rect().get_center())==actor,"street tap "+id)
	model.free()
	var state: Lobby.State = lobby.state
	check.call(town.board.texture==town.board.surface.get_texture() and state.arena_top.size()==3,"live board viewport and initial query")
	state.apply_response(C.CMD_ARENA_RANK_RESP,{"entries":[]})
	check.call(town.board.rows[0][1].text=="虚位以待","empty board clears stale names")
	var entries: Array = []
	for i: int in 4:
		entries.append({"uid":i+1,"nickname":"梁山好汉玩家%d" % i,"score":900-i,"power":12345+i})
	state.apply_response(C.CMD_ARENA_RANK_RESP,{"entries":entries})
	check.call(town.board.rows.size()==3 and town.board.rows[0][1].text=="梁山好汉玩家0" and town.board.rows[0][3].text=="12345","top three name and power")
	entries[0].score = 1011
	state.apply_response(C.CMD_ARENA_RANK_RESP,{"entries":entries})
	check.call(town.board.rows[0][2].text=="1011","live score update")
	lobby._magnify()
	check.call(lobby.modal.find_children("*","TextureRect",true,false)[0].texture==town.board.texture,"magnified live viewport")
	lobby.close_modal()
	await _tap(tree,town.plates.Pass.get_global_rect().get_center(),true)
	check.call(is_instance_valid(lobby.modal),"accountant opens pass choices")
	state.modules.monthlycard = false
	lobby._entry("monthlycard")
	var popup: AcceptDialog = tree.root.get_node("UIManager").get_child(0)
	check.call(popup.visible and tree.current_scene==lobby,"accountant monthly card gate")
	popup.hide()
	state.modules.monthlycard = true
	lobby.close_modal()
	var shop: Vector2 = town.plates.Shop.get_global_rect().get_center()
	town._contact(0,shop,true,false)
	town._move(0,shop+Vector2(10,0))
	town._contact(0,shop,false,false)
	check.call(town.dragged and town.target_pan<1.0,"drag threshold prevents click on return")
	town._contact(0,shop,true,false)
	town._contact(1,shop+Vector2(10,0),true,false)
	town._move(1,shop+Vector2(40,0))
	town._contact(0,shop,false,false)
	town._contact(1,shop,false,false)
	check.call(town.pointers.is_empty() and town.zoom>1.12,"pinch zoom without activation")
	town.zoom = 1.12
	town.pan = 1.0
	town.target_pan = 1.0
	town._layout()
	shop = town.plates.Shop.get_global_rect().get_center()
	state.modules.shop = false
	await _tap(tree,shop,false)
	var dialog: AcceptDialog = tree.root.get_node("UIManager").get_child(0)
	check.call(tree.current_scene==lobby and dialog.visible and dialog.dialog_text=="该玩法暂未开放","mouse shop blocked by gate")
	dialog.hide()
	state.modules.shop = true
	await _tap(tree,shop,true)
	check.call(tree.current_scene.scene_file_path=="res://scenes/modules/shop/shop_panel.tscn","touch shop route enabled")
	tree.change_scene_to_file(Lobby.LOBBY)
	await tree.scene_changed
	await tree.physics_frame
	await tree.physics_frame
	town = (tree.current_scene as Lobby).town
	await _tap(tree,town.board.get_rect().get_center(),false)
	lobby = tree.current_scene as Lobby
	check.call(is_instance_valid(lobby.modal),"board opens ranking")
	for b: Button in lobby.modal.find_children("*","Button",true,false):
		if b.text==lobby.tr("TXT_ENTER_ARENA"):
			b.pressed.emit()
			break
	await tree.scene_changed
	check.call(tree.current_scene.scene_file_path=="res://scenes/modules/arena/arena_panel.tscn","ranking opens arena")
	tree.root.get_node("NetClient").logout()
	tree.change_scene_to_file(Lobby.LOGIN)
	await tree.scene_changed
	print("F7: Song town, 8 archived anchors and street hit tests, feature gate, gestures and arena board checked")
