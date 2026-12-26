extends "res://mobile_tests.gd"

func test():
	root.size=Vector2i(390,844)
	app=load("res://mobile.tscn").instantiate()
	root.add_child(app)
	await frames(18)
	name="Мобильные темы"
	app.action("settings")
	await frames(15)
	var original_panel=app.open_sheet
	var original_back=app.sheet_back
	var close=original_panel.find_child("Close",true,false)
	for state in ["normal","hover","pressed"]:
		check(close.get_theme_stylebox(state).border_width_top==0,"Без светлой каймы у крестика · "+state)
	check(app.fields.follow.get_theme_stylebox("normal").border_width_left==0,"Без светлой каймы у переключателей")
	var level=app.fields.volume
	level.text="72"
	app.fields.follow.button_pressed=false
	app.fields.reduce_motion.button_pressed=true
	var surfaces={}
	for i in [0,1,2,3,1,0]:
		var tile=app.form_stack.find_child("Theme"+str(i),true,false)
		check(tile!=null,"Тема "+str(i))
		if not tile: break
		await button(tile)
		check(app.prefs.theme==i,"Выбор темы "+str(i))
		check(tile.get_theme_stylebox("normal").border_width_left==2,"Рамка выбранной темы")
		check(app.open_sheet==original_panel and app.sheet_back==original_back and original_back.modulate.a==1.0,"Без повторного открытия и вспышки")
		check(app.fields.volume==level and level.text=="72" and not app.fields.follow.button_pressed and app.fields.reduce_motion.button_pressed,"Незавершённые значения сохранены")
		check(app.open_sheet.get_theme_stylebox("panel").bg_color==app.SURFACE and app.spectrum.FIELD==app.RAISED,"Цвета меню и редактора")
		check(app.TXT.get_luminance()>app.RAISED.get_luminance(),"Светлый текст")
		check(app.accent!=app.spectrum.NOTE and app.spectrum.NOTE!=app.spectrum.REV,"Ноты отличаются от кнопок и реверса")
		for color in [app.spectrum.NOTE,app.spectrum.REV,app.spectrum.EV,app.spectrum.FX]:
			check((color.srgb_to_linear().get_luminance()+0.05)/(app.SURFACE.srgb_to_linear().get_luminance()+0.05)>=4.5,"Контраст дорожки · "+str(i))
		surfaces[app.SURFACE]=true
		await shot("theme-"+str(i))
	check(surfaces.size()==4,"Четыре разные поверхности")
	check(app.BG==Color("111318") and app.accent==Color("b5c9ee") and app.spectrum.NOTE==Color("88deff"),"Сохранена тема Лёд")
	check(app.theme_from_accent("#68ddc7")==1 and app.theme_from_accent("#f6bb90")==2 and app.theme_from_accent("#ffb0ce")==3,"Поддержка прежних цветов в SWME.UI")
	await resize(320,568)
	app.sheet_box.scroll_vertical=80
	await frames()
	var offset=app.sheet_box.scroll_vertical
	app.change_theme(2)
	await frames()
	check(offset>0 and app.sheet_box.scroll_vertical==offset and app.fields.volume==level,"Прокрутка сохранена")
	app.change_theme(0)
	await resize(390,844)
	await submit()
	check(is_equal_approx(app.volume,0.72) and not app.follow and app.prefs.reduce_motion,"Значения применены")
	await shot("new-ice")
	for i in [1,2,3,0]:
		app.change_theme(i)
		await frames()
		await shot("workspace-"+str(i))
	for dims in [Vector2i(390,844),Vector2i(320,568),Vector2i(844,390),Vector2i(768,1024)]:
		await resize(dims.x,dims.y)
		name="Меню "+str(dims)
		app.more_menu()
		await frames(8)
		var header=app.open_sheet.find_child("ToolTabs",true,false)
		check(is_instance_valid(header),"Переключатель разделов")
		if not header: break
		var bounds=Rect2(Vector2.ZERO,app.size)
		for i in 4:
			await button(header.get_child(i))
			await frames()
			var key=["project","multi","rhythm","rows"][i]
			var item=app.form_stack.find_child("Mobile_"+key,true,false)
			check(item and item.is_visible_in_tree(),"Доступ к "+key)
			check(bounds.encloses(app.open_sheet.get_rect()) and app.sheet_box.size.y>80,"Меню помещается на экране")
			check(app.sheet_box.scroll_vertical==0,"Начало списка")
			await shot("menu-"+str(dims.x)+"-"+str(i))
			app.sheet_box.scroll_vertical=300
			await frames()
		await button(header.get_child(0))
		await frames()
		await button(app.form_stack.find_child("Mobile_project",true,false))
		check(app.open_sheet and app.fields.has("title"),"Параметры карты")
		await shot("project-"+str(dims.x))
		app.dismiss()
		for key in ["settings","files","rhythm","rows","modules","palette"]:
			app.action(key)
			await frames(7)
			check(app.open_sheet and bounds.encloses(app.open_sheet.get_rect()),key+" в границах экрана")
			await shot(key+"-"+str(dims.x))
			if key=="palette":
				var tabs=app.open_sheet.find_child("ToolTabs",true,false)
				check(tabs and tabs.get_child_count()==3,"Три раздела палитры")
				if tabs:
					await button(tabs.get_child(2))
					check(app.form_stack.get_child(2).is_visible_in_tree(),"Открыть эффекты")
					await button(tabs.get_child(0))
					await button(app.form_stack.get_child(0).get_child(0))
					check(app.sheet_design=="Избранное" and app.sheet_back.modulate.a==1.0,"Нет повторного затемнения при переходе")
					var favorites=app.open_sheet
					var item=app.form_stack.get_child(0).get_child(0)
					var was_favorite=app.Core.DIRECTIONS[0] in app.favorite
					await button(item)
					check((app.Core.DIRECTIONS[0] in app.favorite)!=was_favorite and app.open_sheet==favorites,"Отметить избранное без закрытия")
					await button(item)
					check((app.Core.DIRECTIONS[0] in app.favorite)==was_favorite,"Вернуть избранное")
			app.dismiss()
		await frames()
	print("MATERIAL ",passed.size()," passed, ",errors.size()," failed")
	app.queue_free()
	await frames()
	quit(1 if errors else 0)

