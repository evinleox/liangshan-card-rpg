extends "res://scripts/ui/jade_page.gd"

const Town = preload("res://scripts/lobby/town_25d.gd")
const FeatureGate = preload("res://scripts/lobby/feature_gate.gd")
const ENTRIES: Array[String] = ["monthlycard","battlepass","cross_boss","hero","bag","gacha","shop","arena","quest","mail","campaign","tower"]
const Drawer = preload("res://scripts/lobby/chat_drawer.gd")
const Marquee = preload("res://scripts/ui/marquee_bar.gd")
var chat: Drawer
var marquee: Marquee
var shortcuts: Dictionary = {}
var alerts: Dictionary = {}
const Fonts = preload("res://scripts/ui/ink_theme.gd")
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
	state.changed.connect(_changed)

func build() -> void:
	clear_page()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_profile()
	_wallet()
	shortcuts.clear()
	for i: int in ENTRIES.size():
		_shortcut(ENTRIES[i],i)
	chat = Drawer.new()
	page.add_child(chat)
	chat.setup(self)
	marquee = Marquee.new()
	page.add_child(marquee)
	marquee.setup(self)
	chat.toggled.connect(marquee.shift)
	_alerts()
	if state.modules.get("quest",false):
		net.request(Cmd.CMD_QUEST_LIST_REQ)
	if state.modules.get("mail",false):
		net.request(Cmd.CMD_MAIL_LIST_REQ)
	if state.modules.get("chat",false):
		net.request(Cmd.CMD_CHAT_HISTORY_REQ,{"limit":50})
	if not rank_seq:
		_poll()

func _alerts() -> void:
	set_alert("quest",state.modules.get("quest",false) and state.claimable())
	set_alert("mail",state.modules.get("mail",false) and state.unread>0)

func _edge(node: Control,bottom: bool = false) -> void:
	node.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if bottom else Control.PRESET_TOP_RIGHT,false)
	node.position += Vector2(page.size.x,page.size.y if bottom else 0.0)

func _capsule(x: int,y: int,w: int,h: int) -> Panel:
	var p: Panel = panel(page,x,y,w,h)
	p.add_theme_stylebox_override("panel",painted_box("ui_bar_scroll",35,15))
	return p

