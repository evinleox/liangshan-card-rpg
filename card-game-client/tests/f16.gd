extends RefCounted

const Login = preload("res://scripts/login.gd")
const Hero = preload("res://scripts/modules/hero/hero_panel.gd")
const Stage = preload("res://scripts/shaders/hero_stage_bg.gdshader")

func _login(page: Login,check: Callable) -> void:
	check.call(page.realm.text==page.tr("REALM_ONE") and not page.realm.text.contains("["),"realm name only")
	check.call(page.lamp.is_visible_in_tree() and page.glow.visible,"status lamp and glow")
	page.realm.pressed.emit()
	var cards: Array[Button] = []
	for b: Button in page.modal.find_children("*","Button",true,false):
		if b.size.y>100:
			cards.append(b)
	check.call(cards.size()==2 and cards[0].position.y==cards[1].position.y and cards[0].position.x!=cards[1].position.x,"two realm columns")
	check.call(not page.custom.visible,"collapsed developer field")
	page._expand()
	check.call(page.address.is_visible_in_tree() and page.custom.get_parent().size.y>400,"expanded custom address")
	page._expand()
	check.call(not page.custom.visible and page.custom.get_parent().size.y<350,"compact server window")
	cards[1].pressed.emit()
	check.call(page.online and page.realm.text==page.tr("REALM_TWO"),"online realm")
	page._account()
	check.call(page.password.secret and page.password.editable,"online password")
	page.reveal.pressed.emit()
	check.call(not page.password.secret,"reveal")
	page.reveal.pressed.emit()
	check.call(page.password.secret,"mask")
	page._save_account()
	check.call(is_instance_valid(page.modal) and is_instance_valid(page.toast),"missing password feedback")
	page._select_realm(false)
	page._account()
	check.call(not page.password.editable and page.starter.visible,"offline trial")

func _hero(page: Hero,check: Callable) -> void:
	var shader: Shader = (page.hall.material as ShaderMaterial).shader
	check.call(shader==Stage and not shader.get_shader_uniform_list().is_empty(),"stage shader uniforms")
	check.call(not page.hall.texture.has_meta("placeholder") and page.hall.size==page.size,"full painted hall")
	for child: Node in page.page.get_children():
		if child is Panel:
			check.call(not child.get_rect().has_point(page.page.size/2),"unobstructed stage")
	check.call(page.roster.size()==10,"ten cards")
	for i: int in page.roster.size():
		var bust: Hero.Bust = page.roster[i].get_child(0) as Hero.Bust
		check.call(bust and bust.frame and bust.region.has_area() and not bust.portrait.has_meta("placeholder"),"portrait %d" % i)
		check.call((bust.material as ShaderMaterial).get_shader_parameter("fallen")==page.state.hero(bust.hero).is_empty(),"locked %d" % i)
	page.roster[2].pressed.emit()
	check.call(page.state.selected==1003 and page.upgrades[0].disabled,"locked preview")
	for slot: Button in page.slots:
		check.call(slot.find_child("GearArt",true,false)!=null,"empty slot watermark")
	page.roster[1].pressed.emit()
	check.call(page.slots.size()==10 and page.active_styles.size()==9,"gear and sets")
	check.call(page.skills.size()==4 and page.upgrades.size()==2,"skills and progression")
	for i: int in 2:
		page.upgrades[i].pressed.emit()
		check.call(is_instance_valid(page.modal),"upgrade dialog")
		page.close_modal()
	for bar: ProgressBar in page.page.find_children("*","ProgressBar",true,false):
		check.call(bar.size.y<=9,"compact progress")

func _bag(tree: SceneTree,page: Hero,check: Callable) -> void:
	page._bag()
	check.call(page.tabs.size()==5 and page.inventory.columns==4,"bag layout")
	var total: int = page.entries.size()
	var split: int = 0
	for kind: int in range(1,5):
		page.tabs[kind].pressed.emit()
		split += page.entries.size()
		var valid: bool = not page.entries.is_empty()
		for item: Dictionary in page.entries:
			if item.shard:
				valid = valid and kind==4
			else:
				var slot: int = item.gear.slot
				valid = valid and kind==(1 if slot==0 else (2 if slot<7 else 3))
		check.call(valid,"category %d" % kind)
	check.call(total==split and page.entries.size()==20,"all equipment and both shard types")
	var first: String = page.detail.get_node("ItemTitle").text
	(page.inventory.get_child(1) as Button).pressed.emit()
	check.call(page.choice==1 and first!=page.detail.get_node("ItemTitle").text,"live item detail")
	var amount: int = page.state.equips.size()
	page.action_button.pressed.emit()
	await tree.process_frame
	check.call(page.state.equips.size()==amount+1 and page.state.fragments(301001)==0,"forge via bag")
	page._bag()
	page.tabs[4].pressed.emit()
	for i: int in page.entries.size():
		if page.entries[i].hero and page.entries[i].spec.id==1003:
			page._inspect(i)
			break
	page.action_button.pressed.emit()
	await tree.process_frame
	check.call(not page.state.hero(1003).is_empty() and page.state.fragments(201003)==0,"recruit via bag")
	for equip: bool in [false,true]:
		page._bag()
		page.tabs[2].pressed.emit()
		check.call(page.action_button.text==page.tr("UI_EQUIP" if equip else "UI_UNEQUIP"),"gear action")
		page.action_button.pressed.emit()
		await tree.process_frame
		check.call((page.state.hero(1002).equip_uids[1]!=0)==equip,"wear state")
	page._bag()
	page.tabs[2].pressed.emit()
	page._inspect(6)
	check.call(page.action_button.text==page.tr("F16_SWAP"),"replace action")
	var uid: int = page.entries[6].gear.equip_uid
	page.action_button.pressed.emit()
	await tree.process_frame
	check.call(page.state.hero(1002).equip_uids[1]==uid,"replace item")

func run(tree: SceneTree,check: Callable) -> void:
	tree.change_scene_to_file(Login.LOGIN)
	await tree.scene_changed
	_login(tree.current_scene as Login,check)
	tree.change_scene_to_file(Login.HERO)
	await tree.scene_changed
	var page: Hero = tree.current_scene as Hero
	for i: int in 8:
		await tree.process_frame
	_hero(page,check)
	await _bag(tree,page,check)
	page.net.logout()
	print("F16: login, stage, cards, progression, five tabs, gear and shard actions checked")
