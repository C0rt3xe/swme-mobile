extends "res://tests/editor.gd"
const Core=preload("res://studio/core.gd")
const NumberField=preload("res://studio/number_input.gd")
const PHONE=true
var w
var d
func shot(key):
	var dir=OS.get_environment("SWME_CAPTURE_DIR")
	if not dir or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(("phone-" if PHONE else "desk-")+key+".png"))

func confirm_edit():
	await frames(5)
	app.open_sheet.find_child("Confirm",true,false).pressed.emit()
	await frames(4)

func press_key(key,ctrl=false,shift=false):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=key
	e.ctrl_pressed=ctrl
	e.shift_pressed=shift
	root.push_input(e,true)

func test():
	name="Инструменты"
	root.size=Vector2i(390,844) if PHONE else Vector2i(1280,768)
	app=load("res://mobile.tscn" if PHONE else "res://studio/main.tscn").instantiate()
	root.add_child(app)
	await frames(18)
	app.prefs.reduce_motion=true
	w=app.work
	d=app.doc
	check(NumberField.read("120/2")==60 and NumberField.read("(1,5+2)*4")==14 and NumberField.read("+0.25",2.5)==2.75 and NumberField.read("-1.5")==-1.5,"Арифметика")
	for text in ["1/0","(","NaN","sin(2)","1+","1.2.3","2 2","1/0+1","5;1",""]:
		check(not is_finite(NumberField.read(text)),"Отклонить "+text)
	await shot("editor")
	press_key(KEY_P,true,true)
	await frames(9)
	check(app.sheet_type=="commands","Палитра с клавиатуры")
	await shot("commands")
	w.refresh("паттерн")
	check("patterns" in w.results,"Поиск")
	app.dismiss()
	w.run("quickPanel")
	await frames(4)
	check(app.form_stack.get_child_count()>=5,"Быстрые команды")
	app.dismiss()
	w.run("wheelMenu")
	await frames(6)
	await shot("wheel")
	app.dismiss()
	w.run("options")
	await frames(6)
	app.fields.scale.text="100+0"
	await confirm_edit()
	check(not app.open_sheet,"Настройки")
	w.run("addMark")
	app.fields.title.text="Первый куплет"
	await confirm_edit()
	check(d.meta.swmeMarks.size()==1,"Закладка")
	app.seek_to(2)
	w.run("prevMark")
	check(app.time==0,"Переход к закладке")
	var pts=[{"time":0.0,"bpm":120.0},{"time":3.0,"bpm":60.0}]
	d.load_map({"timing":pts,"notes":[{"type":"LEFT","time":0.1},{"type":"RIGHT","time":0.6},{"type":"UP","time":1.1}],"events":[{"type":"TEXT","time":2.0,"duration":0.75,"text":"Текст"}]})
	d.chosen=d.data.notes.duplicate()
	await frames(4)
	w.run("stretch")
	app.fields.factor.text="100*2"
	await frames(5)
	w.ops.update("stretch")
	await shot("stretch")
	await confirm_edit()
	check(is_equal_approx(d.data.notes.back().time,2.1) and d.history.size()==1,"Растяжение")
	w.run("adjust")
	app.fields.factor.text="150"
	await confirm_edit()
	check(is_equal_approx(d.data.notes.back().time,1.6) and d.history.size()==1,"Изменение операции")
	w.run("soft")
	app.fields.power.text="50"
	await confirm_edit()
	check(is_equal_approx(d.data.notes[0].time,0.05),"Слабая квантизация")
	w.run("group")
	d.select_on_timeline(d.data.notes[0])
	check(d.chosen.size()==3,"Выбор группы")
	w.ops.toggle_selection(true)
	var rev=d.revision
	d.remove()
	d.shift(1)
	check(d.revision==rev and d.data.notes.size()==3,"Защищённая группа")
	var path="user://workbench-"+str(Time.get_ticks_usec())+".swmap"
	var loaded=Core.new()
	check(app.files.save(path,d) and Files.new().open(path,loaded) and loaded.locked(loaded.data.notes[0]) and loaded.data.notes[0].has("_group") and not loaded.game_chart().notes[0].has("_group"),"Защита в пакете")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	w.ops.toggle_selection(false)
	w.run("ungroup")
	w.ops.toggle_lane("LEFT")
	app.dismiss()
	check(not d.add("LEFT",5),"Защита дорожки")
	w.ops.unlock()
	d.chosen=[d.data.notes[0]]
	w.run("similar")
	check(d.chosen.size()==1,"Похожие")
	w.run("invert")
	check(d.chosen.size()==3,"Обратить")
	d.chosen=d.data.notes.duplicate()
	w.run("fitSelection")
	check(app.zoom>100,"К выделению")
	w.run("backView")
	w.run("nextView")
	w.run("copy")
	w.run("pastePreview")
	await frames(6)
	check(w.ops.preview.size()==3 and d.data.notes.size()==3,"Вставка до подтверждения")
	app.fields.at.text="4"
	await confirm_edit()
	check(d.data.notes.size()==6 and d.data.notes[3].time==4,"Вставить")
	d.undo()
	d.chosen=d.data.notes.duplicate()
	check(w.ops.save_pattern("Волна","Тест"),"Сохранить рисунок")
	var pat=w.ops.patterns[0]
	var batch=w.ops.render_pattern(pat,{"at":4.0,"scale":100.0,"rotate":2,"flip":false})
	check(is_equal_approx(batch[1].time-batch[0].time,1.5) and batch[0].type=="UP","Темп и поворот")
	path="user://library-"+str(Time.get_ticks_usec())+".swpatterns"
	check(w.ops.export_patterns(path),"Экспорт")
	w.ops.patterns=[]
	check(w.ops.import_patterns(path) and w.ops.patterns.size()==1,"Импорт")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	w.ops.choose_pattern(pat)
	await confirm_edit()
	check(d.data.notes.size()==6,"Вставка паттерна")
	w.versions.save("До удаления")
	var snapshot=w.versions.versions[0]
	w.run("remove")
	w.versions.compare(snapshot.chart)
	check(w.versions.diff.size()==3,"Сравнение")
	w.versions.restore_version(snapshot)
	check(d.data.notes.size()==6,"Восстановление")
	w.versions.go(0)
	check(d.history.is_empty() and d.future,"История")
	w.versions.go(d.future.size())
	check(d.data.notes.size()==6,"Возврат по истории")
	app.seek_to(0)
	app.zoom=110
	app.pan_to(0)
	d.chosen=[d.data.notes[1]]
	await frames(8)
	var p=region("object",d.chosen[0]).get_center()
	var start=d.chosen[0].time
	if PHONE:
		w.run("clone")
		var touch=InputEventScreenTouch.new()
		touch.pressed=true
		touch.position=p
		root.push_input(touch,true)
		var slide=InputEventScreenDrag.new()
		slide.position=p+Vector2(60,0)
		root.push_input(slide,true)
		touch.position=slide.position
		touch.pressed=false
		root.push_input(touch,true)
	else:
		var mouse_event=InputEventMouseButton.new()
		mouse_event.button_index=MOUSE_BUTTON_LEFT
		mouse_event.alt_pressed=true
		mouse_event.pressed=true
		mouse_event.position=p
		root.push_input(mouse_event,true)
		mouse(p+Vector2(60,0),false)
	await frames(5)
	check(d.data.notes.size()==7 and d.data.notes[1].time==start,"Жест копии")
	w.run("focusMode")
	await frames(6)
	await shot("focus")
	check(w.focus and app.targets.any(func(t):return t.id=="focusMode"),"Фокус")
	w.run("focusMode")
	w.run("history")
	await frames(5)
	await shot("history")
	app.dismiss()
	w.run("graph")
	await frames(5)
	await shot("graph")
	check(w.review.peak>=2 and w.review.issues,"Анализ")
	app.dismiss()
	w.review.report()
	await frames(3)
	app.dismiss()
	w.run("nextIssue")
	d.chosen=d.data.notes.slice(0,3)
	for id in ["space","reverseTime","replace","repeatGap"]:
		w.run(id)
		await frames(4)
		check(app.sheet_type=="editPreview" and w.ops.preview,id)
		app.dismiss()
	w.run("loop")
	app.fields.a.text="1"
	app.fields.b.text="2"
	await confirm_edit()
	check(w.rhythm.active and app.time==1,"Участок")
	app.seek_to(2.25)
	app.playback()
	check(app.time==1,"Повтор")
	app.pause()
	w.run("recordKeys")
	await frames(5)
	await shot("record")
	check(app.sheet_type=="directions" and w.rhythm.capturing,"Дубль")
	w.rhythm.countdown=0
	app.playback()
	w.rhythm.tap(0)
	w.rhythm.finish_take()
	w.rhythm.begin_take()
	w.rhythm.change_take()
	check(w.rhythm.selected==0 and w.rhythm.takes[0].size()==1,"Выбор дубля")
	app.dismiss()
	w.run("calibrate")
	w.rhythm.samples=[11,42,31,12,75]
	await confirm_edit()
	check(app.delay_ms==31,"Медиана")
	app.prefs.keep_pitch=true
	app.action("rate")
	check(is_equal_approx(w.rhythm.pitch.pitch_scale*app.rate,1.0),"Тональность")
	w.run("tempo")
	app.fields.keepBeats.button_pressed=true
	app.fields.b0.text="60"
	var beat=d.beat_at(d.data.notes[0].time)
	await confirm_edit()
	check(is_equal_approx(d.beat_at(d.data.notes[0].time),beat),"Сохранение долей")
	var before_generator=d.data.notes.size()
	var history_count=d.history.size()
	w.run("generate")
	app.fields.a.text="6"
	app.fields.b.text="10"
	app.fields.step.text="1"
	await confirm_edit()
	check(d.data.notes.size()>before_generator and d.history.size()==history_count+1,"Генератор")
	var count_after=d.data.notes.size()
	w.run("adjust")
	app.fields.step.text="1/2"
	await confirm_edit()
	check(d.data.notes.size()>count_after and d.history.size()==history_count+1,"Правка генерации")
	d.undo()
	check(d.data.notes.size()==before_generator,"Отмена всей генерации")
	d.chosen=[d.data.events[0]]
	w.run("copyStyle")
	check(w.ops.sampled.text=="Текст" and not w.ops.sampled.has("time"),"Образец")
	check(d.add("TEXT",10,true,0,w.ops.sampled) and is_equal_approx(d.chosen[0].duration,Core.length_of(d.data.events[0])),"Кисть из образца")
	w.ops.set_filter("events")
	w.run("selectAll")
	check(d.chosen.size()==d.data.events.size(),"Фильтр")
	w.ops.set_filter("all")
	w.run("addMark")
	app.fields.title.text="Метка теста"
	await confirm_edit()
	await frames(4)
	check(app.targets.any(func(t):return t.id=="goMark") or d.meta.swmeMarks[0].time<app.offset,"Метка на линейке")
	w.run("bindKeys")
	w.ask_binding("marks")
	press_key(KEY_J,true)
	await frames(4)
	check(w.bindings.marks=="Ctrl+J","Назначение сочетания")
	app.dismiss()
	press_key(KEY_J,true)
	await frames(3)
	check(app.open_sheet and app.sheet_design=="Закладки","Запуск сочетания")
	app.dismiss()
	for target_size in ([Vector2i(320,568),Vector2i(844,390),Vector2i(768,1024)] if PHONE else [Vector2i(960,660),Vector2i(1366,820)]):
		root.size=target_size
		await frames(5)
		w.palette()
		await frames(5)
		check(Rect2(Vector2.ZERO,app.size).encloses(app.open_sheet.get_rect()),"Границы "+str(target_size))
		await shot("menu-"+str(target_size.x))
		app.dismiss()
	print("WORKBENCH ",passed.size()," passed, ",errors.size()," failed")
	app.queue_free()
	await frames(5)
	quit(1 if errors else 0)
