extends RefCounted
const Surface=preload("res://studio/module_surface.gd")
const Files=preload("res://studio/files.gd")
const Core=preload("res://studio/core.gd")
const BINARY_HASH="182235410ec77b93106c1b4c954660069ee574d1c7d34b0dc4ec70c9c5d8b875"
const ROOT="res://examples/modules/"
const LIBRARY="user://approved-modules.json"
const Request=preload("res://studio/net.gd")
var requests={}
var traffic={}
const CAPS={"apps.dos":"локальная программа DOS по выбору пользователя","network.get":"HTTPS · получить JSON по точным адресам","browser.open":"открыть ссылку в системном браузере после подтверждения","theme":"цвета интерфейса","chart.read":"чтение карты","chart.write":"изменение дорожек","selection":"выделение","playback":"воспроизведение","grid":"сетка","project.write":"метаданные карты после трёх подтверждений","settings.write":"параметры этого модуля","audio.waveform":"огибающая звука","ui.layout":"предлагать раскладки","core.extend":"правила Core после трёх подтверждений","core.inspect":"сводка после трёх подтверждений"}
const DEFAULT={"bg":"#040b1d","surface":"#0c1930","timeline":"#07132a","elevated":"#162c46","border":"#233c58","text":"#effaff","muted":"#a5bdd5","ink":"#05203a","accent":"#7bdcff","note":"#88deff","event":"#62e9cf","fx":"#baaaff","reverse":"#fbc06d","danger":"#ff8394","hover":"#1b3654","selection":"#163e5d","cursor":"#ff7891","playhead":"#ff7891","grid":"#233c58"}
var h
var dos
var registry={}
var paths={}
var hashes={}
var options={}
var workers={}
var seen={}
var error=""
var offered={}
var requested=""
var state_tag=""
var chart_cache={}
var revision=-1
var by_id={}
var selected=[]
var capture=""
var touch=-1
var seen_wave=0
var generation=0
var token_theme=DEFAULT.duplicate()
var card_assets={}
var suspended={}
var last_warning=""
var before={}
var previous={}
var active=""
var pending={}
var access_hash=""
var hovered=""

func _init(app):
	h=app
	dos=preload("res://studio/dos.gd").new(h)
func fail(s):
	error=s
	return false
func ident(k):
	return k is String and RegEx.create_from_string("^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,79}$").search(k)!=null
func version(v):
	return v is String and v.length()<=32 and RegEx.create_from_string("^[0-9]+[.][0-9]+[.][0-9]+$").search(v)!=null

func module_tree_ok(n,allowed):
	if n.type=="module": return n.module in allowed
	if n.type=="group":
		for child in n.children:
			if not module_tree_ok(child,allowed): return false
	return true

func layout_ok(m,layout):
	if not h.board.valid(layout): return fail(h.board.error)
	var allowed=[m.id]
	for d in m.dependencies: allowed.append(d.id)
	if not module_tree_ok(layout.wide,allowed) or not module_tree_ok(layout.compact,allowed):
		return fail("Панель ссылается на необъявленную зависимость")
	return true

