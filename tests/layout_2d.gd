extends "res://tests/editor.gd"

func close_rect(a:Rect2,b:Rect2):
	return a.position.distance_to(b.position)<0.02 and a.size.distance_to(b.size)<0.02

func test():
	var mobile=ResourceLoader.exists("res://mobile.tscn")
	var scene="res://mobile.tscn" if mobile else "res://studio/main.tscn"
	var saved="--saved" in OS.get_cmdline_user_args()
	var design=Vector2i(390,844) if mobile else Vector2i(1366,820)
	root.size=design
	app=load(scene).instantiate()
	root.add_child(app)
	await frames(12)
	var group=app.get_node("Layout/Phone" if mobile else "Layout/Desktop")
	var bar=group.get_node("Транспорт")
	var play=bar.get_node("Пуск")
	var timeline=group.get_node("Таймлайн")
	name="Scene layout"
	check(app.scene_layout.profiles.size()==(4 if mobile else 1),"Device profiles")
	check(not play.visible and play.mouse_filter==Control.MOUSE_FILTER_IGNORE,"No second input layer")
	var baseline=Rect2(bar.home.position+play.home.position,play.home.size)
	if not saved:
		check(close_rect(region("play"),baseline),"Default layout")
		var start_rect=region("start")
		play.position+=Vector2(120,259) if mobile else Vector2(400,190)
		play.size+=Vector2(38,14)
		timeline.position+=Vector2(6,12)
		timeline.size-=Vector2(25,64)
		app.queue_redraw()
		await frames()
		check(close_rect(region("start"),start_rect),"Sibling stays still")
		check(close_rect(region("play"),play.get_global_rect()),"Local move and resize")
		bar.position.y+=9
		bar.size.x-=22
		app.queue_redraw()
		await frames()
	var actual=play.get_global_rect()
	check(play.changed() and bar.changed() and timeline.changed(),"Edited geometry")
	check(close_rect(region("play"),actual),"Button target follows parent")
	check(close_rect(region("start"),bar.get_node("В начало").get_global_rect()),"Child anchors follow bar")
	check(timeline.get_global_rect().encloses(app.plot),"Grid inside moved frame")
	check(absf(app.plot.end.x-timeline.get_global_rect().end.x)<2,"Grid width follows frame")
	check(app.target(baseline.get_center()).get("id")!="play","Original target removed")
	check(app.target(actual.end-Vector2(3,3)).get("id")=="play","New edge is clickable")
	var count=app.doc.data.notes.size()
	await tap_at(actual.get_center(),mobile)
	check(app.playing,"Start from new position")
	await tap_at(actual.end-Vector2(3,3),not mobile)
	check(not app.playing,"Pause at resized edge")
	check(count==app.doc.data.notes.size(),"No note below button")
	if mobile:
		for dims in [Vector2i(844,390),Vector2i(768,1024),Vector2i(1024,768)]:
			root.size=dims
			await frames(6)
			var path="PhoneWide" if dims.x==844 else ("Tablet" if dims.x==768 else "TabletWide")
			var alt=app.get_node("Layout/"+path+"/Транспорт/Пуск")
			check(close_rect(region("play"),alt.get_global_rect()),"Independent "+path)
		root.size=design
		await frames(6)
		check(close_rect(region("play"),actual),"Return to phone")
		var tray=group.get_node("Лента эффектов")
		tray.position.y-=18
		app.queue_redraw()
		await frames()
		check(close_rect(region("drawer"),tray.get_node("Меню").get_global_rect()),"Tray follows panel")
		await tap("drawer")
		check(app.dock.drawer,"Menu opens from moved tray")
		await tap("closeDock")
		check(not app.dock.drawer,"Menu closes")
	else:
		var project=group.get_node("Проект")
		project.position+=Vector2(9,16)
		app.queue_redraw()
		await frames()
		var input=project.get_node("Название").get_global_rect()
		# Spectrum snaps native text inputs to whole pixels.
		check(close_rect(app.spectrum.fields.title.get_global_rect(),Rect2(input.position.round(),input.size.floor())),"Native field tracks panel")
		await tap("builder",false)
		check(app.page=="builder","Builder")
		await tap("editor",false)
		check(close_rect(region("play"),actual),"Return to editor")
	print("LAYOUT ",passed.size()," passed, ",errors.size()," failed")
	app.queue_free()
	await frames()
	quit(0 if not errors else 1)
