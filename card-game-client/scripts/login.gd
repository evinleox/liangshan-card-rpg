extends "res://scripts/ui/page.gd"

var account: LineEdit
var password: LineEdit
var address: LineEdit
var mode: CheckButton
var starter: Button
var submit: Button

func build() -> void:
	var title: Label = label(page,"梁 山 聚 义",66,237,595,122,84,Color("ffedbd"))
	title.add_theme_color_override("font_outline_color",Color("14212b"))
	title.add_theme_constant_override("outline_size",12)
	var seal: Panel = panel(page,615,260,42,77,Color("993728"),Color("ffba78"))
	label(seal,"水\n浒",0,0,42,77,22,PAPER)
	label(page,"——    八 百 里 水 泊    ·    英 雄 聚 首    ——",66,366,595,48,20,PAPER)
	var p: Panel = panel(page,748,70,452,580,Color("10191bf5"),GOLD)
	label(p,"登  录",0,18,452,58,34,PAPER)
	mode = CheckButton.new()
	mode.position = Vector2(35,85)
	mode.size = Vector2(382,52)
	mode.add_theme_font_size_override("font_size",20)
	mode.toggled.connect(_mode)
	p.add_child(mode)
	account = _field(p,144,"账号","梁山客")
	password = _field(p,242,"密码","")
	password.secret = true
	address = _field(p,340,"服务器地址","http://127.0.0.1:9000")
	starter = button(p,"新手启程",35,472,180,66,_start_new,false,21)
	submit = button(p,"五将演示",226,472,191,66,_submit,true,21)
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
	mode.text = "连接真实后端" if real else "离线演示"
	for field: LineEdit in [password,address]:
		field.editable = real
		field.modulate.a = 1.0 if real else 0.45
	password.placeholder_text = "输入密码" if real else "离线无需密码"
	starter.visible = not real
	submit.position.x = 35 if real else 226
	submit.size.x = 382 if real else 191
	submit.text = "连 接 服 务 器" if real else "五将演示"

func _start_new() -> void:
	if not busy and not account.text.strip_edges().is_empty():
		net.starter_demo = true
	_submit()

func _submit() -> void:
	start_login(account.text,password.text,address.text,mode.button_pressed)
