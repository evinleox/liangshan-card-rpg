extends Control

signal replay()
const Director = preload("res://scripts/battle/battle_director.gd")
var director: Director
var font: Font
var speed_button: Button
var skip_button: Button
var return_path: String = ""
var boss_mode: bool = false
var score: int = -1
var replay_button: Button
var return_button: Button
var skill: String = ""
var caster: String = ""
var accent: Color = Color.WHITE
var ultimate: bool = false
var gold: Color = Color("ffdb92")
var ink: Color = Color("101522ed")

func setup(playback: Director, face: Font) -> void:
	theme = get_node("/root/UIManager").shared
	director = playback
	font = face
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_button = _button("1×", 86)
	skip_button = _button(tr("UI_SKIP"), 142)
	replay_button = _button(tr("TXT_REPLAY"), 184)
	speed_button.pressed.connect(_toggle)
	skip_button.pressed.connect(director.skip)
	replay_button.pressed.connect(replay.emit)
	return_button = _button(tr("TXT_TOWN"), 184)
	return_button.pressed.connect(_return_to_lobby)
	resized.connect(_layout)
	_layout()
	reset()

func _button(caption: String, width: int) -> Button:
	var b: Button = Button.new()
	b.text = caption
	b.size = Vector2(width,54)
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size",21)
	b.theme_type_variation = "GoldButton"
	add_child(b)
	return b

func _return_to_lobby() -> void:
	var logged_in: bool = not get_node("/root/GameState").player.is_empty()
	if logged_in and not return_path.is_empty():
		get_tree().change_scene_to_file(return_path)
		return
	get_tree().change_scene_to_file("res://scenes/lobby/lobby_scene.tscn" if logged_in else "res://scenes/login/login_scene.tscn")

func _layout() -> void:
	speed_button.position = size - Vector2(268,80)
	skip_button.position = size - Vector2(168,80)
	replay_button.position = size/2 + Vector2(-196,85)
	return_button.position = size/2 + Vector2(12,85)
	queue_redraw()

func _toggle() -> void:
	director.speed = 2.0 if director.speed == 1.0 else 1.0
	speed_button.text = "2×" if director.speed == 2.0 else "1×"

func reset() -> void:
	speed_button.text = "1×"
	speed_button.show()
	skip_button.show()
	replay_button.hide()
	return_button.hide()
	skill = ""
	queue_redraw()

func settle() -> void:
	speed_button.hide()
	skip_button.hide()
	replay_button.show()
	return_button.show()
	queue_redraw()

func _text(text: String, x: float, baseline: float, pixels: int, tint: Color, width: float = 450.0) -> void:
	var measured: float = font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x
	pixels = mini(pixels,floori(pixels*width/maxf(1.0,measured)))
	var p: Vector2 = Vector2(x - font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x/2,baseline)
	draw_string_outline(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,4,Color("10121c"))
	draw_string(font,p,text,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels,tint)

func _plate(x: float, y: float, w: float, h: float, edge: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in [Vector2(-w/2+14,0),Vector2(w/2-14,0),Vector2(w/2,h/2),Vector2(w/2-14,h),Vector2(-w/2+14,h),Vector2(-w/2,h/2)]:
		points.append(p + Vector2(x,y))
	draw_colored_polygon(points,ink)
	points.append(points[0])
	draw_polyline(points,edge,1.6,true)

func _draw() -> void:
	if director == null:
		return
	var cx: float = size.x/2
	var cy: float = size.y/2
	var cold: Color = Color("83e5ff")
	var hot: Color = Color("ff9580")
	_plate(cx,14,218,57,gold)
	_text(tr("TXT_ROUND_02D_OF_20") % director.current_round,cx,52,25,gold,195)
	for side: int in [-1,1]:
		var x: float = 127 if side < 0 else size.x-127
		var tint: Color = cold if side < 0 else hot
		var count: int = 0
		var alive: int = 0
		for id: int in director.units:
			if id * side < 0:
				count += 1
				if not director.units[id].dead:
					alive += 1
		_plate(x,22,206,46,tint)
		_text((tr("TXT_LIANGSHAN") if side < 0 else tr("TXT_GUARDS")) + "   %d / %d" % [alive,count],x,53,21,tint,180)
	if not director.done:
		if skill != "":
			_plate(274,size.y-87,512,63,accent)
			_text(caster,111,size.y-48,19,Color.WHITE,148)
			_text(skill,352,size.y-46,26,accent,301)
			if ultimate:
				_plate(cx,80,500,57,accent)
				_text(tr("TXT_ULTIMATE") + skill,cx,119,28,accent,468)
		return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.025,0.035,0.08,0.66))
	draw_style_box(theme.get_stylebox("panel","Panel"),Rect2(cx-253,cy-178,506,356))
	var result: Dictionary = director.result
	var outcome: String = tr("UI_VICTORY") if result.won else tr("UI_DEFEAT")
	if boss_mode:
		outcome = tr("TXT_BOSS_RESULTS")
	elif result.timeout:
		outcome += tr("TXT_TIMEOUT")
	_text(outcome,cx,cy-86,48,gold if result.won else hot)
	_text(tr("TXT_TOTAL_DAMAGE_D") % result.damage,cx,cy-26,26,Color.WHITE)
	var loot: PackedStringArray = PackedStringArray()
	for reward: Dictionary in result.rewards:
		var kind: String = {"gold":tr("UI_GOLD"),"diamond":tr("UI_DIAMOND"),"fragment":tr("TXT_SHARDS"),"equip":tr("TXT_GEAR"),"hero":tr("TXT_HERO")}.get(reward.kind,reward.kind)
		loot.append("%s × %d" % [kind,reward.count])
	if score >= 0:
		loot.append(tr("TXT_ARENA_POINTS_D") % score)
	_text("    ".join(loot) if not loot.is_empty() else tr("TXT_NO_REWARDS"),cx,cy+38,22,gold)
