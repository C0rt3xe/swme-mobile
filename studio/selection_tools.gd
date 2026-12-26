@tool
extends RefCounted

const Core=preload("res://studio/core.gd")
const Files=preload("res://studio/files.gd")
const LIB="user://patterns-v1.json"
const RING=["UP","UP_RIGHT","RIGHT","DOWN_RIGHT","DOWN","DOWN_LEFT","LEFT","UP_LEFT"]
const LABELS={"sequence":"Генератор нот","stretch":"Растянуть","soft":"Притянуть к сетке","space":"Распределить","reverseTime":"Обратить время","replace":"Заменить тип","applyStyle":"Вставить свойства","repeatGap":"Повторить с интервалом","pastePreview":"Вставить копию","pattern":"Вставить паттерн","fix":"Исправить выделенное"}
var h
var d
var patterns=[]
var sampled={}
var recent=[]
var previous={}
var preview=[]
var original=[]
var settings={}
var current_pattern={}
var picking=false
var clone_mode=false

func _init(host):
	h=host
	d=h.doc

func load_library():
	if not h.test_mode and FileAccess.file_exists(LIB):
		import_patterns(LIB,true)

func reset():
	previous={}
	preview=[]
	original=[]
	sampled={}
	picking=false
	clone_mode=false

func remember(kind):
	recent.erase(kind)
	recent.push_front(kind)
	if recent.size()>8: recent.pop_back()
	if kind!=sampled.get("type"): sampled={}

func sample(item):
	sampled=item.duplicate(true)
	for key in ["time","_l","_group","_locked"]: sampled.erase(key)
	picking=false
	h.pick(item.type)
	h.notify("Кисть · "+h.note_name(item.type))

func select(id):
	var pool=d.all_items().filter(d.accepts)
	match id:
		"similar":
			var types={}
			for n in d.chosen: types[n.type]=true
			if not types: types[h.brush]=true
			d.chosen=pool.filter(func(n):return types.has(n.type))
		"invert":
			var rest=[]
			# Mark by identity so identical simultaneous swipes remain independent.
			for n in d.chosen: n["_was_selected"]=true
			for n in pool:
				if not n.has("_was_selected"): rest.append(n)
			for n in d.chosen: n.erase("_was_selected")
			d.chosen=rest
		_: d.chosen=pool
	h.notify("Выделено · "+str(d.chosen.size()))

func filter_menu():
	h.sheet("Фильтр выделения")
	for pair in [["all","Все дорожки"],["notes","Ноты и реверсы"],["events","События"],["fx","Эффекты"]]:
		h.menu(pair[1],set_filter.bind(pair[0]),d.selection_filter==pair[0])

func set_filter(kind):
	d.selection_filter=kind
	d.chosen=d.chosen.filter(d.accepts)
	h.queue_redraw()

func group_items(ungroup):
	if not d.chosen or not d.editable(d.chosen): return
	d.checkpoint("Разгруппировать" if ungroup else "Сгруппировать")
	var tag=str(Time.get_unix_time_from_system())+"-"+str(Time.get_ticks_usec())
	for n in d.expand_groups(d.chosen):
		if ungroup: n.erase("_group")
		else: n._group=tag
	d._sync()

func lock_menu():
	h.sheet("Защита дорожек")
	if d.chosen:
		var on=not d.chosen.all(func(n): return n.get("_locked")==true)
		h.menu("Защитить выделение" if on else "Снять защиту выделения",toggle_selection.bind(on),true)
	h.menu("Снять все блокировки",unlock)
	h.info("Защищённые объекты можно выбрать и скопировать. Для изменения снимите защиту.")
	for i in h.row_count():
		var k=h.row_kind(i)
		var idx=i-h.lane_base(k)
		var key=d.lane_key({"type":h.lane_name(k),"_l":idx})
		var label=h.note_name(h.lane_name(k)) if k<10 else ("События " if k==10 else "FX ")+str(idx+1)
		var on=key in d.meta.get("swmeLocks",[])
		h.menu(("Заблокировано · " if on else "")+label,toggle_lane.bind(key),on)

func toggle_lane(key):
	d.checkpoint("Защита дорожки")
	var locks=d.meta.get("swmeLocks",[])
	if key in locks: locks.erase(key)
	else: locks.append(key)
	d.meta.swmeLocks=locks
	d._sync()
	lock_menu()

