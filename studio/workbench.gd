@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
const GROUPS={
	"Таймлайн":{"loop":"Повтор A–B","loopA":"Начало A","loopB":"Конец B","marks":"Закладки","addMark":"Назвать закладку","prevMark":"Предыдущая закладка","nextMark":"Следующая закладка","fitSelection":"Приблизить выделение","centerTime":"Курсор в центр","backView":"Предыдущий вид","nextView":"Следующий вид","ahead":"Слушать с запасом","fitAll":"Вся карта","zin":"Приблизить","zout":"Отдалить","grid":"Привязка","division":"Шаг сетки","rows":"Ряды FX"},
	"Выделение":{"similar":"Выбрать похожие","invert":"Обратить выбор","filterSelection":"Фильтр выделения","locks":"Блокировки","group":"Сгруппировать","ungroup":"Разгруппировать","clone":"Тянуть копию","pastePreview":"Просмотр вставки","replace":"Заменить тип","stretch":"Растянуть","soft":"Мягкая квантизация","space":"Распределить","reverseTime":"Обратить время","repeatGap":"Повтор с интервалом","sample":"Пипетка","copyStyle":"Взять свойства","applyStyle":"Вставить свойства","repeatLast":"Повторить операцию","adjust":"Изменить последнюю","inspect":"Свойства","bigNote":"Большая нота","selectAll":"Выделить всё","multi":"Выделение рамкой","copy":"Копировать","paste":"Вставить","duplicate":"Дублировать","remove":"Удалить"},
	"Музыка":{"patterns":"Паттерны","recordKeys":"Запись направлений","calibrate":"Калибровка задержки","prevPeak":"Предыдущая атака","nextPeak":"Следующая атака","play":"Пуск и пауза","start":"В начало","end":"В конец","rate":"Скорость","tempo":"Карта темпа","rhythm":"Метроном и запись","generate":"Генератор","audio":"Загрузить музыку","addBpm":"Смена BPM"},
	"Проверка":{"graph":"График сложности","review":"Проверка ритма","nextIssue":"Следующая проблема","report":"Проверить карту","preview":"Игровое превью","history":"История действий","versions":"Версии и сравнение","ghostOpen":"Ноты другой карты","hideGhost":"Скрыть сравнение","undo":"Отменить","redo":"Вернуть"},
	"Интерфейс":{"commands":"Поиск команд","bindKeys":"Горячие клавиши","quickPanel":"Быстрая панель","wheelMenu":"Круговое меню","focusMode":"Режим фокуса","options":"Настройки работы","settings":"Настройки","palette":"Палитра объектов","pen":"Кисть","hand":"Панорама","recentMaps":"Недавние карты","files":"Файлы","open":"Открыть карту","export":"Экспорт карты","project":"Параметры карты","modules":"Модули"}
}
const DEFAULTS={"commands":"Ctrl+Shift+P","marks":"Ctrl+M","addMark":"Ctrl+B","prevMark":"Alt+Left","nextMark":"Alt+Right","loop":"Ctrl+L","loopA":"[","loopB":"]","fitSelection":"F","centerTime":"Shift+Home","backView":"Alt+Up","nextView":"Alt+Down","soft":"Ctrl+Q","stretch":"Ctrl+T","similar":"Ctrl+Shift+A","history":"Ctrl+H","patterns":"Ctrl+P","nextIssue":"F8","wheelMenu":"R","quickPanel":"Q","focusMode":"Tab","pastePreview":"Ctrl+Shift+V","copy":"Ctrl+C","paste":"Ctrl+V","duplicate":"Ctrl+D","selectAll":"Ctrl+A","play":"Space","preview":"F6","undo":"Ctrl+Z","redo":"Ctrl+Y","open":"Ctrl+O","export":"Ctrl+S","remove":"Delete","group":"Ctrl+G","ungroup":"Ctrl+Shift+G","repeatLast":"Shift+R","adjust":"F9","sample":"I","graph":"F7","start":"Home","end":"End","inspect":"Enter"}
const HELP={"soft":"60 % сдвигает к сетке на часть расстояния","stretch":"200 % удвоит интервалы и длительности","clone":"Перетащите объект один раз. На ПК также Alt","sample":"Коснитесь образца, затем поставьте кистью","marks":"Имена сохраняются в пакете карты","recordKeys":"QWE, AD и ZXC или восемь экранных кнопок","hand":"Удерживайте H для временной панорамы","pastePreview":"Серые объекты уже на карте, цветные будут добавлены","loop":"Выделите фрагмент или задайте две границы","adjust":"Заменяет результат последней операции","versions":"Сохранение, сравнение и восстановление","patterns":"Запоминание и перенос рисунка по долям"}
var h
var d
var ops
var versions
var review
var rhythm
var overlay
var names={}
var bindings={}
var pins=[]
var focus=false
var capture=""
var temporary=[]
var views=[]
var view_index=-1
var base_scale=1.0
var last_change=0
var last_view=[]
var pending_view=false
var active_group=""
var search=""
var results=[]
var mode="run"
var menu_ref
var undo_rev=-1

