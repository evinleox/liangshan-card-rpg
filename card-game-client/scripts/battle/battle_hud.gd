extends Control

signal replay()
const Director = preload("res://scripts/battle/battle_director.gd")
var director: Director
var font: Font
var sound_button: Button
var speed_button: Button
var skip_button: Button
var return_path: String = ""
var boss_mode: bool = false
var score: int = -1
const PB = preload("res://scripts/net/pb_messages.gd")
const Gate = preload("res://scripts/lobby/feature_gate.gd")
var replay_id: String = ""
var view_only: bool = false
var share_seq: int
var shared: bool = false
var share: Button
var exit_replay: Button
var replay_tag: Label
var replay_button: Button
var return_button: Button
var skill: String = ""
var focused: int = 0
var ultimate: bool = false
var gold: Color = Color("ffdb92")
const Meter = preload("res://scripts/battle/battle_meter.gd")

class Wing:
	var hp: int
	var maximum: int
	var alive: int
	var count: int
	var ratio: float
	var trail: float
	var previous: float
	var age: float

	func sync(units: Dictionary,ally: bool,instant: bool) -> void:
		hp = 0
		maximum = 0
		count = 0
		alive = 0
		for slot: int in units:
			if (slot>0)!=ally:
				continue
			var unit: Dictionary = units[slot]
			count += 1
			maximum += unit.max_hp
			hp += unit.hp
			alive += int(not unit.dead and unit.hp>0)
		var next: float = clampf(float(hp)/maxi(1,maximum),0,1)
		if instant or next>ratio:
			trail = next
		elif next<ratio:
			previous = trail
			age = 0
		ratio = next

	func tick(dt: float) -> bool:
		if trail<=ratio:
			return false
		age += dt
		trail = lerpf(previous,ratio,smoothstep(Meter.DELAY,Meter.DELAY+Meter.SHRINK,age))
		return true

var allies: Wing = Wing.new()
var enemies: Wing = Wing.new()

const Art = preload("res://scripts/battle/battle_art.gd")
const Card = preload("res://scripts/battle/battle_card.gd")
const Loot = preload("res://scripts/ui/asset_icon.gd")
const Data = preload("res://scripts/hero_data.gd")
var assets: Node
var banner: AtlasTexture
var brush: TextureRect
var outcome: Label
var gold_title: ShaderMaterial = ShaderMaterial.new()
var wash: ShaderMaterial = ShaderMaterial.new()
var cards: Dictionary[int,Card] = {}
var shares: Dictionary[int,float] = {}
var grid: GridContainer
var loot: ScrollContainer
var brush_font: Font

