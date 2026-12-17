extends RefCounted

const Scene = preload("res://scenes/battle/battle_25d.tscn")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const Cases = preload("res://tests/f11.gd")

func _clips(rig: Rig,key: String,check: Callable) -> void:
	check.call(rig.skeleton.get_bone_count()==9 and rig.mesh.get_bone_count()==9 and rig.mesh.polygons.size()==704,key+" weighted 9-bone rig")
	var folder: String = "heroes" if key.begins_with("hero_") else "enemies"
	var raw: Image = rig.get_node("/root/AssetManager")._image(FileAccess.get_file_as_bytes("res://assets/art/%s/%s.png" % [folder,key]))
	check.call(not rig.mesh.texture.has_meta("placeholder") and raw!=null and raw.detect_alpha()!=Image.ALPHA_NONE,key+" transparent art")
	var player: AnimationPlayer = rig.player
	for clip: String in ["idle","walk","flourish","run","attack","skill","hit","die"]:
		if not player.has_animation(clip):
			check.call(false,key+" missing "+clip)
			continue
		player.play(clip,0)
		player.seek(0,true)
		var head: Bone2D = rig.bones.Head
		var arm: Bone2D = rig.bones.ArmR
		var start: Transform2D = head.global_transform
		var hand: Transform2D = arm.global_transform
		player.advance(player.current_animation_length*0.32)
		check.call(player.is_playing() and not head.global_transform.is_equal_approx(start) and not arm.global_transform.is_equal_approx(hand),key+" bone motion "+clip)

func run(tree: SceneTree,check: Callable) -> void:
	var b: Battle = Scene.instantiate()
	tree.root.add_child(b)
	b.set_process(false)
	var views: Array[SubViewport] = []
	for slot: int in b.units:
		var unit: Unit = b.units[slot]
		check.call(unit.viewport.transparent_bg and unit.viewport.disable_3d and unit.rig.get_viewport()==unit.viewport and not views.has(unit.viewport),"independent transparent viewport %d" % slot)
		views.append(unit.viewport)
		check.call(unit.body.texture==unit.viewport.get_texture() and not unit.body.no_depth_test and unit.find_children("*","Skeleton3D",true,false).is_empty(),"depth tested 2D projection %d" % slot)
		check.call(unit.body.offset.y+unit.viewport.size.y*0.5==unit.rig.position.y and unit.body.position.y==0,"foot anchor %d" % slot)
		check.call(unit.body.flip_h==((slot<0)!=(unit.rig.forward<0)),"facing %d" % slot)
	var keys: Array[String] = ["enemy_shield","enemy_archer","enemy_captain","boss_cross_1"]
	for id: int in range(1001,1011):
		keys.append("hero_%d" % id)
	for key: String in keys:
		var rig: Rig = Rig.new()
		b.units[1].viewport.add_child(rig)
		var id: int = key.trim_prefix("hero_").to_int() if key.begins_with("hero_") else 9001
		rig.setup(id,b._texture(key),key)
		_clips(rig,key,check)
		rig.free()
	var cases: Cases = Cases.new()
	b.play_response(cases._report("NORMAL",10021))
	b._process(0.7)
	var actor: Unit = b.units[1]
	check.call(actor.player.current_animation=="attack" and actor.rig.bones.Torso.rotation*actor.rig.forward<0,"attack windup")
	b._process(0.27)
	var target: Unit = b.units[-1]
	check.call(actor.rig.bones.Torso.rotation*actor.rig.forward>0 and target.player.current_animation=="hit" and target.rig.flash>0,"strike with recoil flash")
	b.hud.speed_button.pressed.emit()
	actor.update_art(b._texture(actor.art_key))
	check.call(actor.player.current_animation=="attack" and actor.player.speed_scale==2 and actor.player.current_animation_position>0.5,"hot replacement retains clip and speed")
	b.play_response(cases._report("ULTIMATE",10024,false,true))
	check.call(b.cutin.visible and b.cutin.portrait.texture==b.units[1].rig.mesh.texture,"same cutin and mesh art")
	b._process(1.92)
	check.call(b.units[1].player.current_animation=="skill" and not b.cutin.visible and b.vfx.cast!=null,"cutin to skeletal skill and VFX")
	b._process(0.35)
	target = b.units[-1]
	check.call(target.player.current_animation=="die","death motion")
	b.director.skip()
	check.call(target.fall==1 and absf(target.rig.bones.Root.rotation)>1 and target.body.modulate.r<1 and b.vfx.cast==null and b.floats.is_empty() and not b.cutin.visible,"skip holds dimmed final bone pose")
	b.free()
	print("F12: 14 portraits x 8 clips, depth projection, attack, hit, hot art, skill and death checked")