func _init(host):
	h=host
	d=h.doc
	ops=preload("res://studio/selection_tools.gd").new(h)
	review=preload("res://studio/map_review.gd").new(h)
	versions=preload("res://studio/project_versions.gd").new(h)
	rhythm=preload("res://studio/rhythm_tools.gd").new(h)
	overlay=preload("res://studio/timeline_aids.gd").new(h,self)
	for group in GROUPS.values(): names.merge(group)
	bindings=DEFAULTS.duplicate()
	bindings.merge(h.prefs.get("bindings",{}),true)
	pins=h.prefs.get("pins",["loop","patterns","soft","graph","history","focusMode"]).filter(func(id):return id in names)
	base_scale=h.use_scale
	ops.load_library()
	versions.setup()
	apply_scale()

func loaded(path):
	ops.reset()
	rhythm.reset()
	views=[]
	view_index=-1
	last_view=[]
	focus=false
	undo_rev=-1
	versions.loaded(path)
	rhythm.update_pitch()

func tick(delta):
	if d.edit_notice:
		h.notify(d.edit_notice)
		d.edit_notice=""
	rhythm.tick()
	versions.tick()
	if h.page!="editor" or h.preview_large: return
	if h.prefs.get("adaptive",false) and not h.open_sheet:
		var resolution=overlay.division()
		if d.division!=resolution:
			d.division=resolution
			h.queue_redraw()
	overlay.auto_scroll(delta)
	var current=[h.zoom,h.offset]
	if current!=last_view:
		last_view=current
		last_change=Time.get_ticks_msec()
		pending_view=not h.playing
	if pending_view and not h.dragging and Time.get_ticks_msec()-last_change>350:
		remember_view()
		pending_view=false

func remember_view():
	var state=[h.zoom,h.offset,h.time]
	if view_index>=0 and views[view_index].slice(0,2)==state.slice(0,2): return
	views.resize(view_index+1)
	views.append(state)
	if views.size()>40: views.pop_front()
	view_index=views.size()-1

func navigate(step):
	if step<0: remember_view()
	if not views: return
	view_index=clampi(view_index+step,0,views.size()-1)
	var state=views[view_index]
	h.zoom=state[0]
	h.pan_to(state[1])
	h.seek_to(state[2],false)
	last_view=[h.zoom,h.offset]
	pending_view=false

func fit():
	if not d.chosen: return h.notify("Выделите объекты")
	remember_view()
	var span=d.selected_range(d.chosen)
	h.zoom=clampf(h.axis(h.plot.size)*0.82/maxf(0.2,span.y-span.x),0.001,820)
	h.pan_to((span.x+span.y-h.span())*0.5)

func add_mark():
	var at=h.time
	h.sheet("Закладка · "+h.stamp(at),func():
		if not h.val("title"): return h.warn("Введите название")
		d.checkpoint("Добавить закладку")
		var list=d.meta.get("swmeMarks",[])
		list.append({"time":at,"name":h.val("title").left(80)})
		list.sort_custom(Core.earlier)
		d.meta.swmeMarks=list
		d._sync()
		return true)
	h.entry("title","Название","Метка "+str(d.meta.get("swmeMarks",[]).size()+1))

func marks():
	h.sheet("Закладки")
	h.menu("Добавить на курсоре",add_mark,true)
	for m in d.meta.get("swmeMarks",[]):
		var row=h.stack(h.form_stack,true)
		h.menu(h.stamp(m.time)+"   "+m.name,h.seek_to.bind(m.time),false,row)
		var del=h.menu("×",remove_mark.bind(m),false,row)
		del.custom_minimum_size.x=44
		del.size_flags_horizontal=Control.SIZE_SHRINK_END