func validate(m):
	error=""
	if not m is Dictionary or m.get("format")!="SWME.Module" or not ident(m.get("id")) or not version(m.get("version")) or not m.get("name") is String: return fail("Некорректный манифест .swmodule")
	var minor=m.get("apiMinor",0 if m.has("swme") else -1)
	if m.get("api")!=1 or not Core.number(minor) or minor<0 or minor>3 or floor(minor)!=minor: return fail("Поддерживается Module API 1.0–1.3. Проверьте api и apiMinor.")
	if not m.get("capabilities") is Array or not m.get("dependencies") is Array or not m.get("files") is Dictionary or not m.get("settings",{}) is Dictionary: return fail("Проверьте права, файлы и зависимости")
	for k in m.capabilities:
		if not k is String or not CAPS.has(k): return fail("Недоступное право в Godot · "+str(k).left(70))
		if (k in ["core.inspect","ui.layout"] and minor<2) or (k=="core.extend" and minor<3): return fail("Право требует более новой версии API")
	if "apps.dos" in m.capabilities:
		if OS.get_name()!="Windows":return fail("Для DOSBox нужна Windows-версия SWME")
		if minor<3 or m.dependencies or m.capabilities.any(func(c):return c not in ["theme","apps.dos"]): return fail("DOSBox требует API 1.3 без дополнительных прав и зависимостей")
	for field in ["network","links"]:
		var cap="network.get" if field=="network" else "browser.open"
		if cap not in m.capabilities and not m.has(field): continue
		var urls=m.get(field)
		if cap not in m.capabilities or minor<(2 if field=="network" else 3) or not urls is Array or urls.is_empty() or urls.size()>6: return fail("Укажите точные адреса HTTPS для "+cap)
		var seen_urls={}
		for url in urls:
			if not Request.endpoint(url) or url in seen_urls: return fail("Недопустимый или повторный адрес HTTPS")
			seen_urls[url]=true
	if (m.has("layout") or m.get("presets",[])) and not "ui.layout" in m.capabilities: return fail("Раскладка требует ui.layout")
	if m.dependencies.size()>16: return fail("Не более 16 прямых зависимостей")
	var unique_deps={}
	for dep in m.dependencies:
		if not dep is Dictionary or not ident(dep.get("id")) or not version(dep.get("version")) or dep.id==m.id or not registry.has(dep.id) or registry[dep.id].version!=dep.version: return fail("Сначала установите точную зависимость · "+str(dep).left(100))
		if unique_deps.has(dep.id) or depends(dep.id,m.id): return fail("Повтор или цикл зависимостей")
		unique_deps[dep.id]=true
	var ids={}
	if not m.get("contributes",[]) is Array or m.get("contributes",[]).size()>12: return fail("Некорректный список компонентов")
	for item in [m]+m.get("contributes",[]):
		if not item is Dictionary or not ident(item.get("id")) or not ident(item.get("entry")) or not m.files.get(item.entry) is String or m.files[item.entry].length()>800000 or ids.has(item.id): return fail("Ошибка точки входа")
		ids[item.id]=true
	for key in m.get("settings",{}):
		var v=m.settings[key]
		if not ident(key) or not v is Dictionary or not check_value(v,v.get("default")): return fail("Неверная настройка · "+str(key))
	if m.has("layout") and not layout_ok(m,m.layout): return false
	if not m.get("presets",[]) is Array or m.get("presets",[]).size()>20: return fail("Список пресетов повреждён")
	for p in m.get("presets",[]):
		if not p is Dictionary or not p.get("name") is String or not p.get("layout") is Dictionary or not layout_ok(m,p.layout): return fail("Ошибочный пресет")
	if m.has("extensions") and not "core.extend" in m.capabilities: return fail("Нужен core.extend")
	if "core.extend" in m.capabilities:
		if not m.get("extensions") is Array or not m.extensions or m.extensions.size()>8: return fail("Нет поддерживаемых правил")
		var hooks={}
		var names={}
		for e in m.extensions:
			if not e is Dictionary or not ident(e.get("id")) or not e.get("hook") is String or hooks.has(e.hook) or names.has(e.id): return fail("Неверный ID правила")
			hooks[e.hook]=true
			names[e.id]=true
			if e.get("hook")=="note.add" and e.get("effect") in ["mirrorX","mirrorY"]: continue
			if e.get("hook")=="fx.duration" and Core.number(e.get("seconds")) and e.seconds>=0.05 and e.seconds<=60: continue
			return fail("Неизвестное расширение Core")
	return true

func check_value(v,x):
	match v.get("type"):
		"boolean": return x is bool
		"color": return x is String and (x in DEFAULT or Color.html_is_valid(x))
		"number": return Core.number(x) and Core.number(v.get("min",-100000)) and Core.number(v.get("max",100000)) and x>=v.get("min",-100000) and x<=v.get("max",100000)
		"enum": return v.get("options") is Array and v.options.size()<=128 and x is String and x in v.options
		"text","string": return x is String and x.length()<4096
	return false

