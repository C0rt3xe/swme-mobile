extends "res://tests/editor.gd"

func shot(tag):
	var folder=OS.get_environment("SWME_CAPTURE_DIR")
	if not folder or DisplayServer.get_name()=="headless": return
	# Capture resting views, independent of frame rate and tween duration.
	for i in 45:
		if not app.dock.transitions.values().any(func(t): return t.is_running()): break
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(tag+".png"))

func has(id):
	return app.targets.any(func(t):return t.id==id)

func resize(w,h):
	root.size=Vector2i(w,h)
	await frames(6)

func finger(p,down,index=0,cancel=false):
	var e=InputEventScreenTouch.new()
	e.position=p
	e.pressed=down
	e.index=index
	e.canceled=cancel
	root.push_input(e,true)

func slide(p,index=0):
	var e=InputEventScreenDrag.new()
	e.position=p
	e.index=index
	root.push_input(e,true)

func swipe(a,b,cancel=false):
	finger(a,true)
	for i in range(1,7):
		slide(a.lerp(b,i/6.0))
		await process_frame
	finger(b,false,0,cancel)
	await frames()

func check_portrait_bar():
	var area=Rect2(0,0,app.size.x,app.ruler.position.y)
	check(area.size.y<=164,"Три ряда до звуковой волны")
	var controls=[]
	for id in ["settings","zoomBar","files","start","play","toEnd","rate","sync","grid","division","pen","hand","take","selectAll","deleteMenu","generate"]:
		var r=region(id)
		check(area.encloses(r) and r.size.x>=39 and r.size.y>=48 and app.target(r.get_center()).get("id")==id,"Область нажатия "+id)
		for prev in controls:
			if r.grow(-0.1).intersects(prev): check(false,"Перекрытие кнопки "+id)
		controls.append(r)
	if app.size==Vector2(390,844):
		check(app.track_view.size.y>=470 and app.row_region(10,app.row_height).size.y>=42,"Видны все стрелки и первый ряд событий")
	if app.size==Vector2(320,568):
		check(app.track_view.size.y>=300,"На коротком экране место отдано дорожкам")

func test_portrait_bar():
	name="Управление в портрете"
	var zoom0=app.zoom
	var snap0=app.doc.snapping
	var division0=app.doc.division
	var notes0=app.doc.data.notes.size()
	await tap("zoomBar")
	check(app.zoom>180,"Масштаб рядом с названием")
	await tap("grid")
	check(app.doc.snapping!=snap0,"Привязка к сетке")
	await tap("grid")
	await tap("division")
	check(app.doc.division!=division0 and app.doc.snapping==snap0,"Деление сетки")
	await tap("hand")
	check(app.hand,"Панорама")
	await tap("pen")
	check(not app.hand and app.doc.data.notes.size()==notes0,"Правка без вставки ноты")
	app.doc.division=division0
	app.zoom=zoom0
	app.pan_to(0)
	await frames()

