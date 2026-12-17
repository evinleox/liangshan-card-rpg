extends Button

const Audio = preload("res://scripts/autoload/audio_manager.gd")
@onready var audio: Audio = get_node("/root/AudioManager")

static func mount(parent: Control,at: Vector2) -> Button:
	var key: Button = new()
	key.name = "SoundToggle"
	key.position = at
	key.size = Vector2(86,50)
	parent.add_child(key)
	return key

func _ready() -> void:
	theme_type_variation = "GoldButton"
	add_theme_font_size_override("font_size",17)
	pressed.connect(audio.toggle)
	audio.settings_changed.connect(_refresh)
	get_node("/root/I18n").language_changed.connect(_refresh)
	_refresh()

func _refresh() -> void:
	text = tr("AUDIO_ON" if audio.bgm_muted and audio.sfx_muted else "AUDIO_MUTE")
