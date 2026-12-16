extends CanvasLayer

const PB = preload("res://scripts/net/pb_messages.gd")
const InkTheme = preload("res://scripts/ui/ink_theme.gd")
var shared: InkTheme = InkTheme.new()
var _dialog: AcceptDialog = AcceptDialog.new()

func _ready() -> void:
	layer = 100
	shared.setup(get_node("/root/AssetManager"))
	_dialog.theme = shared
	add_child(_dialog)
	_dialog.get_ok_button().custom_minimum_size = Vector2(96, 48)

func show_error(code: int) -> void:
	if code == PB.ErrorCode.ERR_MODULE_DISABLED:
		_dialog.dialog_text = "该玩法暂未开放"
		_dialog.popup_centered(Vector2i(340, 150))

func change_scene(path: String) -> Error:
	return get_tree().change_scene_to_file(path)