func restore():
	if h.test_mode or not FileAccess.file_exists(LIBRARY): return
	var list=Files.parse_json(Files.read_bytes(LIBRARY,512000))
	if not list is Array: return
	for row in list.slice(0,40):
		if not row is Dictionary or not row.get("path") is String or not row.get("hash") is String: continue
		var path=row.path
		if path.get_extension()!="swmodule" or path.begins_with("\\\\") or path.begins_with("//"): continue
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path)==row.hash:
			var m=Files.parse_json(Files.read_bytes(path,3000000))
			if validate(m):
				register(m,path,row.hash)
				if row.get("options") is Dictionary:
					for k in row.options:
						if m.get("settings",{}).has(k) and check_value(m.settings[k],row.options[k]): options[m.id][k]=row.options[k]
				if row.get("disabled")==true: suspended[m.id]=true
func save():
	if h.test_mode: return
	var data=[]
	for id in registry: data.append({"path":paths[id],"hash":hashes[id],"options":options[id],"disabled":suspended.has(id)})
	if not Files.save_text(LIBRARY,JSON.stringify(data)): h.notify("Не удалось записать список модулей")
func register(m,path,hash_value):
	registry[m.id]=m
	paths[m.id]=path
	hashes[m.id]=hash_value
	options[m.id]={}
	suspended.erase(m.id)
func install(path):
	var bytes=Files.read_bytes(path,3000000)
	var m=Files.parse_json(bytes)
	if not validate(m):
		h.sheet("Модуль отключён")
		h.info(error,h.PINK)
		return
	var ctx=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	var sha=ctx.finish().hex_encode()
	h.sheet("Установить   ·   "+m.name.left(36),func():
		if FileAccess.get_sha256(path)!=sha: return h.warn("Файл изменён. Начните заново.")
		var expected=h.val("sha").strip_edges().to_lower()
		if expected and expected!=sha: return h.warn("SHA-256 не совпадает")
		if not validate(m): return h.warn(error)
		if registry.has(m.id):
			if active: leave()
			if h.module_name and depends(h.module_name,m.id): h.revoke()
			stop_all()
			previous[m.id]=[registry[m.id],paths[m.id],hashes[m.id]]
		register(m,path,sha)
		save()
		h.call_deferred("open_package",m.id)
		return true
	,"Установить и открыть","install")
	h.sheet_design="Установка модуля"
	h.info(m.id+"   ·   "+m.version+"    /    API 1."+str(int(m.get("apiMinor",0))),h.accent)
	h.info(str(m.get("description","")).left(320))
	var rights=[]
	for cap in m.capabilities: rights.append(CAPS[cap])
	h.info("Запрашивает   ·   "+", ".join(rights))
	for line in addresses(m): h.info(line)
	h.info("Код выполняется в QuickJS. Сеть и расширения Core требуют трёх дополнительных подтверждений. Проверьте автора и хэш.")
	h.info("SHA-256\n"+sha)
	h.entry("sha","Сверить с хэшем из публикации (необязательно)","")

func depends(id,target):
	var todo=[id]
	var seen_ids={}
	while todo:
		var k=todo.pop_back()
		if k==target: return true
		if k in seen_ids or k not in registry: continue
		seen_ids[k]=true
		for dep in registry[k].dependencies: todo.append(dep.id)
	return false
func available(id,visited=[],depths=null):
	if id not in registry or id in suspended or id in visited or visited.size()>16: return false
	if depths==null: depths={}
	if depths.has(id): return depths[id]+visited.size()<=16
	var depth=0
	for d in registry[id].dependencies:
		if not available(d.id,visited+[id],depths) or registry[d.id].version!=d.version: return false
		depth=maxi(depth,depths[d.id]+1)
	depths[id]=depth
	return true
func open(id,preset=null):
	if not available(id):
		h.notify("Модуль отключён или его зависимости не совпадают")
		return
	if FileAccess.get_sha256(paths[id])!=hashes[id]:
		h.notify("Файл изменился. Установите модуль заново.")
		return
	var pkg=registry[id]
	var ui=preset if preset!=null else pkg.get("layout")
	if ui==null:
		var n={"type":"module","module":id,"id":"panel","size":1,"hideTitle":true,"style":{}}
		ui={"format":"SWME.UI","version":2,"breakpoint":940,"wide":n,"compact":n.duplicate(true),"dependencies":[id]}
	if not layout_ok(pkg,ui):
		h.notify(error)
		return
	if not active:
		before=h.board.snapshot()
		before.classic=h.classic
	else:
		if h.module_name==active and active!=id: h.revoke()
		stop_all()
	active=id
	h.classic=true
	h.spectrum.transform(true)
	h.board.use(ui.duplicate(true))
	h.page="editor"
	h.preview_large=false
	h.queue_redraw()
