extends "res://scripts/modules/gameplay.gd"

const Pools = preload("res://assets/configs/gacha.json")
var selected: int = 1

func _init() -> void:
	title = "MOD_GACHA"

func _select(id: int) -> void:
	if not busy:
		selected = id
		build()

func draw_panel() -> void:
	for i: int in 2:
		button(page,[tr("MOD_GACHA"),tr("TXT_WEAPON_SUMMON")][i],450+i*195,96,180,50,_select.bind(i+1),selected==i+1)
	var cfg: Dictionary = Data.find(Pools.data,selected)
	var p: Panel = panel(page,150,174,980,500)
	label(p,lang.content(cfg.name),0,15,980,56,27,PAPER)
	if selected == 2:
		for i: int in Data.HEROES.data.size():
			var spec: Dictionary = Data.weapon(int(Data.HEROES.data[i].id))
			var x: int = 44+i%5*182
			var y: int = 68+floori(i/5.0)*119
			gear_icon(p,spec,x+36,y,88)
			label(p,gear_name(spec),x,y+87,160,30,16,PAPER)
	else:
		for i: int in 5:
			var id: int = [1002,1007,1001,1008,1005][i]
			var r: Dictionary = {"kind":"hero","id":id}
			reward_icon(p,r,44+i*182,86,160)
			label(p,reward_name(r),44+i*182,248,160,40,18,PAPER)
	var known: bool = state.pity.has(selected) or net.mode==Network.Mode.MOCK
	var count: int = state.pity.get(selected,0)
	progress(p,92,318,796,count,int(cfg.pity))
	label(p,tr("TXT_SHARD_PACK_PITY_S_OF_D") % [str(count) if known else tr("TXT_PENDING"),cfg.pity],0,343,980,40,19,MINT)
	button(p,tr("TXT_DRAW_X1_D_DIAMONDS") % cfg.single_cost,130,406,333,62,action.bind(C.CMD_GACHA_DRAW_REQ,{"pool_id":selected,"count":1}))
	button(p,tr("TXT_DRAW_X10_D_DIAMONDS") % cfg.ten_cost,517,406,333,62,action.bind(C.CMD_GACHA_DRAW_REQ,{"pool_id":selected,"count":10}),true)

func after_action(data: Dictionary) -> void:
	state.pity[selected] = data.pity_count
	var drops: Array = []
	for item: Dictionary in data.drops:
		drops.append({"kind":"fragment","id":item.item_id,"count":item.count})
	build()
	rewards_popup(tr("TXT_SUMMON_RESULTS"),drops)
