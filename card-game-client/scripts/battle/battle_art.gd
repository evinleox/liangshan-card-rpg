extends RefCounted

# Design-space trim rectangles exclude atlas padding and isolated edge marks.
const REGIONS: Dictionary = {
	"battle_bar_frame":Rect2(103,143,536,114),
	"battle_round_banner":Rect2(37,108,532,167),
	"battle_ctrl_btn":Rect2(224,0,296,290),
	"battle_hero_frame":Rect2(166,0,274,280),
	"cutin_banner_bg":Rect2(0,180,1344,415)
}

static func frame(assets: Node,key: String) -> AtlasTexture:
	var source: Texture2D = assets.get_texture(key,"res://assets/art/ui/%s.png" % key)
	var art: AtlasTexture = AtlasTexture.new()
	art.atlas = source
	var rect: Rect2 = REGIONS[key]
	var ratio: Vector2 = source.get_size()/Vector2(672,378)
	if key=="cutin_banner_bg":
		ratio *= 0.5
	art.region = Rect2(rect.position*ratio,rect.size*ratio)
	art.filter_clip = true
	return art

static func bust(texture: Texture2D,head: Vector2) -> Rect2:
	var dim: Vector2 = texture.get_size()
	var side: float = minf(dim.x,dim.y*0.48)
	var origin: Vector2 = head*dim-Vector2(side*0.5,side*0.29)
	return Rect2(origin.clamp(Vector2.ZERO,dim-Vector2.ONE*side),Vector2.ONE*side)

static func text(node: Control,font: Font,value: String,center: Vector2,px: int,color: Color,width: float) -> void:
	var span: float = font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	px = mini(px,maxi(1,floori(px*width/maxf(1,span))))
	var at: Vector2 = (center-Vector2(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x,font.get_descent(px)-font.get_ascent(px))*0.5).round()
	node.draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color("0e100ffe"))
	node.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
