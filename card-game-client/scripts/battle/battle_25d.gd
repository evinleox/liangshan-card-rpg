extends Node3D

const Director = preload("res://scripts/battle/battle_director.gd")
const Unit = preload("res://scripts/battle/battle_unit_3d.gd")
const VFX = preload("res://scripts/battle/skill_vfx_player.gd")
const Cutin = preload("res://scripts/battle/skill_cutin.gd")
var cutin: Cutin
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
	cutin = Cutin.new()
	add_child(cutin)
	layer.layer = 2
	add_child(layer)
	layer.add_child(hud)
	hud.setup(director,font)
	hud.replay.connect(_replay)
	director.speed_changed.connect(_speed)
	director.stepped.connect(_step)
	director.started.connect(_start)
	director.applied.connect(_apply)
	director.ended.connect(_end)
	director.finished.connect(_finish)
	assets.asset_updated.connect(_update_art)
	get_node("/root/I18n").language_changed.connect(_translate)
	var session: Node = get_node("/root/GameState")
	var data: Dictionary = session.pending_battle
	session.pending_battle = {}
	if not data.is_empty():
		hud.return_path = session.battle_return
		hud.return_button.text = tr("TXT_RETURN")
		hud.boss_mode = data.has("weekly_damage")
		hud.score = data.get("score",-1)
	play_response(Demo.load_response() if data.is_empty() else data)

const ENEMY_LABELS: Dictionary = {"enemy_shield":"TXT_SHIELD_GUARD","enemy_archer":"TXT_ARCHER","enemy_captain":"TXT_CAPTAIN","boss_cross_1":"TXT_LORD_FANG_LA"}

func _art_key(id: int,slot: int) -> String:
	if slot<0:
		if hud.boss_mode or id==9001:
			return "boss_cross_1"
		if hud.return_path.is_empty() or hud.return_path.contains("/campaign/"):
			if id in [1003,1010]:
				return "enemy_captain"
			return "enemy_archer" if id in [1001,1004,1005,1008] else "enemy_shield"
	return "hero_%d" % id

func _texture(key: String) -> Texture2D:
	var folder: String = "enemies" if ENEMY_LABELS.has(key) else "heroes"
	return assets.get_texture(key,"res://assets/art/%s/%s.png" % [folder,key])

func _update_art(key: String) -> void:
	if cutin.visible and key==cutin.key:
		cutin.portrait.texture = _texture(key)
	for slot: int in units:
		if _art_key(director.units[slot].hero,slot)==key:
			units[slot].update_art(_texture(key))

func _name_unit(slot: int) -> void:
	var unit: Unit = units[slot]
	var id: int = director.units[slot].hero
	var art: String = _art_key(id,slot)
	unit.title = tr(ENEMY_LABELS[art]) if ENEMY_LABELS.has(art) else (tr("TXT_FOE") if slot<0 else "")+tr("HERO_%d_NAME" % id)
	unit.nametag.text = unit.title

func _translate() -> void:
	hud.return_button.text = tr("TXT_TOWN") if hud.return_path.is_empty() else tr("TXT_RETURN")
	hud.skip_button.text = tr("UI_SKIP")
	hud.replay_button.text = tr("TXT_REPLAY")
	for slot: int in units:
		_name_unit(slot)
		units[slot].sync(director.units[slot])
	if active in units and not director.done:
		hud.caster = units[active].title
		hud.skill = _skill(director.events[director.index])
		if cutin.visible:
			cutin.title.text = hud.skill
			cutin._layout()
	hud.queue_redraw()

func _skill(event: Dictionary) -> String:
	if CONFIG.data.has(str(event.skill_id)):
		return tr("SKILL_%d" % event.skill_id)
	return {"POISON":tr("TXT_POISON"),"SKIP_STUNNED":tr("TXT_STUN"),"START_BUFF":tr("TXT_INSPIRE")}.get(event.kind,"")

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
		var key: String = _art_key(data.hero,id)
		var model: String = "enemy_soldier" if key.begins_with("enemy_") else key
		unit.setup(id,data,font,_texture(key),model)
		units[id] = unit
		_name_unit(id)
	hud.reset()
	director.advance(0)

func _start(event: Dictionary) -> void:
	active = Director.key(event.actor)
	var cfg: Dictionary = CONFIG.data.get(str(event.skill_id),{})
	hud.ultimate = event.kind == "ULTIMATE"
	hud.caster = units[active].title
	hud.accent = Color(cfg.get("color","#cfacff"))
	hud.skill = _skill(event)
	hud.queue_redraw()
	if event.kind == "SKIP_STUNNED":
		_float(units[active],tr("TXT_STUN"),Color("ffca63"),0)
	if event.kind in ["NORMAL","ULTIMATE"]:
		var id: int = director.units[active].hero
		var key: String = "boss_cross_1" if _art_key(id,active)=="boss_cross_1" else "hero_%d" % id
		cutin.begin(hud.skill,key if hud.ultimate else "",_texture(key) if hud.ultimate else null,active>0)
		if not hud.ultimate:
			_release(event)

func _release(event: Dictionary) -> void:
	vfx.begin(event,units,CONFIG.data.get(str(event.skill_id),{}))
	vfx.sample(director,hud.ultimate)

func _speed(value: float) -> void:
	for unit: Unit in units.values():
		if unit.player:
			unit.player.speed_scale = value

func _apply(effect: Dictionary, instant: bool) -> void:
	if instant:
		return
	var id: int = Director.key(effect.target)
	var unit: Unit = units[id]
	unit.sync(director.units[id])
	match effect.kind:
		"DAMAGE", "CRIT":
			unit.motion("hit")
			unit.flash = 0.14
			var crit: bool = effect.kind == "CRIT"
			var shade: Color = Color("ffa06b") if id > 0 else Color("fff3d2")
			_float(unit,(tr("TXT_CRIT") if crit else "−") + str(effect.amount),Color("dba0ff") if effect.buff == "POISON" else shade,0)
		"HEAL":
			_float(unit,"+" + str(effect.amount),Color("74ffc3"),0)
		"BUFF_APPLY":
			_float(unit,{"POISON":tr("TXT_POISON"),"ATK_UP":tr("TXT_ATK_BOOST"),"STUN":tr("TXT_STUN")}.get(effect.buff,effect.buff),Color("ffda68"),0.39)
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
	cutin.clear()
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
		if director.skipped:
			units[id].settle()
		else:
			units[id].tick(0,false)
	hud.settle()

func _process(delta: float) -> void:
	if not director.done:
		director.advance(delta)
	else:
		for unit: Unit in units.values():
			if unit.fall>=0 and unit.fall<1:
				unit.tick(delta*director.speed,false)

func _step(dt: float) -> void:
	for i: int in range(floats.size()-1,-1,-1):
		var label: Label3D = floats[i]
		label.position.y += dt*0.95
		label.modulate.a = maxf(0,label.modulate.a-dt*1.22)
		if label.modulate.a <= 0:
			label.free()
			floats.remove_at(i)
	for id: int in units:
		units[id].tick(dt,id == active)
	if cutin.visible:
		cutin.sample(director.elapsed/(director.intro if hud.ultimate else 0.83))
		if hud.ultimate and not cutin.visible:
			_release(director.events[director.index])
	if vfx.actor:
		vfx.sample(director,hud.ultimate)