func toggle_selection(on):
	d.checkpoint("Защита объектов")
	for n in d.chosen:
		if on: n._locked=true
		else: n.erase("_locked")
	d._sync()

func unlock():
	d.checkpoint("Снять блокировки")
	d.meta.erase("swmeLocks")
	for n in d.all_items(): n.erase("_locked")
	d._sync()

func clone_drag(dt,row):
	var batch=d.fresh_copies(d.chosen)
	for n in batch: n.time+=dt
	if row>=0 and batch.size()==1 and batch[0].type not in Core.DIRECTIONS: Core.set_row(batch[0],row)
	if not d.insert_batch(batch,"Копия перетаскиванием"): h.notify(d.message)
	else: h.notify("Скопировано · "+str(batch.size()))
	clone_mode=false

func operation(id,opts={},source=[]):
	var items=source if source else (d.clipboard if id=="pastePreview" else d.chosen)
	if id not in ["pattern","sequence"] and not items:
		h.notify("Буфер пуст" if id=="pastePreview" else "Сначала выделите объекты")
		return
	if id=="stretch" and items.size()==1 and Core.length_of(items[0])<=0:
		h.notify("Выделите несколько нот или длинный объект")
		return
	if id=="applyStyle" and not sampled:
		h.notify("Сначала скопируйте свойства")
		return
	var defaults={"factor":150.0,"power":60.0,"gap":1.0,"count":2,"at":h.time,"rotate":0,"flip":false,"scale":100.0,"target":h.brush}
	defaults.merge(h.prefs.get("edit_defaults",{}),true)
	defaults.merge(opts,true)
	if id=="sequence":
		defaults.a=opts.get("a",snappedf(h.time,0.000001))
		defaults.b=opts.get("b",snappedf(h.duration,0.000001))
		defaults.step=opts.get("step",h.prefs.get("sequence_step",1.0))
	settings=defaults
	original=[] if id in ["pattern","sequence"] else items.duplicate()
	var rev=d.revision
	h.sheet(LABELS[id],func():
		if rev!=d.revision: return h.warn("Карта изменилась. Откройте команду заново.")
		if not update(id): return false
		return commit(id)
	,"Применить","editPreview")
	var area=Control.new()
	area.custom_minimum_size.y=112
	area.draw.connect(draw_preview.bind(area,id))
	h.form_stack.add_child(area)
	h.fields.area=area
	h.fields.stats=h.text_node("",13,h.DIM)
	h.form_stack.add_child(h.fields.stats)
	match id:
		"sequence":
			var row=h.stack(h.form_stack,true)
			h.entry("a","От, с",settings.a,row)
			h.entry("b","До, с",settings.b,row)
			numeric("step","Шаг в долях")
			h.info("Цикл ← ↑ → ↓ по карте темпа. Занятые позиции пропускаются.")
			h.menu("По частотам и атакам",h.attack_form)
			h.menu("Записать тапами",h.start_take)
			h.menu("Заполнить паузы в выделении · от 3 нот",h.spectrum.fill_selection)
		"stretch": numeric("factor","Длина, % от исходной")
		"soft": numeric("power","Сила, 0–100 %   ·   сетка 1/"+str(d.division))
		"repeatGap":
			numeric("gap","Промежуток между копиями, долей")
			numeric("count","Количество копий, 1–64")
		"pastePreview","pattern":
			numeric("at","Позиция курсора, с")
			if id=="pattern":
				numeric("scale","Длина паттерна, %")
				var row=h.stack(h.form_stack,true)
				h.native_button(row,"Поворот 45°",func():
					settings.rotate=(settings.rotate+1)%8
					update(id))
				h.native_button(row,"Отразить",func():
					settings.flip=not settings.flip
					update(id))
		"replace":
			var choice=OptionButton.new()
			choice.custom_minimum_size.y=44
			var pool=Core.DIRECTIONS if original[0].type in Core.DIRECTIONS else (Core.FX if original[0].type in Core.FX else Core.EVENTS)
			for k in pool: choice.add_item(h.note_name(k))
			if settings.target not in pool: settings.target=pool[0]
			choice.select(pool.find(settings.target))
			h.form_stack.add_child(choice)
			choice.item_selected.connect(func(i):
				settings.target=pool[i]
				update(id))
		"fix": h.info("Сдвиг к ближайшей линии сетки. Одновременные стрелки сохраняются.")
	for k in h.fields:
		if h.fields[k] is LineEdit: h.fields[k].text_changed.connect(func(_v):update(id))
	update(id)