func leave():
	stop_all()
	if h.module_name==active: h.revoke()
	active=""
	h.board.resume(before)
	if before.has("classic"):
		h.classic=before.classic
		h.spectrum.transform(h.classic)
	before={}
	h.page="editor"
	h.preview_large=false
	h.queue_redraw()
func stop_all():
	dos.close()
	cancel_requests()
	capture=""
	touch=-1
	for w in workers.values():
		w.close()
		w.queue_free()
	workers.clear()
	seen.clear()
func disable(id):
	if not suspended.has(id):
		suspended[id]=true
		if active and not available(active): leave()
		if h.module_name and depends(h.module_name,id): h.revoke()
		stop_all()
	else: suspended.erase(id)
	save()
	h.modules_menu()
func rollback(id):
	if active: leave()
	if h.module_name and depends(h.module_name,id): h.revoke()
	stop_all()
	if previous.has(id):
		var v=previous[id]
		if FileAccess.get_sha256(v[1])==v[2] and validate(v[0]): register(v[0],v[1],v[2])
		else: suspended[id]=true
		previous.erase(id)
	else:
		registry.erase(id)
		hashes.erase(id)
		options.erase(id)
		paths.erase(id)
		suspended.erase(id)
	save()
	h.modules_menu()
func config(id):
	var m=registry[id]
	h.sheet(m.name.left(32),func():
		var changes={}
		for k in m.get("settings",{}):
			var cfg=m.settings[k]
			var v=h.val(k)
			if cfg.type=="boolean": v=h.fields[k].button_pressed
			elif cfg.type=="number": v=h.num(k)
			elif cfg.type=="enum": v=h.fields[k].get_item_text(h.fields[k].selected)
			if not check_value(cfg,v): return h.warn("Проверьте "+k)
			changes[k]=v
		options[id]=changes
		generation+=1
		save()
		return true
	)
	h.info(m.id+"   ·   "+m.version+"\n"+hashes[id])
	h.sheet_design="Параметры PHASE" if id=="studio.phase" else "Настройки модуля"
	h.info(", ".join(m.capabilities))
	h.menu("Открыть",open.bind(id),true)
	for preset in m.get("presets",[]): h.menu(preset.name,open.bind(id,preset.layout))
	if "core.extend" in m.capabilities or "core.inspect" in m.capabilities or "project.write" in m.capabilities or "network.get" in m.capabilities or "browser.open" in m.capabilities or "apps.dos" in m.capabilities:
		if h.module_name==id: h.menu("Отозвать доступ",h.revoke)
		else: h.menu("Рассмотреть запрос к Core",grant.bind(id))
	h.menu("Включить" if id in suspended else "Отключить",disable.bind(id))
	h.menu("Вернуть предыдущий пакет" if previous.has(id) else "Удалить модуль",rollback.bind(id))
	for k in m.get("settings",{}):
		var cfg=m.settings[k]
		var current=options[id].get(k,cfg.default)
		var label=str(cfg.get("label",k))
		if cfg.type=="boolean":
			var b=CheckBox.new()
			b.text=label
			b.button_pressed=current
			h.form_stack.add_child(b)
			h.fields[k]=b
		elif cfg.type=="enum":
			h.info(label)
			var b=OptionButton.new()
			for o in cfg.options: b.add_item(str(o))
			b.select(cfg.options.find(current))
			h.form_stack.add_child(b)
			h.fields[k]=b
		else: h.entry(k,label,current)
