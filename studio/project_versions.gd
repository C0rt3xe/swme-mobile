@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
const Files=preload("res://studio/files.gd")
const SESSION="user://work-session.json"
var h
var d
var session={}
var versions=[]
var file=""
var last_auto=-1
var saved_at=0
var ghost=[]
var diff=[]
func version_file(path,id):
	# “Save as” starts its own history, even for two exports of the demo map.
	var key=path if path and path!=h.DRAFT else id
	if path==h.DRAFT and session.get("id")==id: key=session.get("versions_key",id)
	return "user://versions-"+str(key.hash())+".json"

func _init(host):
	h=host
	d=h.doc

func setup():
	if h.test_mode or not FileAccess.file_exists(SESSION): return
	var obj=Files.parse_json(Files.read_bytes(SESSION,256000))
	if obj is Dictionary and obj.get("recent") is Array: session=obj

func loaded(path):
	ghost=[]
	diff=[]
	last_auto=d.revision
	saved_at=0
	var id=d.meta.get("swmeDocument","")
	if not id is String or not id or not id.is_valid_int():
		id=str(hash(path)) if path and path!=h.DRAFT else str(Time.get_ticks_usec())+str(randi())
		if not path and h.files.entries.has("orbit.mp3"): id="0"
		d.meta.swmeDocument=id
	file=version_file(path,id)
	versions=[]
	if h.test_mode: return
	if FileAccess.file_exists(file):
		var store=Files.parse_json(Files.read_bytes(file,48000000))
		if store is Array:
			for v in store:
				if v is Dictionary and v.get("name") is String and v.get("meta") is Dictionary and Core.validate(v.get("chart"))=="" and v.get("manual") is bool: versions.append(v)
	if h.prefs.get("restore_session",true) and (path==h.DRAFT or session.get("path")==path):
		if session.get("id")==id:
			h.zoom=clampf(session.get("zoom",h.zoom),0.001,820)
			h.pan_to(session.get("offset",0))
			h.seek_to(session.get("time",0),false)
			if h.fixed_layout: h.set("track_scroll",session.get("scroll",0))
	if path and path!=h.DRAFT: remember(path)

func exported(path):
	if h.test_mode: return
	var dest=version_file(path,d.meta.get("swmeDocument",""))
	if dest!=file:
		file=dest
		# Preserve existing checkpoints belonging to the destination.
		var combined=versions.duplicate()
		if FileAccess.file_exists(file):
			var existing=Files.parse_json(Files.read_bytes(file,48000000))
			if existing is Array:
				for v in existing:
					if v is Dictionary and v.get("manual")==true and v.get("meta") is Dictionary and v.get("name") is String and Core.validate(v.get("chart"))=="" and not combined.has(v): combined.append(v)
		if combined: persist(combined)
	remember(path)

func remember(path):
	if h.test_mode: return
	var recent=session.get("recent",[])
	recent=recent.filter(func(p): return p is Dictionary and p.get("path") is String and p.get("title") is String and p.path!=path)
	var thumbnail=""
	if h.files.picture:
		var img=h.files.picture.get_image()
		if img and not img.is_empty():
			if img.is_compressed(): img.decompress()
			img.resize(60,60)
			thumbnail=Marshalls.raw_to_base64(img.save_jpg_to_buffer(0.7))
	recent.push_front({"path":path,"title":d.data.title,"cover":thumbnail})
	session.recent=recent.slice(0,10)
	save_session()

func save_session():
	if h.test_mode or d.data.is_empty(): return
	if h.path_now!=h.DRAFT:
		session.versions_key=h.path_now if h.path_now else d.meta.get("swmeDocument","")
	session.merge({"id":d.meta.get("swmeDocument",""),"time":h.time,"zoom":h.zoom,"offset":h.offset,"scroll":h.get("track_scroll") if h.fixed_layout else 0,"path":h.path_now},true)
	if not session.has("recent"): session.recent=[]
	Files.save_text(SESSION,JSON.stringify(session))

func restore():
	var path=session.get("path","")
	if path is String and path!="" and path!=h.DRAFT and not h.test_mode:
		if FileAccess.file_exists(path) and path.get_extension().to_lower() in ["swmap","zip","json"]: h.load_path(path)

func recent_menu():
	h.sheet("Недавние проекты")
	if not session.get("recent",[]): h.info("Откройте или экспортируйте карту, чтобы добавить её сюда.")
	for p in session.get("recent",[]):
		if not p is Dictionary or not p.get("path") is String or not p.get("title") is String: continue
		var row=h.stack(h.form_stack,true)
		if p.get("cover",""):
			var img=Image.new()
			if img.load_jpg_from_buffer(Marshalls.base64_to_raw(p.cover))==OK:
				var pic=TextureRect.new()
				pic.texture=ImageTexture.create_from_image(img)
				row.add_child(pic)
		h.menu(p.title+" · "+p.path.uri_decode().get_file(),h.protect.bind(h.load_path.bind(p.path)),false,row)
	h.menu("Открыть другую карту",h.protect.bind(h.file_dialog.bind("open")))

func tick():
	if not d.dirty or last_auto==d.revision or h.test_mode: return
	if not saved_at: saved_at=Time.get_ticks_msec()+60000
	if Time.get_ticks_msec()>=saved_at: save("",false)

