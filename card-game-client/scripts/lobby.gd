extends "res://scripts/ui/page.gd"

const Town = preload("res://scripts/lobby/town_25d.gd")
const FeatureGate = preload("res://scripts/lobby/feature_gate.gd")
const ENTRIES: Array[String] = ["monthlycard","battlepass","cross_boss","hero","gacha","shop","arena","campaign"]
var shortcuts: Dictionary = {}
var alerts: Dictionary = {}
var speaker: Town.Actor
var bubble: Panel
var speech_time: float = 0
var badge_plate: Icon
@onready var town: Town = $Town
var rank_seq: int = 0
var cooldown: float = 0
var rank_blocked: bool = false

func _ready() -> void:
	super._ready()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.gui_input.connect(town.handle_input)
	town.selected.connect(_entry)
	town.spoken.connect(_speak)
	state.changed.connect(_changed)

func build() -> void:
	_dismiss()
	clear_page()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	town.roster(state)
	_profile()
	_wallet()
	shortcuts.clear()
	for i: int in ENTRIES.size():
		_shortcut(ENTRIES[i],i)
	if not rank_seq:
		_poll()

func _edge(node: Control,bottom: bool = false) -> void:
	node.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if bottom else Control.PRESET_TOP_RIGHT,false)
	node.position += Vector2(page.size.x,page.size.y if bottom else 0.0)

func _capsule(x: int,y: int,w: int,h: int) -> Panel:
	var p: Panel = panel(page,x,y,w,h)
	var style: StyleBoxFlat = box(Color("111d1feb"),Color("d8b36dca"))
	style.set_corner_radius_all(h/2)
	style.shadow_size = 5
	style.shadow_color = Color("150d0870")
	p.add_theme_stylebox_override("panel",style)
	return p

func _profile() -> void:
	var profile: Panel = _capsule(20,17,272,80)
	var id: int = state.lead_hero()
	var avatar: Icon = icon(profile,"hero_%d" % id,"heroes","",0,0,80,80)
	avatar.stretch_mode = TextureRect.STRETCH_SCALE
	var mask: ShaderMaterial = ShaderMaterial.new()
	mask.shader = preload("res://scripts/shaders/avatar.gdshader")
	avatar.material = mask
	label(profile,state.player.nickname,89,3,158,35,21,PAPER,true)
	label(profile,tr("UI_POWER")+"  "+str(state.power()),89,37,162,30,17,GOLD,true)
	badge_plate = icon(page,"title_plaque_gold","ui","",47,57,224,98)
	badge_plate.stretch_mode = TextureRect.STRETCH_SCALE
	badge_label = label(page,state.badge(),80,90,158,30,16,PAPER)
	_update_badge()

func _update_badge() -> void:
	super._update_badge()
	if is_instance_valid(badge_plate):
		badge_plate.visible = state.badge()!=tr("TXT_NO_TITLE")
		badge_label.visible = badge_plate.visible

func _wallet() -> void:
	_edge(preload("res://scripts/ui/sound_toggle.gd").mount(page,Vector2(-610,17)))
	for i: int in 2:
		var key: String = ["gold","diamond"][i]
		var p: Panel = _capsule(-508+i*150,21,140,42)
		_edge(p)
		icon(p,"icon_"+key,"ui","",-1,-6,52,52)
		label(p,str(state.player[key]),46,0,85,42,18,PAPER)
	language_picker(-207,17)
	selector.size.x = 132
	_edge(selector)
	var settings: Button = button(page,"☰",-66,17,50,50,_settings,false,23)
	settings.tooltip_text = tr("CITY_SETTINGS")
	_edge(settings)

