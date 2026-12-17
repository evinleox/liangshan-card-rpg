extends "res://scripts/ui/page.gd"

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

func build() -> void:
	clear_page()
	Atmosphere.motes(page,page.size)
	logo = icon(page,"logo_title","ui","",234,-27,812,457)
	logo.name = "Calligraphy"
	logo.tooltip_text = tr("APP_TITLE")
	button(page,tr("CHANGE_ACCOUNT"),946,16,146,50,_account)
	language_picker(1107,16)
	realm = button(page,"",427,470,426,57,_servers)
	_realm_caption()
	submit = button(page,tr("ENTER_WORLD"),457,554,366,88,_submit,true,34,true)

func _realm_caption() -> void:
	var title: String = tr("REALM_TWO") if online else tr("REALM_ONE")
	var state_text: String = tr("REALM_LOCAL") if online else tr("REALM_READY")
	realm.text = "%s     [ %s ]    ▾" % [title,state_text]
	realm.add_theme_font_size_override("font_size",_fit(realm.text,380,20))

func _field(parent: Control,y: int,value: String) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.text = value
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.max_length = 256
	field.add_theme_font_size_override("font_size",20)
	field.add_theme_stylebox_override("normal",box(JADE,Color("507770")))
	field.position = Vector2(42,y)
	field.size = Vector2(476,52)
	parent.add_child(field)
	return field

func _servers() -> void:
	var p: Panel = dialog(tr("REALM_LIST"),560,437)
	for i: int in 2:
		var title: String = tr("REALM_ONE") if i==0 else tr("REALM_TWO")
		var info: String = tr("REALM_OFFLINE") if i==0 else tr("REALM_LOCAL")
		button(p,"%s   ( %s )" % [title,info],42,78+i*74,476,62,_select_realm.bind(i==1),online==(i==1))
	var toggle: Button = button(p,"＋  "+tr("REALM_CUSTOM"),42,233,476,50,_expand)
	toggle.toggle_mode = true
	custom = Control.new()
	p.add_child(custom)
	custom.position.y = 298
	custom.size = Vector2(560,120)
	address = _field(custom,0,endpoint)
	address.placeholder_text = tr("UI_SERVER_URL")
	button(custom,tr("UI_CONFIRM"),176,60,208,52,_custom_server,true)
	custom.hide()

func _expand() -> void:
	custom.visible = not custom.visible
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
	var p: Panel = dialog(tr("CHANGE_ACCOUNT"),560,405)
	label(p,tr("UI_ACCOUNT"),42,69,476,32,17,MUTED,true)
	account = _field(p,104,username)
	label(p,tr("UI_PASSWORD"),42,169,476,32,17,MUTED,true)
	password = _field(p,204,credential)
	password.secret = true
	password.editable = online
	password.placeholder_text = tr("TXT_ENTER_PASSWORD") if online else tr("TXT_NOT_REQUIRED_OFFLINE")
	password.text_submitted.connect(func(_value: String) -> void: _save_account())
	if not online:
		starter = button(p,tr("TXT_NEW_GAME"),42,296,221,63,_start_new)
	button(p,tr("UI_CONFIRM"),293 if not online else 156,296,225,63,_save_account,true)

func _save_account() -> void:
	if account.text.strip_edges().is_empty():
		notice(tr("TXT_ENTER_ACCOUNT"))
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