func test():
	root.size=Vector2i(390,844)
	app=load("res://mobile.tscn").instantiate()
	root.add_child(app)
	await frames(24)
	var d=app.doc
	name="Мобильная сцена"
	check(app.fixed_layout and not has("builder"),"Фиксированный вид")
	check(d.data.notes.size()==69 and app.wave.size()>500,"Пример с музыкой")
	await test_preview_open()
	await test_portrait_bar()
	app.seek_to(1.36)
	await frames()
	for dims in [Vector2i(390,844),Vector2i(320,568),Vector2i(375,812),Vector2i(768,1024),Vector2i(1024,768),Vector2i(844,390),Vector2i(740,360),Vector2i(568,320)]:
		await resize(dims.x,dims.y)
		name=str(dims)
		var wide=dims.x>dims.y
		check(not app.preview_large and not app.game_panel.visible and app.editing_tracks(),"Поворот оставляет монтаж")
		check(is_equal_approx(app.time,1.36),"Позиция аудио")
		check(d.data.notes.size()==69 and d.chosen.size()==1,"Карта и выделение")
		check(not has("builder") and not has("inspect"),"Без конструктора и инспектора")
		app.track_scroll=0
		app.queue_redraw()
		await frames()
		if not wide: check_portrait_bar()
		if app.scroll_limit()>=app.bar_height:
			check(not has("addFX") and not has("rows") and not app.track_bar.has_area(),"Полоса за нижней границей таймлайна")
			check(app.plot==app.track_view,"Сверху всю высоту занимают дорожки")
		await shot("screen-%dx%d"%[dims.x,dims.y])
		app.track_scroll=app.scroll_limit()
		app.queue_redraw()
		await frames()
		for id in ["play","start","drawer","more","catalog","files","settings","toEnd","pen","hand","take","generate","selectAll","deleteMenu"]:
			check(has(id) and app.target(region(id).get_center()).get("id")==id,"Кнопка "+id)
		check(is_equal_approx(app.row_region(app.row_count()-1,44).end.y,app.track_bar.position.y) and is_equal_approx(app.track_bar.end.y,app.overview.position.y),"Кнопки сразу после последней строки FX")
		check(app.row_at(app.track_bar.get_center())==-1,"Кнопки вне области постановки нот")
		await shot("bottom-%dx%d"%[dims.x,dims.y])
		for id in ["addFX","plot","ruler","rows"]:
			check(has(id) and Rect2(Vector2.ZERO,app.size).encloses(region(id)),"В границах "+id)
		if not wide: check(has("trayItem"),"Лента")
		await tap("drawer")
		check(app.dock.drawer and has("dockTab"),"Открыть меню")
		await tap_at(region("dockTab",0).get_center())
		check(not app.preview_large and app.game_panel.visible and app.preview_rect.size.y<app.size.y and app.preview_rect.size.x<app.size.x,"Превью только в меню")
		await shot("view-%dx%d"%[dims.x,dims.y])
		await tap_at(region("dockTab",1).get_center())
		check(not app.game_panel.visible and has("eventJump"),"Список событий")
		await tap_at(region("dockTab",2).get_center())
		check(has("project") and has("audio"),"Уровень")
		await tap_at(region("dockTab",3).get_center())
		check(has("helpMobile") and has("modules"),"Справка")
		await tap("closeDock")
		check(not app.dock.drawer and not app.game_panel.visible,"Закрыть меню")
		await tap("catalog")
		check(app.dock.palette and app.spectrum.fields.search.is_visible_in_tree(),"Поиск")
		await tap_at(region("filter",2).get_center())
		check(has("catalogPick") and not region("catalogPick","SHAKE").size.is_zero_approx(),"Фильтр событий")
		await tap_at(region("filter",0).get_center())
		await shot("palette-%dx%d"%[dims.x,dims.y])
		await tap("closeDock")
		if wide:
			app.track_scroll=0
			await tap("rail")
			await tap("bar")
			check(not has("pen") and not has("play") and has("drawer"),"Только таймлайн")
			await shot("focus-%dx%d"%[dims.x,dims.y])
			await tap("rail")
			await tap("bar")
			check(has("play") and has("pen"),"Возврат кнопок")
	await resize(390,844)
	await tap("more")
	await shot("mobile-menu")
	app.dismiss()
	await frames()
	name="Жесты на телефоне"
	check(app.editing_tracks(),"Портрет после серии поворотов")
	app.action("builder")
	app.action("advanced")
	app.load_path("res://examples/Orbit.swui")
	check(not app.board.working and app.page=="editor","Нет обхода запрета конструктора")
	app.notice_text=""
	app.more_menu()
	await frames()
	for key in ["files","export","assembly","modules","settings","inspect","palette","project","report","rhythm","generate"]:
		check(app.form_stack.find_child("Mobile_"+key,true,false)!=null,"Меню "+key)
	await button(app.form_stack.find_child("Mobile_assembly",true,false))
	check(app.page=="assembly" and has("editor"),"Открыть сборку")
	await tap("editor")
	await swipe(region("more").get_center(),region("more").get_center()-Vector2(0,70))
	check(app.sheet_type=="mobileMenu","Меню свайпом")
	app.dismiss()
	await frames()
	await tap("start")
	check(app.time==0,"В начало")
	await tap("play")
	await frames(6)
	check(app.playing,"Пуск")
	await swipe(app.ruler.get_center(),app.ruler.get_center()+Vector2(24,0),true)
	check(app.playing and not app.dragging,"Прерванная перемотка не ставит трек на паузу")
	await tap("play")
	check(not app.playing,"Пауза")
	await tap("start")
	d.load_map({"notes":[],"events":[],"bpm":120})
	app.zoom=100
	app.offset=0
	await frames()
	var pan=app.plot.get_center()
	await swipe(pan,pan-Vector2(80,60))
	check(app.track_scroll>0 and abs(app.offset-0.8)<0.01 and not d.data.notes,"Сдвиг сетки по двум осям")
	await swipe(pan,pan+Vector2(90,80))
	check(app.track_scroll==0 and app.offset==0 and not d.data.notes,"Обратный сдвиг")
	finger(pan-Vector2(40,0),true)
	finger(pan+Vector2(40,0),true,1)
	slide(pan+Vector2(100,0),1)
	finger(pan+Vector2(100,0),false,1)
	finger(pan-Vector2(40,0),false)
	await frames()
	check(app.zoom>150 and not d.data.notes,"Масштаб двумя пальцами без лишней ноты")
	app.zoom=100
	app.pan_to(0)
	await frames()
	await tap_at(Vector2(app.plot.position.x+100,app.row_region(1,44).get_center().y))
	check(d.chosen.size()==1 and d.chosen[0].type=="UP" and is_equal_approx(d.chosen[0].time,1.0),"Касание на 1 с")
	await tap("undo")
	check(not d.data.notes,"Отмена касания")
	await tap("redo")
	check(d.data.notes.size()==1,"Повтор касания")
	var note=region("object",d.data.notes[0]).get_center()
	await tap_at(note)
	await tap_at(note)
	check(app.open_sheet!=null and app.fields.has("time"),"Правка двойным касанием")
	app.dismiss()
	await frames()
	var fx=region("trayItem","FX_WAVE").get_center()
	var hidden_bar=app.track_bar
	var bottom=Vector2(app.plot.position.x+275,app.plot.end.y-app.row_height/2)
	check(not app.row_region(11,44).has_area(),"Эффекты ниже нот")
	await swipe(fx,bottom,true)
	check(app.row_region(11,44).has_area() and not d.data.events,"Скрытый FX показывается при перетаскивании")
	check(not hidden_bar.has_area() and app.track_bar.has_area() and is_equal_approx(app.row_region(9,44).end.y,app.row_region(10,44).position.y),"EV идёт сразу за нотами, панель появилась после FX")
	var dest=Vector2(app.plot.position.x+275,app.row_region(11,44).get_center().y)
	await swipe(fx,dest,true)
	check(not d.data.events and not app.dragging,"Отмена пальцем")
	await swipe(fx,Vector2(128,app.row_region(10,44).get_center().y))
	check(not d.data.events,"Эффект не попадает в события")
	await swipe(fx,dest)
	check(d.data.events.size()==1 and d.chosen[0].type=="FX_WAVE" and abs(d.chosen[0].time-2.75)<0.001,"Диагональный перенос эффекта")
	check(app.tray_scroll==0,"Лента не сдвинулась от диагонального переноса")
	await tap("addFX")
	check(d.rows==[1,2] and has("undo"),"Создать FX 2")
	var p=Vector2(app.plot.position.x+275,app.row_region(11,44).get_center().y)
	if d.data.events:
		var fxobj=d.data.events[0]
		p=region("object",fxobj).get_center()
		await swipe(p,Vector2(app.plot.position.x+125,app.row_region(12,44).get_center().y))
		check(app.Core.row_of(fxobj)==1 and abs(fxobj.time-1.0)<0.01,"Между рядами за центр")
		var r=region("object",fxobj)
		var edge=Vector2(r.end.x-7,r.get_center().y)
		await swipe(edge,edge+Vector2(100,0))
		check(abs(fxobj.duration-1.5)<0.01,"За правый край")
		r=region("object",fxobj)
		edge=Vector2(r.position.x+7,r.get_center().y)
		await swipe(edge,edge+Vector2(25,0))
		check(abs(fxobj.duration-1.25)<0.01 and abs(fxobj.time-1.25)<0.01,"За левый край")
		await swipe(region("object",fxobj).get_center(),app.tray.get_center())
		check(abs(fxobj.time-1.25)<0.01,"Отпускание вне дорожки")
		await tap("undo")
		check(abs(d.data.events[0].duration-1.5)<0.01,"Отмена растягивания")
		await tap("redo")
		check(abs(d.data.events[0].duration-1.25)<0.01,"Возврат длины")
		await shot("mobile-fx")
	var scroll_start=region("trayItem","FX_RGB_SPLIT").get_center()
	await swipe(scroll_start,scroll_start-Vector2(185,0))
	check(app.tray_scroll>=180 and d.data.events.size()==1,"Листание без вставки")
	await tap("events")
	check(not app.tab_fx and app.tray_scroll==0,"Переключить ленту на события")
	await swipe(region("trayItem","SHAKE").get_center(),Vector2(148,app.row_region(10,44).get_center().y))
	check(d.data.events.size()==2 and d.chosen[0].type=="SHAKE","Событие на EV")
	for i in range(3,9):
		await tap("addFX")
		check(d.rows[1]==i and app.row_region(10+i,44).has_area(),"Показывать новый FX "+str(i))
	check(not has("addFX"),"Восемь рядов")
	var row_scroll=app.track_scroll
	await swipe(app.plot.end-Vector2(28,14),app.plot.end-Vector2(28,-53))
	check(app.track_scroll<row_scroll,"Прокрутка общей сетки за нижние дорожки")
	check(app.store_slot(3),"Сохранить карту")
	app.load_path(app.local_slot(3))
	check(d.rows==[1,8] and d.data.events.size()==2 and d.data.notes.size()==1,"Открыть карту со слоями")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(app.local_slot(3)))
	app.example()
	await frames(18)
	name="Планшет"
	await resize(768,1024)
	check(has("grid") and has("rate") and has("division"),"Дополнительные кнопки планшета")
	await tap("grid")
	check(not d.snapping,"Привязка")
	await tap("grid")
	await tap("rate")
	check(app.rate>1,"Смена скорости")
	await tap("play")
	await resize(1024,768)
	check(app.playing and not app.game_panel.visible,"Монтаж без паузы при повороте")
	await tap("drawer")
	await tap_at(region("dockTab",0).get_center())
	check(app.playing and app.game_panel.visible,"Встроенное превью без паузы")
	await tap("play")
	check(not app.playing,"Пауза в превью")
	await tap("dockSeek")
	check(abs(app.time-app.duration/2)<0.001,"Перемотать в середину")
	await tap("start")
	check(app.time==0,"Вернуться к началу")
	await tap("closeDock")
	await test_dock()
	await test_scrolling()
	await resize(390,844)
	check(not app.game_panel.visible and not app.playing,"Вернуться в редактор")
	await test_phase()
	print("MOBILE ",passed.size()," passed, ",errors.size()," failed")
	var out="user://mobile-"+str(Time.get_ticks_usec())+".json"
	Files.save_text(out,JSON.stringify({"pass":passed,"fail":errors},"  "))
	print("RESULT ",ProjectSettings.globalize_path(out))
	quit(1 if errors else 0)

