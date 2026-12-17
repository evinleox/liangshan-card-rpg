extends Control

signal finished

const Host = preload("res://scripts/modules/gameplay.gd")
const Fonts = preload("res://scripts/ui/ink_theme.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
const Chapter = preload("res://assets/configs/story_ch1.json")
const GOLD: Color = Color("ffda8b")
var segment: String
var lines: Array
var index: int = 0
var ended: bool = false
var elapsed: float = 0
var rate: float
var stage: Control
var title: Label
var scroll: Panel
var speaker: Label
var cue: Label
var body: Label
var next: Label
var skip: Button
var portraits: Dictionary[String,TextureRect] = {}
var actors: Dictionary[String,String] = {}
var transitions: Dictionary[String,Tween] = {}
var assets: Node

func play(host: Host,key: String) -> void:
	segment = key
	lines = Chapter.data[key].lines
	assets = get_node("/root/AssetManager")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Conceal the underlying controls while keeping the landscape visible.
	var landscape: TextureRect = TextureRect.new()
	landscape.texture = host.backdrop.texture
	landscape.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	landscape.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(landscape)
	landscape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil: ColorRect = ColorRect.new()
	veil.color = Color("080e19a9")
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = Control.new()
	stage.size = Vector2(1280,720)
	add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	for side: String in ["left","right"]:
		var image: TextureRect = TextureRect.new()
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		image.size = Vector2(660,740)
		image.pivot_offset = image.size*0.5
		image.hide()
		stage.add_child(image)
		portraits[side] = image
	title = host.brush(stage,"",380,21,520,68,30)
	title.add_theme_stylebox_override("normal",host.painted_box("ui_bar_scroll",50,22))
	scroll = Panel.new()
	scroll.add_theme_stylebox_override("panel",host.painted_box("ui_silk_card",25,23,Color(1,1,1,0.94)))
	stage.add_child(scroll)
	speaker = host.brush(scroll,"",0,-30,380,60,28,GOLD)
	speaker.add_theme_stylebox_override("normal",host.painted_box("ui_card_crimson",28,20))
	cue = host.label(scroll,"",0,0,650,36,17,Color("deb980"))
	body = host.label(scroll,"",0,0,1000,144,26,Color("fff3d6"),true)
	body.add_theme_font_override("font",Fonts.body_font())
	body.add_theme_constant_override("line_spacing",5)
	body.add_theme_constant_override("outline_size",3)
	body.add_theme_color_override("font_outline_color",Color("150f09b0"))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	next = host.label(scroll,"",0,0,200,31,16,GOLD)
	host.pulse(next,0.62,1.0,0.8)
	for node: Control in find_children("*","Control",true,false):
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skip = host.button(self,tr("BATTLE_SKIP"),0,0,140,56,finish)
	host.framed(skip)
	skip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skip.position = Vector2(size.x-162,22)
	assets.asset_updated.connect(_updated)
	_present()

func _updated(key: String) -> void:
	for side: String in actors:
		if actors[side]==key:
			_load_actor(side,key)

func _load_actor(side: String,key: String) -> void:
	var folder: String = "heroes" if key.begins_with("hero_") else "enemies"
	var image: TextureRect = portraits[side]
	image.texture = assets.get_texture(key,"res://assets/art/%s/%s.png" % [folder,key])
	image.flip_h = (side=="right")!=(key in Rig.LEFT_FACING)

func _cast(line: Dictionary) -> void:
	for side: String in portraits:
		var image: TextureRect = portraits[side]
		var active: bool = side==line.side
		var start: Vector2 = Vector2(-14 if side=="left" else 634,85)
		if active and actors.get(side,"")!=line.portrait_key:
			actors[side] = line.portrait_key
			_load_actor(side,line.portrait_key)
			image.position = start+Vector2(-118 if side=="left" else 118,0)
			image.modulate.a = 0
			image.show()
		if not image.visible:
			continue
		if transitions.has(side):
			transitions[side].kill()
		var tween: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		transitions[side] = tween
		var tint: Color = Color.WHITE if active else Color("938c89cc")
		tween.tween_property(image,"position",start if active else start+Vector2(0,22),0.29)
		tween.tween_property(image,"scale",Vector2.ONE*(1.06 if active else 0.94),0.29)
		tween.tween_property(image,"modulate",tint,0.24)

func _fit(label: Label,width: float,limit: int) -> void:
	var font: Font = label.get_theme_font("font")
	var span: float = font.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,limit).x
	label.add_theme_font_size_override("font_size",mini(limit,floori(limit*width/maxf(1,span))))

func _present() -> void:
	var line: Dictionary = lines[index]
	var center: bool = line.side=="center"
	_cast(line)
	title.text = tr(Chapter.data[segment].title_key)
	_fit(title,410,30)
	scroll.size = Vector2(950,300) if center else Vector2(1176,209)
	scroll.position = Vector2(165,222) if center else Vector2(52,483)
	speaker.text = tr(line.name_key)
	speaker.position.x = (scroll.size.x-speaker.size.x)/2 if center else (47 if line.side=="left" else 749)
	_fit(speaker,333,28)
	cue.text = tr(line.cue_key) if line.has("cue_key") else ""
	cue.position = Vector2(55 if line.side=="right" else 465,3)
	_fit(cue,648,18)
	body.visible_characters = -1
	body.text = tr(line.text_key)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	body.position = Vector2(54,40)
	body.size = Vector2(scroll.size.x-108,scroll.size.y-80)
	var px: int = 28 if center else 27
	body.add_theme_font_size_override("font_size",px)
	while body.get_line_count()*body.get_line_height()+(body.get_line_count()-1)*5>body.size.y and px>17:
		px -= 1
		body.add_theme_font_size_override("font_size",px)
	next.text = tr("STORY_NEXT")
	next.position = scroll.size-Vector2(224,38)
	skip.text = tr("BATTLE_SKIP")
	rate = 48.0 if TranslationServer.get_locale().begins_with("en") else 23.0
	elapsed = 0
	body.visible_characters = 0
	next.hide()
	set_process(true)

func localize() -> void:
	var complete: bool = not is_processing()
	_present()
	if complete:
		reveal()

func _process(delta: float) -> void:
	elapsed += delta
	body.visible_characters = floori(elapsed*rate)
	if body.visible_characters>=body.get_total_character_count():
		reveal()

func reveal() -> void:
	body.visible_characters = -1
	next.show()
	set_process(false)

func advance() -> void:
	if ended:
		return
	get_node("/root/AudioManager").play_sfx("sfx_click")
	if is_processing():
		reveal()
	elif index+1<lines.size():
		index += 1
		_present()
	else:
		finish()

func _gui_input(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		advance()

func finish() -> void:
	if ended:
		return
	ended = true
	set_process(false)
	hide()
	queue_free()
	finished.emit()
