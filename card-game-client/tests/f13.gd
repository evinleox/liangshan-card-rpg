extends RefCounted

const Battle = preload("res://scripts/battle/battle_25d.gd")
const Scene = preload("res://scenes/battle/battle_25d.tscn")
const Art = preload("res://scripts/battle/battle_art.gd")
const Meter = preload("res://scripts/battle/battle_meter.gd")
const Cases = preload("res://tests/f11.gd")
const GOLD = preload("res://scripts/shaders/gold_calligraphy.gdshader")

func _summary(b: Battle,check: Callable) -> void:
	var expected: Dictionary = {1:1234,2:1108,3:956,4:377,5:6531}
	check.call(b.director.damage==expected and b.director.result.damage==10206,"per-slot totals include poison from the caster")
	var sum: float = 0
	for slot: int in expected:
		sum += b.hud.shares[slot]
		check.call(is_equal_approx(b.hud.shares[slot],expected[slot]/10206.0),"damage share %d" % slot)
	check.call(is_equal_approx(sum,1) and b.hud.grid.get_child_count()==2 and b.hud.return_button.visible,"loot and shares sum to 100%")

func run(tree: SceneTree,check: Callable) -> void:
	var assets: Node = tree.root.get_node("AssetManager")
	for key: String in ["battle_bar_frame","battle_round_banner","battle_ctrl_btn","battle_hero_frame","cutin_banner_bg"]:
		var frame: AtlasTexture = Art.frame(assets,key)
		check.call(not frame.atlas.has_meta("placeholder") and frame.region.has_area() and Rect2(Vector2.ZERO,frame.atlas.get_size()).encloses(frame.region),key+" source and crop")
	check.call(GOLD.get_mode()==Shader.MODE_CANVAS_ITEM and GOLD.get_rid().is_valid(),"gold shader resource")
	var b: Battle = Scene.instantiate()
	tree.root.add_child(b)
	b.set_process(false)
	check.call(b.hud.cards.size()==5 and b.hud.banner.atlas==assets.get_texture("battle_round_banner"),"five active portraits and top banner")
	check.call(b.hud.skip_button.position.y<100 and b.hud.speed_button.position.x>1000,"controls at upper right")
	for slot: int in b.hud.cards:
		check.call(b.hud.cards[slot].hero==b.director.units[slot].hero and b.hud.cards[slot].meter.hp==1,"portrait slot %d" % slot)
	b._process(3.0)
	b.director.skip()
	_summary(b,check)
	b._replay()
	b._process(180.0)
	_summary(b,check)
	var cases: Cases = Cases.new()
	var data: Dictionary = cases._report("NORMAL",10101,true)
	var hit: Dictionary = data.report.rounds[0].events[0].effects[0]
	hit.rage_after = 100
	var actions: Array = data.report.rounds[0].events[0].effects
	for type: String in ["SHIELD","HEAL","DAMAGE","BUFF_APPLY"]:
		var extra: Dictionary = hit.duplicate()
		extra.kind = type
		extra.buff = "POISON" if type=="DAMAGE" else "STUN"
		extra.duration = 2
		actions.append(extra)
	b.play_response(data)
	var meter: Meter = b.units[1].bars
	var card: Battle.HUD.Card = b.hud.cards[1]
	b._process(0.22)
	check.call(b.cutin.strip.visible and b.cutin.anchor.x==b.units[-1].bars.position.x+46,"normal banner follows moving unit")
	b._process(b.director.impact-b.director.elapsed+0.01)
	check.call(meter.hp<1 and meter.trail==1 and card.meter.hp==meter.hp and card.meter.full and meter.full and card.lift>0,"HP instant, rage full and portrait raised")
	check.call(b.floats.size()==5 and b.floats[0].kind=="normal" and b.floats[1].kind=="shield" and b.floats[2].kind=="heal" and b.floats[3].kind=="poison","damage, shield, heal and poison grades")
	check.call(meter.buffs.get("STUN")==2,"status badge duration")
	b._process(0.26)
	check.call(meter.trail==1 and card.meter.trail==1,"hold until 0.28s")
	b.hud.speed_button.pressed.emit()
	b._process(0.07)
	check.call(meter.hp<meter.trail and meter.trail<1 and is_equal_approx(card.meter.trail,meter.trail),"smooth white trail at 2x")
	b._process(0.11)
	check.call(meter.trail==meter.hp,"trail caught up")
	var loss: Dictionary = cases._report("NORMAL",10101,true,true)
	loss.report.attacker_won = false
	b.play_response(loss)
	b._process(b.director.impact+0.01)
	check.call(b.hud.cards[1].dead and b.hud.cards[1].meter.hp==0 and b.hud.cards[1].tint.get_shader_parameter("fallen"),"fallen portrait")
	b.director.skip()
	check.call(b.hud.shares[1]==0 and not b.hud.wash.get_shader_parameter("victory"),"defeat with zero damage safe")
	b.play_response(cases._report("ULTIMATE",10024))
	b._process(0.36)
	check.call(b.cutin.banner.visible and b.cutin.banner.texture.atlas==assets.get_texture("cutin_banner_bg") and b.cutin.seal.visible,"ink banner and seal")
	check.call(b.cutin.title.material.shader==GOLD and b.hud.focused==1 and b.hud.cards[1].flash>0 and b.hud.skip_button.visible,"metal title and cast flash")
	b._process(b.director.impact-b.director.elapsed+0.05)
	check.call(b.floats[0].kind=="ultimate" and b.floats[0].material.shader==GOLD and b.hud.focused==0,"crimson gold heavy hit")
	b.director.skip()
	check.call(b.floats.is_empty() and not b.cutin.visible,"no residual overlay")
	b.free()
	print("F13: five UI assets, delayed HP, portraits, gold shader, damage shares and loot checked")
