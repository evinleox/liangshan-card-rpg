extends "res://scripts/ui/page.gd"

const BRASS: Color = Color("b79053")
const INK: Color = Color("081c20e6")

func painted_box(key: String,mx: int,my: int,tint: Color = Color.WHITE) -> StyleBoxTexture:
	var art: Texture2D = get_node("/root/AssetManager").get_texture(key,"res://assets/art/ui/%s.png" % key)
	var style: StyleBoxTexture = StyleBoxTexture.new()
	style.texture = art
	style.modulate_color = tint
	for side: int in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_texture_margin(side,mx if side in [SIDE_LEFT,SIDE_RIGHT] else my)
		style.set_content_margin(side,0)
	return style

func framed(b: Button,selected: bool = false,radius: int = 24) -> StyleBoxTexture:
	var key: String = "ui_bar_scroll"
	var mx: int = 38
	var my: int = 16
	var tint: Color = Color("dfd6c6") if not selected else Color("fff2cf")
	if radius==12:
		key = "ui_card_crimson" if selected else "ui_bar_scroll"
		mx = 24 if selected else 32
		my = 14 if selected else 16
		tint = Color("ffe9d2") if selected else Color("bdb5a6")
	elif radius<=10:
		key = "ui_card_crimson" if selected else "ui_card_ink"
		mx = 24
		my = 20
		tint = Color("f7e8d0") if selected else Color("cfc7b8")
	var normal: StyleBoxTexture = painted_box(key,mx,my,tint)
	for mode: String in ["normal","hover","pressed","disabled","focus"]:
		var style: StyleBoxTexture = normal
		if mode in ["hover","pressed","focus","disabled"]:
			style = normal.duplicate() as StyleBoxTexture
			var mul: float = {"hover":1.18,"pressed":0.86,"focus":1.12,"disabled":0.52}[mode]
			style.modulate_color = Color(minf(1.35,tint.r*mul),minf(1.35,tint.g*mul),minf(1.35,tint.b*mul),tint.a)
		b.add_theme_stylebox_override(mode,style)
	b.add_theme_color_override("font_color",Color("fff1cc") if selected else PAPER)
	b.add_theme_color_override("font_hover_color",Color("fff8e0"))
	b.add_theme_color_override("font_outline_color",Color("23150c"))
	b.add_theme_constant_override("outline_size",3)
	return normal

func pulse(node: CanvasItem,low: float,high: float,period: float) -> void:
	var tween: Tween = node.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(node,"modulate:a",low,period)
	tween.tween_property(node,"modulate:a",high,period)

func haze(parent: Control,rect: Rect2,tint: Color) -> TextureRect:
	var light: GradientTexture2D = GradientTexture2D.new()
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5,0.5)
	light.fill_to = Vector2(1,0.5)
	light.gradient = Gradient.new()
	light.gradient.colors = PackedColorArray([tint,Color(tint,0)])
	var node: TextureRect = TextureRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.texture = light
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.position = rect.position
	node.size = rect.size
	parent.add_child(node)
	return node

func progress(parent: Control,x: int,y: int,w: int,held: int,need: int) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.position = Vector2(x,y)
	bar.add_theme_font_size_override("font_size",1)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.max_value = maxi(1,need)
	bar.value = held
	bar.add_theme_stylebox_override("background",box(Color("040f12"),Color("504931")))
	var tint: Color = GOLD if held>=need else Color("48b49d")
	bar.add_theme_stylebox_override("fill",box(tint,tint))
	parent.add_child(bar)
	bar.size = Vector2(w,6)
	return bar
