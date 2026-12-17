extends "res://scripts/modules/gameplay.gd"

const Stages = preload("res://assets/configs/stages.json")

func _init() -> void:
	title = "TXT_CHAPTER_1_THE_GATHERING"

const ORIGINS: Array[Vector2] = [Vector2(28,361),Vector2(282,167),Vector2(536,345),Vector2(790,139),Vector2(1044,307)]

func draw_panel() -> void:
	var highest: int = state.player.max_stage_id
	strip(page,tr("TXT_CLEARED_D_OF_5") % clampi(highest-1,0,5),56,133,212,52,19)
	var road: Control = Control.new()
	road.name = "Route"
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(road)
	road.draw.connect(_route.bind(road))
	for stage: Dictionary in Stages.data:
		var id: int = int(stage.id)
		var locked: bool = id>highest
		var done: bool = id<highest
		var origin: Vector2 = ORIGINS[id-1]
		if id==highest:
			pulse(haze(page,Rect2(origin-Vector2(55,52),Vector2(318,414)),Color("ffb539ef")),0.34,1,1.3)
		var p: Panel = card(page,int(origin.x),int(origin.y),208,307,id==highest)
		label(p,"1 – %d" % id,16,14,176,32,19,GOLD)
		brush(p,tr("STAGE_%d_NAME" % id).split(" ",true,1)[-1],13,46,182,49,28)
		if done:
			var seal: Label = brush(p,tr("F17_BROKEN"),123,11,71,41,22)
			seal.add_theme_stylebox_override("normal",painted_box("ui_card_crimson",14,12))
			seal.rotation = -0.12
		label(p,tr("TXT_REPEAT_DROPS" if done else "TXT_FIRST_CLEAR"),11,97,186,35,16,MINT)
		var drops: Array = stage.normal_rewards if done else stage.first_rewards
		var span: int = 180/maxi(1,drops.size())
		for i: int in drops.size():
			var x: int = 14+i*span
			reward_icon(p,drops[i],x+span/2-32,135,64)
			label(p,reward_text(drops[i]),x,200,span,29,14,PAPER)
		var b: Button = button(p,tr("TXT_LOCKED") if locked else (tr("TXT_RETRY") if done else tr("UI_CHALLENGE")),25,235,158,52,_challenge.bind(id),true,22,not locked)
		b.disabled = locked
		if locked:
			p.modulate = Color("b2b7ba")
			var gray: ShaderMaterial = ShaderMaterial.new()
			gray.shader = preload("res://scripts/shaders/battle_portrait.gdshader")
			gray.set_shader_parameter("fallen",true)
			p.material = gray

func _route(road: Control) -> void:
	for i: int in range(1,ORIGINS.size()):
		var a: Vector2 = ORIGINS[i-1]+Vector2(104,154)
		var b: Vector2 = ORIGINS[i]+Vector2(104,154)
		var bend: Vector2 = Vector2(b.x,a.y)
		for tint: Color in [Color("442405"),Color("ffda79")]:
			var width: float = 6 if tint.r<0.5 else 3
			road.draw_dashed_line(a,bend,tint,width,9)
			road.draw_dashed_line(bend,b,tint,width,9)

func _challenge(id: int) -> void:
	if not busy:
		action(C.CMD_PVE_CHALLENGE_REQ,{"stage_id":id})

func after_battle(data: Dictionary) -> void:
	if data.rewards.is_empty():
		return
	var debut: bool = data.first_clear
	rewards_popup(tr("TXT_FIRST_CLEAR_HEROES_WEAPONS") if debut and data.request.stage_id<5 else (tr("TXT_FIRST_CLEAR_BONUS") if debut else tr("TXT_STAGE_REWARDS")),data.rewards)
