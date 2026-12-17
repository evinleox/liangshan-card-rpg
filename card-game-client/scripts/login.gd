extends "res://scripts/ui/jade_page.gd"

const Atmosphere = preload("res://scripts/ui/atmosphere.gd")
const LOCAL: String = "http://127.0.0.1:9000"
var username: String = "梁山客"
var credential: String = ""
var endpoint: String = LOCAL
var online: bool = false
var account: LineEdit
var password: LineEdit
var address: LineEdit
var starter: Button
var submit: Button
var logo: Icon
var realm: Button
var custom: Control

var lamp: Panel
var glow: TextureRect
var reveal: Button
var bounce: Tween
var backdrop: Ink

func _background() -> Control:
	backdrop = super() as Ink
	return backdrop

func _ready() -> void:
	super()
	backdrop.resized.connect(_pivot.bind(backdrop))
	_pivot(backdrop)
	var drift: Tween = backdrop.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	drift.tween_property(backdrop,"scale",Vector2.ONE*1.05,13.0)
	drift.tween_property(backdrop,"scale",Vector2.ONE,13.0)
	var veil: ColorRect = ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade: ShaderMaterial = ShaderMaterial.new()
	fade.shader = preload("res://scripts/shaders/login_ink.gdshader")
	veil.material = fade
	add_child(veil)
	move_child(veil,1)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _pivot(bg: Control) -> void:
	bg.pivot_offset = bg.size*0.5

func build() -> void:
	clear_page()
	Atmosphere.motes(page,page.size)
	logo = icon(page,"logo_title","ui","",234,-27,812,457)
	logo.name = "Calligraphy"
	logo.tooltip_text = tr("APP_TITLE")
	var shine: Icon = icon(page,"logo_title","ui","",234,-27,812,457)
	var add: CanvasItemMaterial = CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	shine.material = add
	shine.modulate.a = 0.08
	pulse(shine,0.03,0.21,2.4)
	preload("res://scripts/ui/sound_toggle.gd").mount(page,Vector2(31,18))
	framed(button(page,tr("CHANGE_ACCOUNT"),946,18,146,50,_account))
	language_picker(1107,18)
	framed(selector)
	realm = button(page,"",405,462,470,56,_servers)
	framed(realm,false,24)
	lamp = panel(realm,30,21,14,14)
	lamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pulse(lamp,0.57,1,1.1)
	label(realm,tr("F16_SWITCH")+" ▸",363,0,97,56,17,PAPER)
	_realm_caption()
	glow = haze(page,Rect2(397,513,486,166),Color("ff9623cd"))
	pulse(glow,0.4,1,1.25)
	submit = button(page,"",457,550,366,88,_submit,true,34,true)
	submit.pivot_offset = submit.size/2
	submit.button_down.connect(_press)
	submit.button_up.connect(_release)
	var title: Label = label(submit,tr("ENTER_WORLD"),0,0,366,86,42)
	title.add_theme_font_override("font",preload("res://scripts/ui/ink_theme.gd").brush_font())
	title.add_theme_constant_override("outline_size",5)
	title.add_theme_color_override("font_outline_color",Color("421108"))
	var gold: ShaderMaterial = ShaderMaterial.new()
	gold.shader = preload("res://scripts/shaders/gold_calligraphy.gdshader")
	gold.set_shader_parameter("auto_sweep",true)
	gold.set_shader_parameter("extent",title.size)
	title.material = gold
	label(page,"v1.0.0  ·  "+tr("F16_BRAND")+"  ·  MIT Open Source",360,677,560,28,14,Color("e5d9c198"))

func _press() -> void:
	if bounce:
		bounce.kill()
	submit.scale = Vector2.ONE*0.94

func _release() -> void:
	bounce = submit.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	bounce.tween_property(submit,"scale",Vector2.ONE,0.32)

func _realm_caption() -> void:
	realm.text = tr("REALM_TWO") if online else tr("REALM_ONE")
	realm.add_theme_font_size_override("font_size",_fit(realm.text,246,21))
	var tint: Color = Color("ffba4f") if online else Color("49eab4")
	var pearl: StyleBoxFlat = box(tint,PAPER)
	pearl.set_corner_radius_all(7)
	pearl.shadow_size = 10
	pearl.shadow_color = Color(tint,0.68)
	lamp.add_theme_stylebox_override("panel",pearl)

