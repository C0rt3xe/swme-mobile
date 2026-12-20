extends "res://mobile_tests.gd"

var bar
var d

func hold(p):
	finger(p,true)
	await create_timer(bar.HOLD_MS/1000.0+0.09).timeout
	finger(p,false)
	await frames()

func right_click(p):
	mouse(p,true,MOUSE_BUTTON_RIGHT)
	mouse(p,false,MOUSE_BUTTON_RIGHT)
	await frames()

func icon(id):
	var b=bar.get_node_or_null(id)
	if not b or not b.is_visible_in_tree():
		check(false,"Нет кнопки "+id)
		return
	check(b.tooltip_text!="" and b.accessibility_name==b.tooltip_text and b.text=="","Подсказка · "+id)
	await tap_at(b.get_global_rect().get_center())

func compact_bar(height):
	return bar.visible and not app.open_sheet and not app.sheet_back and bar.size.y==height and Rect2(Vector2.ZERO,app.size).encloses(bar.get_rect())

func point(track,t):
	return Vector2(app.plot.position.x+(t-app.offset)*app.zoom,app.row_region(track,app.row_height).get_center().y)

func escape():
	var key=InputEventKey.new()
	key.keycode=KEY_ESCAPE
	key.pressed=true
	root.push_input(key,true)
	await frames()