func setup(playback: Director,face: Font) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	theme = get_node("/root/UIManager").shared
	sound_button = preload("res://scripts/ui/sound_toggle.gd").mount(self,Vector2(22,24))
	director = playback
	font = face
	brush_font = preload("res://scripts/ui/ink_theme.gd").brush_font()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_button = _button("1×",74)
	skip_button = _button(tr("BATTLE_SKIP"),74)
	replay_button = _button(tr("TXT_REPLAY"),180)
	return_button = _button(tr("BATTLE_NEXT"),180)
	share = _button(tr("F21_SHARE"),218)
	share.add_theme_font_override("font",brush_font)
	share.pressed.connect(_share)
	exit_replay = _button(tr("F21_EXIT"),160)
	exit_replay.pressed.connect(_return_to_lobby)
	replay_tag = Label.new()
	replay_tag.position = Vector2(32,19)
	replay_tag.size = Vector2(200,48)
	replay_tag.add_theme_font_override("font",brush_font)
	replay_tag.add_theme_font_size_override("font_size",26)
	replay_tag.add_theme_color_override("font_color",gold)
	replay_tag.add_theme_constant_override("outline_size",5)
	add_child(replay_tag)
	get_node("/root/NetClient").response.connect(_shared)
	speed_button.pressed.connect(_toggle)
	skip_button.pressed.connect(director.skip)
	replay_button.pressed.connect(replay.emit)
	return_button.pressed.connect(_return_to_lobby)
	brush = TextureRect.new()
	brush.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	brush.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.shader = preload("res://scripts/shaders/battle_result.gdshader")
	brush.material = wash
	add_child(brush)
	outcome = Label.new()
	outcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outcome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outcome.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var bold: FontVariation = FontVariation.new()
	bold.base_font = brush_font
	bold.variation_embolden = 0.75
	outcome.add_theme_font_override("font",bold)
	outcome.add_theme_color_override("font_outline_color",Color("180e0a"))
	outcome.add_theme_constant_override("outline_size",9)
	outcome.add_theme_constant_override("shadow_offset_y",4)
	outcome.add_theme_constant_override("shadow_outline_size",10)
	outcome.add_theme_color_override("font_shadow_color",Color("6b1c09"))
	gold_title.shader = preload("res://scripts/shaders/gold_calligraphy.gdshader")
	gold_title.set_shader_parameter("auto_sweep",true)
	add_child(outcome)
	assets = get_node("/root/AssetManager")
	assets.asset_updated.connect(_art)
	for key: String in ["battle_round_banner","battle_ctrl_btn","cutin_banner_bg"]:
		_art(key)
	loot = ScrollContainer.new()
	add_child(loot)
	loot.size = Vector2(314,240)
	grid = GridContainer.new()
	grid.columns = 4
	loot.add_child(grid)
	resized.connect(_layout)
	_layout()
	reset()

func _art(key: String) -> void:
	match key:
		"battle_round_banner": banner = Art.frame(assets,key)
		"cutin_banner_bg": brush.texture = Art.frame(assets,key)
		"battle_ctrl_btn":
			var button_art: AtlasTexture = Art.frame(assets,key)
			for mode: String in ["normal","pressed","hover","disabled","focus"]:
				var style: StyleBoxTexture = StyleBoxTexture.new()
				style.texture = button_art
				style.modulate_color = Color("c3ac8d") if mode=="pressed" else Color.WHITE
				style.set_content_margin_all(0)
				for button: Button in [speed_button,skip_button,sound_button]:
					button.alignment = HORIZONTAL_ALIGNMENT_CENTER
					button.clip_text = true
					button.add_theme_stylebox_override(mode,style)
	queue_redraw()

func _button(caption: String,width: int) -> Button:
	var b: Button = Button.new()
	b.text = caption
	b.size = Vector2(width,74 if width==74 else 56)
	b.add_theme_font_override("font",font)
	b.add_theme_font_size_override("font_size",20)
	if width==74:
		b.add_theme_color_override("font_color",gold)
		b.add_theme_color_override("font_hover_color",Color.WHITE)
		b.focus_mode = Control.FOCUS_NONE
	else:
		b.theme_type_variation = "GoldButton"
	add_child(b)
	return b

func _share() -> void:
	if view_only or replay_id.is_empty() or share_seq or shared:
		return
	if not Gate.allow(get_node("/root/GameState").modules,"chat",get_node("/root/UIManager")):
		return
	share_seq = get_node("/root/NetClient").request(PB.CmdID.CMD_CHAT_SEND_REQ,{"replay_id":replay_id,"content":tr("F21_REPLAY")})
	share.disabled = share_seq!=0
	if not share_seq:
		share.text = tr("TXT_NOT_CONNECTED")

func _shared(cmd: int,seq: int,data: Dictionary) -> void:
	if cmd!=PB.CmdID.CMD_CHAT_SEND_RESP or seq!=share_seq:
		return
	share_seq = 0
	shared = data.code==0
	share.disabled = shared
	share.text = tr("F21_SHARED" if shared else ("F21_WAIT" if data.code==PB.ErrorCode.ERR_CHAT_COOLDOWN else "F21_SHARE"))
	if data.code==PB.ErrorCode.ERR_REPLAY_NOT_FOUND:
		share.text = tr("F21_EXPIRED")
		share.disabled = true
	share.add_theme_font_size_override("font_size",14 if share.text.length()>18 else 19)