func test_preview_open():
	name="Первый запуск превью Polar Orbit"
	check(not app.game_panel.visible and not is_instance_valid(app.game.scene),"До открытия игровая сцена не создана")
	check(app.screen.size==Vector2i(540,960) and app.screen.size_2d_override_stretch,"Разрешение мобильного буфера")
	check(app.screen.get_visible_rect().size==Vector2(1080,1920),"Исходная система координат")
	await tap("drawer")
	await tap_at(region("dockTab",0).get_center())
	await frames(5)
	check(app.game_panel.visible and not app.pending_reload and is_instance_valid(app.game.scene),"Первый кадр")
	if not is_instance_valid(app.game.scene): return
	var scene_id=app.game.scene.get_instance_id()
	var background=app.game.manager._background_viewport()
	check(background.size.x<=550 and background.size.y<=970,"Уменьшенный буфер фона")
	check(background.render_target_update_mode==SubViewport.UPDATE_WHEN_PARENT_VISIBLE,"Фон зависит от игрового экрана")
	check(app.game.snapshot().total==69,"Загрузились все ноты")
	await shot("preview-first")
	for i in 6:
		await tap_at(region("dockTab",1).get_center())
		check(not app.game_panel.visible and app.screen.render_target_update_mode==SubViewport.UPDATE_DISABLED,"Остановка вывода "+str(i))
		app.seek_to((i+1)*0.05)
		await tap_at(region("dockTab",0).get_center())
		check(app.game.scene.get_instance_id()==scene_id and is_equal_approx(app.time,app.game.position_seconds),"Возврат без пересборки "+str(i))
	await tap("closeDock")
	check(app.doc.add("UP",11.437,true),"Изменить карту при скрытой вкладке")
	await tap("drawer")
	await frames(4)
	check(app.game.scene.get_instance_id()!=scene_id and app.game.snapshot().total==70,"Обновить игровую сцену после изменения карты")
	await tap("closeDock")
	app.example()
	await frames(14)
	app.action("settings")
	await frames(3)
	check(app.fields.has("reduce_motion"),"Настройка движения")
	app.fields.reduce_motion.button_pressed=true
	await submit()
	await tap("drawer")
	check(app.dock.motion.drawer==1.0 and not app.dock.transitions.values().any(func(t):return t.is_running()),"Без движения в экономном режиме")
	await tap_at(region("dockTab",3).get_center())
	check(app.dock.motion.tab==3 and app.dock.tab==3,"Мгновенная смена вкладки")
	await tap("closeDock")
	app.prefs.reduce_motion=false
	app.dock.select_tab(1)
	app.dock.select_tab(2)
	app.dock.select_tab(0)
	app.dock.select_tab(1)
	# The menu must finish opening even when screenshot capture is disabled.
	for i in 50:
		await process_frame
		if not app.dock.transitions.values().any(func(t): return t.is_running()): break
	await frames()
	await shot("motion-rest")
	check(app.dock.tab==1 and app.dock.motion.tab==1.0 and not app.game_panel.visible,"Прерывание переходов")
	await tap("closeDock")