func numeric(key,title):
	h.entry(key,title,settings[key])

func update(id):
	preview=[]
	for k in ["factor","power","gap","count","at","scale","a","b","step"]:
		if h.fields.has(k): settings[k]=h.num(k)
	h.fields.area.queue_redraw()
	h.fields.stats.text=""
	if not (settings.factor>0 and settings.factor<=10000 and settings.scale>0 and settings.scale<=10000 and settings.gap>=0 and settings.gap<=10000 and settings.count>=1 and settings.count<=64 and floorf(settings.count)==settings.count and settings.at>=0 and settings.at<=86400 and settings.power>=0 and settings.power<=100):
		return h.warn("Проверьте значения и диапазоны")
	if id=="repeatGap" and settings.count*original.size()>250000: return h.warn("Слишком много копий")
	if id=="sequence":
		if not (settings.a>=0 and settings.b>settings.a and settings.b<=h.duration+0.001 and settings.step>=0.0625 and settings.step<=64):
			return h.warn("Проверьте границы и шаг от 0,0625 до 64 долей")
		if d.beat_at(settings.b)-d.beat_at(settings.a)>5000*settings.step+0.000001:
			return h.warn("Выберите до 5000 позиций")
	preview=build(id,original,settings)
	if not preview: return h.warn("Нет свободных позиций" if id=="sequence" else "Нет подходящих объектов")
	if preview.any(func(n): return not Core.number(n.time) or n.time<0 or n.time>86400): return h.warn("За пределами карты")
	var span=d.selected_range(preview)
	h.fields.stats.text="%d шт.    %s – %s   ·   %.2f доли"%[preview.size(),h.stamp(span.x),h.stamp(span.y),d.beat_at(span.y)-d.beat_at(span.x)]
	h.sheet_error.hide()
	return true

func build(id,items,opt):
	if id=="sequence":
		var first=ceil(d.beat_at(opt.a)/opt.step-0.000001)*opt.step
		var count=ceili((d.beat_at(opt.b)-first)/opt.step-0.000001)
		if count<1 or count>5000: return []
		var occupied={}
		var notes=d.history.back()[0].notes if h.fields.has("adjusting") else d.data.notes
		for note in notes: occupied[roundi(note.time*1000000)]=true
		var result=[]
		for i in count:
			var t=d.time_at(first+i*opt.step)
			if t<0 or occupied.has(roundi(t*1000000)): continue
			result.append({"time":t,"type":d.added_direction(["LEFT","UP","RIGHT","DOWN"][i%4])})
		return result
	if id=="pattern": return render_pattern(current_pattern,opt)
	if not items: return []
	var limits=d.selected_range(items)
	var a=limits.x
	var b=limits.y
	var times={}
	for n in items: times[n.time]=true
	var ordered=times.keys()
	ordered.sort()
	for i in ordered.size(): times[ordered[i]]=i
	var out=[]
	if id=="repeatGap":
		var step=d.beat_at(b)-d.beat_at(a)+opt.gap
		for j in range(1,int(opt.count)+1):
			for n in d.fresh_copies(items):
				var start=d.beat_at(n.time)
				var finish=d.beat_at(n.time+Core.length_of(n))
				n.time=d.time_at(start+step*j)
				if finish>start: n.duration=d.time_at(finish+step*j)-n.time
				out.append(n)
		return out
	var anchor=d.snap(opt.at)
	for n in (d.fresh_copies(items) if id=="pastePreview" else items.duplicate(true)):
		match id:
			"pastePreview": n.time=anchor+(n.time-a)
			"stretch":
				n.time=a+(n.time-a)*opt.factor/100.0
				if Core.length_of(n)>0: n.duration=Core.length_of(n)*opt.factor/100.0
			"reverseTime": n.time=maxf(a,a+(b-n.time-Core.length_of(n)))
			"space":
				if ordered.size()>1: n.time=lerpf(a,ordered.back(),float(times[n.time])/(ordered.size()-1))
			"soft","fix":
				var beat=roundf(d.beat_at(n.time)*d.division)/d.division
				n.time=lerpf(n.time,maxf(0,d.time_at(beat)),1.0 if id=="fix" else opt.power/100.0)
			"replace":
				if (n.type in Core.DIRECTIONS)!=(opt.target in Core.DIRECTIONS) or (n.type in Core.FX)!=(opt.target in Core.FX): return []
				n.type=opt.target
				if n.type=="TEXT" and not n.has("text"): n.text="Текст"
				if n.type=="NOTE_SPEED" and not n.has("speed"): n.speed=1.0
			"applyStyle":
				if n.type!=sampled.type: return []
				n.merge(sampled,true)
		out.append(n)
	return out

