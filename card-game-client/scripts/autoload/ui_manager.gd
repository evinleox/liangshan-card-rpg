extends CanvasLayer

const PB = preload("res://scripts/net/pb_messages.gd")
const InkTheme = preload("res://scripts/ui/ink_theme.gd")
var shared: InkTheme = InkTheme.new()
var _dialog: AcceptDialog = AcceptDialog.new()

func _ready() -> void:
	get_node("/root/I18n").language_changed.connect(_localize)
	_localize()
	layer = 100
	shared.setup(get_node("/root/AssetManager"))
	_dialog.theme = shared
	add_child(_dialog)
	_dialog.get_ok_button().custom_minimum_size = Vector2(96, 48)

func _localize() -> void:
	_dialog.get_ok_button().text = tr("UI_CONFIRM")
	_dialog.dialog_text = tr("ERR_MODULE_DISABLED")

func show_error(code: int) -> void:
	if code == PB.ErrorCode.ERR_MODULE_DISABLED:
		_dialog.dialog_text = tr("ERR_MODULE_DISABLED")
		_dialog.popup_centered(Vector2i(340, 150))

func change_scene(path: String) -> Error:
	return get_tree().change_scene_to_file(path)
