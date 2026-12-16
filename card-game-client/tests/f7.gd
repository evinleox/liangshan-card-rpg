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
	check.call(town.model.scene_file_path=="res://assets/models/song_town.glb","town GLB instance")
	for id: String in ROUTES:
		var anchor: Node3D = town.model.find_child("Anchor_"+id,true,false) as Node3D
		var zone: Area3D = town.zones.get(id)
		check.call(anchor!=null and zone!=null and anchor.is_ancestor_of(zone),"anchor "+id)
		if zone==null:
			continue
		check.call(zone.get_meta("module")==ROUTES[id] and zone.get_child(0) is CollisionShape3D,"binding "+id)
		var point: Vector2 = town.camera.unproject_position(zone.global_position)
		check.call(town.pick(point)==zone,"camera ray "+id)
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
	await _tap(tree,town.camera.unproject_position(town.zones.Pass.global_position),true)
	check.call(is_instance_valid(lobby.modal),"accountant opens pass choices")
	state.modules.monthlycard = false
	lobby._entry("monthlycard")
	var popup: AcceptDialog = tree.root.get_node("UIManager").get_child(0)
	check.call(popup.visible and tree.current_scene==lobby,"accountant monthly card gate")
	popup.hide()
	state.modules.monthlycard = true
	lobby.close_modal()
	var shop: Vector2 = town.camera.unproject_position(town.zones.Shop.global_position)
	town._contact(0,shop,true,false)
	town._move(0,shop+Vector2(10,0))
	town._contact(0,shop,false,false)
	check.call(town.pending.is_empty() and town.dragged,"drag threshold prevents click on return")
	town._contact(0,shop,true,false)
	town._contact(1,shop+Vector2(10,0),true,false)
	town._move(1,shop+Vector2(40,0))
	town._contact(0,shop,false,false)
	town._contact(1,shop,false,false)
	check.call(town.pending.is_empty() and town.camera.size<town.OVERVIEW,"pinch zoom without activation")
	town.focus = Vector3.ZERO
	town._view(town.OVERVIEW)
	shop = town.camera.unproject_position(town.zones.Shop.global_position)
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
	await _tap(tree,town.camera.unproject_position(town.board.global_position),false)
	check.call(tree.current_scene.scene_file_path=="res://scenes/modules/arena/arena_panel.tscn","board opens arena")
	tree.root.get_node("NetClient").logout()
	tree.change_scene_to_file(Lobby.LOGIN)
	await tree.scene_changed
	print("F7: Song town, 8 anchor rays, feature gate, gestures and arena board checked")