func _return_to_lobby() -> void:
	var logged_in: bool = not get_node("/root/GameState").player.is_empty()
	if logged_in and not return_path.is_empty():
		get_tree().change_scene_to_file(return_path)
		return
	get_tree().change_scene_to_file("res://scenes/lobby/lobby_scene.tscn" if logged_in else "res://scenes/login/login_scene.tscn")

func _layout() -> void:
	sound_button.size = Vector2(74,74)
	sound_button.position = Vector2(size.x-262,14)
	speed_button.position = Vector2(size.x-178,14)
	skip_button.position = Vector2(size.x-94,14)
	exit_replay.position = Vector2(24,77)
	share.position = size/2+Vector2(-109,199)
	replay_button.position = size/2+Vector2(-320 if share.visible else -198,199)
	return_button.position = size/2+Vector2(140 if share.visible else 18,199)
	brush.size = Vector2(size.x,197)
	brush.position = Vector2(0,size.y/2-327)
	outcome.position = size/2-outcome.size/2-Vector2(0,229)
	loot.position = size/2+Vector2(267-mini(4,grid.get_child_count())*36.5,-91)
	_place_cards()
	queue_redraw()

func _place_cards() -> void:
	var x: float = size.x/2-52*cards.size()+6
	for card: Card in cards.values():
		card.position = Vector2(x,size.y-104-card.lift)
		x += 104

func focus_cast(slot: int) -> void:
	if focused==slot:
		return
	focused = slot
	for id: int in cards:
		cards[id].modulate.a = 1.0 if slot==0 or slot==id else 0.38
		if slot==id:
			cards[id].flash = 0.55
			cards[id].tick(0)
	queue_redraw()

func tick(dt: float) -> void:
	var changed: bool = allies.tick(dt)
	if enemies.tick(dt) or changed:
		queue_redraw()
	for card: Card in cards.values():
		card.tick(dt)
	_place_cards()

func _toggle() -> void:
	director.speed = 2.0 if director.speed==1.0 else 1.0
	speed_button.text = "2×" if director.speed==2 else "1×"

func _result_title() -> void:
	var victory: bool = director.result.won or boss_mode
	var caption: String = tr("TXT_BOSS_RESULTS") if boss_mode else tr("UI_VICTORY" if victory else "UI_DEFEAT")
	if director.result.timeout and not boss_mode:
		caption += tr("TXT_TIMEOUT")
	if view_only:
		caption = tr("F21_END")
	outcome.text = caption
	var width: float = brush_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,74).x
	var px: int = mini(74,floori(74*730/maxf(width,1)))
	outcome.add_theme_font_size_override("font_size",px)
	outcome.size = Vector2(minf(width,730)+42,px*1.7)
	gold_title.set_shader_parameter("extent",outcome.size)
	outcome.material = gold_title if victory else null
	outcome.add_theme_color_override("font_color",Color.WHITE if victory else Color("cbe6ec"))
	outcome.add_theme_color_override("font_shadow_color",Color("6b1c09" if victory else "143248"))
	wash.set_shader_parameter("victory",victory)
	_layout()

func translate() -> void:
	if outcome.visible:
		_result_title()
	replay_tag.text = tr("F21_REPLAY")
	exit_replay.text = tr("F21_EXIT")
	share.text = tr("F21_SHARED" if shared else "F21_SHARE")
	return_button.text = tr("F21_RETURN" if view_only else "BATTLE_NEXT")
	skip_button.text = tr("BATTLE_SKIP")
	skip_button.add_theme_font_size_override("font_size",13 if skip_button.text.length()>3 else 19)
	replay_button.text = tr("TXT_REPLAY")
	queue_redraw()