func remove_mark(m):
	d.checkpoint("Удалить закладку")
	d.meta.swmeMarks.erase(m)
	d._sync()
	marks()

func jump_mark(dir):
	var list=d.meta.get("swmeMarks",[]).duplicate()
	if not list: return marks()
	if dir<0: list.reverse()
	for m in list:
		if dir*(m.time-h.time)>0.001:
			h.seek_to(m.time)
			return
	h.seek_to(list[0].time)

func run(id):
	if not id in names: return
	if h.open_sheet: h.dismiss()
	h.close_overlay()
	if id in ops.LABELS:
		ops.operation(id)
		return
	match id:
		"commands": palette()
		"quickPanel": quick_panel()
		"wheelMenu": wheel()
		"bindKeys": palette("bind")
		"options": options()
		"focusMode":
			focus=not focus
			h.preview_large=false
			h.page="editor"
			h.queue_redraw()
		"fitSelection": fit()
		"centerTime": h.pan_to(h.time-h.span()*0.5)
		"backView","nextView": navigate(-1 if id=="backView" else 1)
		"loop": rhythm.loop_menu()
		"loopA":
			rhythm.start=h.time
			rhythm.active=false
			h.notify("A · "+h.stamp(h.time))
		"loopB": rhythm.set_loop(rhythm.start,h.time)
		"marks": marks()
		"addMark": add_mark()
		"prevMark","nextMark": jump_mark(-1 if id=="prevMark" else 1)
		"prevPeak","nextPeak": rhythm.peak(-1 if id=="prevPeak" else 1)
		"recordKeys": rhythm.record()
		"calibrate": rhythm.calibrate()
		"ahead": rhythm.ahead()
		"patterns": ops.library()
		"similar","invert": ops.select(id)
		"filterSelection": ops.filter_menu()
		"locks": ops.lock_menu()
		"group","ungroup": ops.group_items(id=="ungroup")
		"sample":
			ops.picking=not ops.picking
			h.notify("Выберите образец" if ops.picking else "Пипетка отключена")
		"copyStyle":
			if d.chosen: ops.sample(d.chosen[0])
			else: h.notify("Выделите образец")
		"clone":
			ops.clone_mode=not ops.clone_mode
			h.hand=false
			h.notify("Перетащите копию" if ops.clone_mode else "Обычное перемещение")
		"repeatLast": ops.repeat_last()
		"adjust": ops.adjust()
		"graph": review.graph()
		"review": review.report()
		"nextIssue": review.jump()
		"history": versions.history()
		"versions": versions.menu()
		"recentMaps": versions.recent_menu()
		"ghostOpen": h.file_dialog("ghostOpen")
		"hideGhost": versions.clear()
		"copy": d.copy_selection()
		"paste":
			if h.prefs.get("preview_paste",false): ops.operation("pastePreview")
			else: d.paste(h.time)
		"open": h.protect(h.file_dialog.bind("open"))
		"end": h.seek_to(h.duration)
		"remove":
			var count=d.chosen.size()
			var rev=d.revision
			d.remove()
			if rev!=d.revision:
				undo_rev=d.revision
				h.notify("Удалено · "+str(count)+"   ↶ Отменить")
		"undo","redo":
			d.undo(id=="redo")
			h.notice_text=""
		"fitAll","generate","addBpm": h.spectrum.action(id,null)
		_:
			h.action(id)
	h.queue_redraw()

func keyname(e):
	var parts=[]
	if e.ctrl_pressed or e.meta_pressed: parts.append("Ctrl")
	if e.alt_pressed: parts.append("Alt")
	if e.shift_pressed: parts.append("Shift")
	parts.append(OS.get_keycode_string(e.keycode))
	return "+".join(parts)

func handle(e):
	if not e is InputEventKey or h.dialog.visible: return false
	if not e.pressed:
		if e.keycode==KEY_H and temporary:
			restore_tool()
			return true
		return false
	if h.open_sheet:
		if h.sheet_type=="assignKey" and capture and not e.echo and not h.fields.shortcut.has_focus():
			if e.keycode==KEY_ESCAPE: h.dismiss()
			elif e.keycode not in [KEY_CTRL,KEY_SHIFT,KEY_ALT,KEY_META,KEY_NONE]: bind_command(capture,keyname(e))
			return true
		return rhythm.key(e)
	if h.spectrum.editing() or h.page!="editor" or h.get_viewport().gui_get_focus_owner() is LineEdit: return false
	if e.keycode==KEY_ESCAPE:
		if h.dragging:
			var resume=h.dragging.get("was_playing",false)
			h.dragging={}
			h.touch_points.clear()
			h.active_touch=-1
			h.drag_delta=0
			if resume: h.playback()
		elif ops.clone_mode or ops.picking:
			ops.clone_mode=false
			ops.picking=false
		elif focus: focus=false
		else: return false
		h.queue_redraw()
		return true
	if e.echo: return false
	var key=keyname(e)
	var id=bindings.find_key(key)
	if id and id in names:
		run(id)
		return true
	if key=="H" and not temporary:
		temporary=[h.hand,h.multi]
		h.hand=true
		h.multi=false
		h.queue_redraw()
		return true
	return false

