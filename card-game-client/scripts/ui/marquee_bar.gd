extends Panel

const Host = preload("res://scripts/ui/jade_page.gd")
var line: Label
var ui: Host
var playing: bool = false

func setup(host: Host) -> void:
	ui = host
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	position = Vector2(329,19)
	size = Vector2(host.page.size.x-956,49)
	anchor_right = 1
	offset_right = -627
	add_theme_stylebox_override("panel",host.painted_box("ui_silk_card",16,14))
	line = host.label(self,"",0,0,1,49,18,host.PAPER)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("font_size",18)
	hide()
	pump()

func shift(expanded: bool) -> void:
	offset_left = 575 if expanded else 329
	offset_right = -390 if expanded else -627
	position.y = 95 if expanded else 19

func pump() -> void:
	if playing or ui.state.announcements.is_empty() or not ui.state.modules.get("chat",false):
		return
	playing = true
	var content: String = ui.state.announcements.pop_front()
	line.text = tr(content) if content.begins_with("F21_") and ui.net.mode==Host.Network.Mode.MOCK else content.replace("\n"," ")
	line.size.x = line.get_theme_font("font").get_string_size(line.text,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+15
	line.position.x = size.x
	modulate.a = 1
	show()
	var flow: Tween = create_tween()
	flow.tween_property(line,"position:x",-line.size.x,(line.size.x+size.x)/95.0)
	flow.tween_property(self,"modulate:a",0.0,0.35)
	flow.tween_callback(_done)

func _done() -> void:
	playing = false
	hide()
	pump()
