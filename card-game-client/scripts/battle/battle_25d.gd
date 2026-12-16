extends Node3D

const Director = preload("res://scripts/battle/battle_director.gd")
const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const VFX = preload("res://scripts/battle/skill_vfx_player.gd")
const HUD = preload("res://scripts/battle/battle_hud.gd")
const Demo = preload("res://scripts/battle/demo_report.gd")
const CONFIG = preload("res://assets/configs/skill_vfx.json")

var director: Director = Director.new()
var units: Dictionary[int, Unit] = {}
var vfx: VFX = VFX.new()
var hud: HUD = HUD.new()
var font: SystemFont = SystemFont.new()
var floats: Array[Label3D] = []
@onready var assets: Node = get_node("/root/AssetManager")
var response: Dictionary
var active: int = 0

func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","Droid Sans Fallback"])
	font.font_weight = 700
	add_child(vfx)
	vfx.camera = $Camera3D
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.setup(director,font)
	hud.replay.connect(_replay)
	director.started.connect(_start)
	director.applied.connect(_apply)
	director.ended.connect(_end)
	director.finished.connect(_finish)
	assets.asset_updated.connect(_update_art)
	var session: Node = get_node("/root/GameState")
	var data: Dictionary = session.pending_battle
	session.pending_battle = {}
	if not data.is_empty():
		hud.return_path = session.battle_return
		hud.return_button.text = "返回玩法"
		hud.boss_mode = data.has("weekly_damage")
		hud.score = data.get("score",-1)
	play_response(Demo.load_response() if data.is_empty() else data)

func _art_key(id: int) -> String:
	return ("boss_" if id == 9001 else "hero_")+str(id)

func _texture(id: int) -> Texture2D:
	var key: String = _art_key(id)
	return assets.get_texture(key,"res://assets/art/"+("bosses/" if id==9001 else "heroes/")+key+".png")

func _update_art(key: String) -> void:
	for slot: int in units:
		var id: int = director.units[slot].hero
		if _art_key(id)==key:
			units[slot].update_art(_texture(id))

func play_response(data: Dictionary) -> void:
	response = data
	_replay()

func _replay() -> void:
	_end()
	_clear_floats()
	for unit: Unit in units.values():
		unit.free()
	units.clear()
	director.prepare(response.report,response.get("rewards",[]))
	for id: int in director.units:
		var data: Dictionary = director.units[id]
		var unit: Unit = Unit.new()
		add_child(unit)
		unit.setup(id,data,font,_texture(data.hero))
		units[id] = unit
	hud.reset()
	director.advance(0)

func _start(event: Dictionary) -> void:
	active = Director.key(event.actor)
	var cfg: Dictionary = CONFIG.data.get(str(event.skill_id),{})
	hud.ultimate = event.kind == "ULTIMATE"
	hud.caster = units[active].title
	hud.accent = Color(cfg.get("color","#cfacff"))
	hud.skill = cfg.get("name", {"POISON":"中毒","SKIP_STUNNED":"眩晕","START_BUFF":"鼓舞"}.get(event.kind,""))
	hud.queue_redraw()
	if event.kind == "SKIP_STUNNED":
		_float(units[active],"眩晕",Color("ffca63"),0)
	vfx.begin(event,units,cfg)

func _apply(effect: Dictionary, instant: bool) -> void:
	if instant:
		return
	var id: int = Director.key(effect.target)
	var unit: Unit = units[id]
	unit.sync(director.units[id])
	match effect.kind:
		"DAMAGE", "CRIT":
			unit.flash = 0.14
			var crit: bool = effect.kind == "CRIT"
			var shade: Color = Color("ffa06b") if id > 0 else Color("fff3d2")
			_float(unit,("暴击 " if crit else "−") + str(effect.amount),Color("dba0ff") if effect.buff == "POISON" else shade,0)
		"HEAL":
			_float(unit,"+" + str(effect.amount),Color("74ffc3"),0)
		"BUFF_APPLY":
			_float(unit,{"POISON":"中毒","ATK_UP":"攻击提升","STUN":"眩晕"}.get(effect.buff,effect.buff),Color("ffda68"),0.39)
	hud.queue_redraw()

func _float(unit: Unit, text: String, tint: Color, offset: float) -> void:
	var label: Label3D = Label3D.new()
	label.font = font
	label.font_size = 52
	label.outline_size = 14
	label.text = text
	label.no_depth_test = true
	label.render_priority = 10
	label.modulate = tint
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0063
	label.position = unit.position + Vector3(0,1.0+offset,0.23)
	add_child(label)
	floats.append(label)

func _end() -> void:
	active = 0
	vfx.clear()

func _clear_floats() -> void:
	for label: Label3D in floats:
		label.free()
	floats.clear()

func _finish() -> void:
	_end()
	_clear_floats()
	for id: int in units:
		units[id].sync(director.units[id])
		units[id].tick(1.0,false)
	hud.settle()

func _process(delta: float) -> void:
	if director.done:
		return
	var dt: float = delta * director.speed
	for i: int in range(floats.size()-1,-1,-1):
		var label: Label3D = floats[i]
		label.position.y += dt*0.95
		label.modulate.a = maxf(0,label.modulate.a-dt*1.22)
		if label.modulate.a <= 0:
			label.free()
			floats.remove_at(i)
	for id: int in units:
		units[id].tick(dt,id == active)
	director.advance(delta)
	if not director.done:
		vfx.update_cast(director.elapsed/director.duration)