func test():
	root.size=Vector2i(390,844)
	app=load("res://mobile.tscn").instantiate()
	root.add_child(app)
	await frames(20)
	d=app.doc
	bar=app.timeline_actions
	d.load_map({"timing":[{"time":0.0,"bpm":120},{"time":2.0,"bpm":150}],
		"notes":[{"type":"UP_LEFT","time":1.0},{"type":"UP","time":1.5},{"type":"DOWN_RIGHT","time":8.0}],
		"events":[{"type":"TEXT","time":0.5,"text":"Test","duration":0.75},{"type":"FX_WAVE","time":1.0,"duration":1.0},{"type":"FX_GLITCH","time":1.25,"duration":0.75}]})
	app.zoom=100
	app.pan_to(0)
	await frames()
	name="Плашки мобильной сцены"
	var p=region("object",d.data.notes[0]).get_center()
	var blank=point(2,0.25)
	await hold(p)
	check(compact_bar(40) and bar.buttons[0].size==Vector2(32,32) and not bar.get_rect().has_point(p),"Удержание над стрелкой")
	check(not bar.has_node("paste") and not app.dragging and not d.history,"Нет лишних действий")
	await shot("actions-phone")
	if bar.has_node("remove"):
		var del=bar.get_node("remove").get_global_rect().get_center()
		finger(del,true)
		await create_timer(0.57).timeout
		check(bar.hint.visible and bar.hint.text=="Удалить","Подсказка при удержании")
		finger(del,false)
		await frames()
	check(bar.visible and not d.history,"Подсказка не удаляет объект")
	await tap_at(blank)
	check(not bar.visible and not d.history and d.data.notes.size()==3,"Закрытие без постановки ноты")
	finger(p,true)
	finger(p+Vector2(36,18),true,1)
	await create_timer(0.57).timeout
	finger(p+Vector2(36,18),false,1)
	finger(p,false)
	check(not bar.visible,"Два пальца отменяют удержание")
	finger(p,true)
	slide(p+Vector2(50,0))
	await create_timer(0.57).timeout
	finger(p+Vector2(50,0),false)
	await frames()
	check(not bar.visible and d.chosen[0].time==1.5,"Долгое перетаскивание")
	await tap("undo")
	await right_click(p)
	await icon("inspect")
	check(app.open_sheet and app.fields.has("time"),"Обычный диалог свойств")
	app.dismiss()
	await frames()
	await right_click(p)
	await icon("duplicate")
	check(d.data.notes.size()==4,"Дублирование")
	await tap("undo")
	await tap("redo")
	check(d.data.notes.size()==4,"Повтор")
	await tap("undo")
	app.multi=true
	await tap_at(p)
	await tap_at(region("object",d.data.notes[1]).get_center())
	await hold(p)
	check(compact_bar(40) and d.chosen.size()==2,"Сохранено выделение группы")
	await icon("more")
	await icon("mirrorX")
	check(d.data.notes[0].type=="UP_RIGHT","Отражение группы")
	await tap("undo")
	app.multi=false
	d.select(d.data.notes[0])
	d.select(d.data.notes[1],true)
	await right_click(p)
	await icon("copy")
	check(d.clipboard.size()==2,"Копия группы")
	await hold(blank)
	check(compact_bar(42) and bar.buttons.size()==6 and bar.buttons[0].size==Vector2(34,34),"Удержание на пустом месте")
	await icon("paste")
	check(d.chosen.size()==2 and d.data.notes.size()==5 and d.chosen[0].time==0.25,"Вставка группы")
	await tap("undo")
	await right_click(blank)
	await icon("selectAll")
	check(d.chosen.size()==6,"Выбраны все, включая объекты вне экрана")
	await right_click(p)
	await icon("remove")
	check(not d.data.notes and not d.data.events and d.points().size()==2,"Удаление группы без BPM")
	await tap("undo")
	check(d.data.notes.size()==3 and d.data.events.size()==3,"Одна отмена")
	await hold(region("marker",1).get_center())
	check(compact_bar(40) and bar.has_node("deleteTempo"),"Маркер BPM")
	await icon("editTempo")
	check(app.sheet_type=="tempo","Диалог BPM")
	app.dismiss()
	await frames()
	await right_click(Vector2(app.plot.position.x+75,app.ruler.get_center().y))
	check(compact_bar(42) and not bar.has_node("add"),"Линейка времени")
	await icon("addTempo")
	check(app.sheet_type=="tempo" and app.num("t1")==0.75,"Позиция новой точки BPM")
	app.dismiss()
	await frames()
	await right_click(blank)
	await icon("palette")
	check(app.dock.palette and not bar.visible,"Открывается мобильная палитра")
	app.dock.close()
	await frames()
	app.track_scroll=app.scroll_limit()
	app.queue_redraw()
	await frames()
	await hold(region("object",d.data.events[0]).get_center())
	await icon("inspect")
	check(app.fields.has("text"),"Свойства события")
	app.dismiss()
	await frames()
	var overlap=region("object",d.data.events[1]).intersection(region("object",d.data.events[2])).get_center()
	await hold(overlap)
	var upper=d.chosen[0]
	await icon("layer")
	check(compact_bar(40) and not is_same(upper,d.chosen[0]),"Слои FX")
	await escape()
	check(not bar.visible,"Escape")
	await tap("addFX")
	check(d.rows[1]==2,"Существующая кнопка + FX")
	await hold(point(app.row_count()-1,0.75))
	check(compact_bar(42) and bar.get_rect().end.y<point(app.row_count()-1,0.75).y,"Плашка над прокрученным рядом")
	app.pan_to(0.25)
	app.magnify(1.2,0.75)
	await frames()
	await icon("add")
	check(d.chosen.size()==1 and d.chosen[0].time==0.75 and app.track_row(d.chosen[0])==app.row_count()-1,"Вставка в исходный ряд после масштаба")
	await tap("undo")
	app.pan_to(0)
	await frames()
	await right_click(point(app.row_count()-1,0.75))
	app.track_scroll=0
	app.queue_redraw()
	await frames()
	check(not bar.visible,"Закрытие за пределами видимой области")
	app.zoom=100
	for dims in [Vector2i(320,568),Vector2i(844,390),Vector2i(768,1024),Vector2i(1024,768)]:
		name=str(dims)
		await resize(dims.x,dims.y)
		await right_click(region("object",d.data.notes[0]).get_center())
		check(compact_bar(40) and bar.buttons[0].size==Vector2(32,32),"Размер кнопок объекта")
		await escape()
		await right_click(point(1,0.1))
		check(compact_bar(42) and bar.buttons.size()==6 and bar.buttons[0].size==Vector2(34,34),"Все кнопки у края")
		await shot("actions-"+str(dims.x))
		app.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await frames()
		check(not bar.visible and not app.open_sheet,"Назад закрывает плашку")
	print("MOBILE ACTIONS ",passed.size()," passed, ",errors.size()," failed")
	app.queue_free()
	await frames()
	quit(1 if errors else 0)