func reset() -> void:
	allies.sync(director.units,true,true)
	enemies.sync(director.units,false,true)
	for card: Card in cards.values():
		card.free()
	cards.clear()
	shares.clear()
	for item: Node in grid.get_children():
		item.free()
	for slot: int in range(1,6):
		if slot in director.units:
			var card: Card = Card.new()
			add_child(card)
			card.setup(director.units[slot],font)
			cards[slot] = card
	speed_button.text = "1×"
	speed_button.show()
	skip_button.show()
	share.hide()
	replay_tag.visible = view_only
	exit_replay.visible = view_only
	replay_button.hide()
	return_button.hide()
	loot.hide()
	brush.hide()
	outcome.hide()
	skill = ""
	translate()
	_place_cards()

func _reward(r: Dictionary) -> void:
	var frame: Panel = Panel.new()
	frame.theme_type_variation = "SlotFrame"
	frame.custom_minimum_size = Vector2(69,72)
	grid.add_child(frame)
	var icon: Loot = Loot.new()
	icon.position = Vector2(11,5)
	icon.size = Vector2(48,48)
	frame.add_child(icon)
	var id: int = r.get("id",0)
	var key: String = "%s_%d" % [r.kind,id]
	var folder: String = "items"
	var spec: Dictionary = {}
	if r.kind in ["gold","diamond","pass_token","arena_coin","boss_coin"]:
		key = "icon_"+str(r.kind)
		folder = "ui"
	elif r.kind=="hero":
		key = "avatar_%d" % id
		folder = "avatars"
	elif r.kind in ["equip","fragment"]:
		spec = Data.find(Data.EQUIPS.data,id,"id" if r.kind=="equip" else "fragment_id")
		if spec.is_empty() and r.kind=="fragment":
			var hero: Dictionary = Data.find(Data.HEROES.data,id,"fragment_id")
			if hero:
				key = "avatar_%d" % hero.id
				folder = "avatars"
	if spec:
		icon.bind_gear(spec,[])
	else:
		icon.bind(key,"res://assets/art/%s/%s.png" % [folder,key],tr("TXT_ITEM"))
	var count: Label = Label.new()
	count.text = ("◇ " if r.kind=="fragment" else "×")+str(r.count)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.position = Vector2(0,48)
	count.size = Vector2(69,19)
	count.add_theme_font_size_override("font_size",14)
	count.add_theme_color_override("font_color",gold)
	count.add_theme_constant_override("outline_size",4)
	frame.add_child(count)

func settle() -> void:
	get_node("/root/AudioManager").play_sfx("sfx_victory" if director.result.won or boss_mode else "sfx_defeat")
	allies.sync(director.units,true,true)
	enemies.sync(director.units,false,true)
	speed_button.hide()
	skip_button.hide()
	share.visible = not view_only and not replay_id.is_empty()
	exit_replay.hide()
	replay_button.show()
	return_button.show()
	loot.show()
	brush.show()
	outcome.show()
	_result_title()
	var total: int = 0
	for amount: int in director.damage.values():
		total += amount
	for slot: int in cards:
		shares[slot] = float(director.damage[slot])/maxi(total,1)
		cards[slot].sync(director.units[slot],true)
		cards[slot].hide()
	for reward: Dictionary in director.result.rewards:
		_reward(reward)
	_layout()

# Draw in local coordinates from the outer tip toward the center plaque.
func _band(length: float,inset: float,top: Color,bottom: Color) -> void:
	if length<=0:
		return
	var y: float = 12-inset
	var x: float = inset*1.7
	var end: float = x+length
	draw_polygon(PackedVector2Array([Vector2(x,-y),Vector2(end,-y),
		Vector2(end+y*1.25,y),Vector2(x+y*1.25,y)]),
		PackedColorArray([top,top,bottom,bottom]))

