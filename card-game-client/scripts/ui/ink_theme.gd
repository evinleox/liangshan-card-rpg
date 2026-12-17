extends Theme

# One shared resource per skin. Normalize the artist's transparent padding at UI scale.
const SKINS: Dictionary = {
	"ui_frame_gold": [264,47,47],
	"slot_frame_gold": [72,21,21],
	"btn_primary_gold": [58,28,19],
	"btn_battle_crimson": [58,28,19]
}
var manager: Node

const BODY_RES: FontFile = preload("res://assets/fonts/NotoSerifSC.ttf")
const BRUSH_RES: FontFile = preload("res://assets/fonts/MaShanZheng-Regular.ttf")
static var _body: Font
static var _brush: Font

static func body_font() -> Font:
	if _body == null:
		var v: FontVariation = FontVariation.new()
		v.base_font = BODY_RES
		v.variation_opentype = {0x77676874: 650}
		var fb: SystemFont = SystemFont.new()
		fb.font_names = PackedStringArray(["Yu Mincho","Noto Serif CJK JP","Noto Serif CJK SC"])
		v.fallbacks = [fb]
		_body = v
	return _body

static func brush_font() -> Font:
	if _brush == null:
		var v: FontVariation = FontVariation.new()
		v.base_font = BRUSH_RES
		v.fallbacks = [body_font()]
		_brush = v
	return _brush

func setup(assets: Node) -> void:
	manager = assets
	default_font = body_font()
	set_type_variation("GoldButton","Button")
	set_type_variation("BattleButton","Button")
	set_type_variation("SlotFrame","Panel")
	set_font("font","GoldButton",brush_font())
	set_font("font","BattleButton",brush_font())
	for key: String in SKINS:
		_refresh(key)
	manager.asset_updated.connect(_refresh)

func _skin(key: String) -> StyleBox:
	var art: Texture2D = manager.get_texture(key,"res://assets/art/ui/%s.png" % key)
	if art.has_meta("placeholder"):
		var flat: StyleBoxFlat = StyleBoxFlat.new()
		flat.bg_color = Color("72241c") if key=="btn_battle_crimson" else Color("1f3a3d")
		flat.border_color = Color("d4af37")
		flat.set_border_width_all(1)
		return flat
	var spec: Array = SKINS[key]
	var style: StyleBoxTexture = StyleBoxTexture.new()
	var img: Image = art.get_image()
	style.texture = art
	if img and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		var bounds: Rect2i = img.get_used_rect()
		if bounds.has_area():
			var region: Image = img.get_region(bounds)
			var height: int = spec[0]
			var width: int = maxi(1,roundi(float(bounds.size.x)*height/bounds.size.y))
			region.resize(width,height,Image.INTERPOLATE_LANCZOS)
			style.texture = ImageTexture.create_from_image(region)
	for side: int in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_texture_margin(side,spec[1] if side in [SIDE_LEFT,SIDE_RIGHT] else spec[2])
		style.set_content_margin(side,0)
	return style

func _refresh(key: String) -> void:
	if not SKINS.has(key):
		return
	var style: StyleBox = _skin(key)
	match key:
		"ui_frame_gold":
			set_stylebox("panel","Panel",style)
			set_stylebox("panel","AcceptDialog",style)
		"slot_frame_gold":
			set_stylebox("panel","SlotFrame",style)
		"btn_primary_gold":
			_buttons("Button",style,Color("a3b7b5"))
			_buttons("GoldButton",style,Color.WHITE)
		"btn_battle_crimson":
			_buttons("BattleButton",style,Color.WHITE)

func _buttons(variant_name: String, base: StyleBox, tint: Color) -> void:
	for state: String in ["normal","hover","pressed","hover_pressed","disabled"]:
		var style: StyleBox = base.duplicate(false)
		var light: float = {"normal":1.0,"hover":1.35,"pressed":0.83,"hover_pressed":0.86,"disabled":0.49}[state]
		if style is StyleBoxTexture:
			style.modulate_color = Color(tint.r*light,tint.g*light,tint.b*light,1)
		set_stylebox(state,variant_name,style)
		var color_key: String = "font_color" if state=="normal" else "font_"+state+"_color"
		set_color(color_key,variant_name,Color("a69b82") if state=="disabled" else Color("ffe5a5"))
	set_color("font_focus_color",variant_name,Color("fff1be"))
	set_color("font_outline_color",variant_name,Color("271810"))
	set_constant("outline_size",variant_name,3)