func commit(id):
	var before=original.duplicate(true)
	var adjusting=h.fields.has("adjusting")
	if adjusting and d.revision!=previous.revision: return false
	if not d.editable(preview): return h.warn(d.message)
	if id in ["pastePreview","pattern","repeatGap","sequence"]:
		if adjusting:
			var targets=previous.targets
			if not d.editable(targets): return h.warn(d.message)
			var base=d.history.back()[0]
			var added_notes=preview.filter(func(n):return n.type in Core.DIRECTIONS).size()
			if base.notes.size()+added_notes>250000 or base.events.size()+preview.size()-added_notes>250000 or Core.validate({"notes":preview})!="": return h.warn("Слишком много объектов или неверные параметры")
			d.data=base.duplicate(true)
			d.rows=d.history.back()[2].duplicate()
			d.history.pop_back()
		if not d.insert_batch(preview,LABELS[id]): return h.warn(d.message)
		h.seek_to(d.selected_range(preview).x)
	else:
		if not d.editable(original): return h.warn(d.message)
		if preview==original: return h.warn("Изменений нет")
		if Core.validate({"events":preview})!="": return h.warn("Недопустимые параметры")
		if adjusting:
			original=previous.targets
			if not d.editable(original): return false
		else: d.checkpoint(LABELS[id])
		for i in original.size(): original[i].merge(preview[i],true)
		d.chosen=original.duplicate()
		d._sync()
	previous={"id":id,"settings":settings.duplicate(),"revision":d.revision,"before":before,"targets":d.chosen.duplicate(),"pattern":current_pattern,"sample":sampled.duplicate(true)}
	var saved=settings.duplicate()
	if id=="sequence": h.prefs.sequence_step=settings.step
	for k in ["a","b","step","at"]: saved.erase(k)
	h.prefs.edit_defaults=saved
	h.save_prefs()
	h.notify(LABELS[id]+" · "+str(preview.size()))
	return true

func repeat_last():
	if not previous: return h.notify("Сначала примените преобразование")
	var opt=previous.settings.duplicate()
	opt.at=h.time
	current_pattern=previous.pattern
	if previous.id=="applyStyle": sampled=previous.sample
	operation(previous.id,opt)

func adjust():
	if not previous or previous.revision!=d.revision or not d.history:
		h.notify("Сразу после применения откройте параметры операции")
		return
	# Work against a snapshot until the user confirms. Cancel leaves the live map intact.
	current_pattern=previous.pattern
	if previous.id=="applyStyle": sampled=previous.sample
	operation(previous.id,previous.settings,previous.before)
	if h.sheet_type=="editPreview":
		h.fields.adjusting=true
		update(previous.id)

func draw_preview(area,id):
	var r=Rect2(Vector2.ZERO,area.size)
	h_preview_bg(area,r)
	if not preview: return
	var first=d.selected_range(preview)
	var show_source=id not in ["pastePreview","pattern","sequence"]
	if show_source:
		var src=d.selected_range(original)
		first.x=minf(first.x,src.x)
		first.y=maxf(first.y,src.y)
	var span=maxf(0.25,first.y-first.x)
	if not show_source:
		for lane in [d.data.notes,d.data.events]:
			var i=lane.bsearch_custom({"time":first.x},Core.earlier)
			while i<lane.size() and lane[i].time<=first.x+span:
				preview_mark(area,lane[i],first.x,span,Color(h.DIM,0.55),false)
				i+=1
	else:
		for n in original: preview_mark(area,n,first.x,span,Color(h.DIM,0.55),false)
	for n in preview: preview_mark(area,n,first.x,span,h.accent,true)

func h_preview_bg(area,r):
	area.draw_rect(r,h.INSET)
	for i in 12:
		area.draw_line(Vector2(0,8+i*8.7),Vector2(r.size.x,8+i*8.7),Color(h.DIM,0.15))

