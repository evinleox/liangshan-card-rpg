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
var font: Font
const FloatText = preload("res://scripts/battle/battle_float.gd")
var floats: Array[FloatText] = []
@onready var assets: Node = get_node("/root/AssetManager")
var response: Dictionary
var arena_replay: bool = false
var active: int = 0
var strike_pending: bool = false
@onready var audio: Node = get_node("/root/AudioManager")

func _ready() -> void:
	font = preload("res://scripts/ui/ink_theme.gd").body_font()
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
		hud.view_only = data.get("view_only",false)
		hud.replay_id = data.get("replay_id","")
		hud.return_path = "" if hud.view_only else session.battle_return
		hud.boss_mode = data.has("weekly_damage")
		if hud.view_only:
			# ReplayGetResp carries the encounter type in the archive summary.
			var summary: String = data.get("summary","")
			arena_replay = summary.begins_with("演武 · ") or summary.ends_with("|CITY_ARENA") or summary.ends_with("|CITY_TOWER") or summary.contains("演武塔")
			hud.boss_mode = summary.begins_with("跨服讨伐 · ") or summary.ends_with("|CITY_CROSS_BOSS")
		hud.score = data.get("score",-1)
	play_response(Demo.load_response() if data.is_empty() else data)

const ENEMY_LABELS: Dictionary = {"enemy_shield":"TXT_SHIELD_GUARD","enemy_archer":"TXT_ARCHER","enemy_captain":"TXT_CAPTAIN","boss_cross_1":"TXT_LORD_FANG_LA"}

func _art_key(id: int,slot: int) -> String:
	if slot<0:
		if hud.boss_mode or id==9001:
			return "boss_cross_1"
		if not arena_replay and (hud.return_path.is_empty() or hud.return_path.contains("/campaign/")):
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
	unit.bars.caption = unit.title
	unit.bars.queue_redraw()

func _translate() -> void:
	hud.translate()
	for slot: int in units:
		_name_unit(slot)
		units[slot].sync(director.units[slot])
	if active in units and not director.done:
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
		unit.setup(id,data,font,_texture(key),key)
		units[id] = unit
		_name_unit(id)
	hud.reset()
	director.advance(0)

func _start(event: Dictionary) -> void:
	active = Director.key(event.actor)
	hud.ultimate = event.kind == "ULTIMATE"
	hud.skill = _skill(event)
	hud.queue_redraw()
	if event.kind == "SKIP_STUNNED":
		_float(units[active],tr("TXT_STUN"),"status",0)
	if event.kind in ["NORMAL","ULTIMATE"]:
		var id: int = director.units[active].hero
		var key: String = _art_key(id,active)
		cutin.anchor = units[active].bars.position+Vector2(46,-40)
		if hud.ultimate:
			hud.focus_cast(active)
		cutin.begin(hud.skill,key if hud.ultimate else "",_texture(key) if hud.ultimate else null,active>0)
		if not hud.ultimate:
			_release(event)

func _release(event: Dictionary) -> void:
	hud.focus_cast(0)
	strike_pending = true
	_strike_sound()
	vfx.begin(event,units,CONFIG.data.get(str(event.skill_id),{}))
	vfx.sample(director,hud.ultimate)

func _strike_sound() -> void:
	if strike_pending and director.elapsed>=director.strike:
		strike_pending = false
		audio.play_sfx("sfx_slash",0.05)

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
	var side: HUD.Wing = hud.allies if id>0 else hud.enemies
	side.sync(director.units,id>0,false)
	if id in hud.cards:
		hud.cards[id].sync(director.units[id])
	match effect.kind:
		"DAMAGE", "CRIT":
			unit.motion("hit")
			unit.flash = 0.14
			var crit: bool = effect.kind == "CRIT"
			audio.play_sfx("sfx_crit" if crit or hud.ultimate else "sfx_hit",0.06)
			var kind: String = "ultimate" if hud.ultimate else "normal"
			if effect.get("buff","")=="POISON" or director.events[director.index].kind=="POISON":
				kind = "poison"
			_float(unit,(tr("TXT_CRIT") if crit else "−")+str(effect.amount),kind,0)
		"SHIELD":
			audio.play_sfx("sfx_buff")
			_float(unit,"+"+str(effect.amount),"shield",0.32)
		"HEAL":
			audio.play_sfx("sfx_heal")
			_float(unit,"+" + str(effect.amount),"heal",0)
		"BUFF_APPLY":
			if effect.buff=="ATK_UP":
				audio.play_sfx("sfx_buff")
			_float(unit,{"POISON":tr("TXT_POISON"),"ATK_UP":tr("TXT_ATK_BOOST"),"STUN":tr("TXT_STUN")}.get(effect.buff,effect.buff),"status",0.0)
	hud.queue_redraw()

func _float(unit: Unit,text: String,kind: String,offset: float) -> void:
	var label: FloatText = FloatText.new()
	add_child(label)
	label.z_index = 100
	var at: Vector2 = vfx.camera.unproject_position(unit.global_position+Vector3.UP*(1.0+offset))
	label.setup(font,text,kind,at,-unit.facing)
	floats.append(label)

func _end() -> void:
	strike_pending = false
	active = 0
	hud.focus_cast(0)
	cutin.clear()
	vfx.clear()

func _clear_floats() -> void:
	for label: FloatText in floats:
		label.free()
	floats.clear()

func _finish() -> void:
	_end()
	_clear_floats()
	for id: int in units:
		units[id].sync(director.units[id])
		if director.skipped:
			units[id].bars.sync(director.units[id],true)
			units[id].settle()
		else:
			units[id].tick(0,false)
	hud.settle()

func _process(delta: float) -> void:
	if not director.done:
		director.advance(delta)
		for unit: Unit in units.values():
			unit.project()
		if active in units:
			_place_cast()
	else:
		for unit: Unit in units.values():
			if unit.fall>=0 and unit.fall<1:
				unit.tick(delta*director.speed,false)

func _step(dt: float) -> void:
	for i: int in range(floats.size()-1,-1,-1):
		var label: FloatText = floats[i]
		if label.tick(dt):
			label.free()
			floats.remove_at(i)
	for id: int in units:
		units[id].tick(dt,id == active)
	hud.tick(dt)
	if cutin.visible:
		if hud.ultimate:
			cutin.sample(director.elapsed/director.intro)
		if hud.ultimate and not cutin.visible:
			_release(director.events[director.index])
	_strike_sound()
	if vfx.actor:
		vfx.sample(director,hud.ultimate)

# The lower viewing angle can bring the attacker's plate over the target's.
# Resolve in screen space after projection, without changing the attack path.
func _place_cast() -> void:
	var actor: Unit = units[active]
	var plate: Control = actor.bars
	var small: bool = cutin.visible and not hud.ultimate
	var ceiling: float = plate.position.y-46
	for other: Unit in units.values():
		if actor==other or not other.bars.visible:
			continue
		var diff: Vector2 = plate.position-other.bars.position
		if director.dash>0 and absf(diff.x)<92 and absf(diff.y)<40:
			plate.position.y = other.bars.position.y-42
		if small and absf(diff.x)<46+cutin.strip.size.x/2 and diff.y<110:
			ceiling = minf(ceiling,other.bars.position.y-60)
	if small:
		cutin.anchor = Vector2(plate.position.x+46,maxf(143,minf(ceiling,plate.position.y-46)))
		cutin.sample(director.elapsed/0.83)
