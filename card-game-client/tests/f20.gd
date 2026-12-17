extends RefCounted

const Campaign = preload("res://scripts/modules/campaign/campaign_panel.gd")
const Story = Campaign.Story
const Catalog = preload("res://scripts/i18n/catalog.gd")
const PATH: String = "res://scenes/modules/campaign/campaign_panel.tscn"
var check: Callable
var tree: SceneTree
var calls: int = 0

func _config() -> void:
	var entries: Dictionary = Story.Chapter.data
	var strings: Dictionary = Catalog.read("res://assets/i18n/extra.csv")
	strings.merge(Catalog.read("res://assets/i18n/content.csv"))
	var lengths: Array[int] = [3,5,3,5,3,5,3,5,2,7,3]
	var count: int = 0
	var cues: int = 0
	var used: Dictionary = {}
	check.call(entries.size()==11,"chapter length")
	for i: int in lengths.size():
		var stage: int = (i+1)/2
		var phase: String = "prologue" if not i else ("pre" if i%2 else "post")
		var key: String = "prologue" if not i else "%s_%d" % [phase,stage]
		var part: Dictionary = entries[key]
		check.call(part.phase==phase and part.stage==stage and part.lines.size()==lengths[i] and strings.has(part.title_key),"chapter part "+key)
		for line: Dictionary in part.lines:
			count += 1
			check.call(line.has("speaker_id") and line.side in ["center","left","right"] and line.portrait_key.is_empty()==(line.side=="center"),"speaker "+line.text_key)
			check.call(not used.has(line.text_key),"unique line")
			used[line.text_key] = true
			if line.has("cue_key"):
				cues += 1
			for prop: String in ["name_key","text_key","cue_key"]:
				if line.has(prop):
					var values: PackedStringArray = strings.get(line[prop],PackedStringArray())
					check.call(values.size()==3 and not "" in values and values[0]!=values[1],"translations "+line[prop])
			if line.side!="center":
				var folder: String = "heroes" if line.speaker_id>0 else "enemies"
				var art: Texture2D = tree.root.get_node("AssetManager").get_texture(line.portrait_key,"res://assets/art/%s/%s.png" % [folder,line.portrait_key])
				check.call(not art.has_meta("placeholder"),"portrait "+line.portrait_key)
	check.call(count==44 and cues==21,"all lines and directions")

func _enter() -> Campaign:
	tree.change_scene_to_file(PATH)
	await tree.scene_changed
	for frame: int in 8:
		await tree.process_frame
	return tree.current_scene as Campaign

func _tap(point: Vector2,touch: bool) -> void:
	for down: bool in [true,false]:
		if touch:
			var finger: InputEventScreenTouch = InputEventScreenTouch.new()
			finger.position = point
			finger.pressed = down
			tree.root.push_input(finger,true)
		else:
			var mouse: InputEventMouseButton = InputEventMouseButton.new()
			mouse.position = point
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.pressed = down
			tree.root.push_input(mouse,true)

func _done() -> void:
	calls += 1

func _layout(ui: Campaign) -> void:
	var locale: String = ui.lang.locale
	for language: String in Catalog.LOCALES:
		ui.lang.set_language(language,false)
		for key: String in Story.Chapter.data:
			var preview: Story = Story.new()
			ui.overlay.add_child(preview)
			preview.play(ui,key)
			for line: Dictionary in preview.lines:
				preview.reveal()
				var text: Label = preview.body
				check.call(text.text==ui.tr(line.text_key) and text.get_visible_line_count()==text.get_line_count(),"unclipped "+language+" "+line.text_key)
				preview.advance()
			preview.free()
	ui.lang.set_language(locale,false)

func _flow() -> void:
	var ui: Campaign = await _enter()
	var intro: Story = ui.dialogue
	check.call(intro and intro.segment=="prologue" and intro.scroll.position.y<300,"first visit")
	intro._process(0.1)
	check.call(intro.body.visible_characters>0 and not intro.next.visible,"typewriter")
	_tap(Vector2(620,320),false)
	check.call(intro.index==0 and intro.next.visible,"tap to reveal")
	_tap(Vector2(1100,600),true)
	check.call(intro.index==1 and not intro.next.visible,"touch to advance")
	intro.finished.connect(_done)
	_tap(intro.skip.get_global_rect().get_center(),false)
	check.call(not ui.dialogue and ui._read("prologue"),"skip persists")
	intro.finish()
	check.call(calls==1,"single completion")
	ui = await _enter()
	check.call(not ui.dialogue and ui._read("prologue"),"reload progress")
	_layout(ui)
	ui.replay_button.pressed.emit()
	check.call(ui.modal.find_child("post_1",true,false).disabled and ui.modal.find_child("pre_2",true,false).disabled,"locked chapters")
	ui._review("post_1")
	check.call(not ui.dialogue,"locked replay rejected")
	ui.modal.find_child("pre_1",true,false).pressed.emit()
	var story: Story = ui.dialogue
	story.reveal()
	story.advance()
	story.reveal()
	story.advance()
	check.call(story.portraits.left.visible and story.portraits.right.visible and story.scroll.position.y>400,"two-sided cast")
	var original: String = ui.lang.locale
	for language: String in Catalog.LOCALES:
		ui.lang.set_language(language,false)
		check.call(story.index==2 and story.body.text==ui.tr(story.lines[2].text_key),"live dialogue "+language)
	ui.lang.set_language(original,false)
	story.finish()
	check.call(not ui.busy and ui.last_payload.is_empty() and ui.modal!=null,"review never sends challenge")
	ui.modal.find_child("prologue",true,false).pressed.emit()
	check.call(ui.dialogue.segment=="prologue","replay prologue")
	ui.dialogue.finish()
	ui.close_modal()
	ui.after_battle({"request":{"stage_id":1},"first_clear":true,"max_stage_id":1,"rewards":[]})
	check.call(not ui.dialogue and not ui._read("post_1"),"no post on defeat")
	ui.after_battle({"request":{"stage_id":1},"first_clear":false,"max_stage_id":2,"rewards":[]})
	check.call(not ui.dialogue,"no post on repeat")
	ui._play("post_1",_done)
	story = ui.dialogue
	for i: int in story.lines.size():
		story.reveal()
		story.advance()
	check.call(calls==2 and not ui.dialogue,"natural completion")
	ui._challenge(1)
	check.call(ui.busy and not ui.dialogue and ui.last_payload.stage_id==1,"read scene proceeds immediately")
	await tree.scene_changed
	tree.root.get_node("NetClient").logout()
	tree.unload_current_scene()
	await tree.process_frame

func run(main: SceneTree,verify: Callable) -> void:
	tree = main
	check = verify
	_config()
	await _flow()
	if FileAccess.file_exists(Campaign.progress_path):
		DirAccess.remove_absolute(Campaign.progress_path)
	print("F20: 11 scenes, 44 lines, 21 directions, trilingual playback, persistence and review checked")
