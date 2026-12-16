extends RefCounted

const Assets = preload("res://scripts/autoload/asset_manager.gd")
const InkTheme = preload("res://scripts/ui/ink_theme.gd")
const VFX = preload("res://scripts/battle/skill_vfx_player.gd")
const Skills = preload("res://assets/configs/skill_vfx.json")

static func verify(check: Callable) -> void:
	# A fresh manager outside the tree has no manifest overrides, so a cache cannot hide missing files.
	var assets: Assets = Assets.new()
	var paths: Array[String] = [
		"vfx/vfx_sheet_2x2.jpg","env/arena_floor.jpg","equips/slot_7_ring.png","equips/slot_8_necklace.png",
		"equips/slot_9_bracelet.png","ui/ui_frame_gold.png","ui/slot_frame_gold.png",
		"ui/btn_primary_gold.png","ui/btn_battle_crimson.png",
		"vfx/vfx_slash.png","vfx/vfx_lightning.png","vfx/vfx_whirlwind.png","vfx/vfx_pillar.png"
	]
	# Keep the inventory explicit and independent of the directory contents.
	for id: int in range(1001,1011):
		paths.append("heroes/hero_%d.png" % id)
		paths.append("weapons/weapon_%d.png" % id)
	check.call(paths.size()==33,"F6 art inventory")
	for path: String in paths:
		var local: String = "res://assets/art/"+path
		var art: Texture2D = assets.get_texture(path.get_file().get_basename(),local)
		var exists: bool = FileAccess.file_exists(local) or ResourceLoader.exists(local)
		check.call(exists and art!=null and not art.has_meta("placeholder") and art.get_width()>0 and art.get_height()>0,path)
		if path.begins_with("heroes/"):
			var raw: Image = assets._image(FileAccess.get_file_as_bytes(local))
			check.call(raw!=null and raw.detect_alpha()!=Image.ALPHA_NONE,path+" transparent")
	var skin: InkTheme = InkTheme.new()
	skin.setup(assets)
	for type_name: String in ["Panel","SlotFrame","GoldButton","BattleButton"]:
		var state: String = "normal" if type_name.ends_with("Button") else "panel"
		var style: StyleBoxTexture = skin.get_stylebox(state,type_name) as StyleBoxTexture
		check.call(style!=null and style.texture!=null and style.get_texture_margin(SIDE_LEFT)>0,type_name)
	var old: StyleBox = skin.get_stylebox("normal","BattleButton")
	assets.asset_updated.emit("btn_battle_crimson")
	check.call(old!=skin.get_stylebox("normal","BattleButton"),"live theme refresh")
	var seen: Dictionary = {}
	for cfg: Dictionary in Skills.data.values():
		var key: String = VFX.art_key(cfg)
		seen[key] = true
		if cfg.name.contains("雷"):
			check.call(key=="lightning",cfg.name)
	check.call(seen.size()==4,"four VFX textures")
	assets.free()
