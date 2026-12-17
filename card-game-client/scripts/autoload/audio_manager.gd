extends Node

signal settings_changed
signal sfx_played(key: String)
const CROSSFADE: float = 0.55
const MUSIC: Array[String] = ["bgm_login","bgm_town","bgm_hero","bgm_crossboss","bgm_battle"]
const EFFECTS: Array[String] = ["sfx_slash","sfx_hit","sfx_crit","sfx_ult_cutin","sfx_heal","sfx_buff","sfx_victory","sfx_defeat","sfx_click"]
var settings_path: String = "user://settings.cfg"
var bgm_muted: bool = false
var sfx_muted: bool = false
var bgm_volume: float = 0.7
var sfx_volume: float = 0.82
var current_bgm: String = ""
var streams: Dictionary[String,AudioStreamWAV] = {}
var music: Array[AudioStreamPlayer] = []
var voices: Array[AudioStreamPlayer] = []
var history: Array[String] = []
var active: int = 0
var cursor: int = 0
var fade: Tween
var gains: Array[float] = [0.0,0.0]
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
	for key: String in MUSIC+EFFECTS:
		var song: bool = key in MUSIC
		var stream: AudioStreamWAV = load("res://assets/audio/%s/%s.wav" % ["bgm" if song else "sfx",key])
		if song:
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		streams[key] = stream
	for i: int in 8:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(player)
		if i<2:
			music.append(player)
		else:
			voices.append(player)
	load_settings()
	get_tree().node_added.connect(_added)
	get_tree().scene_changed.connect(_scene)
	call_deferred("_scene")

func _added(node: Node) -> void:
	if node is BaseButton and not node.pressed.is_connected(_click):
		node.pressed.connect(_click)

func _click() -> void:
	play_sfx("sfx_click",0.035)

func _scene() -> void:
	if Engine.get_process_frames()<2:
		# Start once the mixer has a frame to consume the first playback.
		await get_tree().process_frame
		await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	if not scene:
		return
	match scene.scene_file_path.get_file():
		"login_scene.tscn": play_bgm("bgm_login")
		"hero_panel.tscn": play_bgm("bgm_hero")
		"crossboss_panel.tscn": play_bgm("bgm_crossboss")
		"battle_25d.tscn": play_bgm("bgm_battle")
		_: play_bgm("bgm_town")

func _gain(value: float,index: int) -> void:
	gains[index] = value
	music[index].volume_linear = 0.0 if bgm_muted else value*bgm_volume

func play_bgm(key: String) -> void:
	if key not in MUSIC or (key==current_bgm and music[active].playing):
		return
	if fade:
		fade.kill()
	var old: int = active
	active = 1-active
	current_bgm = key
	var next: AudioStreamPlayer = music[active]
	# A quick return to the fading track preserves its playhead.
	if next.stream!=streams[key] or not next.playing:
		_gain(0,active)
		next.stream = streams[key]
		next.play()
	fade = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade.tween_method(_gain.bind(active),gains[active],1.0,CROSSFADE)
	fade.tween_method(_gain.bind(old),gains[old],0.0,CROSSFADE)
	fade.chain().tween_callback(music[old].stop)

func play_sfx(key: String,pitch_jitter: float = 0.0) -> void:
	if sfx_muted or sfx_volume<=0 or key not in EFFECTS:
		return
	for i: int in voices.size():
		var index: int = (cursor+i)%voices.size()
		if not voices[index].playing:
			cursor = index
			break
	var voice: AudioStreamPlayer = voices[cursor]
	cursor = (cursor+1)%voices.size()
	voice.stream = streams[key]
	var spread: float = clampf(pitch_jitter,0,0.35)
	voice.pitch_scale = rng.randf_range(1-spread,1+spread)
	voice.volume_linear = sfx_volume
	voice.play()
	if history.size()>=64:
		history.pop_front()
	history.append(key)
	sfx_played.emit(key)

func load_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(settings_path)==OK:
		bgm_muted = bool(cfg.get_value("audio","bgm_muted",false))
		sfx_muted = bool(cfg.get_value("audio","sfx_muted",false))
		bgm_volume = clampf(float(cfg.get_value("audio","bgm_volume",0.7)),0,1)
		sfx_volume = clampf(float(cfg.get_value("audio","sfx_volume",0.82)),0,1)
	_apply()

func _apply() -> void:
	for i: int in music.size():
		_gain(gains[i],i)
	for voice: AudioStreamPlayer in voices:
		if sfx_muted:
			voice.stop()
		voice.volume_linear = sfx_volume
	settings_changed.emit()

func configure(music_off: bool,effects_off: bool,bgm: float,sfx: float) -> void:
	bgm_muted = music_off
	sfx_muted = effects_off
	bgm_volume = clampf(bgm,0,1)
	sfx_volume = clampf(sfx,0,1)
	_apply()
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(settings_path)
	if err!=OK and err!=ERR_FILE_NOT_FOUND:
		push_warning("Cannot load audio settings")
		return
	cfg.set_value("audio","bgm_muted",bgm_muted)
	cfg.set_value("audio","sfx_muted",sfx_muted)
	cfg.set_value("audio","bgm_volume",bgm_volume)
	cfg.set_value("audio","sfx_volume",sfx_volume)
	if cfg.save(settings_path)!=OK:
		push_warning("Cannot save audio settings")

func toggle() -> void:
	var off: bool = not (bgm_muted and sfx_muted)
	configure(off,off,bgm_volume,sfx_volume)

func stop_all() -> void:
	if fade:
		fade.kill()
	for player: AudioStreamPlayer in music+voices:
		player.stop()
		player.stream = null
	current_bgm = ""
	gains.fill(0.0)

func _exit_tree() -> void:
	stop_all()
