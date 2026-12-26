@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
const KEYS=[KEY_Q,KEY_W,KEY_E,KEY_A,KEY_D,KEY_Z,KEY_X,KEY_C]
const SYMBOLS=["↖","↑","↗","←","→","↙","↓","↘"]
var h
var d
var pitch
var bus=""
var start=0.0
var end=0.0
var active=false
var origin=0.0
var take_end=0.0
var takes=[]
var selected=-1
var beat_ms=500
var next=0
var countdown=0
var measuring=false
var first=0
var samples=[]
var capturing=false

func _init(host):
	h=host
	d=h.doc

func reset():
	active=false
	start=0
	end=0
	takes=[]
	selected=-1
	capturing=false

func update_pitch():
	if h.prefs.get("keep_pitch",false) and not pitch:
		var slot=AudioServer.bus_count
		AudioServer.add_bus()
		bus="SWME Playback "+str(h.get_instance_id())
		AudioServer.set_bus_name(slot,bus)
		pitch=AudioEffectPitchShift.new()
		AudioServer.add_bus_effect(slot,pitch)
	if pitch:
		pitch.pitch_scale=1.0/h.rate
		h.audio.bus=bus if h.prefs.get("keep_pitch",false) and h.rate!=1.0 else "Master"

func shutdown():
	if bus:
		var slot=AudioServer.get_bus_index(bus)
		if slot>0: AudioServer.remove_bus(slot)

func loop_menu():
	var range=d.selected_range(d.chosen) if d.chosen else {"x":h.time,"y":minf(h.duration,h.time+8)}
	if range.y<=range.x: range.y=minf(h.duration,d.time_at(d.beat_at(range.x)+1))
	if end>start: range={"x":start,"y":end}
	h.sheet("Повтор A–B",func():return set_loop(h.num("a"),h.num("b")),"Включить")
	var row=h.stack(h.form_stack,true)
	h.entry("a","A · начало, с",range.x,row)
	h.entry("b","B · конец, с",range.y,row)
	row=h.stack(h.form_stack,true)
	h.native_button(row,"A на курсоре",func():h.fields.a.text=str(h.time))
	h.native_button(row,"B на курсоре",func():h.fields.b.text=str(h.time))
	h.menu("Взять выделение",from_selection).disabled=d.chosen.is_empty()
	if active: h.menu("Отключить повтор",stop_loop,true)
	h.info("Границы можно задавать на таймлайне командами «Начало A» и «Конец B». Минимальная длина 0,1 с.")

func set_loop(a,b):
	if not (a>=0 and b<=h.duration and b-a>=0.099999): return h.warn("Проверьте A и B · от 0,1 с в пределах песни")
	start=a
	end=b
	active=true
	h.seek_to(a)
	return true

func from_selection():
	if not d.chosen: return
	var span=d.selected_range(d.chosen)
	set_loop(span.x,minf(h.duration,maxf(d.time_at(d.beat_at(span.y)+1.0/d.division),span.x+0.1)))

func stop_loop():
	active=false
	h.queue_redraw()

func looping():
	return active and end<=h.duration and end>start and not capturing and h.sheet_type!="record"

func ahead():
	var t=h.time if not d.chosen else d.selected_range(d.chosen).x
	h.seek_to(maxf(0,t-h.prefs.get("lead",2.0)))
	if not h.playing: h.playback()

func peak(dir):
	if not d.transients: return h.notify("Атаки не найдены")
	var idx=d.transients.bsearch(h.time+0.001) if dir>0 else d.transients.bsearch(h.time-0.001)-1
	if idx<0 or idx>=d.transients.size(): return h.notify("Больше нет атак")
	h.seek_to(d.transients[idx])

func tempo(points):
	if not h.fields.get("keepBeats") or not h.fields.keepBeats.button_pressed: return d.tempo(points)
	var trial=Core.new()
	if not trial.load_map({"notes":[],"timing":points,"bpm":points[0].bpm,"gridOffset":points[0].time}): return false
	if not d.editable(d.all_items()): return h.warn(d.message)
	var changes=[]
	for n in d.all_items():
		var a=trial.time_at(d.beat_at(n.time))
		var b=trial.time_at(d.beat_at(n.time+Core.length_of(n)))
		if a<0 or a>86400 or not is_finite(b): return h.warn("После смены темпа объект выйдет за границы")
		changes.append([n,a,b-a])
	d.checkpoint("Темп с переносом нот")
	d.data.bpm=points[0].bpm
	d.data.gridOffset=points[0].time
	d.data.timing=points.duplicate(true)
	for item in changes:
		item[0].time=item[1]
		if item[2]>0: item[0].duration=item[2]
	d._sync()
	return true