func _settings() -> void:
	var p: Panel = dialog(tr("CITY_SETTINGS"),480,512)
	button(p,tr("TXT_RANKS"),52,79,376,60,_magnify)
	button(p,tr("TXT_WATCH"),52,154,376,60,go.bind("res://scenes/battle/battle_25d.tscn"))
	button(p,tr("TXT_LOG_OUT"),52,391,376,60,leave,true,18,true)

	var audio: Audio = get_node("/root/AudioManager")
	for i: int in 2:
		var y: int = 229+i*76
		var music: bool = i==0
		var control: Button = button(p,"",52,y,134,52,_mute.bind(music))
		_sound_label(control,music)
		control.pressed.connect(_sound_label.bind(control,music))
		var slider: HSlider = HSlider.new()
		slider.position = Vector2(205,y)
		slider.size = Vector2(217,52)
		slider.value = (audio.bgm_volume if music else audio.sfx_volume)*100
		p.add_child(slider)
		slider.value_changed.connect(_volume.bind(music))

const Audio = preload("res://scripts/autoload/audio_manager.gd")

func _sound_label(control: Button,music: bool) -> void:
	var audio: Audio = get_node("/root/AudioManager")
	var muted: bool = audio.bgm_muted if music else audio.sfx_muted
	control.text = tr("AUDIO_BGM" if music else "AUDIO_SFX")+" · "+tr("AUDIO_OFF" if muted else "AUDIO_ENABLED")
	control.add_theme_font_size_override("font_size",_fit(control.text,108,17))

func _mute(music: bool) -> void:
	var audio: Audio = get_node("/root/AudioManager")
	audio.configure(not audio.bgm_muted if music else audio.bgm_muted,audio.sfx_muted if music else not audio.sfx_muted,audio.bgm_volume,audio.sfx_volume)

func _volume(value: float,music: bool) -> void:
	var audio: Audio = get_node("/root/AudioManager")
	audio.configure(audio.bgm_muted,audio.sfx_muted,value/100 if music else audio.bgm_volume,audio.sfx_volume if music else value/100)

func _shortcut(key: String,i: int) -> void:
	var large: bool = key=="campaign"
	var side: int = 122 if large else 77
	var bottom: bool = i>=3
	var x: int = -284+i*90 if not bottom else -521+(i-3)*94
	var y: int = 79 if not bottom else (-157 if large else -109)
	var b: Button = button(page,"",x,y,side,side+25,_entry.bind(key))
	b.name = "Shortcut_"+key
	b.tooltip_text = tr("CITY_"+key.to_upper())
	b.flat = true
	for style: String in ["normal","pressed","hover","focus","hover_pressed"]:
		b.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	b.pivot_offset = Vector2.ONE*side/2
	_edge(b,bottom)
	var art: Icon = icon(b,"icon_mod_"+key.replace("_",""),"ui","",-side*0.1,-side*0.19,side*1.2,side*1.22)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var caption: Label = label(b,b.tooltip_text,-7,side-6,side+14,30,23 if large else 17,Color("ffe29e"))
	caption.add_theme_constant_override("outline_size",6)
	caption.add_theme_color_override("font_outline_color",Color("1c1109"))
	var dot: Panel = panel(b,side-17,0,13,13,Color("d42f1e"),PAPER)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.name = "Alert"
	dot.visible = alerts.get(key,false)
	b.modulate = Color.WHITE if FeatureGate.enabled(state.modules,key) else Color("878787")
	b.button_down.connect(func() -> void: b.scale = Vector2.ONE*0.93)
	b.button_up.connect(func() -> void: b.scale = Vector2.ONE)
	shortcuts[key] = b

func set_alert(key: String,visible_dot: bool) -> void:
	alerts[key] = visible_dot
	if shortcuts.has(key):
		shortcuts[key].get_node("Alert").visible = visible_dot

func _dismiss() -> void:
	if is_instance_valid(speaker):
		speaker.speaking = false
		speaker.portrait.walk(speaker.walking)
	speaker = null
	if is_instance_valid(bubble):
		bubble.queue_free()
	bubble = null

