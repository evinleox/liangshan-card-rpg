extends TextureRect

const Assets = preload("res://scripts/autoload/asset_manager.gd")
var key: String
const Data = preload("res://scripts/hero_data.gd")
const SLOT_KEYS: Dictionary = {1:"slot_1_helmet",2:"slot_2_armor",3:"slot_3_bracer",
	4:"slot_4_waist",5:"slot_5_greaves",6:"slot_6_boots",7:"slot_7_ring",8:"slot_8_necklace",9:"slot_9_bracelet"}
var choices: Dictionary = {}
var caption: Label
var manager: Assets

func bind(asset_key: String, local_path: String, fallback: String, source: Assets = null) -> void:
	key = asset_key
	choices[key] = local_path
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

func bind_gear(spec: Dictionary, preferred: Array[String]) -> void:
	for custom: String in preferred:
		var category: String = "shop" if custom.begins_with("shop_goods_") else "items"
		choices[custom] = "res://assets/art/%s/%s.png" % [category,custom]
	var slot: int = int(spec.slot)
	var custom_key: String = "equip_%d" % spec.id
	choices[custom_key] = "res://assets/art/equips/%s.png" % custom_key
	var name_key: String = SLOT_KEYS.get(slot,"slot_%d" % slot)
	var folder: String = "equips"
	if slot == 0:
		name_key = "weapon_%d" % spec.exclusive_hero_id
		folder = "weapons"
	bind(name_key,"res://assets/art/%s/%s.png" % [folder,name_key],tr(Data.SLOTS[slot]))

func _refresh(updated: String) -> void:
	if not choices.has(updated):
		return
	for candidate: String in choices:
		texture = manager.get_texture(candidate,choices[candidate])
		if not texture.has_meta("placeholder"):
			break
	caption.visible = texture.has_meta("placeholder")
