extends Control

const Assets = preload("res://scripts/autoload/asset_manager.gd")
const Rig = preload("res://scripts/hero/hero_rig_2d.gd")
var manager: Assets
var art: Texture2D
var rig: Rig
var automatic: float
var pulses: int = 0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var hero_id: int
var facing_left: bool = false
var idle: bool = true

func _update(key: String) -> void:
	if key!="hero_%d" % hero_id:
		return
	art = manager.get_texture(key,"res://assets/art/heroes/%s.png" % key)
	if rig:
		rig.free()
	rig = Rig.new()
	add_child(rig)
	rig.setup(hero_id,art)
	_layout()
	if not idle:
		rig.locomotion(true)

func _layout() -> void:
	if not rig or rig.dimensions.y<=0:
		return
	# Reserve room for raised hands above the rest pose without moving the feet.
	var factor: float = minf(size.x/rig.dimensions.x,size.y*0.89/rig.dimensions.y)
	rig.position = Vector2(size.x*0.5,size.y)
	rig.scale = Vector2(-factor if facing_left else factor,factor)

func face(left: bool) -> void:
	facing_left = left
	_layout()

func walk(moving: bool) -> void:
	idle = not moving
	rig.locomotion(moving)

func setup(id: int,source: Assets = null) -> void:
	hero_id = id
	manager = source if source else get_node("/root/AssetManager")
	manager.asset_updated.connect(_update)
	resized.connect(_layout)
	_update("hero_%d" % id)
	automatic = rng.randf_range(4.0,6.0)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = tr("TXT_TAP_FOR_ACTION")

func _gui_input(event: InputEvent) -> void:
	if event.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		trigger()
		accept_event()

func trigger() -> void:
	pulses += 1
	automatic = rng.randf_range(4.0,6.0)
	rig.flourish()

func _process(delta: float) -> void:
	if idle and rig:
		automatic -= delta
		if automatic<=0:
			trigger()