func grant(id):
	if not available(id) or FileAccess.get_sha256(paths[id])!=hashes[id]: return
	var rules={}
	var notes=addresses(registry[id])
	if "project.write" in registry[id].capabilities: notes.append("Изменение названия, автора, BPM, смещения, сложности и времени полёта")
	if "core.inspect" in registry[id].capabilities: notes.append("Сводка карты · число нот, событий и ошибок")
	for e in registry[id].get("extensions",[]):
		if not "core.extend" in registry[id].capabilities: return
		rules[e.hook]=e.get("effect",e.get("seconds"))
		notes.append(str(e.hook)+"   →   "+str(rules[e.hook]))
	h.consent={"path":paths[id],"id":id,"version":registry[id].version,"hash":hashes[id],"rules":rules,"summary":"\n".join(notes),"step":1,"expires":Time.get_ticks_msec()+180000}
	h.permit(1)

func refresh_chart():
	var d=h.doc
	var list=[]
	var links=[]
	by_id.clear()
	var prev=""
	for lane in [d.data.notes,d.data.events]:
		for o in lane:
			var id=str(d.revision)+"_"+str(list.size())
			by_id[id]=o
			var item={"id":id,"data":o.duplicate(true),"kind":"note" if o.type in Core.DIRECTIONS else ("fx" if o.type in Core.FX or o.type in ["BLACKOUT","DISCO"] else "event")}
			item.data.erase("_l")
			item.data.erase("_locked")
			item.data.erase("_group")
			if o.type=="REVERSE":
				item.flow="reverse"
				prev=id
			if o.type=="REVERSE_BACK":
				item.flow="normal"
				if prev: links.append({"from":prev,"to":id})
				prev=""
			list.append(item)
	chart_cache={"items":list,"links":links,"directions":Core.DIRECTIONS,"glyphs":{"UP_LEFT":"↖","UP":"↑","UP_RIGHT":"↗","LEFT":"←","RIGHT":"→","DOWN_LEFT":"↙","DOWN":"↓","DOWN_RIGHT":"↘","REVERSE":"⟳","REVERSE_BACK":"⟲"},"events":Core.EVENTS+Core.FX,"title":d.data.title,"artist":d.data.artist,"difficulty":d.meta.get("difficulty",5),"noteTravelTime":d.data.noteTravelTime,"bpm":d.data.bpm}
	revision=d.revision
func frame():
	dos.tick()
	poll_requests()
	if not workers: return
	if revision!=h.doc.revision: refresh_chart()
	if seen_wave!=h.wave.size():
		seen_wave=h.wave.size()
		for w in workers.values(): w.revision=-1
	selected=[]
	if h.doc.chosen:
		var selected_refs={}
		for obj in h.doc.chosen: selected_refs[str(obj.type)+"@"+str(obj.time)]=true
		for k in by_id:
			var o=by_id[k]
			if selected_refs.has(str(o.type)+"@"+str(o.time)) and (h.doc.chosen.size()==by_id.size() or h.doc.index_of(o)>=0): selected.append(k)
	state_tag=str(hash([selected,h.doc.division,h.doc.snap_mode,h.doc.snapping,h.rate,h.playing,generation,h.module_name,h.doc.rules,token_theme]))
	var now=Time.get_ticks_msec()
	for id in workers.keys():
		if workers.has(id): workers[id].tick(now)
func snapshot(id,topic,full):
	if not available(id): return {}
	var m=registry[id]
	var caps=m.capabilities
	var d=h.doc
	if revision!=d.revision: refresh_chart()
	var extended=h.module_name==id and access_hash==hashes[id]
	var data={"topic":topic,"extended":extended,"extensions":[]}
	if extended:
		for e in m.get("extensions",[]):
			if h.doc.rules.has(e.hook): data.extensions.append(e.id)
	if "playback" in caps: data.playback={"time":h.time,"duration":h.duration,"playing":h.playing,"speed":h.rate}
	if topic=="playback": return data
	if "theme" in caps: data.theme=token_theme.duplicate()
	data.settings={}
	for k in m.get("settings",{}):
		var cfg=m.settings[k]
		var v=options[id].get(k,cfg.default)
		if cfg.type=="color": v=token_theme.get(v,v) if "theme" in caps else DEFAULT.get(v,v)
		data.settings[k]=v
	if "grid" in caps:
		data.grid={"offset":d.data.gridOffset,"bpm":d.data.bpm,"enabled":d.snapping,"division":d.division,"timing":d.points(),"mode":d.snap_mode}
	if "selection" in caps: data.selection=selected
	if "chart.read" in caps:
		data.history={"canUndo":not d.history.is_empty(),"canRedo":not d.future.is_empty()}
		if full: data.chart=chart_cache
	if full and "audio.waveform" in caps: data.waveform={"values":Array(h.wave),"duration":minf(900,h.duration)}
	return data