func test_scrolling():
	name="Горизонтальный таймлайн"
	app.notice_text=""
	await resize(568,320)
	app.dock.row_scale=1.0
	app.seek_to(2.5)
	await frames()
	check(not app.track_bar.has_area() and not has("rows"),"Сверху нет кнопок последней строки")
	var count=app.doc.data.notes.size()
	var point=Vector2(app.plot.position.x-18,app.plot.end.y-18)
	for i in 4:
		await swipe(point,point-Vector2(0,app.plot.size.y-36))
	check(app.track_scroll>0 and app.row_region(11,44).has_area(),"От нот до FX свайпом")
	check(app.track_bar.has_area() and has("rows") and app.doc.data.notes.size()==count,"Полоса появилась при прокрутке без новых нот")
	await shot("scroll-568x320")
	var start=app.track_bar.get_center()
	var from=app.track_scroll
	await swipe(start,start+Vector2(0,54))
	check(app.track_scroll<from and not app.track_bar.has_area() and not app.dock.palette,"Свайп прямо за панель уводит её за край без открытия палитры")
	for i in 4:
		await swipe(point-Vector2(0,app.plot.size.y-36),point)
	check(app.track_scroll==0 and app.row_region(0,44).has_area() and not has('addFX'),"От FX обратно к первой ноте")
	await shot("top-568x320")
	await tap("play")
	await frames(5)
	var x=app.time-app.offset
	var first=app.offset
	await frames(12)
	check(app.offset>first and abs(app.time-app.offset-x)<0.01,"Сетка движется под курсором")
	await tap("play")
	app.follow=false
	first=app.offset
	await tap("play")
	await frames(8)
	check(is_equal_approx(first,app.offset),"Выключенное слежение сохраняет позицию")
	await tap("play")
	app.follow=true
	await tap("start")

