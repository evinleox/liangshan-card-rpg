extends "res://scripts/modules/gameplay.gd"

const Story = preload("res://scripts/ui/story_dialogue.gd")
static var progress_path: String = "user://story_progress.cfg"
var dialogue: Story
var replay_button: Button
var record: ConfigFile = ConfigFile.new()
var section: String

const Stages = preload("res://assets/configs/stages.json")

func _init() -> void:
	title = "TXT_CHAPTER_1_THE_GATHERING"

const ORIGINS: Array[Vector2] = [Vector2(28,361),Vector2(282,167),Vector2(536,345),Vector2(790,139),Vector2(1044,307)]

func draw_panel() -> void:
	var identity: String = str(state.player.uid)
	if net.mode==Network.Mode.MOCK:
		identity += ":"+state.player.nickname
	section = "ch1_%d_" % net.mode+identity.sha256_text()
	var err: Error = record.load(progress_path)
	if err!=OK and err!=ERR_FILE_NOT_FOUND:
		push_warning("Could not load story progress")
	replay_button = button(page,tr("STORY_REPLAY"),56,202,212,56,_archive,true)
	if not dialogue and state.settlement.is_empty() and not _read("prologue"):
		_play("prologue")
	var highest: int = state.player.max_stage_id
	strip(page,tr("TXT_CLEARED_D_OF_5") % clampi(highest-1,0,5),56,133,212,52,19)
	var road: Control = Control.new()
	road.name = "Route"
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(road)
	road.draw.connect(_route.bind(road))
	for stage: Dictionary in Stages.data:
		var id: int = int(stage.id)
		var locked: bool = id>highest
		var done: bool = id<highest
		var origin: Vector2 = ORIGINS[id-1]
		if id==highest:
			pulse(haze(page,Rect2(origin-Vector2(55,52),Vector2(318,414)),Color("ffb539ef")),0.34,1,1.3)
		var p: Panel = card(page,int(origin.x),int(origin.y),208,307,id==highest)
		label(p,"1 – %d" % id,16,14,176,32,19,GOLD)
		brush(p,tr("STAGE_%d_NAME" % id).split(" ",true,1)[-1],13,46,182,49,28)
		if done:
			var seal: Label = brush(p,tr("F17_BROKEN"),123,11,71,41,22)
			seal.add_theme_stylebox_override("normal",painted_box("ui_card_crimson",14,12))
			seal.rotation = -0.12
		label(p,tr("TXT_REPEAT_DROPS" if done else "TXT_FIRST_CLEAR"),11,97,186,35,16,MINT)
		var drops: Array = stage.normal_rewards if done else stage.first_rewards
		var span: int = 180/maxi(1,drops.size())
		for i: int in drops.size():
			var x: int = 14+i*span
			reward_icon(p,drops[i],x+span/2-32,135,64)
			label(p,reward_text(drops[i]),x,200,span,29,14,PAPER)
		var b: Button = button(p,tr("TXT_LOCKED") if locked else (tr("TXT_RETRY") if done else tr("UI_CHALLENGE")),25,235,158,52,_challenge.bind(id),true,22,not locked)
		b.disabled = locked
		if locked:
			p.modulate = Color("b2b7ba")
			var gray: ShaderMaterial = ShaderMaterial.new()
			gray.shader = preload("res://scripts/shaders/battle_portrait.gdshader")
			gray.set_shader_parameter("fallen",true)
			p.material = gray

func _route(road: Control) -> void:
	for i: int in range(1,ORIGINS.size()):
		var a: Vector2 = ORIGINS[i-1]+Vector2(104,154)
		var b: Vector2 = ORIGINS[i]+Vector2(104,154)
		var bend: Vector2 = Vector2(b.x,a.y)
		for tint: Color in [Color("442405"),Color("ffda79")]:
			var width: float = 6 if tint.r<0.5 else 3
			road.draw_dashed_line(a,bend,tint,width,9)
			road.draw_dashed_line(bend,b,tint,width,9)

func _read(key: String) -> bool:
	return bool(record.get_value(section,key,false))

func _play(key: String,callback: Callable = Callable()) -> void:
	if dialogue or busy:
		return
	dialogue = Story.new()
	overlay.add_child(dialogue)
	dialogue.play(self,key)
	dialogue.finished.connect(_finished.bind(key,callback),CONNECT_ONE_SHOT)

func _finished(key: String,callback: Callable) -> void:
	dialogue = null
	if not _read(key):
		record.set_value(section,key,true)
		if record.save(progress_path)!=OK:
			push_warning("Could not save story progress")
	if callback.is_valid():
		callback.call()

func _language_changed() -> void:
	super._language_changed()
	if dialogue:
		dialogue.localize()

func _challenge(id: int) -> void:
	if busy or dialogue or id<1 or id>Stages.data.size() or id>state.player.max_stage_id:
		return
	var key: String = "pre_%d" % id
	var challenge: Callable = action.bind(C.CMD_PVE_CHALLENGE_REQ,{"stage_id":id})
	if id==state.player.max_stage_id and not _read(key):
		_play(key,challenge)
	else:
		challenge.call()

func after_battle(data: Dictionary) -> void:
	var id: int = data.request.stage_id
	# The request can target an uncleared stage and still lose. Only the server advances it.
	var debut: bool = data.first_clear and data.max_stage_id>id
	var key: String = "post_%d" % id
	var rewards: Callable = _reward_after.bind(data,debut)
	if debut and not _read(key):
		_play(key,rewards)
	else:
		rewards.call()

func _reward_after(data: Dictionary,debut: bool) -> void:
	if data.rewards.is_empty():
		return
	var heading_key: String = "TXT_STAGE_REWARDS"
	if debut:
		heading_key = "TXT_FIRST_CLEAR_HEROES_WEAPONS" if data.request.stage_id<5 else "TXT_FIRST_CLEAR_BONUS"
	rewards_popup(tr(heading_key),data.rewards)

func unlocked(key: String) -> bool:
	if not Story.Chapter.data.has(key):
		return false
	var part: Dictionary = Story.Chapter.data[key]
	return part.stage<state.player.max_stage_id or (part.stage==state.player.max_stage_id and part.phase=="pre")

func _archive() -> void:
	if busy or dialogue:
		return
	var p: Panel = dialog(tr("STORY_REPLAY"),910,604)
	var intro: Button = button(p,tr("STORY_PROLOGUE"),100,82,710,57,_review.bind("prologue"),true)
	intro.name = "prologue"
	for id: int in range(1,6):
		var y: int = 155+(id-1)*82
		strip(p,tr("STAGE_%d_NAME" % id),54,y,370,59,21)
		for phase: String in ["pre","post"]:
			var key: String = "%s_%d" % [phase,id]
			var available: bool = unlocked(key)
			var caption: String = tr("STORY_"+phase.to_upper()) if available else tr("TXT_LOCKED")
			var b: Button = button(p,caption,449 if phase=="pre" else 656,y,192,59,_review.bind(key),available)
			b.name = key
			b.disabled = not available
			if not available:
				framed(b)

func _review(key: String) -> void:
	if not unlocked(key) or dialogue or busy:
		return
	close_modal()
	_play(key,_archive)