func _profile() -> void:
	var profile: Panel = _capsule(20,17,296,80)
	var id: int = state.lead_hero()
	var avatar: Icon = icon(profile,"avatar_%d" % id,"avatars","",12,2,76,76)
	avatar.stretch_mode = TextureRect.STRETCH_SCALE
	var mask: ShaderMaterial = ShaderMaterial.new()
	mask.shader = preload("res://scripts/shaders/avatar.gdshader")
	avatar.material = mask
	label(profile,state.player.nickname,89,3,158,35,23,PAPER,true).add_theme_font_override("font",Fonts.brush_font())
	label(profile,tr("UI_POWER")+"  "+str(state.power()),89,37,162,30,17,GOLD,true).add_theme_font_override("font",Fonts.body_font())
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
		icon(p,"icon_"+key,"ui","",13,-2,46,46)
		label(p,str(state.player[key]),44,0,82,42,17,PAPER).add_theme_font_override("font",Fonts.body_font())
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
	var side: int = 108 if large else 72
	var bottom: bool = i>=3 and key!="tower"
	var x: int = -284+i*90 if not bottom else (-134 if large else -838+(i-3)*94)
	if key=="tower":
		x = -374
	var y: int = 79 if not bottom else -side-34
	var b: Button = button(page,"",x,y,side,side+25,_entry.bind(key))
	b.name = "Shortcut_"+key
	b.tooltip_text = tr("F16_BAG" if key=="bag" else "CITY_"+key.to_upper())
	b.flat = true
	for style: String in ["normal","pressed","hover","focus","hover_pressed"]:
		b.add_theme_stylebox_override(style,StyleBoxEmpty.new())
	b.pivot_offset = Vector2.ONE*side/2
	_edge(b,bottom)
	var art: Icon = preload("res://scripts/lobby/shortcut_icon.gd").new()
	b.add_child(art)
	art.name = "Art"
	art.size = Vector2.ONE*side
	var resource: String = "icon_mod_"+key.replace("_","")
	if key=="bag":
		art.choices[resource] = "res://assets/art/ui/icon_mod_bag.png"
		art.choices["slot_8_necklace"] = "res://assets/art/equips/slot_8_necklace.png"
		art.choices["icon_mod_monthlycard"] = "res://assets/art/ui/icon_mod_monthlycard.png"
	art.bind(resource,"res://assets/art/ui/%s.png" % resource,"")
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var caption: Label = label(b,b.tooltip_text,-10,side,side+20,30,20,Color("ffe29e"))
	caption.name = "Caption"
	caption.add_theme_font_override("font",Fonts.brush_font())
	caption.add_theme_font_size_override("font_size",18 if lang.locale=="en_US" else 20)
	caption.add_theme_constant_override("outline_size",6)
	caption.add_theme_color_override("font_outline_color",Color("1c1109"))
	var dot: Panel = panel(b,side-17,0,13,13,Color("d42f1e"),PAPER)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.name = "Alert"
	var bead: StyleBoxFlat = StyleBoxFlat.new()
	bead.bg_color = Color("ef4933")
	bead.set_corner_radius_all(8)
	bead.set_border_width_all(1)
	bead.border_color = PAPER
	bead.shadow_color = Color("ed491b9a")
	bead.shadow_size = 4
	dot.add_theme_stylebox_override("panel",bead)
	dot.visible = alerts.get(key,false)
	b.modulate = Color.WHITE if FeatureGate.enabled(state.modules,"hero" if key=="bag" else key) else Color("878787")
	b.button_down.connect(func() -> void: b.scale = Vector2.ONE*0.93)
	b.button_up.connect(func() -> void: b.scale = Vector2.ONE)
	shortcuts[key] = b

func set_alert(key: String,visible_dot: bool) -> void:
	alerts[key] = visible_dot
	if shortcuts.has(key):
		shortcuts[key].get_node("Alert").visible = visible_dot

func _magnify() -> void:
	if not FeatureGate.allow(state.modules,"arena",get_node("/root/UIManager")):
		return
	var p: Panel = dialog(tr("TXT_SERVER_RANKINGS"),700,545)
	var enlarged: TextureRect = TextureRect.new()
	enlarged.size = Vector2(640,370)
	enlarged.position = Vector2(30,65)
	enlarged.texture = town.board.texture
	p.add_child(enlarged)
	button(p,tr("TXT_ENTER_ARENA"),238,454,224,60,_entry.bind("arena"),true,20,true)

func _process(delta: float) -> void:
	if busy or state.player.is_empty():
		return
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
	elif cmd in [Cmd.CMD_MAIL_LIST_RESP,Cmd.CMD_MAIL_NOTIFY,Cmd.CMD_QUEST_LIST_RESP]:
		_alerts()
	elif cmd in [Cmd.CMD_CHAT_HISTORY_RESP,Cmd.CMD_CHAT_SEND_RESP,Cmd.CMD_CHAT_NOTIFY] and is_instance_valid(chat):
		chat.refresh()
		marquee.pump()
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
	if busy or not FeatureGate.allow(state.modules,"hero" if key=="bag" else ("arena" if key=="board" else key),get_node("/root/UIManager")):
		return
	if key=="board":
		_magnify()
		return
	if key=="bag":
		state.open_bag = true
		go(HERO)
	elif key=="pass":
		var p: Panel = dialog(tr("NPC_PASS"),520,216)
		button(p,tr("TXT_MONTHLY_CARD"),37,97,211,64,_entry.bind("monthlycard"),true)
		button(p,tr("TXT_BATTLE_PASS"),272,97,211,64,_entry.bind("battlepass"),true)
	elif key=="tower":
		go("res://scenes/modules/tower/tower_scene.tscn")
	elif ENTRIES.has(key):
		var folder: String = key.replace("_","")
		go("res://scenes/modules/%s/%s_panel.tscn" % [folder,folder])