func draw(node,r):
	var id=node.module
	var key=node.id
	var script=""
	if available(id):
		var m=registry[id]
		if not node.get("part",""): script=m.files[m.entry]
		else:
			for part in m.get("contributes",[]):
				if part.id==node.part: script=m.files[part.entry]
	if not script or not r.has_area():
		h.spectrum.draw_text(r,"Модуль недоступен · "+id,13,h.PINK,true,true)
		return
	seen[key]=true
	if not workers.has(key):
		if workers.size()>=10: return
		var p=Surface.new()
		workers[key]=p
		h.add_child(p)
		h.move_child(p,h.spectrum.nodes.get_index())
		p.launch(self,node,script,hashes[id])
	var panel=workers[key]
	if id=="studio.phase": panel.design_controls=h.designs.controls_for(key)
	if panel.failure:
		h.spectrum.draw_text(r,panel.failure,12,h.PINK,true,true)
		return
	panel.position=r.position.round()
	panel.size=r.size.floor()
	panel.visible=true
	h.hit(r,"mod_surface",key)
func finish():
	for key in workers:
		if not seen.has(key): workers[key].visible=false
	seen.clear()

func event(e):
	if not workers or h.page!="editor" or h.preview_large: return false
	if not (e is InputEventMouse or e is InputEventScreenDrag or e is InputEventScreenTouch): return false
	var p=e.position
	var hit=h.target(p)
	var key=capture if capture else (hit.value if hit.get("id")=="mod_surface" else "")
	if key not in workers: return false
	var w=workers[key]
	if not w.visible or w.failure: return false
	var q=p-w.position
	var val={"x":q.x,"y":q.y,"button":0,"ctrl":false,"shift":false,"delta":0,"alt":false,"buttons":0,"pointerId":1}
	var kind="pointermove"
	if e is InputEventMouse:
		val.ctrl=e.ctrl_pressed
		val.shift=e.shift_pressed
		val.alt=e.alt_pressed
		val.buttons=e.button_mask
	if e is InputEventMouseButton:
		if e.button_index in [4,5,6,7]:
			if not e.pressed: return true
			kind="wheel"
			val.delta=(-100 if e.button_index in [4,6] else 100)*maxf(e.factor,0.1)
		else:
			kind="pointerdown" if e.pressed else "pointerup"
			val.button=2 if e.button_index==2 else (1 if e.button_index==3 else 0)
	elif e is InputEventScreenTouch:
		if touch!=-1 and touch!=e.index: return true
		touch=e.index if e.pressed else -1
		kind="pointerdown" if e.pressed else ("pointercancel" if e.canceled else "pointerup")
	elif e is InputEventScreenDrag and touch!=e.index: return true
	if kind=="pointerdown":
		if h.spectrum.editing(): h.get_viewport().gui_release_focus()
		capture=key
	if kind in ["pointerup","pointercancel"]: capture=""
	w.event(kind,val)
	return true

