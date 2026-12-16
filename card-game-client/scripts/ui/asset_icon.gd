extends TextureRect

const Assets = preload("res://scripts/autoload/asset_manager.gd")
var key: String
var path: String
var caption: Label
var manager: Assets

func bind(asset_key: String, local_path: String, fallback: String, source: Assets = null) -> void:
	key = asset_key
	path = local_path
	manager = source if source else get_node("/root/AssetManager")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption = Label.new()
	caption.text = fallback
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size",clampi(int(size.x/4),12,22))
	caption.clip_text = true
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	manager.asset_updated.connect(_refresh)
	_refresh(key)

func _refresh(updated: String) -> void:
	if key == updated:
		texture = manager.get_texture(key,path)
		caption.visible = texture.has_meta("placeholder")
