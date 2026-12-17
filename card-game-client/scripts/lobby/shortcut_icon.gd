extends "res://scripts/ui/asset_icon.gd"

# Centres measured on the 336 × 378 source sheets. Square hot updates need no trim.
const CENTERS: Dictionary = {
	"hero":Vector2(182,206),"shop":Vector2(182,173),"arena":Vector2(163,206),
	"gacha":Vector2(153,206),"campaign":Vector2(173,206),"crossboss":Vector2(153,173),
	"monthlycard":Vector2(173,173),"battlepass":Vector2(163,173)
}

var pendant: TextureRect

func _refresh(updated: String) -> void:
	if not choices.has(updated):
		return
	super(updated)
	var module: String = key.trim_prefix("icon_mod_")
	if module=="bag":
		if not pendant:
			pendant = TextureRect.new()
			pendant.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pendant.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pendant.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pendant.position = size*0.12
			pendant.size = size*0.76
			var mask: ShaderMaterial = ShaderMaterial.new()
			mask.shader = preload("res://scripts/shaders/avatar.gdshader")
			pendant.material = mask
			add_child(pendant)
		# Reuse the carved rim and an accessory until a dedicated bag icon arrives.
		pendant.visible = manager.get_texture(key,choices[key]).has_meta("placeholder")
		if not pendant.visible:
			return
		module = "monthlycard"
		pendant.texture = manager.get_texture("slot_8_necklace",choices.slot_8_necklace)
		texture = manager.get_texture("icon_mod_monthlycard",choices.icon_mod_monthlycard)
	if not CENTERS.has(module) or not is_equal_approx(texture.get_size().aspect(),336.0/378):
		return
	var crop: AtlasTexture = AtlasTexture.new()
	crop.atlas = texture
	var factor: float = texture.get_width()/336.0
	crop.region = Rect2((CENTERS[module]-Vector2.ONE*146)*factor,Vector2.ONE*292*factor)
	texture = crop