func dispatch(w,c):
	var id=w.owner_id
	if not available(id) or hashes[id]!=w.security_tag: return {}
	if not w.allowed or w.credits<=0 or Time.get_ticks_msec()>w.deadline or h.open_sheet or h.dialog.visible or not w.is_visible_in_tree() or h.page!="editor" or h.preview_large: return {}
	w.credits-=1
	var key=c.op
	if key in ["requestExtended","inspect","setExtension","offerLayout","getJSON","openExternal","launchDOS"]:
		if w.special: return {}
		w.special=true
	var v=c.get("value")
	var m=registry[id]
	var caps=m.capabilities
	var ok=false
	var data=null
	match key:
		"command":
			if not v is Dictionary: return {}
			key=v.get("op","")
			if key in ["add","move","update","remove","duplicate","undo","redo","project"]:
				if w.spent or w.gesture_revision!=h.doc.revision: return {}
				w.spent=true
			if key=="project":
				if "project.write" in caps and h.module_name==id and hashes[id]==access_hash and w.revision==h.doc.revision:
					ok=project_patch(v.get("fields"))
			else: ok=command(v,caps,w.revision)
		"setting":
			if "settings.write" in caps and v is Dictionary and m.get("settings",{}).has(v.get("key")) and check_value(m.settings[v.key],v.get("value")):
				options[id][v.key]=v.value
				save()
				generation+=1
				ok=true
		"requestExtended":
			if "core.inspect" in caps or "core.extend" in caps or "project.write" in caps or "network.get" in caps or "browser.open" in caps or "apps.dos" in caps:
				requested=id
				h.notify("Запрос "+id+" · откройте «Модули»")
				ok=true
		"inspect":
			if h.module_name==id and hashes[id]==access_hash and "core.inspect" in caps:
				data={"notes":h.doc.data.notes.size(),"events":h.doc.data.events.size(),"errors":h.doc.issues.size()}
				ok=true
		"setExtension":
			if h.module_name==id and hashes[id]==access_hash and "core.extend" in caps and v is Dictionary and v.get("enabled") is bool:
				for e in m.extensions:
					if e.id!=v.get("id"): continue
					if v.enabled: h.doc.rules[e.hook]=e.get("effect",e.get("seconds"))
					else: h.doc.rules.erase(e.hook)
					ok=true
		"launchDOS":
			if "apps.dos" in caps and h.module_name==id and hashes[id]==access_hash:
				dos.offer(id)
				ok=true
		"getJSON":
			if authorized(w,"network.get","network",v) and not requests.has(id):
				var now=Time.get_ticks_msec()
				var recent=traffic.get(id,[]).filter(func(t):return now-t<60000)
				if recent.size()<8:
					recent.append(now)
					traffic[id]=recent
					var req=Request.new()
					requests[id]=req
					req.start(w,v)
					return {}
		"openExternal":
			if authorized(w,"browser.open","links",v):
				var ref=weakref(w)
				h.confirm("Открыть в браузере?",id+"\n"+v+"\nСайт увидит ваш IP. Дальнейший переход контролирует браузер.",func():
					var obj=ref.get_ref()
					if not obj or not authorized(obj,"browser.open","links",v): return
					if not h.test_mode: OS.shell_open(v)
					obj.event("result",{"ok":true,"op":"openExternal"})
				,"Открыть")
				return {}
		"offerLayout":
			if "ui.layout" in caps and layout_ok(m,v):
				offered={"id":id,"layout":v}
				ok=true
				h.notify("Новый макет · откройте «Модули»")
	if ok: h.queue_redraw()
	return {"ok":ok,"op":str(key).left(60),"data":data,"error":"" if ok else "Действие недоступно"}