func _field(parent: Control,y: int,value: String) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.text = value
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.max_length = 256
	field.add_theme_font_size_override("font_size",20)
	var border: StyleBoxFlat = box(JADE,Color("507770"))
	border.content_margin_left = 14
	border.content_margin_right = 14
	field.add_theme_stylebox_override("normal",border)
	field.position = Vector2(42,y)
	field.size = Vector2(476,52)
	parent.add_child(field)
	return field

func _servers() -> void:
	var p: Panel = dialog("",720,310)
	label(p,tr("REALM_LIST"),90,11,540,51,24,PAPER)
	for i: int in 2:
		var card: Button = button(p,"",36+i*333,83,315,119,_select_realm.bind(i==1))
		framed(card,online==(i==1),12)
		label(card,tr("REALM_ONE" if i==0 else "REALM_TWO"),9,11,297,42,22,PAPER)
		_badge(card,tr("F16_RECOMMEND" if i==0 else "F16_LOCAL"),28,Color("90382a" if i==0 else "92601d"))
		_badge(card,tr("REALM_READY" if i==0 else "F16_ONLINE"),165,Color("156051" if i==0 else "285461"))
	var toggle: Button = button(p,tr("REALM_CUSTOM")+"  ▾",122,226,476,50,_expand)
	framed(toggle)
	toggle.toggle_mode = true
	custom = Control.new()
	p.add_child(custom)
	custom.position = Vector2(80,292)
	custom.size = Vector2(560,120)
	address = _field(custom,0,endpoint)
	address.placeholder_text = tr("UI_SERVER_URL")
	button(custom,tr("UI_CONFIRM"),176,60,208,52,_custom_server,true)
	custom.hide()

func _badge(parent: Button,caption: String,x: int,tint: Color) -> void:
	var badge: Label = label(parent,caption,x,65,121,33,16)
	badge.add_theme_stylebox_override("normal",box(tint,Color(tint.lightened(0.25))))

func _expand() -> void:
	custom.visible = not custom.visible
	var window: Panel = custom.get_parent() as Panel
	window.size.y = 437 if custom.visible else 310
	window.set_anchors_and_offsets_preset(Control.PRESET_CENTER,Control.PRESET_MODE_KEEP_SIZE)
	if custom.visible:
		address.grab_focus()

func _custom_server() -> void:
	var value: String = address.text.strip_edges()
	if not (value.begins_with("http://") or value.begins_with("https://")) or value.get_slice("/",2).is_empty():
		notice(_message(2))
		return
	_select_realm(true,value)

func _select_realm(real: bool,url: String = LOCAL) -> void:
	if endpoint!=url:
		credential = ""
	endpoint = url
	online = real
	_realm_caption()
	close_modal()

func _account() -> void:
	var p: Panel = dialog("",560,405)
	label(p,tr("F16_ONLINE" if online else "F16_OFFLINE"),70,12,420,50,24,PAPER)
	label(p,tr("UI_ACCOUNT"),42,69,476,32,17,MUTED,true)
	account = _field(p,104,username)
	label(p,tr("UI_PASSWORD"),42,169,476,32,17,MUTED,true)
	password = _field(p,204,credential if online else "")
	password.secret = true
	password.editable = online
	password.placeholder_text = tr("TXT_ENTER_PASSWORD") if online else tr("TXT_NOT_REQUIRED_OFFLINE")
	password.text_submitted.connect(func(_value: String) -> void: _save_account())
	if online:
		password.size.x = 367
		reveal = button(p,tr("F16_SHOW"),420,204,98,52,_reveal)
		framed(reveal)
	else:
		starter = button(p,tr("TXT_NEW_GAME"),42,296,221,63,_start_new)
	button(p,tr("UI_CONFIRM"),293 if not online else 156,296,225,63,_save_account,true)

func _reveal() -> void:
	password.secret = not password.secret
	reveal.text = tr("F16_SHOW" if password.secret else "F16_HIDE")

func _save_account() -> void:
	if account.text.strip_edges().is_empty():
		notice(tr("TXT_ENTER_ACCOUNT"))
		return
	if online and password.text.is_empty():
		notice(tr("TXT_ENTER_PASSWORD"))
		return
	username = account.text.strip_edges()
	credential = password.text
	close_modal()

func _start_new() -> void:
	if busy:
		return
	_save_account()
	if not is_instance_valid(modal):
		net.starter_demo = true
		_submit()

func _submit() -> void:
	if online and credential.is_empty():
		_account()
		return
	start_login(username,credential,endpoint,online)