func test_dock():
	name="Встроенные панели"
	await tap("drawer")
	await tap_at(region("dockTab",1).get_center())
	var event=app.doc.data.events[0]
	await tap("eventJump")
	check(not app.dock.drawer and app.doc.chosen[0]==event and is_equal_approx(app.time,event.time),"Переход к событию из списка")
	await tap("selectAll")
	check(app.doc.chosen.size()==app.doc.data.notes.size()+app.doc.data.events.size(),"Выделить всю карту")
	await tap("selectAll")
	check(not app.doc.chosen,"Снять выделение")
	await tap("hand")
	check(app.hand,"Включить панораму")
	await tap("pen")
	check(not app.hand and not app.multi,"Вернуться к правке")
	await tap("toEnd")
	check(is_equal_approx(app.time,app.duration) and not app.playing,"К концу песни")
	await tap("start")
	var row=app.row_height
	await tap("heightBar")
	check(app.row_height>row,"Высота дорожек Y")
	await tap("zoomBar")
	check(app.zoom>180,"Масштаб X")
	await tap("drawer")
	await tap_at(region("dockTab",1).get_center())
	await tap_at(Vector2(app.size.x-235,88))
	check(app.dock.palette and app.dock.drawer,"Палитра и меню рядом")
	await shot("combined")
	if app.dock.palette:
		var search=app.spectrum.fields.search
		search.grab_focus()
		search.text="тряс"
		await frames(6)
		check(app.targets.filter(func(t):return t.id=="catalogPick").size()==1,"Фильтр по части названия")
		await tap_at(region("catalogPick","SHAKE").get_center())
		check(app.brush=="SHAKE" and not app.tab_fx and not app.dock.drawer and not app.dock.palette,"Выбрать кисть по результату")
	await tap("drawer")
	await tap_at(region("dockTab",0).get_center())
	app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames()
	check(not app.dock.drawer and not app.game_panel.visible,"Системная кнопка «Назад» закрывает панель")
	await tap("drawer")
	app.example()
	await frames(12)
	check(not app.dock.drawer and not app.game_panel.visible and app.editing_tracks(),"Загрузка карты в альбомной ориентации")
	await tap("take")
	check(app.sheet_type=="record","Запись тапами")
	app.dismiss()
	await frames()

