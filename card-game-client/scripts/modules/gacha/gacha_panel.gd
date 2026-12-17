extends "res://scripts/modules/gameplay.gd"

const Pools = preload("res://assets/configs/gacha.json")
var selected: int = 1

func _init() -> void:
	title = "F17_RECRUIT"

func _select(id: int) -> void:
	if not busy:
		selected = id
		build()

func draw_panel() -> void:
	for i: int in 2:
		var tab: Button = button(page,tr("F17_HERO" if i==0 else "F17_WEAPON"),392+i*255,109,241,56,_select.bind(i+1),false,24)
		framed(tab,selected==i+1,12)
	var cfg: Dictionary = Data.find(Pools.data,selected)
	brush(page,lang.content(cfg.name),290,168,700,54,32)
	if selected==2:
		for i: int in Data.HEROES.data.size():
			var spec: Dictionary = Data.weapon(int(Data.HEROES.data[i].id))
			var x: int = 95+i%5*220
			var y: int = 224+floori(i/5.0)*145
			gear_icon(page,spec,x+52,y,107)
			brush(page,gear_name(spec),x,y+105,210,38,21)
	else:
		var featured: Array[int] = [1002,1007,1001,1008,1005]
		for i: int in featured.size():
			var id: int = featured[i]
			var tile: Panel = card(page,56+i*236,238 if i!=2 else 222,224,272)
			var frame: TextureRect = TextureRect.new()
			frame.texture = Art.frame(get_node("/root/AssetManager"),"battle_hero_frame")
			frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			frame.position = Vector2(18,17)
			frame.size = Vector2(188,188)
			tile.add_child(frame)
			haze(tile,Rect2(20,18,183,185),Color("ffa93466"))
			icon(tile,"hero_%d" % id,"heroes",tr("HERO_%d_NAME" % id),27,9,170,187)
			brush(tile,tr("HERO_%d_NAME" % id),15,209,194,48,29)
	var known: bool = state.pity.has(selected) or net.mode==Network.Mode.MOCK
	var count: int = state.pity.get(selected,0)
	strip(page,tr("TXT_SHARD_PACK_PITY_S_OF_D") % [str(count) if known else tr("TXT_PENDING"),cfg.pity],463,516,354,45,18)
	progress(page,278,571,724,count,int(cfg.pity))
	button(page,tr("TXT_DRAW_X1_D_DIAMONDS") % cfg.single_cost,253,614,358,70,action.bind(C.CMD_GACHA_DRAW_REQ,{"pool_id":selected,"count":1}),true,25)
	var ten: Button = button(page,tr("TXT_DRAW_X10_D_DIAMONDS") % cfg.ten_cost,669,614,358,70,action.bind(C.CMD_GACHA_DRAW_REQ,{"pool_id":selected,"count":10}),true,25,true)
	var glint: ShaderMaterial = ShaderMaterial.new()
	glint.shader = preload("res://scripts/shaders/gold_calligraphy.gdshader")
	glint.set_shader_parameter("auto_sweep",true)
	glint.set_shader_parameter("extent",ten.size)
	ten.material = glint

func after_action(data: Dictionary) -> void:
	state.pity[selected] = data.pity_count
	var drops: Array = []
	for item: Dictionary in data.drops:
		drops.append({"kind":"fragment","id":item.item_id,"count":item.count})
	build()
	rewards_popup(tr("F17_ROLL" if selected==1 else "F17_FORGE"),drops)