func _wing(side: Wing,ally: bool) -> void:
	var sign_x: float = 1 if ally else -1
	var span: float = minf(343,size.x*0.5-435)
	var tip: float = size.x*0.5-sign_x*(span+161)
	var boss: bool = not ally and (boss_mode or (-1 in director.units and director.units[-1].hero==9001))
	var title: String = tr("BATTLE_LIANGSHAN" if ally else ("BATTLE_FANG" if boss else "BATTLE_ARMY"))
	var value: String = "%d%%" % ceili(side.ratio*100) if boss else "%d/%d" % [side.alive,side.count]
	var light: Color = Color("83ffdc" if ally else "ff9e78")
	Art.text(self,brush_font,title,Vector2(tip+sign_x*(span-82)/2,32),24,gold,minf(145,span-92))
	Art.text(self,font,value,Vector2(tip+sign_x*(span-41),32),20,light,84)
	draw_set_transform(Vector2(tip,61),0,Vector2(sign_x,1))
	_band(span,0,Color("ffe2a1"),Color("754018"))
	_band(span-3,1.3,Color("663e20"),Color("f7cc76"))
	_band(span-6,2.6,Color("0a1119"),Color("262222"))
	_band((span-9)*side.trail,4,Color.WHITE,Color("e1d8ca"))
	_band((span-9)*side.ratio,4,Color("32e6ae" if ally else "fa6144"),Color("005644" if ally else "800f1c"))
	if side.ratio>0:
		draw_line(Vector2(7, -8),Vector2(7+(span-9)*side.ratio,-8),light,1.5,true)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if not director or not director.result or focused!=0:
		return
	var c: Vector2 = size/2
	if not director.done:
		_wing(allies,true)
		_wing(enemies,false)
		draw_texture_rect(banner,Rect2(c.x-171,0,342,102),false)
		Art.text(self,brush_font,tr("BATTLE_ROUND") % director.current_round,Vector2(c.x,50),27,gold,196)
		return
	var result: Dictionary = director.result
	var victory: bool = result.won or boss_mode
	var tone: Color = gold if victory else Color("b6d5ec")
	draw_rect(Rect2(Vector2.ZERO,size),Color("060e14d9"))
	draw_style_box(theme.get_stylebox("panel","Panel"),Rect2(c-Vector2(485,186),Vector2(970,475)))
	var summary: String = tr("TXT_TOTAL_DAMAGE_D") % result.damage
	if score>=0:
		summary += "     "+tr("TXT_ARENA_POINTS_D") % score
	Art.text(self,font,summary,c+Vector2(-245,-142),22,gold,345)
	Art.text(self,font,tr("BATTLE_SHARE"),c+Vector2(-12,-142),16,tone,110)
	Art.text(self,font,tr("TXT_BATTLE_REWARDS"),c+Vector2(267,-142),23,gold,285)
	draw_line(c+Vector2(72,-155),c+Vector2(72,156),Color("c498515e"),1)
	draw_line(c+Vector2(-435,-115),c+Vector2(435,-115),Color("c498515e"),1)
	if result.rewards.is_empty():
		Art.text(self,font,tr("TXT_NO_REWARDS"),c+Vector2(267,10),19,Color("d6c8ad"),275)
	var y: float = -82
	for slot: int in cards:
		var card: Card = cards[slot]
		draw_texture_rect(card.frame,Rect2(c+Vector2(-432,y-23),Vector2(46,46)),false)
		draw_texture_rect_region(card.portrait,Rect2(c+Vector2(-428,y-19),Vector2(38,38)),card.face)
		Art.text(self,font,tr("HERO_%d_NAME" % card.hero),c+Vector2(-324,y),18,Color("fff3d5"),105)
		draw_rect(Rect2(c+Vector2(-261,y+6),Vector2(282,7)),Color("080e11"))
		draw_rect(Rect2(c+Vector2(-261,y+6),Vector2(282*shares[slot],7)),tone)
		Art.text(self,font,str(director.damage[slot]),c+Vector2(-217,y-9),17,Color.WHITE,95)
		Art.text(self,font,"%.1f%%" % (100*shares[slot]),c+Vector2(-13,y-9),17,tone,80)
		y += 54