func record():
	if not h.has_sound: return h.notify("Загрузите музыку")
	origin=start if active else (0 if h.time>=h.duration else h.time)
	take_end=end if active else h.duration
	takes=[]
	h.pause()
	h.sheet("Запись направлений",func():
		if selected<0 or not takes[selected]: return h.warn("Запишите хотя бы одну стрелку")
		if not d.insert_batch(takes[selected].duplicate(true),"Записать дубль"): return h.warn(d.message)
		return true,"Вставить дубль","directions")
	h.fields.status=h.text_node("",15,h.accent)
	h.form_stack.add_child(h.fields.status)
	for indices in [[0,1,2],[3,-1,4],[5,6,7]]:
		var row=h.stack(h.form_stack,true)
		for i in indices:
			var pad=h.native_button(row,("Стоп" if i<0 else SYMBOLS[i]+"  "+OS.get_keycode_string(KEYS[i])),finish_take if i<0 else tap.bind(i),i<0)
			pad.focus_mode=Control.FOCUS_NONE
			pad.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
			pad.custom_minimum_size.y=48
	var row=h.stack(h.form_stack,true)
	h.native_button(row,"Ещё дубль",begin_take)
	h.native_button(row,"Сменить дубль",change_take)
	h.native_button(h.form_stack,"Прослушать дубль",listen)
	h.info("Четыре удара до старта. Вставляется только выбранный дубль. A–B ограничивает запись.")
	begin_take()

func begin_take():
	h.pause()
	measuring=false
	capturing=true
	takes.append([])
	selected=takes.size()-1
	beat_ms=clampi(roundi(60000.0/d.segment(origin).bpm/h.rate),120,3000)
	h.seek_to(origin)
	countdown=4
	next=Time.get_ticks_msec()
	status()

func status():
	if h.sheet_type=="directions":
		var desc="Отсчёт · "+str(countdown) if countdown else ("Запись" if capturing else "Выбран")
		h.fields.status.text=desc+"   ·   дубль %d/%d   ·   %d нот"%[selected+1,takes.size(),takes[selected].size()]

func finish_take():
	capturing=false
	countdown=0
	h.pause()
	status()

func change_take():
	finish_take()
	selected=(selected+1)%takes.size()
	status()

var listen_idx=-1
func listen():
	finish_take()
	listen_idx=0
	h.seek_to(origin)
	h.playback()

func tap(i):
	if not capturing or countdown or not h.playing: return
	var t=snappedf(clampf(h.time-h.delay_ms*h.rate/1000.0,0,h.duration),0.001)
	var take=takes[selected]
	if take and take.back().type==Core.ARROWS[i] and t-take.back().time<0.025: return
	take.append({"time":t,"type":d.added_direction(Core.ARROWS[i])})
	status()

func calibrate():
	h.pause()
	h.sheet("Задержка нажатий",func():
		if samples.size()<5: return h.warn("Нужно хотя бы пять нажатий")
		h.delay_ms=median()
		h.save_prefs()
		return true,"Применить","calibrate")
	h.info("Нажимайте в такт щелчкам или используйте пробел. Медиана отклонения учитывает реакцию и задержку вывода.")
	var pad=h.native_button(h.form_stack,"ТАП",measure,true)
	pad.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	pad.focus_mode=Control.FOCUS_NONE
	pad.custom_minimum_size.y=106
	h.fields.status=h.text_node("Ожидание ударов",15,h.accent)
	h.form_stack.add_child(h.fields.status)
	samples=[]
	measuring=true
	next=Time.get_ticks_msec()+350
	first=next
	beat_ms=600

func median():
	var values=samples.duplicate()
	values.sort()
	return values[values.size()/2]

func measure():
	var elapsed=Time.get_ticks_msec()-first
	if elapsed<0: return
	samples.append(posmod(elapsed+300,600)-300)
	h.fields.status.text="%d тапов   ·   %+d мс"%[samples.size(),median()]

func tick():
	var now=Time.get_ticks_msec()
	if h.sheet_type=="calibrate" and measuring and now>=next:
		h.clicks.hit(0,maxf(0.25,h.volume))
		next+=beat_ms
	if h.sheet_type!="directions": return
	if capturing and not h.playing and now>=next:
		if countdown:
			status()
			h.clicks.hit(1 if countdown==4 else 0,h.volume)
			countdown-=1
			next+=beat_ms
		else:
			h.seek_to(origin)
			h.playback()
			status()
			next=9223372036854775807
	if h.playing and not capturing and listen_idx>=0:
		while listen_idx<takes[selected].size() and takes[selected][listen_idx].time<=h.time:
			h.clicks.hit(2,h.volume)
			listen_idx+=1
	if h.time>=take_end and (h.playing or next==9223372036854775807):
		next=0
		finish_take()

func key(e):
	if not e.pressed or e.echo: return false
	if h.sheet_type=="calibrate" and e.keycode==KEY_SPACE:
		measure()
		return true
	if h.sheet_type=="directions" and e.keycode in KEYS:
		tap(KEYS.find(e.keycode))
		return true
	return false

func closed():
	if h.sheet_type in ["directions","calibrate"]:
		capturing=false
		measuring=false
		countdown=0
		h.pause()