func save(title,manual=true):
	saved_at=Time.get_ticks_msec()+60000
	if not manual and last_auto==d.revision: return true
	if manual and not title.strip_edges(): return h.warn("Введите название версии")
	var entry={"name":(title+" · " if manual else "Авто · ")+Time.get_datetime_string_from_system(false,true),"manual":manual,"chart":d.data.duplicate(true),"meta":d.meta.duplicate(true),"rows":d.rows.duplicate()}
	var next=[entry]
	var automatic=0 if manual else 1
	for v in versions:
		if not v.manual:
			if automatic>=5: continue
			automatic+=1
		next.append(v)
	if not persist(next): return false
	last_auto=d.revision
	return true

func persist(next):
	if not h.test_mode:
		var json=JSON.stringify(next,"",false,true)
		if json.to_utf8_buffer().size()>48000000 or not Files.save_text(file,json): return h.warn("Нет места для версии. Удалите старые точки.")
	versions=next
	return true

func menu():
	h.sheet("Версии карты")
	h.menu("Создать контрольную точку",named,true)
	h.menu("Показать ноты другой карты",h.file_dialog.bind("ghostOpen"))
	if ghost or diff: h.menu("Скрыть сравнение",clear)
	h.info("На устройстве сохраняются правки карты и пять автоматических версий. Музыка, видео и обложка остаются текущими.")
	for v in versions: h.menu(v.name,detail.bind(v))

func clear():
	ghost=[]
	diff=[]
	h.queue_redraw()

func named():
	h.sheet("Контрольная точка",func():return save(h.val("label")))
	h.entry("label","Название","Версия "+str(versions.size()+1))

func detail(v):
	h.sheet("Версия карты")
	h.info(v.name)
	compare(v.chart)
	h.info("Добавлено %d · убрано %d · изменено %d"%[diff.filter(func(r):return r.mode==1).size(),diff.filter(func(r):return r.mode==-1).size(),diff.filter(func(r):return r.mode==0).size()])
	h.menu("Сравнить на таймлайне",func():h.notify("Зелёный +   Красный −   Жёлтый · правка"),true)
	h.menu("Ноты версии полупрозрачно",show_ghost.bind(v.chart.notes))
	h.menu("Восстановить с отменой",restore_version.bind(v))
	h.menu("Удалить версию",h.confirm.bind("Удалить версию?",v.name,erase.bind(v),"Удалить"))

func erase(v):
	var next=versions.duplicate()
	next.erase(v)
	persist(next)
	clear()
	menu()

func restore_version(v):
	var trial=Core.new()
	if not trial.load_map(v.chart,v.meta): return h.notify("Повреждённая версия")
	if not d.editable(d.all_items()) or d.meta.get("swmeLocks",[]): return h.notify("Снимите защиту перед восстановлением")
	for k in ["audioFile","audioFormat","background","backgroundFile","backgroundStart","videoFile","coverFile"]:
		trial.data.erase(k)
		if k in d.data: trial.data[k]=d.data[k]
	d.checkpoint("Восстановить версию")
	d.data=trial.data
	trial.meta.swmeDocument=d.meta.get("swmeDocument","")
	d.meta=trial.meta
	d.rows=trial.rows
	if v.get("rows") is Array and v.rows.size()==2 and v.rows.all(func(n):return Core.number(n) and n>=1 and n<=8): d.rows=[int(v.rows[0]),int(v.rows[1])]
	d.chosen.clear()
	clear()
	d._sync()

func show_ghost(notes):
	diff=[]
	ghost=notes.duplicate(true)
	h.queue_redraw()

func import_ghost(path):
	var temp=Core.new()
	if Files.new().open(path,temp): show_ghost(temp.data.notes)
	else: h.notify("Не удалось открыть карту")

func compare(chart):
	clear()
	# Match equal objects first, then pair remaining objects at the same timestamp.
	for key in ["notes","events"]:
		var old={}
		for n in chart[key]:
			var signature=JSON.stringify(n,"",true,true)
			if not old.has(signature): old[signature]=[]
			old[signature].append(n)
		var extra=[]
		for n in d.data[key]:
			var bucket=old.get(JSON.stringify(n,"",true,true),[])
			if bucket: bucket.pop_back()
			else: extra.append(n)
		var removed={}
		for bucket in old.values():
			for n in bucket:
				if not removed.has(n.time): removed[n.time]=[]
				removed[n.time].append(n)
		for n in extra:
			var group=removed.get(n.time,[])
			var mode=1
			if group:
				group.pop_back()
				mode=0
			diff.append({"item":n,"mode":mode})
		for group in removed.values():
			for n in group: diff.append({"item":n,"mode":-1})

func history():
	h.sheet("История карты")
	h.menu("Версии и сравнение",menu,true)
	var list=d.history.duplicate()
	var ahead=d.future.duplicate()
	ahead.reverse()
	list.append_array(ahead)
	for i in range(list.size(),-1,-1):
		var label=list[i-1][3] if i else "Начало истории"
		h.menu(("%02d   "%i)+label,go.bind(i),i==d.history.size())

func go(i):
	var delta=i-d.history.size()
	for j in absi(delta):
		if not d.undo(delta>0): break
	h.queue_redraw()
