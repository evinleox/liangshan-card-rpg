extends "res://scripts/ui/page.gd"

var account: LineEdit
var password: LineEdit
var address: LineEdit
var mode: CheckButton
var starter: Button
var submit: Button

func _language_changed() -> void:
	var values: Array[String] = [account.text,password.text,address.text]
	var online: bool = mode.button_pressed
	clear_page()
	build()
	account.text = values[0]
	password.text = values[1]
	address.text = values[2]
	mode.button_pressed = online

func build() -> void:
	language_picker(1107,12)
	var title: Label = label(page,tr("APP_TITLE"),45,237,562,122,84,Color("ffedbd"))
	title.add_theme_color_override("font_outline_color",Color("14212b"))
	title.add_theme_constant_override("outline_size",12)
	title.name = "AppTitle"
	var seal: Panel = panel(page,615,260,42,77,Color("993728"),Color("ffba78"))
	seal.visible = lang.locale!="en_US"
	label(seal,tr("TXT_N"),0,0,42,77,22,PAPER)
	var motto: Label = label(page,tr("TXT_HEROES_GATHER_ON_THE_WATERS_OF_LIANGSHAN"),66,366,595,48,20,PAPER)
	motto.add_theme_color_override("font_outline_color",DARK)
	motto.add_theme_constant_override("outline_size",5)
	var p: Panel = panel(page,748,70,452,580,Color("10191bf5"),GOLD)
	label(p,tr("UI_LOGIN"),0,18,452,58,34,PAPER)
	mode = CheckButton.new()
	mode.alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode.position = Vector2(35,85)
	mode.size = Vector2(382,52)
	mode.add_theme_font_size_override("font_size",20)
	mode.toggled.connect(_mode)
	p.add_child(mode)
	account = _field(p,144,tr("UI_ACCOUNT"),"梁山客")
	password = _field(p,242,tr("UI_PASSWORD"),"")
	password.secret = true
	address = _field(p,340,tr("UI_SERVER_URL"),"http://127.0.0.1:9000")
	starter = button(p,tr("TXT_NEW_GAME"),35,472,180,66,_start_new,false,21)
	submit = button(p,tr("TXT_SQUAD_DEMO"),226,472,191,66,_submit,true,21)
	_mode(false)

func _field(p: Panel,y: int,title: String,value: String) -> LineEdit:
	label(p,title,35,y,380,29,16,MUTED,true)
	var field: LineEdit = LineEdit.new()
	field.text = value
	field.max_length = 256
	field.add_theme_font_size_override("font_size",20)
	field.add_theme_stylebox_override("normal",box(JADE,Color("507770")))
	field.position = Vector2(35,y+33)
	field.size = Vector2(382,51)
	field.text_submitted.connect(func(_value: String) -> void: _submit())
	p.add_child(field)
	return field

func _mode(real: bool) -> void:
	mode.text = tr("UI_ONLINE_SERVER") if real else tr("UI_OFFLINE_DEMO")
	for field: LineEdit in [password,address]:
		field.editable = real
		field.modulate.a = 1.0 if real else 0.45
	password.placeholder_text = tr("TXT_ENTER_PASSWORD") if real else tr("TXT_NOT_REQUIRED_OFFLINE")
	starter.visible = not real
	submit.position.x = 35 if real else 226
	submit.size.x = 382 if real else 191
	submit.text = tr("UI_ONLINE_SERVER") if real else tr("TXT_SQUAD_DEMO")

func _start_new() -> void:
	if not busy and not account.text.strip_edges().is_empty():
		net.starter_demo = true
	_submit()

func _submit() -> void:
	start_login(account.text,password.text,address.text,mode.button_pressed)
