extends "res://tests/editor.gd"

var mobile=ResourceLoader.exists("res://mobile.tscn")
var saved="--saved" in OS.get_cmdline_user_args()
var size0=Vector2i(390,844) if mobile else Vector2i(1366,820)
const D=preload("res://studio/design_layout.gd")

func altered(root_node):
	var packed=PackedScene.new()
	check(packed.pack(root_node)==OK,"pack")
	root_node.free()
	return packed

func test():
	name="2D"
	root.size=size0
	app=load("res://mobile.tscn" if mobile else "res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(8)
	await forms()
	await phase()
	app.queue_free()
	await frames()
	print("DESIGN ",passed.size()," passed, ",errors.size()," failed")
	quit(0 if not errors else 1)

func forms():
	var scene=load("res://ui/Menus.tscn")
	var menus=scene.instantiate()
	var changed=app.designs
	check(menus.get_child_count()>=(38 if mobile else 60),"menu count")
	for panel in menus.get_children():
		var keys={}
		for part in panel.get_children():
			if part.slot in keys: check(false,"duplicate "+part.slot)
			keys[part.slot]=true
		check(keys.has("head/Close") and keys.has("head/title"),panel.name)
	app.project_form()
	await frames(7)
	var before=app.fields.title.get_global_rect()
	var old=app.open_sheet.get_rect()
	var submit=app.open_sheet.find_child("Confirm",true,false).get_global_rect()
	var original=app.fields.artist.get_rect()
	app.dismiss()
	if saved:
		var open=menus.get_child(0)
		for button in open.get_children():
			if button.slot=="body/Открыть карту" and button.changed():
				app.file_menu()
				await frames(6)
				var actual=D.widgets(app)[button.slot]
				check(actual.size.distance_to(button.size)<1.1 and (actual.global_position-app.open_sheet.global_position).distance_to(button.position)<1.1,"saved button")
				app.dismiss()
	else: check(changed.menus.is_empty(),"unmodified natural forms")
	var panel=menus.get_node("Параметры карты")
	panel.position.y-=18
	for part in panel.get_children():
		if part.slot=="body/field/title":
			part.position+=Vector2(31,2)
			part.size.x-=54
		if part.slot=="foot/Confirm":
			part.position.x+=48
			part.size.x-=55
	changed.read_menu_scene(altered(menus))
	app.project_form()
	await frames(8)
	var field=app.fields.title
	check(absf(app.open_sheet.position.y-old.position.y+18)<1,"panel move")
	check(field.get_global_rect().position.distance_to(before.position+Vector2(31,-16))<1,"field move")
	check(absf(field.size.x-before.size.x+54)<1,"field resize")
	check(app.fields.artist.get_rect()==original,"unrelated control")
	var actual=app.open_sheet.find_child("Confirm",true,false).get_global_rect()
	check(absf(actual.position.x-submit.position.x-48)<1,"footer move")
	for i in 3:
		field.get_parent().queue_sort()
		await frames()
	check(absf(field.global_position.x-before.position.x-31)<1,"no drift")
	await tap_at(field.get_global_rect().get_center(),false)
	check(field.has_focus(),"field focus")
	field.text="2D edit"
	await tap_at(Vector2(submit.position.x+10,actual.get_center().y),false)
	check(app.open_sheet!=null,"no ghost submit")
	await tap_at(actual.get_center(),false)
	check(not app.open_sheet and app.doc.data.title=="2D edit","moved submit")
	app.project_form()
	await frames(5)
	root.size=Vector2i(343,315)
	await frames(7)
	check(Rect2(Vector2.ZERO,app.size).encloses(app.open_sheet.get_rect()),"small screen")
	var close=app.open_sheet.find_child("Close",true,false)
	await tap_at(close.get_global_rect().get_center(),false)
	check(not app.open_sheet,"close")
	root.size=size0
	await frames(6)

func phase():
	var scene=load("res://ui/PHASE.tscn")
	var editor=scene.instantiate()
	var changed=app.designs
	changed.read_phase_scene(scene)
	for key in changed.profiles:
		if not saved: check(changed.profiles[key].panels.is_empty(),"untouched "+key)
	var group=editor.get_child(0)
	var deck=group.get_node("Транспорт")
	var play=deck.get_node("Пуск")
	var old=play.home.get_center()/deck.home.size
	if not saved or D.anchored(play,deck.size).position.distance_to(play.home.position)<0.01:
		var shift=deck.size.x*0.15-play.home.position.x
		play.offset_left+=shift
		play.offset_right+=shift+17
		deck.size.y+=6
		group.get_node("Секвенсор").position.y+=12
		group.get_node("Секвенсор").size.y-=20
	var target=D.anchored(play,deck.size).get_center()/deck.size
	changed.read_phase_scene(altered(editor))
	var m=app.modules
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(m.validate(pkg),"manifest")
	m.register(pkg,path,FileAccess.get_sha256(path))
	m.open(pkg.id)
	await frames(25)
	check(m.workers.size()==(2 if mobile else 4),"workers")
	for key in m.workers:
		var worker=m.workers[key]
		check(worker.received>0 and not worker.failure,"first draw "+key)
		check(worker.position.y>=app.board.top,"trusted bar "+key)
	var w=m.workers.deck
	check(w.design_controls.has("play"),"play bound")
	check((app.board.boxes.score.size.y+app.board.boxes.score.position.y)<=app.size.y,"score fits")
	var center=w.position+w.size*target
	var drawn=false
	for op in w.canvas.ops:
		if op[0]=="c" and Vector2(op[4][0],op[4][1]).distance_to(w.size*target)<1.1: drawn=true
	check(drawn,"play glyph at new position")
	await tap_at(w.position+w.size*old,mobile)
	await frames(9)
	check(not app.playing,"old play inactive")
	await tap_at(center,mobile)
	await frames(10)
	check(app.playing,"play moved")
	await tap_at(center,mobile)
	await frames(10)
	check(not app.playing,"pause moved")
	for dims in ([Vector2i(844,390),Vector2i(768,1024),Vector2i(1024,768)] if mobile else [Vector2i(768,860)]):
		root.size=dims
		await frames(10)
		check(w.design_controls.is_empty(),"other profile "+str(dims))
	root.size=size0
	await frames(10)
	check(w.design_controls.has("play"),"restore profile")
	m.leave()
	await frames(4)
	check(m.active=="" and m.workers.is_empty(),"exit")
