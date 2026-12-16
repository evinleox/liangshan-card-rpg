extends "res://scripts/ui/page.gd"

const ENTRIES: Dictionary = {"campaign":"主线征战","arena":"竞技场","gacha":"聚义寻访","shop":"集市","monthlycard":"月卡","battlepass":"通行证","cross_boss":"跨服首领"}

func build() -> void:
	clear_page()
	header("退出登录",leave)
	var title: Label = label(page,"聚  义  厅",68,126,348,106,62,PAPER)
	title.add_theme_color_override("font_outline_color",DARK)
	title.add_theme_constant_override("outline_size",8)
	var line: Panel = panel(page,780,138,450,402)
	label(line,"出 战 阵 容",16,12,418,52,25,PAPER)
	for pos: int in range(1,6):
		var id: int = Data.find(state.formation(1),pos,"pos").get("hero_id",0)
		var name_text: String = Data.hero(id).get("name","空位")
		var y: int = 64+(pos-1)*48
		label(line,"%02d    %s" % [pos,"前排" if pos <= 2 else "后排"],22,y,130,48,17,MUTED)
		label(line,name_text,150,y,130,48,20,PAPER)
		label(line,"%s   %d星" % [state.hero(id).rarity,state.hero(id).star] if id else "—",292,y,138,48,18,MINT)
	button(line,"武将养成  ·  布阵",28,323,394,58,go.bind(HERO),true,22)
	button(page,"观战  ·  梁山擂台",80,453,230,58,go.bind("res://scenes/battle/battle_25d.tscn"),true,18,true)
	var i: int = 0
	for key: String in ENTRIES:
		var b: Button = button(page,ENTRIES[key],31+i*175,596,165,86,_entry.bind(key),false,21)
		if not state.modules.get(key,false):
			b.modulate = Color("838383")
		i += 1

func _entry(key: String) -> void:
	if not state.modules.get(key,false):
		get_node("/root/UIManager").show_error(PB.ErrorCode.ERR_MODULE_DISABLED)
		return
	var path: String = "res://scenes/modules/%s/%s_panel.tscn" % [key.replace("_",""),key.replace("_","")]
	if ResourceLoader.exists(path):
		go(path)
	else:
		notice(ENTRIES[key]+"  ·  敬请期待")
