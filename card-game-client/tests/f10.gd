extends RefCounted

const Lobby = preload("res://scripts/lobby.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const HeroPage = preload("res://scripts/modules/hero/hero_panel.gd")
const State = preload("res://scripts/autoload/game_state.gd")
const Cmd = preload("res://scripts/net/pb_messages.gd").CmdID

func _clean(node: Node) -> bool:
	if node is CPUParticles2D or node is GPUParticles2D:
		return false
	for child: Node in node.get_children(true):
		if not _clean(child):
			return false
	return true

func _skin(rig: Rig,check: Callable) -> void:
	var mesh: Polygon2D = rig.mesh
	check.call(rig.skeleton.get_bone_count()==9 and mesh.get_bone_count()==9,"nine native bones")
	check.call(mesh.get_node(mesh.skeleton)==rig.skeleton and mesh.texture!=null,"bound skeleton and texture")
	check.call(rig.skeleton.has_node("Root/Pelvis/Torso/Head") and rig.skeleton.has_node("Root/Pelvis/Torso/ArmR/HandR") and rig.skeleton.has_node("Root/Pelvis/LegL"),"bone hierarchy")
	var count: int = mesh.polygon.size()
	var valid: bool = count>=140 and mesh.uv.size()==count and mesh.polygons.size()==Rig.COLS*Rig.ROWS*2
	for face: PackedInt32Array in mesh.polygons:
		valid = valid and face.size()==3 and Array(face).min()>=0 and Array(face).max()<count
	check.call(valid,"indexed triangles and UVs")
	var sums: PackedFloat32Array = PackedFloat32Array()
	sums.resize(count)
	var influences: PackedInt32Array = PackedInt32Array()
	influences.resize(count)
	for i: int in mesh.get_bone_count():
		var weights: PackedFloat32Array = mesh.get_bone_weights(i)
		var bone: Bone2D = rig.skeleton.get_node(mesh.get_bone_path(i)) as Bone2D
		check.call(bone!=null and weights.size()==count and Array(weights).max()>0.0,"bound weights %d" % i)
		for j: int in weights.size():
			sums[j] += weights[j]
			if weights[j]>0.0:
				influences[j] += 1
	check.call(is_equal_approx(Array(sums).min(),1.0) and is_equal_approx(Array(sums).max(),1.0) and Array(influences).max()==4,"normalized four-way skinning")

func _motion(rig: Rig,check: Callable) -> void:
	var player: AnimationPlayer = rig.player
	check.call(is_equal_approx(player.playback_default_blend_time,0.25),"quarter second blend")
	var arm: Bone2D = rig.bones.ArmR
	var head: Bone2D = rig.bones.Head
	var left: Bone2D = rig.bones.LegL
	var right: Bone2D = rig.bones.LegR
	var hip: Bone2D = rig.bones.Pelvis
	for clip: String in ["idle","walk","flourish"]:
		check.call(player.has_animation(clip) and player.get_animation(clip).get_track_count()>=5,clip+" native tracks")
		player.play(clip,0.0)
		player.seek(0,true)
		var a: Transform2D = arm.global_transform
		var h: Transform2D = head.global_transform
		var foot: Transform2D = left.global_transform
		player.advance(player.current_animation_length*0.25)
		check.call(not arm.global_transform.is_equal_approx(a) and not head.global_transform.is_equal_approx(h),clip+" animates skeleton")
		if clip=="idle":
			check.call(foot.is_equal_approx(left.global_transform),"idle foot planted")
		elif clip=="walk":
			check.call(hip.position.y<hip.rest.origin.y and right.position.y<right.rest.origin.y,"pelvis bob and leg lift")
			player.seek(player.current_animation_length*0.5,true)
			check.call(left.rotation>0 and right.rotation<0,"opposing steps")
		else:
			player.seek(player.current_animation_length*0.5,true)
			check.call(arm.position.y<arm.rest.origin.y and head.rotation<0,"flourish raises arm and head")
			player.advance(1.0)
			check.call(player.current_animation=="idle","flourish returns to idle")

func run(tree: SceneTree,check: Callable) -> void:
	tree.change_scene_to_file(Lobby.LOBBY)
	await tree.scene_changed
	for i: int in 6:
		await tree.process_frame
	var lobby: Lobby = tree.current_scene as Lobby
	var town: Lobby.Town = lobby.town
	var state: State = lobby.state
	var first: int = state.heroes[0].hero_id
	var second: int = state.heroes[1].hero_id
	var members: Array = [{"pos":2,"hero_id":first},{"pos":1,"hero_id":second}]
	state.apply_response(Cmd.CMD_SET_FORMATION_RESP,{"formation":{"type":1,"members":members}})
	check.call(town.walkers.size()==1 and town.walkers[0].hero_id==second,"pos 1 regardless of list order")
	var actor: Lobby.Town.Actor = town.walkers[0]
	state.apply_response(Cmd.CMD_SET_FORMATION_RESP,{"formation":{"type":2,"members":[{"pos":1,"hero_id":first}]}})
	check.call(town.walkers[0]==actor,"defense changes preserve street actor")
	check.call(_clean(actor),"no particles on street hero")
	for npc: Lobby.Town.Actor in town.npcs.values():
		check.call(_clean(npc),"no particles on "+npc.module)
	_skin(actor.portrait.rig,check)
	_motion(actor.portrait.rig,check)
	actor.rest = 0
	actor.advance(0.1)
	check.call(actor.walking and actor.portrait.rig.player.current_animation=="walk","street motion starts walk")
	check.call(actor.portrait.facing_left==(actor.destination.x<actor.foot.x),"walk faces destination")
	lobby._speak(actor)
	check.call(actor.portrait.rig.player.current_animation=="flourish","street click flourish")
	state.apply_response(Cmd.CMD_SET_FORMATION_RESP,{"formation":{"type":1,"members":[{"pos":3,"hero_id":second}]}})
	check.call(town.walkers.size()==1 and town.walkers[0].hero_id==first and actor.get_parent()==null and lobby.bubble==null,"vacant leader fallback and old actor removed")
	lobby._entry("hero")
	await tree.scene_changed
	var page: HeroPage = tree.current_scene as HeroPage
	check.call(_clean(page) and page.portrait.rig is Rig,"shared rig without particles on hero page")
	_skin(page.portrait.rig,check)
	_motion(page.portrait.rig,check)
	page.leave()
	await tree.scene_changed
	print("F10: live Pos 1, no hero particles, weighted skeleton and three clips checked")