func preview_mark(area,n,a,span,col,filled):
	var ww=area.size.x-20
	var pos=Vector2(10+ww*(n.time-a)/span,8+8.7*h.track_index(n))
	var w=clampf(Core.length_of(n)*ww/span,6.0,maxf(6,area.size.x-pos.x))
	area.draw_rect(Rect2(pos-Vector2(3,3),Vector2(w,6)).grow(0 if filled else 1),col,filled)

func save_pattern(title,category):
	if not d.chosen or not title.strip_edges(): return h.warn("Нужны выделение и название")
	var anchor=d.beat_at(d.selected_range(d.chosen).x)
	var items=d.fresh_copies(d.chosen)
	for n in items:
		var begin=d.beat_at(n.time)
		if Core.length_of(n)>0: n.duration=d.beat_at(n.time+Core.length_of(n))-begin
		n.time=maxf(0,begin-anchor)
	patterns.append({"title":title,"category":category,"items":items,"star":false})
	return persist()

func render_pattern(p,opt):
	var out=d.fresh_copies(p.items)
	var beat=d.beat_at(d.snap(opt.at))
	for n in out:
		var start=beat+n.time*opt.scale/100.0
		if n.has("duration"): n.duration=d.time_at(start+n.duration*opt.scale/100.0)-d.time_at(start)
		n.time=d.time_at(start)
		if n.type in RING: n.type=RING[(RING.find(n.type)+int(opt.rotate))%8]
		if opt.flip: n.type=Core.reflected(n.type,"mirrorX")
	return out

func library():
	h.sheet("Паттерны")
	h.menu("Сохранить выделение",name_pattern,true).disabled=d.chosen.is_empty()
	var row=h.stack(h.form_stack,true)
	h.menu("Импорт",h.file_dialog.bind("patternOpen"),false,row)
	h.menu("Экспорт",h.file_dialog.bind("patternSave"),false,row).disabled=patterns.is_empty()
	if not patterns:
		h.info("Выделите ноты и эффекты. Рисунок сохранится в долях и подстроится под темп новой карты.")
		return
	var order=patterns.duplicate()
	order.sort_custom(func(a,b):return a.star if a.star!=b.star else a.category.naturalnocasecmp_to(b.category)<0)
	var heading=""
	for p in order:
		var tag=("★  " if p.star else "")+(p.category if p.category else "Без категории")
		if tag!=heading:
			heading=tag
			h.info(tag,h.accent)
		row=h.stack(h.form_stack,true)
		h.menu(p.title+"  ·  "+str(p.items.size()),choose_pattern.bind(p),false,row)
		for pair in [[("★" if p.star else "☆"),star.bind(p)],["×",delete_pattern.bind(p)]]:
			var b=h.menu(pair[0],pair[1],false,row)
			b.size_flags_horizontal=Control.SIZE_SHRINK_END
			b.custom_minimum_size.x=44

func choose_pattern(p):
	current_pattern=p
	operation("pattern",{"rotate":0,"flip":false,"scale":100.0})

func name_pattern():
	h.sheet("Новый паттерн",func():return save_pattern(h.val("title"),h.val("category")))
	h.entry("title","Название","Рисунок "+str(patterns.size()+1))
	h.entry("category","Категория","")

func star(p):
	p.star=not p.star
	persist()
	library()

func delete_pattern(p):
	h.confirm("Удалить паттерн?",p.title,func():
		patterns.erase(p)
		persist()
		library(),"Удалить")

func persist():
	if h.test_mode: return true
	return export_patterns(LIB)

func export_patterns(path):
	var text=JSON.stringify({"version":1,"patterns":patterns},"",false,true)
	if text.to_utf8_buffer().size()>16000000 or not Files.save_text(path,text): return h.warn("Не удалось записать библиотеку")
	return true

func import_patterns(path,startup=false):
	var data=Files.parse_json(Files.read_bytes(path,16000000))
	if not data is Dictionary or data.get("version")!=1 or not data.get("patterns") is Array: return h.warn("Нужен файл .swpatterns")
	for p in data.patterns:
		if not p is Dictionary or not p.get("title") is String or not p.get("category") is String or not p.get("star") is bool or not p.get("items") is Array or not p.items or Core.validate({"notes":p.items})!="": return h.warn("Проверьте паттерны")
		for n in p.items:
			if n.type not in Core.DIRECTIONS+Core.FX+Core.EVENTS or not n.get("_group","") is String: return h.warn("Неизвестный объект")
	for p in data.patterns:
		if not patterns.has(p): patterns.append(p)
	if not startup: persist()
	return true