func command(c,caps,rev):
	var d=h.doc
	if not c is Dictionary or not c.get("op") is String: return false
	var t=c.get("time")
	match c.op:
		"play","seek","speed","pause":
			if not "playback" in caps: return false
			match c.op:
				"play": h.playback()
				"pause": h.pause()
				"seek":
					if not Core.number(t): return false
					h.seek_to(t)
				"speed":
					if not Core.number(c.get("value")) or c.value<0.25 or c.value>3: return false
					h.rate=c.value
					h.audio.pitch_scale=h.rate
		"snapMode":
			if "grid" not in caps or c.get("value") not in ["grid","onset","grid-onset"]: return false
			d.snap_mode=c.value
		"grid":
			if not "grid" in caps or not Core.number(c.get("division",d.division)) or floor(c.get("division",d.division))!=c.get("division",d.division) or int(c.get("division",d.division)) not in Core.DIVISIONS or not c.get("enabled",d.snapping) is bool: return false
			d.division=int(c.get("division",d.division))
			d.snapping=c.get("enabled",d.snapping)
		"select":
			if not "selection" in caps or rev!=d.revision or not c.get("ids") is Array or c.ids.size()>5000: return false
			var chosen=[]
			var ids={}
			for k in c.ids:
				if not by_id.has(k) or ids.has(k): return false
				ids[k]=true
				chosen.append(by_id[k])
			d.chosen=chosen
		"add","move","remove","update","undo","redo","duplicate":
			if "chart.write" not in caps or rev!=d.revision or not c.get("snap",false) is bool: return false
			if c.op=="add":
				if not Core.number(t) or not c.get("type") is String or t<0 or t>86400: return false
				return d.add(c.type,t,not c.get("snap",false))
			if c.op in ["undo","redo"]: return d.undo(c.op=="redo")
			if not "selection" in caps or not d.chosen: return false
			if c.op=="remove": d.remove()
			if c.op in ["move","duplicate"]:
				if not Core.number(c.get("delta")) or absf(c.delta)>86400: return false
				var first=d.chosen[0].time
				if c.op=="move": d.shift(d.snap(first+c.delta,not c.get("snap",false))-first)
				else:
					var saved=d.clipboard
					d.copy_selection()
					var result=d.paste(first+c.delta)
					d.clipboard=saved
					return result
			if c.op=="update":
				if not c.get("fields") is Dictionary or d.chosen.size()!=1: return false
				for k in c.fields:
					var v=c.fields[k]
					match k:
						"type":
							if v not in Core.DIRECTIONS+Core.EVENTS+Core.FX: return false
						"duration","time","speed":
							if not Core.number(v) or v<0 or v>86400 or (k=="speed" and (v<0.25 or v>4)): return false
							if k=="duration" and not Core.can_stretch(d.chosen[0]): return false
						"color":
							if not v is String or not Color.html_is_valid(v):return false
						"text":
							if not v is String or v.length()>4096:return false
						_: return false
				return d.edit(d.chosen[0],c.fields)
		_: return false
	return true

func project_patch(fields):
	if not fields is Dictionary or fields.is_empty(): return false
	var d=h.doc
	var pts=d.points()
	for k in fields:
		var v=fields[k]
		match k:
			"title","artist":
				if not v is String or v.length()>256: return false
			"difficulty":
				if not Core.number(v) or v<0 or v>100: return false
			"noteTravelTime":
				if not Core.number(v) or v<=0 or v>100000: return false
			"bpm": pts[0].bpm=v
			"gridOffset": pts[0].time=v
			_: return false
	if not Core.valid_timing(pts) or pts[0].time>86400: return false
	d.checkpoint()
	for k in fields:
		if k!="difficulty": d.data[k]=fields[k]
		if k in ["title","artist","difficulty"]: d.meta[k]=fields[k]
	if fields.has("bpm") or fields.has("gridOffset"): d.data.timing=pts
	d._sync()
	return true
func addresses(pkg):
	var lines=[]
	if "apps.dos" in pkg.capabilities:lines.append("DOSBox · запустить выбранные вами DOS-файлы в памяти, читать клавиши окна и воспроизводить звук. Модуль не получает файлы. Сеть для модуля выключена.")
	for url in pkg.get("network",[]): lines.append("Чтение JSON · "+url+" · сервер увидит IP")
	for url in pkg.get("links",[]): lines.append("Внешний браузер · "+url+" · подтверждение каждого перехода")
	return lines
func authorized(w,cap,field,url):
	if not w or not w.host or not w.is_visible_in_tree() or not available(w.owner_id): return false
	var id=w.owner_id
	return h.module_name==id and hashes[id]==access_hash and w.security_tag==access_hash and cap in registry[id].capabilities and Request.endpoint(url) and url in registry[id].get(field,[])
func cancel_requests():
	for req in requests.values(): req.end("Доступ отозван")
	requests.clear()
func poll_requests():
	for id in requests.keys():
		var r=requests[id]
		var w=r.worker.get_ref()
		if not authorized(w,"network.get","network","https://"+r.host_name+r.path) or r.digest!=access_hash:
			r.end("Доступ отозван")
			requests.erase(id)
			continue
		r.tick()
		if r.done:
			w.event("result",r.result)
			requests.erase(id)