func _speak(actor: Town.Actor) -> void:
	_dismiss()
	speaker = actor
	actor.speaking = true
	actor.portrait.walk(false)
	actor.portrait.trigger()
	speech_time = 5
	bubble = panel(page,0,0,306,130,Color("101e20f6"),GOLD)
	label(bubble,tr("HERO_%d_NAME" % actor.hero_id),12,3,282,30,18,GOLD)
	label(bubble,tr("CITY_LINE_%d" % actor.hero_id),8,33,290,35,17,PAPER)
	button(bubble,tr("CITY_VISIT"),59,72,188,49,_visit,true,16)
	_follow()

func _follow() -> void:
	bubble.position = Vector2(clampf(speaker.position.x-153,12,page.size.x-318),speaker.position.y-150*speaker.scale.y-136)

func _visit() -> void:
	if is_instance_valid(speaker) and FeatureGate.allow(state.modules,"hero",get_node("/root/UIManager")):
		state.selected = speaker.hero_id
		go(HERO)

func _magnify() -> void:
	if not FeatureGate.allow(state.modules,"arena",get_node("/root/UIManager")):
		return
	var p: Panel = dialog(tr("TXT_SERVER_RANKINGS"),700,545)
	var enlarged: TextureRect = TextureRect.new()
	enlarged.position = Vector2(30,65)
	enlarged.texture = town.board.texture
	p.add_child(enlarged)
	button(p,tr("TXT_ENTER_ARENA"),238,454,224,60,_entry.bind("arena"),true,20,true)

func _process(delta: float) -> void:
	if busy or state.player.is_empty():
		return
	if is_instance_valid(speaker):
		speech_time -= delta
		if speech_time<=0:
			_dismiss()
		else:
			_follow()
	cooldown -= delta
	if cooldown<=0:
		_poll()

func _poll() -> void:
	cooldown = 10.0
	if not FeatureGate.enabled(state.modules,"arena") or rank_blocked:
		town.board.refresh([],"ERR_MODULE_DISABLED")
		return
	if net.phase==Network.Phase.ONLINE and not rank_seq:
		rank_seq = net.request(Cmd.CMD_ARENA_RANK_REQ,{"limit":3})
		town.board.refresh(state.arena_top,"TXT_SYNCING" if state.arena_top.is_empty() else "")

func _changed(cmd: int) -> void:
	if not is_inside_tree():
		return
	if cmd in [Cmd.CMD_PLAYER_INFO_RESP,Cmd.CMD_HERO_LIST_RESP,Cmd.CMD_SET_FORMATION_RESP,Cmd.CMD_SYNTHESIZE_HERO_RESP]:
		if not busy and not state.player.is_empty():
			build()
	elif cmd==Cmd.CMD_ARENA_RANK_RESP and FeatureGate.enabled(state.modules,"arena"):
		town.board.refresh(state.arena_top)
	elif cmd==Cmd.CMD_ARENA_CHALLENGE_RESP:
		_poll()

func _response(cmd: int,seq: int,data: Dictionary) -> void:
	if cmd==Cmd.CMD_ARENA_RANK_RESP and seq==rank_seq:
		rank_seq = 0
		if data.code:
			rank_blocked = data.code==PB.ErrorCode.ERR_MODULE_DISABLED
			town.board.refresh([],"ERR_MODULE_DISABLED" if rank_blocked else "TXT_UNAVAILABLE")
		return
	super._response(cmd,seq,data)

func _entry(key: String) -> void:
	if busy or not FeatureGate.allow(state.modules,key,get_node("/root/UIManager")):
		return
	if key=="pass":
		var p: Panel = dialog(tr("NPC_PASS"),520,216)
		button(p,tr("TXT_MONTHLY_CARD"),37,97,211,64,_entry.bind("monthlycard"),true)
		button(p,tr("TXT_BATTLE_PASS"),272,97,211,64,_entry.bind("battlepass"),true)
	elif ENTRIES.has(key):
		var folder: String = key.replace("_","")
		go("res://scenes/modules/%s/%s_panel.tscn" % [folder,folder])