func restore_tool():
	if not temporary: return
	h.hand=temporary[0]
	h.multi=temporary[1]
	temporary=[]
	h.queue_redraw()

func bind_command(id,key):
	if key=="Escape": return h.warn("Esc отменяет действие")
	if key:
		var other=bindings.find_key(key)
		if other and other!=id: return h.warn("Уже назначено · "+names[other])
	bindings[id]=key
	h.prefs.bindings=bindings
	h.save_prefs()
	capture=""
	palette("bind",active_group)

func ask_binding(id):
	capture=id
	h.sheet("Горячая клавиша",Callable(),"","assignKey")
	h.info(names[id]+"   ·   "+bindings.get(id,""))
	h.info("Нажмите сочетание на клавиатуре или введите его вручную. Esc отменяет назначение.")
	h.entry("shortcut","Например, Ctrl+Alt+K","")
	h.native_button(h.form_stack,"Назначить",func():
		var parts=h.val("shortcut").to_lower().replace(" ","").split("+")
		var k=OS.find_keycode_from_string(parts[-1].capitalize())
		if not k or k==KEY_ESCAPE: return h.warn("Не удалось распознать сочетание")
		var e=InputEventKey.new()
		e.keycode=k&KEY_CODE_MASK
		e.ctrl_pressed="ctrl" in parts
		e.shift_pressed="shift" in parts
		e.alt_pressed="alt" in parts
		bind_command(id,keyname(e)))
	h.menu("Сбросить",bind_command.bind(id,DEFAULTS.get(id,"")))
	h.menu("Убрать сочетание",bind_command.bind(id,""))

func pin(id):
	if id in pins: pins.erase(id)
	else: pins.append(id)
	h.prefs.pins=pins
	h.save_prefs()
	refresh(search)

func palette(kind="run",group=""):
	mode=kind
	active_group=group
	search=""
	h.sheet({"bind":"Горячие клавиши","pin":"Закрепить команды","run":"Команды"}[mode],Callable(),"","commands")
	var input=h.entry("query","Поиск по всем разделам","")
	input.placeholder_text="Например, паттерны"
	input.text_changed.connect(refresh)
	input.text_submitted.connect(func(_s):
		if results: choose(results[0]))
	var row=h.stack(h.form_stack,true)
	for pair in [["Быстрые",quick_panel],["Закрепить",palette.bind("pin")],["Клавиши",palette.bind("bind")]]:
		h.native_button(row,pair[0],pair[1])
	var sections=h.stack(h.form_stack,true)
	for i in GROUPS.size():
		if i==3: sections=h.stack(h.form_stack,true)
		var title=GROUPS.keys()[i]
		var compact_name="Правка" if title=="Выделение" and h.size.x<380 else title
		h.native_button(sections,compact_name,palette.bind(kind,title),title==(active_group if active_group else "Таймлайн"))
	menu_ref=h.stack(h.form_stack)
	refresh("")
	if not h.fixed_layout and not group: input.call_deferred("grab_focus")

func refresh(value):
	search=value.strip_edges().to_lower()
	for b in menu_ref.get_children():
		menu_ref.remove_child(b)
		b.queue_free()
	results=[]
	var normal=active_group if active_group else "Таймлайн"
	for id in names:
		var key=bindings.get(id,"")
		var label=names[id]
		if search:
			if not (label+" "+id+" "+key+" "+HELP.get(id,"")).to_lower().contains(search): continue
		elif not id in GROUPS[normal]: continue
		results.append(id)
		var text=label
		if mode=="pin": text=("★   " if id in pins else "☆   ")+label
		elif key and (not h.fixed_layout or mode=="bind"): text+="    "+key
		var b=h.native_button(menu_ref,text,choose.bind(id),mode=="pin" and id in pins)
		if h.fixed_layout and HELP.has(id):
			var tip=h.text_node(HELP[id],12,h.DIM)
			tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
			menu_ref.add_child(tip)
		b.name="Command_"+id
		b.tooltip_text=label+"    "+key+"\n"+HELP.get(id,"")
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		for state in ["normal","hover","pressed"]:
			var style=b.get_theme_stylebox(state).duplicate()
			style.content_margin_left=14
			b.add_theme_stylebox_override(state,style)
	if not results: menu_ref.add_child(h.text_node("Нет совпадений",14,h.DIM))

