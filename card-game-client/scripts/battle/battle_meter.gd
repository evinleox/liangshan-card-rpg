extends Control

const Art = preload("res://scripts/battle/battle_art.gd")
const DELAY: float = 0.28
const SHRINK: float = 0.32
const BUFF: Dictionary = {"STUN":["TXT_STUN_ALT","a65814"],"POISON":["TXT_POISON_ALT","723d96"],"ATK_UP":["↑","ad3425"]}
var frame: AtlasTexture
var font: Font
var ally: bool
var caption: String
var hp: float = -1
var trail: float
var previous: float
var rage: float
var age: float
var clock: float
var buffs: Dictionary
var full: bool
var compact: bool

func setup(face: Font,friendly: bool,small: bool = false) -> void:
	font = face
	ally = friendly
	compact = small
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(92,22)
	get_node("/root/AssetManager").asset_updated.connect(_art)
	_art("battle_bar_frame")

func _art(key: String) -> void:
	if key=="battle_bar_frame":
		frame = Art.frame(get_node("/root/AssetManager"),key)
		queue_redraw()

func sync(data: Dictionary,instant: bool = false) -> void:
	var next: float = clampf(float(data.hp)/maxi(data.max_hp,1),0,1)
	if data.dead:
		next = 0
	if instant or next>hp or data.dead:
		trail = next
	elif next<hp:
		previous = trail
		age = 0
	hp = next
	rage = 0.0 if data.dead else clampf(data.rage/100.0,0,1)
	full = rage>=1.0
	buffs = data.buffs
	queue_redraw()

func tick(dt: float) -> void:
	clock += dt
	var moving: bool = trail>hp
	if moving:
		age += dt
		trail = hp if age>=DELAY+SHRINK else lerpf(previous,hp,smoothstep(DELAY,DELAY+SHRINK,age))
	if moving or rage>0 or not buffs.is_empty():
		queue_redraw()

func _draw() -> void:
	if not frame or hp<0:
		return
	draw_texture_rect(frame,Rect2(0,0,92,22),false)
	var start: Vector2 = Vector2(12,7)
	var length: float = 68
	draw_rect(Rect2(start,Vector2(length,9)),Color("101614"))
	draw_rect(Rect2(start,Vector2(length*trail,6)),Color("fff4e1"))
	var top: Color = Color("8bffd0") if ally else Color("ff987c")
	var base: Color = Color("007654") if ally else Color("8b1316")
	for row: int in 6:
		draw_rect(Rect2(12,7+row,length*hp,1),top.lerp(base,pow(row/5.0,0.6)))
	for i: int in range(1,5):
		draw_rect(Rect2(roundf(12+i*length/5),7,1,6),Color("12202388"))
	var pulse: float = 0.5+0.5*sin(clock*7)
	if full:
		draw_rect(Rect2(10,12,72,6),Color(1.0,0.62,0.09,0.18+0.27*pulse))
	draw_rect(Rect2(12,14,length*rage,2),Color("ed961c").lerp(Color("fff5a5"),pulse if full else 0.26))
	var shine: float = fmod(clock*57,length+10)-5
	if shine>0 and shine<length*rage:
		draw_rect(Rect2(12+shine,14,minf(4,length*rage-shine),2),Color("fff7c1"))
	if compact:
		return
	Art.text(self,font,caption,Vector2(46,-8),15,Color("fff0c7") if ally else Color("ffcfb1"),92)
	var x: float = 12 if ally else 80
	for kind: String in buffs:
		if not BUFF.has(kind):
			continue
		var center: Vector2 = Vector2(x,29)
		draw_circle(center,10,Color("f7ce7e"),true,-1,true)
		draw_circle(center,8.8,Color(BUFF[kind][1]),true,-1,true)
		Art.text(self,font,tr(BUFF[kind][0]),center,12,Color.WHITE,16)
		Art.text(self,font,str(buffs[kind]),center+Vector2(8,6),11,Color("ffdf87"),13)
		x += 25 if ally else -25
