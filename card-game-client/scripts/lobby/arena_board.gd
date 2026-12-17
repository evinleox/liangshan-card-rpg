extends Panel

const Fonts = preload("res://scripts/ui/ink_theme.gd")
var hint: Label
var texture: Texture2D

var surface: SubViewport = SubViewport.new()
var rows: Array[Array] = []
var heading: Label
var headers: Array[Label] = []
var current: Array = []
var status: String = ""

func _ready() -> void:
	surface.size = Vector2i(640,370)
	surface.disable_3d = true
	surface.gui_disable_input = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface)
	texture = surface.get_texture()
	theme = get_node("/root/UIManager").shared
	get_node("/root/AssetManager").asset_updated.connect(_skin)
	_skin("ui_card_ink")
	heading = _line(self,"",9,26,Color("ffdf94"))
	heading.size = Vector2(164,40)
	heading.add_theme_font_override("font",Fonts.brush_font())
	hint = _line(self,"",46,17,Color("fff2cc"))
	hint.size = Vector2(164,30)
	hint.add_theme_font_override("font",Fonts.body_font())
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var frame: Panel = Panel.new()
	frame.theme = get_node("/root/UIManager").shared
	frame.size = surface.size
	surface.add_child(frame)
	_line(frame,tr("ARENA_BOARD_TITLE"),8,42,Color("ffdc83")).add_theme_font_override("font",Fonts.brush_font())
	get_node("/root/I18n").language_changed.connect(_localize)
	var widths: Array[int] = [78,216,136,170]
	for i: int in range(-1,3):
		var cells: Array[Label] = []
		var x: int = 20
		for col: int in 4:
			var tint: Color = [Color("ffdd80"),Color("d6ebff"),Color("edab78")][i]
			var cell: Label = _line(frame,"",141+i*66,26 if i<0 else 42,Color("9edacf") if i<0 else tint)
			cell.position.x = x
			cell.size.x = widths[col]
			x += widths[col]
			if i>=0 and col==0:
				var medal: StyleBoxTexture = StyleBoxTexture.new()
				medal.texture = get_node("/root/AssetManager").get_texture("slot_frame_gold","res://assets/art/ui/slot_frame_gold.png")
				medal.modulate_color = tint
				cell.add_theme_stylebox_override("normal",medal)
				cell.add_theme_font_override("font",Fonts.brush_font())
				cell.size = Vector2(62,62)
			cells.append(cell)
		if i>=0:
			rows.append(cells)
		else:
			headers = cells
	status = "TXT_SYNCING"
	_localize()

func _skin(key: String) -> void:
	if key!="ui_card_ink":
		return
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = get_node("/root/AssetManager").get_texture(key,"res://assets/art/ui/ui_card_ink.png")
	style.set_texture_margin_all(22)
	style.set_content_margin_all(0)
	add_theme_stylebox_override("panel",style)

func _localize() -> void:
	heading.text = tr("F19_BOARD")
	hint.text = tr("F19_VIEW")
	var width: float = heading.get_theme_font("font").get_string_size(heading.text,HORIZONTAL_ALIGNMENT_LEFT,-1,48).x
	heading.add_theme_font_size_override("font_size",clampi(floori(48*160/maxf(width,1)),14,26))
	for i: int in 4:
		headers[i].text = tr(["TXT_RANK","TXT_HERO_ALT","TXT_SCORE","UI_POWER"][i])
	refresh(current,status,true)

func _line(frame: Panel,caption: String,y: int,px: int,tint: Color) -> Label:
	var line: Label = Label.new()
	line.position = Vector2(20,y)
	line.size = Vector2(600,70)
	line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line.text = caption
	line.clip_text = true
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size",px)
	line.add_theme_color_override("font_color",tint)
	frame.add_child(line)
	return line

func refresh(entries: Array,message: String = "",force: bool = false) -> void:
	if not force and entries==current and status==message:
		return
	current = entries.duplicate(true)
	status = message
	for i: int in 3:
		var columns: Array[String] = [str(i+1),tr(message) if i==0 and message!="" else tr("TXT_VACANT"),"—","—"]
		if i<entries.size():
			var entry: Dictionary = entries[i]
			var nick: String = entry.nickname
			if entry.get("uid",0)<0:
				nick = get_node("/root/I18n").content(nick)
			columns[1] = nick.replace("\n"," ").replace("\r"," ")
			columns[2] = str(entry.score)
			columns[3] = str(entry.power)
		for col: int in 4:
			var cell: Label = rows[i][col]
			cell.text = columns[col]
			var font: Font = cell.get_theme_font("font")
			var width: float = font.get_string_size(cell.text,HORIZONTAL_ALIGNMENT_LEFT,-1,42).x
			cell.add_theme_font_size_override("font_size",clampi(floori(42*(cell.size.x-6)/maxf(width,1)),10,42))
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