func choose(id):
	if mode=="pin": pin(id)
	elif mode=="bind": ask_binding(id)
	else: run(id)

func quick_panel():
	h.sheet("Быстрые команды")
	h.menu("Все команды и поиск",palette,true)
	h.menu("Изменить панель",palette.bind("pin"))
	h.menu("Круговое меню",wheel)
	for id in pins: h.menu(names[id],run.bind(id))
	if ops.recent: h.info("Недавние кисти",h.accent)
	for k in ops.recent: h.menu(h.note_name(k),h.pick.bind(k))

func wheel():
	h.sheet("Круговое меню",Callable(),"","wheel")
	var surface=Control.new()
	h.form_stack.add_child(surface)
	surface.custom_minimum_size.y=248
	var list=pins.slice(0,6)
	list.append("commands")
	for i in list.size():
		var id=list[i]
		var short={"commands":"Поиск","loop":"A–B","focusMode":"Фокус","soft":"К сетке","graph":"График","fitSelection":"К выбору","pastePreview":"Вставка","clone":"Копия","quickPanel":"Быстрые","similar":"Похожие","recordKeys":"Запись"}.get(id,names[id])
		var b=h.native_button(surface,short,run.bind(id),id=="commands")
		b.tooltip_text=names[id]
		var angle=-PI*0.5+TAU*i/maxi(1,list.size()-1)
		var dir=Vector2.ZERO if id=="commands" else Vector2.RIGHT.rotated(angle)
		var layout=func():
			var w=minf(124,surface.size.x*0.32)
			b.size=Vector2(w,48)
			b.position=(surface.size-b.size)*0.5+dir*Vector2(surface.size.x*0.34,95)
		surface.resized.connect(layout)
		layout.call()

func toggle(id,title,on):
	var b=CheckBox.new()
	b.text=title
	b.custom_minimum_size.y=44
	b.button_pressed=on
	b.add_theme_color_override("font_color",h.TXT)
	b.add_theme_color_override("font_pressed_color",h.accent)
	b.add_theme_font_size_override("font_size",14)
	h.form_stack.add_child(b)
	h.fields[id]=b

func options():
	var flags={"adaptive":"Адаптивная сетка","keep_pitch":"Сохранять тональность","preview_paste":"Показывать вставку","reduce_motion":"Уменьшить анимацию","restore_session":"Возвращаться к карте","guides":"Направляющие","show_density":"Плотность на обзоре","show_issues":"Подсветка замечаний"}
	h.sheet("Настройки работы",func():
		if not (h.num("lead")>=0 and h.num("lead")<=10 and h.num("scale")>=75 and h.num("scale")<=160): return h.warn("Проверьте диапазоны")
		for k in flags: h.prefs[k]=h.fields[k].button_pressed
		h.prefs.lead=h.num("lead")
		h.prefs.ui_scale=h.num("scale")
		h.save_prefs()
		rhythm.update_pitch()
		apply_scale()
		return true)
	h.entry("scale","Масштаб интерфейса, 75–160 %",h.prefs.get("ui_scale",100))
	h.entry("lead","Запас перед прослушиванием, 0–10 с",h.prefs.get("lead",2))
	for k in flags: toggle(k,flags[k],h.prefs.get(k,k in ["guides","show_density","restore_session"]))
	h.info("Введите 120/2, (1+2)*3 или +0.25 к прежнему значению. Ведите по подписи поля для изменения числа. Двойное нажатие сбрасывает ввод.")

func apply_scale():
	var window=h.get_window()
	var limit=maxf(0.75,minf(window.size.x/320.0,window.size.y/300.0))
	h.use_scale=clampf(base_scale*h.prefs.get("ui_scale",100)/100.0,0.75,limit)
	window.content_scale_factor=h.use_scale
