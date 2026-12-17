extends RefCounted

const Scene = preload("res://scenes/battle/battle_25d.tscn")
const Battle = preload("res://scripts/battle/battle_25d.gd")
const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const Demo = preload("res://scripts/battle/demo_report.gd")

func _report(kind: String,id: int,boss: bool = false,lethal: bool = false) -> Dictionary:
	var report: Dictionary = Demo.load_response().report
	report.attacker.units.resize(1)
	report.defender.units.resize(1)
	report.attacker.units[0].hero_id = 1002
	if boss:
		report.defender.units[0].hero_id = 9001
	var target: Dictionary = {"attacker":boss,"pos":1}
	var effect: Dictionary = {"kind":"DAMAGE","buff":"","target":target,"amount":55,"hp_after":0 if lethal else 123,"rage_after":15}
	var event: Dictionary = {"actor":{"attacker":not boss,"pos":1},"kind":kind,"skill_id":id,"effects":[effect]}
	if lethal:
		var death: Dictionary = effect.duplicate()
		death.kind = "DEATH"
		event.effects.append(death)
	report.rounds = [{"round":1,"events":[event]}]
	return {"report":report}

func run(tree: SceneTree,check: Callable) -> void:
	var b: Battle = Scene.instantiate()
	tree.root.add_child(b)
	b.set_process(false)
	b.play_response(_report("NORMAL",10021))
	var a: Unit = b.units[1]
	var d: Unit = b.units[-1]
	check.call(is_equal_approx(a.player.playback_default_blend_time,0.15) and d.player.current_animation=="idle","idle and blend")
	check.call(b.cutin.visible and not b.cutin.ultimate and b.cutin.title.text==b.tr("SKILL_10021"),"normal banner")
	var leg: Bone2D = a.rig.bones.LegL
	var start: Transform2D = leg.global_transform
	b._process(0.21)
	check.call(a.position!=a.home and a.player.current_animation=="run" and not start.is_equal_approx(leg.global_transform),"approach with animated thigh")
	b._process(0.35)
	check.call(a.player.current_animation=="attack" and b.floats.is_empty(),"attack before impact")
	b._process(0.45)
	check.call(d.player.current_animation=="hit" and b.floats.size()==1 and b.director.units[-1].hp==123,"hit with report effect")
	b._process(0.62)
	check.call(a.player.current_animation=="run" and d.player.current_animation=="idle","return run and hit recovery")
	b._process(0.4)
	check.call(a.position==a.home and a.player.current_animation=="idle","home idle")
	b.play_response(_report("NORMAL",10011,false,true))
	check.call(b.units[1].player.current_animation=="attack" and b.units[1].position==b.units[1].home,"ranged stationary attack")
	b._process(0.64)
	d = b.units[-1]
	check.call(d.player.current_animation=="die","lethal hit overrides recoil")
	b._process(0.5)
	b._process(0.65)
	check.call(d.visible and d.fall==1 and not d.player.is_playing() and not d.bars.visible,"death stays down")
	var lang: Node = tree.root.get_node("I18n")
	var original: String = lang.locale
	b.play_response(_report("ULTIMATE",10024))
	check.call(b.cutin.visible and b.cutin.key=="hero_1002" and b.cutin.portrait.texture==b._texture("hero_1002"),"caster portrait")
	for locale: String in ["zh_CN","ja_JP","en_US"]:
		lang.set_language(locale,false)
		check.call(b.cutin.title.text==b.tr("SKILL_10024") and b.cutin.title.text!="SKILL_10024","translated cutin "+locale)
	lang.set_language(original,false)
	b._process(0.4)
	b.hud.speed_button.pressed.emit()
	check.call(b.units[1].player.speed_scale==2 and b.units[-1].player.speed_scale==2,"all players at 2x")
	b._process(0.21)
	check.call(b.cutin.visible and b.vfx.cast==null and b.units[1].player.current_animation=="idle","cutin before 3D")
	b._process(0.03)
	check.call(not b.cutin.visible and b.units[1].player.current_animation=="run","cutin to dash")
	b._process(0.24)
	check.call(b.units[1].player.current_animation=="skill","ultimate skeleton")
	b.play_response(_report("ULTIMATE",10104,true))
	check.call(b.units[-1].art_key=="boss_cross_1" and b.cutin.key=="boss_cross_1","boss model and cutin")
	b.hud.speed_button.pressed.emit()
	b._process(0.42)
	check.call(b.cutin.visible,"2x cutin before boundary")
	b._process(0.01)
	check.call(not b.cutin.visible and b.units[-1].player.current_animation=="skill","2x stationary skill")
	b._replay()
	b._process(0.34)
	b.hud.skip_button.pressed.emit()
	check.call(b.director.done and b.hud.replay_button.visible and not b.cutin.visible and b.cutin.portrait.texture==null and b.cutin.title.text.is_empty() and b.vfx.cast==null,"instant skip clears cutin")
	check.call(b.director.units[1].hp==123,"skip preserves report")
	for id: int in [10021,10022,10023]:
		b.play_response(_report("NORMAL",id))
		check.call(b.cutin.title.text==b.tr("SKILL_%d" % id) and not b.cutin.ultimate,"rotating skill %d" % id)
	b.free()
	print("F11: cast phases, localized cutins, speed and skip checked")