func test_phase():
	name="Мобильный PHASE"
	var m=app.modules
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	check(m.validate(pkg),"Проверка манифеста")
	m.register(pkg,path,FileAccess.get_sha256(path))
	m.open(pkg.id)
	await frames(25)
	check(m.active==pkg.id and not has("builder") and has("leaveUI"),"Открытие без конструктора")
	check(m.workers.size()==2 and m.workers.has("score") and m.workers.has("deck"),"Только транспорт и секвенсор")
	check(not app.board.parts.has("scope") and not app.board.parts.has("edit"),"Радар и инспектор исключены")
	check(app.board.boxes.score.size.y>app.size.y*0.7,"Секвенсор занимает освободившуюся высоту")
	check(pkg.layout.compact.children.size()==4,"Оригинал пакета не изменён")
	await tap("more")
	check(app.sheet_type=="phaseTools","Инструменты PHASE")
	var fx_buttons=app.form_stack.get_children().filter(func(n):return n is Button and n.text=="Эффекты")
	check(fx_buttons.size()==1,"Доступ к палитре")
	if fx_buttons:
		await button(fx_buttons[0])
		var buttons=app.form_stack.get_children().filter(func(n):return n is Button)
		check(buttons.size()>=15,"Список эффектов")
		await button(buttons[0])
		check(m.options[pkg.id].get("fxbrush")=="FX_DUOTONE","Смена кисти")
	await tap("restoreUI")
	await frames(12)
	check(not m.workers.has("scope") and not m.workers.has("edit"),"Откат сохраняет мобильную раскладку")
	for id in ["modules","restoreUI","undo","settings"]:
		check(has(id) and app.target(region(id).get_center()).get("id")==id,"Доступ к "+id)
	check(m.workers.size()>=2 and m.workers.values().all(func(p):return p.received>0 and p.failure.is_empty()),"Живые панели")
	await shot("phase-phone")
	await resize(844,390)
	check(not app.preview_large and not app.game_panel.visible and has("mod_surface"),"Поворот PHASE оставляет монтаж")
	app.action("preview")
	await frames()
	check(app.game_panel.visible and has("leaveUI") and m.workers.values().all(func(p):return not p.visible),"Меню PHASE с превью и выходом")
	await tap("closeDock")
	check(not app.game_panel.visible and has("mod_surface"),"Закрыть превью модуля")
	await resize(390,844)
	check(m.active==pkg.id and has("mod_surface") and not has("builder"),"Возврат в модуль")
	await resize(768,1024)
	await shot("phase-tablet")
	check(not has("builder") and has("restoreUI") and has("leaveUI"),"Планшет с PHASE")
	await resize(1120,780)
	await frames(12)
	check(not m.workers.has("scope") and not m.workers.has("edit") and app.board.boxes.score.size.x>app.size.x*0.95,"Широкая раскладка планшета без боковых панелей")
	await shot("phase-wide-tablet")
	await tap("leaveUI")
	check(not m.active and app.editing_tracks() and has("catalog") and has("plot"),"Выход из модуля в горизонтальный монтаж")
