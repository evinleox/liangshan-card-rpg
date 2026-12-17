extends RefCounted

const Game = preload("res://scripts/modules/gameplay.gd")
const Gacha = preload("res://scripts/modules/gacha/gacha_panel.gd")
const InkTheme = preload("res://scripts/ui/ink_theme.gd")
const Assets = preload("res://scripts/autoload/asset_manager.gd")
const BACKGROUNDS: Dictionary = {
	"gacha":"bg_login","campaign":"bg_login","monthlycard":"bg_login",
	"arena":"battle_arena_stage_25d","crossboss":"battle_arena_stage_25d",
	"shop":"town_panorama_25d","battlepass":"town_panorama_25d"
}

func _painted(style: StyleBox) -> bool:
	return style is StyleBoxTexture and style.texture!=null and not style.texture.has_meta("placeholder") and style.get_texture_margin(SIDE_LEFT)>0

func _skin(root: Node,check: Callable) -> void:
	for panel: Panel in root.find_children("*","Panel",true,false):
		check.call(_painted(panel.get_theme_stylebox("panel")),"painted panel "+str(panel.get_path()))
	for button: Button in root.find_children("*","Button",true,false):
		check.call(button.get_theme_font("font")==InkTheme.brush_font(),"brush button "+button.text)
		for mode: String in ["normal","pressed","disabled"]:
			check.call(_painted(button.get_theme_stylebox(mode)),mode+" "+button.text)
	for meter: ProgressBar in root.find_children("*","ProgressBar",true,false):
		check.call(_painted(meter.get_theme_stylebox("background")) and _painted(meter.get_theme_stylebox("fill")),"painted progress")
	for caption: Label in root.find_children("*","Label",true,false):
		check.call(caption.get_theme_font("font") in [InkTheme.body_font(),InkTheme.brush_font()],"theme typography")

func _backdrop(view: Game,module: String,check: Callable) -> void:
	var key: String = "ui_"+module
	var original: Texture2D = view.backdrop.texture
	check.call(view.background_key==key and original.resource_path=="res://assets/art/env/%s.jpg" % BACKGROUNDS[module],module+" scenic background")
	check.call(view.backdrop.size==view.size and (view.backdrop.material as ShaderMaterial).shader==Game.Focus,module+" focus")
	check.call(view.heading.get_theme_font("font")==InkTheme.brush_font() and view.theme.default_font==InkTheme.body_font(),module+" fonts")
	# Simulate publication without touching the player's persistent cache.
	var assets: Assets = view.get_node("/root/AssetManager")
	var replacement: Texture2D = assets.get_texture("hero_1002","res://assets/art/heroes/hero_1002.png")
	assets._textures[key] = replacement
	assets.asset_updated.emit(key)
	check.call(view.backdrop.texture==replacement,module+" live replacement")
	assets._textures[key] = original
	assets.asset_updated.emit(key)
	check.call(view.backdrop.texture==original,module+" restoration")

func _button(view: Game,caption: String) -> Button:
	for b: Button in view.page.find_children("*","Button",true,false):
		if b.text==caption:
			return b
	return null

func _draws(tree: SceneTree,view: Gacha,check: Callable) -> void:
	check.call(view.page.find_children("*","Panel",true,false).size()==5,"five featured cards")
	_button(view,view.tr("F17_WEAPON")).pressed.emit()
	check.call(view.selected==2 and view.page.find_children("GearArt","",true,false).size()==10,"ten weapons")
	var cfg: Dictionary = Game.Data.find(Gacha.Pools.data,view.selected)
	var ten: Button = _button(view,view.tr("TXT_DRAW_X10_D_DIAMONDS") % cfg.ten_cost)
	check.call(ten.material is ShaderMaterial and ten.material.get_shader_parameter("auto_sweep"),"gold sweep")
	var before: int = view.state.player.diamond
	ten.pressed.emit()
	for i: int in 8:
		await tree.process_frame
	check.call(before-view.state.player.diamond==cfg.ten_cost and view.state.pity.has(2),"weapon draw transaction")
	check.call(is_instance_valid(view.modal) and view.modal.find_children("GearArt","",true,false).size()==10,"ten reveals")
	if is_instance_valid(view.modal):
		_skin(view.modal,check)
		view.close_modal()

func run(tree: SceneTree,check: Callable) -> void:
	for module: String in BACKGROUNDS:
		tree.change_scene_to_file("res://scenes/modules/%s/%s_panel.tscn" % [module,module])
		await tree.scene_changed
		for i: int in 9:
			await tree.process_frame
		var view: Game = tree.current_scene as Game
		check.call(not view.busy and not view.blocked,module+" loaded")
		_backdrop(view,module,check)
		_skin(view.page,check)
		match module:
			"gacha": await _draws(tree,view as Gacha,check)
			"campaign":
				check.call(view.page.has_node("Route") and _button(view,view.tr("TXT_LOCKED")).disabled,"route and locks")
			"arena","crossboss":
				var medals: int = 0
				for node: TextureRect in view.page.find_children("*","TextureRect",true,false):
					if node.texture is AtlasTexture and node.size==Vector2(53,53):
						medals += 1
				var rows: Array = view.info[Game.C.CMD_ARENA_RANK_RESP if module=="arena" else Game.C.CMD_CROSS_BOSS_RANK_RESP].entries
				check.call(medals==mini(3,rows.size()) and medals>0,module+" medal count")
				if module=="crossboss":
					_button(view,view.tr("F17_TITLES")).pressed.emit()
					_skin(view.modal,check)
			"shop":
				var grid: GridContainer = view.page.find_children("*","GridContainer",true,false)[0]
				check.call(grid.columns==3 and grid.get_child_count()==view.info[Game.C.CMD_SHOP_LIST_RESP].goods.filter(func(g: Dictionary) -> bool: return g.tab=="general").size(),"shelf grid")
			"battlepass":
				check.call(_button(view,view.tr("TXT_LOCKED")).disabled and not _button(view,view.tr("UI_CLAIM")).disabled,"two reward tracks")
			"monthlycard":
				check.call(view.page.find_children("*","Panel",true,false).size()==2 and _button(view,view.tr("F17_CLAIM")).disabled,"two inactive passes")
	tree.root.get_node("NetClient").logout()
	print("F17: seven painted scenes, live backdrops, typography, cards, medals and reward controls checked")
