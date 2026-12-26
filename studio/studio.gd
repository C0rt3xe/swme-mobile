@tool
extends "res://studio/roll.gd"

@onready var audio:AudioStreamPlayer=$Transport
@onready var game_panel:TextureRect=$GamePanel
@onready var game=$GamePanel/Screen/Game
@onready var screen:SubViewport=$GamePanel/Screen
const LOGO=preload("res://art/app.png")
const PREFS="user://native-settings.json"
const DRAFT="user://recovery.swmap"
var work
const NumInput=preload("res://studio/number_input.gd")
var page="editor"
var tab_fx=false
var list_scroll:=0
var assembly_scroll:=0
var playing=false
var rate:=1.0
var clicks=preload("res://studio/click_track.gd").new()
var volume:=0.45
var follow:=true
var has_sound:=false
var pending_reload:=false
var resume_preview:=false
var saving_at:=0
var prefs={}
var preview_rect:=Rect2()
var sidebar:=Rect2()
var open_sheet:PanelContainer
var md=preload("res://mobile_material.gd").new(self)
var sheet_back:ColorRect
var fields={}
var form_stack:VBoxContainer
var sheet_type=""
var sheet_error:Label
var dialog:FileDialog
var consent={}
var module_name=""
var ui_selected="palette"
var sheet_box:ScrollContainer
var active_touch:=-1
var restore_pending=false
var test_mode=false
var use_scale:=1.0
var audio_worker:Thread
var from_audio:AudioStream
var pref_past:Array=[]
var pref_future:Array=[]
var drag_ready:=false
var path_now:=""
var last_snapshot:={}
var before_drag=0.0
const PALETTE_DEFAULT={"left":214,"right":264,"preview":true,"palette":true,"mirror":false,"vertical":false}
const MOBILE_DEFAULT={"left":200,"right":230,"preview":false,"palette":true,"mirror":false,"vertical":false}
var edit_variant="wide"

var spectrum
var modules
var cutter
var board
var classic:=true
var fixed_layout:=false
var scene_layout=preload("res://studio/scene_layout.gd").new()
var sheet_design=""
var designs=preload("res://studio/design_layout.gd").new()

@export_tool_button("Меню и диалоги · 2D","Window") var edit_dialogs=open_design.bind("Menus")
@export_tool_button("Интерфейс PHASE · 2D","Control") var edit_phase=open_design.bind("PHASE")

func open_design(scene):
	if Engine.is_editor_hint():
		Engine.get_singleton("EditorInterface").open_scene_from_path("res://ui/"+scene+".tscn")

## Положение курсора на примере Polar Orbit. Только для просмотра в Godot.
@export_custom(PROPERTY_HINT_RANGE,"0,24,0.01,suffix:с",PROPERTY_USAGE_EDITOR)
var preview_time:=1.36:
	set(value):
		preview_time=value
		if Engine.is_editor_hint(): queue_redraw()

# Keep the editor independent of user settings, modules, recovery files,
# playback, project windows and global signals.
func setup_canvas_preview():
	set_process(false)
	set_process_input(false)
	set_process_unhandled_key_input(false)
	art=preload("res://studio/art.gd").new(self)
	spectrum=preload("res://studio/spectrum.gd").new(self)
	spectrum.transform(true)
	board={"working":false}
	prefs=default_prefs()
	doc.load_map(example_data(),{"difficulty":4})
	if doc.data.notes.size()>2: doc.select(doc.data.notes[2])
	var sound=load("res://examples/Orbit.mp3")
	if sound:
		duration=sound.get_length()
		has_sound=true
		wave=Files.analyze(sound)[0]
	zoom=94.0
	queue_redraw()

func prepare_canvas_preview(view_size:Vector2):
	slim=view_size.y<535
	compact=view_size.x<940 or view_size.y<610
	time=preview_time
	offset=maxf(0,time-view_size.x*0.32/zoom)

func _get_tooltip(at_position:Vector2) -> String:
	if not work or fixed_layout: return super._get_tooltip(at_position)
	var item=target(at_position)
	var id=item.get("id","")
	var text=item.get("tip","")
	if id in work.names:
		if not text: text=work.names[id]
		var key=work.bindings.get(id,"")
		if key and not text.contains(key): text+="    "+key
		if work.HELP.has(id): text+="\n"+work.HELP[id]
	elif id=="object":
		text+="\nAlt и перетаскивание создают копию. Ctrl отключает привязку."
	return text

func _ready():
	scene_layout.attach(self)
	setup_skin()
	if Engine.is_editor_hint():
		setup_canvas_preview()
		return
	video=preload("res://studio/video.gd").new(self)
	art=preload("res://studio/art.gd").new(self)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	modules=preload("res://studio/module_host.gd").new(self)
	board=preload("res://studio/layout.gd").new(self)
	cutter=preload("res://studio/trim.gd").new(self)
	spectrum=preload("res://studio/spectrum.gd").new(self)
	test_mode="--swme-test" in OS.get_cmdline_user_args()
	if not test_mode:
		get_tree().auto_accept_quit=false
		get_tree().quit_on_go_back=false
	var w=get_window()
	if not DisplayServer.is_touchscreen_available() and not test_mode:
		var usable=DisplayServer.screen_get_usable_rect(w.current_screen)
		if w.size.x>usable.size.x or w.size.y>usable.size.y:
			w.size=Vector2i(mini(1366,usable.size.x-20),mini(820,usable.size.y-40))
			w.move_to_center()
	w.min_size=Vector2i(320,300)
	if OS.has_feature("mobile"):
		use_scale=clampf(float(DisplayServer.screen_get_dpi())/165.0,1.0,minf(3.5,minf(w.size.x,w.size.y)/320.0))
		w.content_scale_factor=use_scale
	clicks.setup(self)
	load_prefs()
	work=preload("res://studio/workbench.gd").new(self)
	clicks.metro=prefs.get("metro")==true
	clicks.notes=prefs.get("ticks")==true
	if prefs.get("favorite") is Array:
		for k in prefs.favorite:
			if k in Core.DIRECTIONS+Core.EVENTS+Core.FX: favorite.append(k)
	if prefs.get("snap_mode") in ["grid","onset","grid-onset"]: doc.snap_mode=prefs.snap_mode
	if Core.number(prefs.get("delay_ms")): delay_ms=clampf(prefs.delay_ms,-500,500)
	modules.restore()
	board.restore()
	spectrum.transform(classic)
	dialog=FileDialog.new()
	dialog.use_native_dialog=OS.has_feature("windows") or OS.has_feature("macos") or OS.has_feature("android")
	dialog.access=FileDialog.ACCESS_FILESYSTEM
	add_child(dialog)
	w.files_dropped.connect(_on_drop)
	doc.changed.connect(_changed)
	audio.finished.connect(_finished)
	resized.connect(_resize)
	_resize()
	restore_pending=not test_mode and FileAccess.file_exists(DRAFT)
	example()
	if restore_pending: call_deferred("recovery_prompt")
	elif prefs.get("restore_session",true): work.versions.restore.call_deferred()

func default_prefs():
	return {"wide":PALETTE_DEFAULT.duplicate(),"compact":MOBILE_DEFAULT.duplicate(),"theme":0,"sound":0.45,"follow":true}

func load_prefs():
	prefs=default_prefs()
	if not test_mode and FileAccess.file_exists(PREFS):
		var old=Files.parse_json(Files.read_bytes(PREFS,65536))
		if old is Dictionary:
			for k in ["wide","compact"]:
				if valid_layout(old.get(k)): prefs[k]=old[k]
			if Core.number(old.get("theme")): prefs.theme=clampi(int(old.theme),0,3)
			if Core.number(old.get("sound")): prefs.sound=clampf(old.sound,0,1)
			if old.get("classic") is bool: classic=old.classic
			if old.get("follow") is bool: prefs.follow=old.follow
			if fixed_layout and old.get("reduce_motion") is bool: prefs.reduce_motion=old.reduce_motion
			for k in ["delay_ms","favorite","snap_mode","metro","ticks","adaptive","keep_pitch","preview_paste","reduce_motion","restore_session","guides","show_density","show_issues","lead","ui_scale","bindings","pins","edit_defaults","sequence_step"]:
				if old.has(k):prefs[k]=old[k]
	volume=prefs.sound
	follow=prefs.follow
	accent=ACCENTS[int(prefs.theme)]
	audio.volume_db=linear_to_db(volume)

func valid_layout(v):
	if not v is Dictionary: return false
	if v.has("slots") and not spectrum.valid_slots(v.slots): return false
	for k in ["preview","palette","mirror","vertical"]:
		if not v.get(k) is bool: return false
	for k in ["left","right"]:
		if not Core.number(v.get(k)) or v[k]<150 or v[k]>420: return false
	return true

func save_prefs():
	prefs.metro=clicks.metro
	prefs.ticks=clicks.notes
	prefs.favorite=favorite.duplicate()
	prefs.snap_mode=doc.snap_mode
	prefs.delay_ms=delay_ms
	prefs.classic=classic
	prefs.sound=volume
	prefs.follow=follow
	if not test_mode and not Files.save_text(PREFS,JSON.stringify(prefs)): notify("Не удалось сохранить настройки")
	accent=ACCENTS[int(prefs.theme)]
	if fixed_layout and md.active_index!=int(prefs.theme): md.apply_palette()
	vertical=profile().vertical
	queue_redraw()

func profile():
	return prefs.compact if compact else prefs.wide

func _resize():
	touch_points.clear()
	slim=size.y<535
	compact=size.x<940 or size.y<610
	vertical=profile().vertical
	dragging={}
	if board:
		board.drag={}
		board.slider={}
	active_touch=-1
	if is_instance_valid(sheet_back): resize_sheet()
	queue_redraw()

func close_overlay():
	return false

func _notification(what):
	if Engine.is_editor_hint(): return
	if what==NOTIFICATION_WM_CLOSE_REQUEST and not test_mode:
		if spectrum and spectrum.editing(): get_viewport().gui_release_focus()
		if doc.dirty:
			confirm("Закрыть редактор?","Новая версия карты останется в локальном черновике. Экспортировать её можно через меню файлов.",func():
				if write_draft(): get_tree().quit()
				else: warn("Не удалось записать черновик. Экспортируйте карту вручную.")
			,"Сохранить черновик и выйти")
		else: get_tree().quit()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if open_sheet: dismiss()
		elif close_overlay(): return
		elif work and work.focus:
			work.focus=false
			queue_redraw()
		elif board.test_view: board.action("builder",null)
		elif preview_large or page!="editor": action("editor")
		else: _notification(NOTIFICATION_WM_CLOSE_REQUEST)
	elif what==NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		if work: work.versions.save_session()
		pause()
		if doc.dirty: write_draft()
	elif what==NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if work: work.restore_tool()
		dragging={}
		active_touch=-1
		queue_redraw()

func _exit_tree():
	if work:
		work.versions.save_session()
		if doc.dirty and not test_mode: work.versions.save("",false)
		work.rhythm.shutdown()
	if video: video.close()
	if cutter: cutter.close()
	if modules: modules.stop_all()
	if audio_worker: audio_worker.wait_to_finish()

func example_data():
	var raw=Files.parse_json(Files.read_bytes("res://example.json"))
	raw.title="Polar Orbit"
	raw.artist="SWME Studio"
	raw.audioFile="orbit.mp3"
	raw.audioFormat="mp3"
	return raw

func example():
	var raw=example_data()
	files=Files.new()
	var bytes=load("res://examples/Orbit.mp3").data if OS.has_feature("android") else Files.read_bytes("res://examples/Orbit.mp3")
	files.stream=Files.decode("orbit.mp3",bytes)
	files.entries["orbit.mp3"]=bytes
	doc.load_map(raw,{"difficulty":4})
	if classic and doc.data.notes.size()>2: doc.select(doc.data.notes[2])
	loaded("")

func loaded(path:String):
	video.open_map()
	pause()
	time=0.0
	offset=0.0
	zoom=94.0 if classic else 110.0
	spectrum.reset()
	path_now=path
	page="editor"
	preview_large=false
	doc.dirty=false
	saving_at=0
	use_sound()
	if work: work.loaded(path)
	pending_reload=true
	queue_redraw()

func use_sound():
	audio.stream=files.stream
	has_sound=audio.stream!=null
	duration=maxf(0.1,audio.stream.get_length()) if has_sound else maxf(60,doc.last_time+4)
	wave.clear()
	bands=[]
	doc.transients=PackedFloat32Array()
	if audio_worker: audio_worker.wait_to_finish()
	audio_worker=null
	if has_sound:
		from_audio=audio.stream
		audio_worker=Thread.new()
		audio_worker.start(Files.analyze.bind(from_audio),Thread.PRIORITY_LOW)

func _changed():
	if work: work.versions.diff=[]
	pending_reload=true
	if not has_sound: duration=maxf(60,doc.last_time+4)
	if doc.dirty: saving_at=Time.get_ticks_msec()+1700
	queue_redraw()

func write_draft():
	if test_mode or not doc.dirty: return true
	if files.save(DRAFT,doc):
		work.versions.save_session()
		return true
	notify("Ошибка автосохранения")
	return false

func local_slot(index):
	return "user://"+("test-"+str(get_instance_id())+"-" if test_mode else "")+"slot-"+str(index)+".swmap"

func store_slot(index):
	if not index in [1,2,3]: return false
	var ok=files.save(local_slot(index),doc)
	notify("Копия сохранена   ·   "+str(index) if ok else files.error)
	return ok

func remove_slot(index):
	if index in [1,2,3]:
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(local_slot(index)))!=OK: notify("Не удалось удалить копию")

func slots_menu():
	sheet("Локальные копии")
	info("Сохраняются карта, фон и музыка. Автосохранение работает отдельно.")
	for index in range(1,4):
		var path=local_slot(index)
		var exists=FileAccess.file_exists(path)
		var title="Копия "+str(index)
		if exists:
			var stamp_local=Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path)+int(Time.get_time_zone_from_system().bias)*60,true)
			info(title+"    ·    "+stamp_local.left(16),accent)
			menu("Открыть",protect.bind(load_path.bind(path)))
			var row=stack(form_stack,true)
			menu("Заменить",confirm.bind("Заменить копию?",title,store_slot.bind(index),"Заменить"),false,row)
			menu("Удалить",confirm.bind("Удалить копию?",title,remove_slot.bind(index),"Удалить"),false,row)
		else: menu("Сохранить   ·   "+title,store_slot.bind(index))

func recovery_prompt():
	confirm("Продолжить работу?","В SWME есть локальный черновик. Его можно открыть и позже через меню файлов.",func(): load_path(DRAFT),"Открыть черновик","Позже")

func seek_to(t:float,track=true):
	clicks.reset()
	time=clampf(t,0,duration)
	if playing and has_sound: audio.play(time)
	if track and (time<offset or time>offset+span()*0.96): pan_to(time-span()*0.24)
	if game_panel.visible and not pending_reload: game.sync_time(time)
	queue_redraw()

func pause():
	clicks.reset()
	playing=false
	if is_instance_valid(audio): audio.stop()
	queue_redraw()

func playback():
	if playing:
		pause()
		return
	if work.rhythm.looping() and time>=work.rhythm.end-0.002: seek_to(work.rhythm.start)
	elif time>=duration-0.002: seek_to(0)
	playing=true
	clicks.advance(doc,time,volume)
	if has_sound:
		audio.pitch_scale=rate
		audio.play(time)
	queue_redraw()

func _finished():
	if playing and work.rhythm.looping():
		seek_to(work.rhythm.start)
		return
	if playing:
		playing=false
		seek_to(duration,false)

func _process(delta):
	if Engine.is_editor_hint(): return
	work.tick(delta)
	cutter.tick()
	video.tick()
	modules.frame()
	if classic: spectrum.tick(1.0 if prefs.get("reduce_motion",false) else delta)
	if open_sheet and OS.has_feature("mobile"): resize_sheet()
	var now=Time.get_ticks_msec()
	if audio_worker and not audio_worker.is_alive():
		var analyzed=audio_worker.wait_to_finish()
		wave=analyzed[0]
		bands=analyzed[1]
		doc.transients=bands[0]
		audio_worker=null
		from_audio=null
		queue_redraw()
	if saving_at and now>saving_at:
		saving_at=0
		write_draft()
	if game_panel.visible and (pending_reload or resume_preview):
		resume_preview=false
		if pending_reload:
			pending_reload=false
			game.load_chart(preview_data(),time,video.texture())
		else:
			game.sync_time(time)
	if playing:
		var t=time+delta*rate
		if has_sound:
			t=maxf(time,audio.get_playback_position()+(AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency())*rate)
		time=minf(t,duration)
		if work.rhythm.looping() and time>=work.rhythm.end:
			seek_to(work.rhythm.start)
		if clicks.metro or clicks.notes:
			var ahead=rate*AudioServer.get_output_latency() if has_sound else 0.0
			clicks.advance(doc,minf(time+ahead,duration),volume)
		if time>=duration: pause()
		if follow and page=="editor" and dragging.is_empty() and (time<offset or time>offset+span()*0.83): pan_to(time-span()*0.22)
		if game_panel.visible: game.sync_time(time)
		queue_redraw()
	if notice_text!="" and now>=notice_until:
		notice_text=""
		queue_redraw()

func _draw():
	targets.clear()
	if Engine.is_editor_hint():
		if not spectrum or doc.data.is_empty(): return
		prepare_canvas_preview(size)
		spectrum.begin()
		return
	draw_rect(Rect2(Vector2.ZERO,size),BG)
	if doc.data.is_empty(): return
	preview_rect=Rect2()
	sidebar=Rect2()
	if work.focus and page=="editor" and not preview_large and not board.working:
		spectrum.nodes.visible=false
		var top=work.overlay.focus_header()
		var body_focus=Rect2(5,top,size.x-10,size.y-top-4)
		if vertical or not classic: draw_roll(body_focus)
		else: spectrum.timeline(body_focus)
		work.overlay.draw()
		update_preview()
		modules.finish()
		if notice_text!="": draw_notice(16,size.y-28)
		return
	if classic and not preview_large:
		spectrum.begin()
		work.overlay.draw()
		modules.finish()
		if notice_text!="": draw_notice(16,size.y-28)
		return
	modules.finish()
	spectrum.nodes.visible=false
	var y=draw_header()
	var footer_h=0 if slim else (51 if compact else 34)
	if page=="editor" or preview_large: y=draw_transport(y)
	var space=6 if compact else 12
	var body=Rect2(space,y+space,size.x-2*space,size.y-y-space-footer_h-(2 if compact else 4))
	if preview_large: draw_big(body)
	elif page=="editor": draw_desk(body)
	elif page=="assembly": draw_assembly(body)
	else: draw_layout(body)
	if compact and not slim: draw_tools()
	if not compact: draw_status()
	work.overlay.draw()
	update_preview()
	if notice_text!="": draw_notice(y,body.end.y)

func update_preview():
	if Engine.is_editor_hint(): return
	if preview_rect.has_area():
		if not game_panel.visible:
			if fixed_layout and is_instance_valid(game.scene) and not pending_reload:
				resume_preview=true
			else:
				pending_reload=true
		game_panel.position=preview_rect.position
		game_panel.size=preview_rect.size
		game_panel.visible=true
		screen.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE
	else:
		resume_preview=false
		game_panel.visible=false
		screen.render_target_update_mode=SubViewport.UPDATE_DISABLED

func draw_notice(y,bottom):
	var wid=minf(size.x-22,font_bold.get_string_size(notice_text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+36)
	var rr=Rect2((size.x-wid)/2,maxf(y+6,bottom-49),wid,39)
	box(rr,Color("17334f"),10,accent)
	center(rr.grow(-3),notice_text,13,TXT,true)

func draw_header() -> float:
	var h=44 if slim else (51 if compact else 66)
	var mid=h/2.0
	var x=12 if compact else 20
	box(Rect2(0,0,size.x,h),SURFACE,0)
	stroke(0,h-1,size.x,h-1)
	if compact:
		var w=36 if size.x<365 else 41
		var yy=mid-18
		button(Rect2(5,yy,w,36),"files","","folder",3,"Файлы")
		if size.x>=555 and not slim:
			label(Rect2(52,0,size.x-432,h),doc.data.title,14,TXT,true)
		var start=(size.x-3*(w+3))*0.5 if size.x>=440 else w+10
		for i in 3:
			var id=["editor","assembly","builder"][i]
			button(Rect2(start+i*(w+3),yy,w,36),id,"",["roll","stack","layout"][i],2 if page==id else 3)
		button(Rect2(size.x-w*3-13,yy,w,36),"modules","","modules",2 if doc.rules else 3)
		button(Rect2(size.x-w*2-10,yy,w,36),"more","","more",3)
		button(Rect2(size.x-w-5,yy,w,36),"export","","export",1)
	else:
		draw_texture_rect(LOGO,Rect2(x,mid-18,36,36),false)
		label(Rect2(65,0,76,h),"SWME",20,TXT,true)
		box(Rect2(138,mid-10,32,20),fade(accent,0.16),6)
		center(Rect2(138,mid-10,32,20),"2.0",11,accent,true)
		stroke(188,16,188,h-16)
		button(Rect2(201,mid-18,88,36),"files","Файлы","folder",3)
		var start=(size.x-370)/2
		for i in 3:
			var id=["editor","assembly","builder"][i]
			var r=Rect2(start+i*124,mid-19,120,38)
			button(r,id,["Редактор","Сборка","Интерфейс"][i],["roll","stack","layout"][i],2 if page==id else 3)
		button(Rect2(size.x-287,mid-18,106,36),"modules","Модули","modules",2 if doc.rules else 3)
		button(Rect2(size.x-174,mid-18,36,36),"settings","","settings",3,"Настройки")
		button(Rect2(size.x-126,mid-19,108,38),"export","Экспорт","export",1,"Экспорт карты   Ctrl+S")
	if doc.rules:
		var guard=Rect2(0,h,size.x,36)
		box(guard,Color("332332"),0)
		label(Rect2(12,h,size.x-144,36),"Core   ·   "+module_name,13,PINK,true)
		button(Rect2(size.x-125,h+2,120,32),"revoke","Отозвать","x",5)
		h+=36
	return h

func draw_transport(y) -> float:
	var h=43 if slim else (52 if compact else 63)
	var m=y+h*0.5
	box(Rect2(0,y,size.x,h),Color("0c1930"),0)
	stroke(0,y+h-1,size.x,y+h-1)
	var x=5 if compact else 15
	var w=33 if compact else 38
	if size.x>365 and (not slim or size.x>415):
		button(Rect2(x,m-w/2,w,w),"start","","start",3,"В начало   Home")
		x+=w+4
	var mid=Vector2(x+w*0.5,m)
	draw_circle(mid,w*0.5,accent.lightened(0.13) if hover=="play" else accent,true,-1,true)
	symbol(mid,"pause" if playing else "play",DARK,21)
	hit(Rect2(x,m-w/2,w,w),"play",null,"Воспроизведение   Пробел")
	x+=w+(7 if compact else 14)
	label(Rect2(x,y,114,h),stamp(time),15 if compact else 19,TXT,true)
	x+=85 if compact else 112
	if size.x>610:
		label(Rect2(x,y,98,h),"/   "+stamp(duration),13,DIM)
		x+=112
	var tempo=snappedf(doc.segment(time).bpm,0.001)
	var bpm_width=78 if compact else 101
	button(Rect2(x,m-17,bpm_width,34),"tempo",str(tempo).trim_suffix(".0")+" BPM","",2 if doc.segments.size()>1 else 0,"Карта темпа",12 if compact else 13)
	x+=bpm_width+7
	if size.x>490:
		button(Rect2(x,m-17,60,34),"rate",str(rate).trim_suffix(".0")+"×","",0,"Скорость")
		x+=70
	var right=size.x-(6 if compact else 17)
	if not compact:
		button(Rect2(right-120,m-18,120,36),"preview","Превью","screen",2 if preview_large else 0,"Игровое превью   F6")
		right-=135
	if slim:
		button(Rect2(right-38,m-18,38,36),"palette","","plus",2,"Палитра")
		right-=41
	for id in ["redo","undo"]:
		var disabled=doc.future.is_empty() if id=="redo" else doc.history.is_empty()
		right-=w
		button(Rect2(right,m-w/2,w,w),id,"",id,4 if disabled else 3,"Отменить   Ctrl+Z" if id=="undo" else "Повторить   Ctrl+Y")
		right-=3
	if right-x>158:
		stroke(x+6,m-14,x+6,m+14)
		symbol(Vector2(x+31,m),"wave",MINT,20)
		label(Rect2(x+50,y,right-x-56,h),doc.data.title+("  •" if doc.dirty else ""),14,TXT,true)
		hit(Rect2(x+12,y+5,right-x-15,h-10),"project",null,"Сведения о карте")
	return y+h

func draw_status():
	var y=size.y-32
	var fx=0
	for e in doc.data.events:
		if e.type in Core.FX: fx+=1
	draw_circle(Vector2(22,y+16),3.5,accent)
	label(Rect2(34,y,203,32),doc.data.title,12,TXT,true)
	label(Rect2(240,y,277,32),"%d нот   ·   %d событий   ·   %d FX"%[doc.data.notes.size(),doc.data.events.size()-fx,fx],12,DIM)
	label(Rect2(520,y,size.x-735,32),"Пробел   Пуск   ·   Ctrl + колесо   Масштаб   ·   ПКМ   Удалить",12,DIM)
	var warnings=doc.issues.size()+int(has_sound and doc.last_time>duration)
	button(Rect2(size.x-196,y,188,30),"report",("Замечаний  ·  "+str(warnings)) if warnings else "Проверено","event" if warnings else "check",5 if warnings else 3,"Проверка карты",12)

func draw_tools():
	var tools=[["palette","plus","Добавить"],["inspect","roll","Объект"],["preview","screen","Превью"],["project","pen","Карта"],["settings","settings","Опции"]]
	if page!="editor": tools=[["editor","back","Назад"],["modules","modules","Модули"],["settings","settings","Опции"]]
	for i in tools.size():
		var a=tools[i]
		var w=size.x/tools.size()
		var rect=Rect2(i*w,size.y-49,w,49)
		var col=accent if (a[0]=="preview" and preview_large) or (a[0]=="inspect" and doc.chosen) else DIM
		symbol(rect.get_center()+Vector2(0,-9),a[1],col,18)
		center(Rect2(i*w,size.y-23,w,19),a[2],11,col,true)
		hit(rect,a[0])

func draw_desk(body):
	var p=profile()
	if compact and (size.x<700 or size.y<590):
		draw_compact_workspace(body,p)
		return
	var left=clampf(p.left,164,minf(318,body.size.x*0.24)) if p.palette and (not compact or size.x>=700) else 0.0
	var right=clampf(p.right,182,minf(360,body.size.x*0.27)) if p.preview and (not compact or size.x>=700) else 0.0
	var gap=11
	if left:
		sidebar=Rect2(body.end.x-left if p.mirror else body.position.x,body.position.y,left,body.size.y)
		draw_palette(sidebar)
		hit(Rect2((sidebar.position.x-gap if p.mirror else sidebar.end.x),sidebar.position.y,gap,body.size.y),"resize","left","Размер палитры")
	if right:
		var inspector=Rect2(body.position.x if p.mirror else body.end.x-right,body.position.y,right,body.size.y)
		draw_inspector(inspector)
		hit(Rect2((inspector.end.x if p.mirror else inspector.position.x-gap),inspector.position.y,gap,body.size.y),"resize","right","Размер превью")
	var a=left+gap if left else 0
	var b=right+gap if right else 0
	draw_roll(Rect2(body.position.x+(b if p.mirror else a),body.position.y,body.size.x-a-b,body.size.y))

func draw_palette(r):
	box(r,SURFACE,12,BORDER)
	var x=r.position.x+12
	var y=r.position.y+10
	var w=r.size.x-24
	label(Rect2(x,y,w,27),"Палитра",16,TXT,true)
	y+=37
	var h=clampf((r.size.y-260)*0.18,31,49)
	var a=(w-12)/3
	for i in 9:
		var rr=Rect2(x+(i%3)*(a+6),y+floori(i/3.0)*(h+5),a,h)
		if i==4:
			box(rr,INSET,8)
			draw_circle(rr.get_center(),4,accent)
			continue
		var idx=i if i<4 else i-1
		var chosen=brush==Core.DIRECTIONS[idx]
		var col=DIR_COL[idx]
		box(rr,fade(col,0.19 if chosen else (0.13 if hover=="pick"+str(idx) else 0.07)),8,col if chosen else fade(col,0.2))
		arrow(rr.get_center(),idx,col,20)
		hit(rr,"pick"+str(idx),Core.DIRECTIONS[idx],note_name(Core.DIRECTIONS[idx]))
	y+=3*(h+5)
	for i in 2:
		var rr=Rect2(x+i*(w+6)*0.5,y,(w-6)*0.5,35)
		var k=Core.DIRECTIONS[i+8]
		var col=DIR_COL[8+i]
		box(rr,fade(col,0.16 if brush==k else 0.065),7,col if brush==k else fade(col,0.24))
		symbol(Vector2(rr.position.x+15,rr.get_center().y),"turn" if not i else "back",col,16)
		label(Rect2(rr.position.x+27,y,rr.size.x-28,35),note_name(k),11,col,true)
		hit(rr,"pick"+str(i+8),k,note_name(k))
	y+=50
	box(Rect2(x,y,w,38),INSET,9)
	button(Rect2(x+3,y+3,w*0.62-3,32),"events","События","",3 if tab_fx else 2)
	button(Rect2(x+w*0.62,y+3,w*0.38-3,32),"fx","FX","",2 if tab_fx else 3)
	y+=48
	var pool=Core.FX if tab_fx else Core.EVENTS
	var count=maxi(0,floori((r.end.y-y-53)/36))
	list_scroll=clampi(list_scroll,0,maxi(0,pool.size()-count))
	for i in mini(count,pool.size()):
		var k=pool[i+list_scroll]
		var col=MINT if tab_fx else GOLD
		var rr=Rect2(x,y+i*36,w-5,33)
		if brush==k or hover=="pick"+k: box(rr,fade(col,0.14),7)
		symbol(Vector2(x+15,rr.get_center().y),"fx" if tab_fx else "event",col,16)
		label(Rect2(rr.position+Vector2(32,0),rr.size-Vector2(33,0)),note_name(k),13,col if k==brush else TXT)
		hit(rr,"pick"+k,k,k)
	if count>0:
		var end=y+count*36
		box(Rect2(x+w-3,y,3,end-y),BORDER,1)
		box(Rect2(x+w-3,y+(end-y)*list_scroll/pool.size(),3,(end-y)*count/pool.size()),DIM,1)
	button(Rect2(x,r.end.y-46,w,35),"palette","Вся палитра","modules",0)

func draw_inspector(r):
	box(r,SURFACE,12,BORDER)
	var x=r.position.x+12
	var y=r.position.y+7
	var w=r.size.x-24
	label(Rect2(x,y,w-74,34),"Превью",15,TXT,true)
	button(Rect2(r.end.x-45,y,34,33),"preview","","expand",3,"Развернуть")
	y+=40
	var h=maxf(85,minf(w*1.78,r.size.y-226))
	box(Rect2(x,y,w,h),Color("040b1d"),8)
	preview_rect=Rect2(x+1,y+1,w-2,h-2)
	hit(preview_rect,"preview",null,"Открыть крупнее")
	y+=h+15
	stroke(x,y,x+w,y)
	y+=9
	var selected=doc.chosen.size()
	label(Rect2(x,y,w,29),"Инспектор" if selected else "Карта",15,TXT,true)
	y+=35
	if selected:
		var o=doc.chosen[0]
		label(Rect2(x,y,w,22),note_name(o.type) if selected==1 else "Выбрано · "+str(selected),14,lane_color(track_index(o)),true)
		label(Rect2(x,y+26,w,22),stamp(o.time)+("  ·  "+str(snappedf(o.duration,0.001))+" с" if "duration" in o else ""),13,DIM)
		button(Rect2(x,r.end.y-49,w-82,36),"inspect","Правка","pen",2)
		button(Rect2(x+w-76,r.end.y-49,35,36),"duplicate","","copy",0,"Дублировать")
		button(Rect2(x+w-36,r.end.y-49,36,36),"remove","","trash",5,"Удалить")
	else:
		label(Rect2(x,y,w,22),doc.data.title,15,TXT,true)
		label(Rect2(x,y+25,w,22),doc.data.artist if doc.data.artist else "Без исполнителя",13,DIM)
		button(Rect2(x,r.end.y-49,w-46,36),"project","Параметры","roll",0)
		button(Rect2(x+w-39,r.end.y-49,39,36),"audio","","wave",2,"Загрузить трек")

func draw_big(body):
	box(body,INSET,12,BORDER)
	var side=body.size.x>body.size.y*0.56+180
	preview_rect=body.grow(-6)
	if not side:
		preview_rect.position.y+=42
		preview_rect.size.y-=42
	hit(preview_rect,"play",null,"Пауза или воспроизведение")
	button(Rect2(body.position.x+9,body.position.y+7,90,35),"backPreview","Назад","back",0)

func draw_layout(r):
	box(r,SURFACE,12,BORDER)
	var x=r.position.x+10
	var y=r.position.y+9
	var w=r.size.x-20
	var c=prefs[edit_variant]
	var wide=w>610
	if wide: label(Rect2(x+6,y,220,37),"Конструктор",18,TXT,true)
	button(Rect2(x+w-282,y,119,36),"variant","Компактный" if edit_variant=="compact" else "Широкий","",2)
	button(Rect2(x+w-157,y,36,36),"uiUndo","","undo",4 if not pref_past else 0)
	button(Rect2(x+w-116,y,36,36),"uiRedo","","redo",4 if not pref_future else 0)
	button(Rect2(x+w-75,y,75,36),"editor","Готово","",1)
	var frame=Rect2(x,y+46,w,r.size.y-120)
	box(frame,INSET,9)
	var names=["palette","roll","preview"]
	if edit_variant=="compact": names=["preview","roll","palette"]
	if c.mirror: names.reverse()
	var total=500+(c.left if c.palette else 0)+(c.right if c.preview else 0)
	var start=x+5
	var stacked=edit_variant=="compact"
	var surface=frame.grow(-6)
	if stacked:
		var maxwidth=minf(surface.size.x,maxf(220,surface.size.y*0.73))
		surface=Rect2(surface.get_center().x-maxwidth/2,surface.position.y,maxwidth,surface.size.y)
		start=surface.position.y
		total=470+(100 if c.palette else 0)+(c.right if c.preview else 0)
	for key in names:
		if key!="roll" and not c[key]: continue
		var ratio=500 if key=="roll" else (c.left if key=="palette" else c.right)
		var width=(w-10)*ratio/total
		var tile=Rect2(start+4,frame.position.y+8,width-8,frame.size.y-16)
		if stacked:
			width=surface.size.y*(470 if key=="roll" else (100 if key=="palette" else c.right))/total
			tile=Rect2(surface.position.x,start+2,surface.size.x,width-4)
		var chosen=ui_selected==key
		box(tile,fade(accent,0.13) if chosen else SURFACE,9,accent if chosen else BORDER)
		var m=tile.get_center()
		var heading={"palette":"Палитра","roll":"Таймлайн","preview":"Превью"}[key]
		if classic and key=="palette": heading="Инспектор и аудио" if stacked else "Проект"
		if classic and not stacked and key=="preview": heading="Палитра"
		if tile.size.y>62:
			symbol(m-Vector2(0,12),{"palette":"modules","roll":"roll","preview":"screen"}[key],accent if chosen else DIM,24)
			center(Rect2(tile.position.x,m.y+3,tile.size.x,31),heading,12,TXT,true)
		else: center(tile,heading,12,TXT,true)
		hit(tile,"tile",key,heading)
		start+=width
	var ids=[["layers","Слои","stack"],["position","Позиция","turn"],["props","Свойства","roll"],["layout","Макет","layout"]]
	for i in 4:
		var rr=Rect2(x+i*w/4,r.end.y-54,w/4-3,43)
		button(rr,ids[i][0],ids[i][1],ids[i][2] if wide else "",0,"",13 if wide else 11)

func draw_assembly(r):
	box(r,SURFACE,12,BORDER)
	var x=r.position.x+12
	var y=r.position.y+10
	var w=r.size.x-24
	label(Rect2(x,y,w-108,36),"Сборка  ·  "+str(assembly.parts.size()),17,TXT,true)
	button(Rect2(x+w-102,y,102,37),"partOpen","Часть","plus",2)
	y+=47
	var rows=maxi(1,floori((r.end.y-y-59)/67))
	assembly_scroll=clampi(assembly_scroll,0,maxi(0,assembly.parts.size()-rows))
	if not assembly.parts:
		center(Rect2(x,y,w,r.end.y-y-54),"Загрузите .swpart или .swassembly",14,DIM)
	for j in mini(assembly.parts.size(),rows):
		var idx=assembly_scroll+j
		var part=assembly.parts[idx]
		var rr=Rect2(x,y+j*67,w,60)
		box(rr,RAISED,8)
		label(Rect2(x+12,rr.position.y+3,w-101,26),part.file.payload.name+"   ·   "+part.file.payload.author,14,TXT,true)
		label(Rect2(x+12,rr.position.y+27,w-72,27),stamp(part.at)+"   →   "+stamp(part.at+part.end-part.start),12,MINT)
		hit(rr,"partEdit",idx)
		symbol(Vector2(rr.end.x-63,rr.get_center().y),"pen",DIM)
		button(Rect2(rr.end.x-42,rr.position.y+11,36,36),"drop"+str(idx),"","trash",5)
		targets.back().value=idx
	var actions=[["partSave","В часть"],["asmSave","Проект"],["merge","Собрать"]]
	for i in actions.size(): button(Rect2(x+w*i/3,r.end.y-50,w/3-5,38),actions[i][0],actions[i][1],"",1 if i==2 else 0)

func style(bg:Color,border=Color.TRANSPARENT,radius=9):
	var s=StyleBoxFlat.new()
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	s.bg_color=bg
	# A transparent white border still bleeds into antialiased corners.
	if border.a>0:
		s.border_color=border
		s.set_border_width_all(1)
	return s

func text_node(s:String,fs=14,col=TXT) -> Label:
	var l=Label.new()
	l.text=s
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal=SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_color_override("font_color",col)
	return l

func stack(parent,horizontal=false):
	var list=HBoxContainer.new() if horizontal else VBoxContainer.new()
	parent.add_child(list)
	list.add_theme_constant_override("separation",9)
	list.size_flags_horizontal=SIZE_EXPAND_FILL
	return list

func native_button(parent,title:String,action:Callable,primary=false) -> Button:
	var b=Button.new()
	b.text=title
	b.custom_minimum_size=Vector2(0,43 if compact else 39)
	b.size_flags_horizontal=SIZE_EXPAND_FILL
	b.clip_text=true
	if fixed_layout:
		md.decorate(b,"primary" if primary else "button")
		parent.add_child(b)
		b.pressed.connect(action)
		return b
	b.add_theme_font_size_override("font_size",14)
	b.add_theme_font_override("font",font_bold)
	b.add_theme_stylebox_override("normal",style(accent if primary else (spectrum.FIELD if classic else RAISED),Color.TRANSPARENT,20 if classic else 9))
	b.add_theme_stylebox_override("hover",style(accent.lightened(0.12) if primary else BORDER,Color.TRANSPARENT,20 if classic else 9))
	b.add_theme_stylebox_override("pressed",style(accent.darkened(0.1) if primary else Color("245071"),Color.TRANSPARENT,20 if classic else 9))
	b.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,accent))
	for c in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]: b.add_theme_color_override(c,DARK if primary else TXT)
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func dismiss():
	if work: work.rhythm.closed()
	if sheet_type=="dos":modules.dos.close()
	if sheet_type=="record": pause()
	if is_instance_valid(sheet_back):
		sheet_back.visible=false
		sheet_back.queue_free()
	sheet_back=null
	open_sheet=null
	form_stack=null
	fields={}
	sheet_type=""
	queue_redraw()

func resize_sheet():
	var available=size
	if OS.has_feature("mobile"):
		available.y=maxf(224,size.y-DisplayServer.virtual_keyboard_get_height()/use_scale)
	var w=minf(680 if sheet_type=="bigNote" and available.y<500 else 510,available.x-16)
	var wanted=635.0
	if is_instance_valid(form_stack) and form_stack.get_child_count():
		wanted=form_stack.get_combined_minimum_size().y+120.0
		if open_sheet.find_child("Confirm",true,false): wanted+=52
		if sheet_error.visible: wanted+=42
	# Keep the command tabs at the same height when switching categories.
	var tabbed=sheet_type in ["mobileMenu","mobilePalette"]
	if tabbed: wanted=660
	var height=clampf(wanted,minf(250,available.y-18),minf(660 if tabbed else 635,available.y-18))
	var rect=Rect2((available.x-w)*0.5,(available.y-height)*0.5 if not compact else available.y-height-6,w,height)
	rect=designs.place(open_sheet,rect,available)
	if sheet_type=="wheel" and not fixed_layout:
		rect.size.x=minf(424,available.x-16)
		rect.position.x=clampf(pointer.x-rect.size.x*0.5,8,available.x-rect.size.x-8)
		rect.position.y=clampf(pointer.y-rect.size.y*0.5,8,available.y-rect.size.y-8)
	open_sheet.size=rect.size
	open_sheet.position=rect.position

func reflow_sheet():
	if is_instance_valid(open_sheet): resize_sheet()

func sheet(title:String,action=Callable(),ok="Сохранить",kind=""):
	dismiss()
	sheet_type=kind
	sheet_design=title
	sheet_back=ColorRect.new()
	sheet_back.color=Color(0.02,0.025,0.05,0.76)
	add_child(sheet_back)
	sheet_back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	open_sheet=PanelContainer.new()
	sheet_back.add_child(open_sheet)
	designs.bind_sheet.call_deferred(self,open_sheet)
	var panel_style=style(spectrum.SURF if classic else SURFACE,spectrum.LINE if classic else BORDER,24 if classic else 14)
	panel_style.set_content_margin_all(13 if compact else 18)
	open_sheet.add_theme_stylebox_override("panel",panel_style)
	var column=stack(open_sheet)
	var header=stack(column,true)
	var heading=text_node(title,17,TXT)
	heading.add_theme_font_override("font",font_bold)
	header.add_child(heading)
	var close_button=native_button(header,"×",dismiss)
	close_button.size_flags_horizontal=SIZE_SHRINK_END
	close_button.custom_minimum_size.x=42
	close_button.name="Close"
	sheet_box=ScrollContainer.new()
	sheet_box.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	sheet_box.size_flags_vertical=SIZE_EXPAND_FILL
	sheet_box.follow_focus=true
	sheet_box.scroll_deadzone=10
	column.add_child(sheet_box)
	form_stack=stack(sheet_box)
	sheet_error=text_node("",13,PINK)
	column.add_child(sheet_error)
	sheet_error.visible=false
	if action.is_valid():
		var footer=stack(column,true)
		var cancel=native_button(footer,"Отмена",dismiss)
		if fixed_layout: md.decorate(cancel,"cancel")
		var submit=native_button(footer,ok,func():
			if action.call()==true: dismiss()
		,true)
		submit.name="Confirm"
	resize_sheet()
	form_stack.minimum_size_changed.connect(reflow_sheet)
	sheet_back.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and not open_sheet.get_rect().has_point(e.position): dismiss()
	)

func warn(s):
	if is_instance_valid(sheet_back):
		sheet_error.size.x=maxf(80,open_sheet.size.x-40)
		sheet_error.text=s
		sheet_error.visible=true
		call_deferred("reflow_sheet")
	else: notify(s)
	return false

func info(text:String,c=DIM):
	if fixed_layout and c==accent:
		md.section(text)
		return
	form_stack.add_child(text_node(text,14,c))

func entry(k:String,caption:String,val,where=null):
	var group=stack(form_stack if where==null else where)
	group.add_child(text_node(caption,13,DIM))
	var field=LineEdit.new()
	field.name="Entry"+k
	field.text=JSON.stringify(val,"",false,true).trim_suffix(".0") if val is float else str(val)
	field.context_menu_enabled=true
	field.size_flags_horizontal=SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",16)
	field.add_theme_stylebox_override("normal",style(spectrum.FIELD if classic else INSET,spectrum.LINE if classic else BORDER))
	field.add_theme_stylebox_override("focus",style(Color.TRANSPARENT,accent))
	field.max_length=65536 if k=="text" else maxi(512,field.text.length())
	if val is float or val is int:
		NumInput.attach(field,val)
		NumInput.slider(group.get_child(0),field)
	group.add_child(field)
	if fixed_layout: md.field(field)
	fields[k]=field
	return field

func val(k):
	return fields[k].text if k=="text" else fields[k].text.strip_edges()

func num(k):
	return NumInput.read(val(k),fields[k].get_meta("base",0.0))

func menu(title:String,action:Callable,strong=false,where=null,icon="",opens=false):
	var b=native_button(form_stack if where==null else where,title,func():
		dismiss()
		action.call()
	,strong)
	if fixed_layout and not (where is HBoxContainer) and not form_stack.has_meta("confirm_template"):
		md.row_button(b,icon,opens,strong)
	return b

func confirm(title,body,yes,ok="Продолжить",cancel="Отмена"):
	sheet(title)
	sheet_design="Подтверждение"
	form_stack.set_meta("confirm_template",true)
	info(body)
	menu(ok,yes,true)
	menu(cancel,func(): pass)
	if not slim:
		open_sheet.size.y=minf(300,size.y-16)
		open_sheet.position.y=(size.y-open_sheet.size.y)*0.5

func protect(action:Callable):
	if doc.dirty: confirm("Заменить открытую карту?","Несохранённые изменения будут заменены. Перед продолжением можно отменить действие и экспортировать карту.",action,"Заменить")
	else: action.call()

func file_dialog(mode:String):
	if dialog.file_selected.get_connections():
		for con in dialog.file_selected.get_connections(): dialog.file_selected.disconnect(con.callable)
	var save=mode in ["patternSave","export","cut","json","partSave","asmSave","layoutSave"]
	dialog.file_mode=FileDialog.FILE_MODE_SAVE_FILE if save else FileDialog.FILE_MODE_OPEN_FILE
	var ext={"patternSave":"swpatterns","cut":"swmap","export":"swmap","json":"json","partSave":"swpart","asmSave":"swassembly","layoutSave":"swui"}
	var masks={"patternOpen":"*.swpatterns","ghostOpen":"*.swmap,*.zip,*.json","video":"*.ogv,*.mp4,*.webm,*.mkv,*.avi" if OS.get_name()=="Windows" else "*.ogv","image":"*.png,*.jpg,*.jpeg,*.webp","open":"*.swmap,*.json,*.zip","audio":"*.mp3,*.ogg","partOpen":"*.swpart,*.swassembly","module":"*.swmodule","layoutOpen":"*.swui"}
	dialog.title="Сохранить" if save else "Открыть"
	dialog.filters=PackedStringArray(["*."+ext[mode] if save else masks[mode]])
	dialog.current_file=(doc.data.title.validate_filename()+("-cut" if mode=="cut" else "")+"."+ext[mode]) if save else ""
	dialog.file_selected.connect(func(path):
		if save:
			if not path.begins_with("content://") and path.get_extension().to_lower()!=ext[mode]: path+="."+ext[mode]
			save_path(path,mode)
		elif mode=="patternOpen":
			if work.ops.import_patterns(path): work.ops.library()
		elif mode=="ghostOpen": work.versions.import_ghost(path)
		elif mode=="image": board.add_image(path)
		else: load_path(path)
	,CONNECT_ONE_SHOT)
	dialog.popup_centered_ratio(0.83)

func save_path(path,mode):
	if mode=="patternSave":
		if work.ops.export_patterns(path): notify("Паттерны сохранены")
		return
	if mode=="cut":
		cutter.start(path)
		return
	if mode in ["export","json"]:
		if not (Files.save_text(path,JSON.stringify(doc.game_chart(),"",false,true)) if mode=="json" and path.begins_with("content://") else files.save(path,doc)):
			notify(files.error)
			return
		if mode=="export":
			doc.dirty=false
			path_now=path
			work.versions.exported(path)
			saving_at=0
			if not test_mode and FileAccess.file_exists(DRAFT): DirAccess.remove_absolute(ProjectSettings.globalize_path(DRAFT))
	else:
		var payload
		if mode=="partSave": payload=last_snapshot
		elif mode=="asmSave": payload=assembly.package()
		else: payload=layout_file()
		if not Files.save_text(path,Assembly.canonical(payload)):
			notify("Не удалось записать файл")
			return
	notify("Сохранено   ·   "+path.uri_decode().get_file())

func _on_drop(paths):
	if open_sheet or dialog.visible or paths.is_empty(): return
	if paths.size()>1:
		var batch=Assembly.new()
		for part in paths:
			if part.get_extension().to_lower()!="swpart" or not batch.include(Files.parse_json(Files.read_bytes(part,32000000))):
				notify("Перетаскивайте вместе только разные части .swpart")
				return
		assembly=batch
		action("assembly")
		return
	var path=paths[0]
	if path.get_extension().to_lower() in ["swmap","zip","json"]: protect(func(): load_path(path))
	else: load_path(path)

func load_path(path):
	match path.get_extension().to_lower():
		"swmap","zip","json":
			var fresh=Files.new()
			if not fresh.open(path,doc):
				notify(fresh.error)
				return
			files=fresh
			loaded(path)
			if path==DRAFT: doc.dirty=true
		"ogv","mp4","webm","mkv","avi":
			video.choose(path)
			return
		"mp3","ogg":
			pause()
			if not files.audio(path,doc):
				notify(files.error)
				return
			time=0.0
			use_sound()
			_changed()
		"swpart","swassembly":
			if not assembly.include(Files.parse_json(Files.read_bytes(path,32000000))):
				notify(assembly.error)
				return
			page="assembly"
			preview_large=false
			assembly_scroll=maxi(assembly.parts.size()-1,0)
		"swmodule":
			modules.install(path)
			return
		"swui":
			if fixed_layout:
				notify("Редактирование макетов доступно на ПК")
				return
			var tree=Files.parse_json(Files.read_bytes(path,12000000))
			if classic and board.valid(tree):
				if modules.active: modules.leave()
				board.use(tree)
				page="builder"
			elif not apply_layout(tree):
				notify("Нужен совместимый макет SWME.UI")
				return
		_:
			notify("Формат не поддерживается")
			return
	notify("Открыто   ·   "+path.uri_decode().get_file())

func file_menu():
	sheet("Файлы")
	menu("Недавние карты",work.versions.recent_menu)
	menu("Версии и сравнение",work.versions.menu)
	info("Карты",accent)
	menu("Открыть карту",func(): protect(func(): file_dialog("open")),false,null,"folder",true)
	menu("Новая карта",func(): protect(new_chart),false,null,"plus",true)
	if FileAccess.file_exists(DRAFT): menu("Восстановить черновик",func(): protect(func(): load_path(DRAFT)),false,null,"undo",true)
	menu("Локальные копии",slots_menu,false,null,"stack",true)
	menu("Пример   ·   Polar Orbit",func(): protect(example),false,null,"play")
	info("Экспорт",accent)
	menu("Карта с музыкой   ·   .swmap",func(): file_dialog("export"),false,null,"export",true)
	menu("Данные   ·   chart.json",func(): file_dialog("json"),false,null,"save",true)
	info("Музыка и видео",accent)
	menu("Загрузить музыку",func(): file_dialog("audio"),false,null,"music",true)
	if has_sound: menu("Обрезать аудио и карту",cutter.form,false,null,"wave",true)
	menu("Добавить видео",file_dialog.bind("video"),false,null,"screen",true)
	info("Замена музыки очистит историю правок.")
	info("Настройка карты",accent)
	menu("Параметры карты",project_form,false,null,"inspect",true)
	menu("Ритм · запись и привязка",rhythm,false,null,"roll",true)

func new_chart():
	files=Files.new()
	doc.load_map(Core.blank())
	loaded("")
	project_form()

func project_form():
	sheet("Параметры карты",func():
		if val("title")=="" or not num("travel")>0 or num("travel")>100000 or not (num("diff")>=0 and num("diff")<=100): return warn("Проверьте название, время полёта и сложность")
		doc.project(val("title"),val("artist"),num("travel"),num("diff"))
		return true
	)
	entry("title","Название",doc.data.title)
	entry("artist","Исполнитель",doc.data.artist)
	entry("travel","Время полёта, мс",doc.data.noteTravelTime)
	entry("diff","Сложность",doc.meta.get("difficulty",5))
	info("Длительность   "+stamp(duration)+"    •    "+doc.data.get("audioFile","Без аудио"))
	menu("Карта темпа",tempo_form)
	menu("Проверить карту",show_report)

func tempo_form(pts=[],focus=-1):
	if pts.is_empty(): pts=doc.points()
	var entries=pts.duplicate(true)
	sheet("Карта темпа",func():
		var result=tempo_read(entries)
		if not result: return false
		return work.rhythm.tempo(result)
	,"Применить","tempo")
	info("Время в секундах. По умолчанию ноты сохраняют время.")
	work.toggle("keepBeats","Перенести объекты по долям",false)
	for i in entries.size():
		var row=stack(form_stack,true)
		entry("t"+str(i),"Время, с",entries[i].time,row)
		entry("b"+str(i),"BPM",entries[i].bpm,row)
		if i>0:
			var del=native_button(row,"×",tempo_remove.bind(entries,i))
			del.custom_minimum_size.x=38
			del.size_flags_horizontal=SIZE_SHRINK_END
			del.size_flags_vertical=SIZE_SHRINK_END
	native_button(form_stack,"+ Смена BPM",func():
		var next=tempo_read(entries)
		if not next: return
		var t=time
		if t<=next[0].time: t=next[0].time+60.0/next[0].bpm
		while next.any(func(p): return absf(p.time-t)<0.000001): t+=60.0/next[0].bpm
		var tmp={"time":snappedf(t,0.000001),"bpm":doc.segment(t).bpm}
		next.append(tmp)
		next.sort_custom(Core.earlier)
		tempo_form(next,next.find(tmp))
	)
	if focus>=0 and focus<entries.size():
		fields["b"+str(focus)].call_deferred("grab_focus")
		fields["b"+str(focus)].select_all()

func tempo_remove(entries,i):
	var values=tempo_read(entries,i)
	if values: tempo_form(values)

func tempo_read(entries,skip=-1):
	var arr=[]
	for j in entries.size():
		if j==skip: continue
		var pt=entries[j].duplicate()
		pt.time=num("t"+str(j))
		pt.bpm=num("b"+str(j))
		arr.append(pt)
	if not Core.valid_timing(arr):
		warn("Время должно возрастать от нуля, BPM от 0 до 100 000 без нуля")
		return []
	return arr

func inspect_form():
	if doc.chosen.is_empty():
		sheet("Инспектор")
		info("Коснитесь ноты или эффекта на таймлайне. Двойное нажатие откроет свойства.")
		menu("Поставить на курсоре   ·   "+note_name(brush),func(): doc.add(brush,time))
		if doc.clipboard: menu("Вставить на курсоре",work.run.bind("paste"))
		return
	var obj=doc.chosen[0]
	var count=doc.chosen.size()
	var big=doc.selected_big_note()
	var title=note_name(obj.type) if count==1 else "Выбрано · "+str(count)
	sheet("Большая нота" if big else title,func():
		var t=num("time")
		if not (t>=0 and t<=86400): return warn("Недопустимая позиция")
		if count>1:
			doc.shift(t-obj.time)
			return true
		var patch={"time":t}
		if fields.has("duration"):
			if not (num("duration")>=0 and num("duration")<=86400) or (num("duration")==0 and not obj.type in ["FLASH","BG_COLOR"]): return warn("Проверьте длительность")
			if obj.has("duration") or num("duration")!=Core.length_of(obj): patch.duration=num("duration")
		if fields.has("text"): patch.text=val("text")
		if fields.has("color"):
			if not Color.html_is_valid(val("color")): return warn("Введите цвет #RRGGBB")
			patch.color="#"+Color.html(val("color")).to_html(false)
		if fields.has("speed"):
			if not (num("speed")>=0.25 and num("speed")<=4): return warn("Скорость от 0,25 до 4")
			patch.speed=num("speed")
		return doc.edit(obj,patch)
	)
	sheet_design="Несколько объектов" if count>1 else ("Нота" if obj.type in Core.DIRECTIONS else {"NOTE_SPEED":"Скорость ноты","TEXT":"Текст события","BG_COLOR":"Цвет сцены"}.get(obj.type,"Эффект"))
	entry("time","Позиция первого объекта, с" if count>1 and not big else "Позиция, с",obj.time)
	if big: menu("Изменить стрелки",action.bind("editBigNote"),false,null,"pen",true)
	if count==1:
		if Core.can_stretch(obj): entry("duration","Длительность, с",Core.length_of(obj))
		if obj.type=="TEXT": entry("text","Текст",obj.get("text",""))
		if obj.type in ["TEXT","BG_COLOR"] or "color" in obj: entry("color","Цвет",obj.get("color","#ffffff"))
		if obj.type=="NOTE_SPEED": entry("speed","Скорость",obj.get("speed",1))
		if obj.type in Core.DIRECTIONS: menu("Изменить направление",func(): palette_menu(true))
	var line=stack(form_stack,true)
	menu("Копировать",doc.copy_selection,false,line)
	menu("Дублировать",duplicate_selected,false,line)
	menu("Удалить выделение",work.run.bind("remove"))
	menu("Другие действия с выделением",work.palette.bind("run","Выделение"))


func pick(k):
	if work: work.ops.remember(k)
	brush=k
	hand=false
	if k in Core.FX: fx_tool=k
	if k in Core.EVENTS: event_tool=k
	queue_redraw()

func palette_menu(replace=false):
	if fixed_layout and not replace:
		md.palette_pages(false)
		return
	sheet("Направление" if replace else "Палитра")
	if not replace:
		menu("Избранное…",favorite_menu)
		for k in favorite: menu("★  "+note_name(k),pick_replace.bind(k,false),true)
	for type in ["Стрелки","События","Эффекты"]:
		if replace and type!="Стрелки": break
		info(type,accent)
		var pool=Core.DIRECTIONS if type=="Стрелки" else (Core.EVENTS if type=="События" else Core.FX)
		var row
		for i in pool.size():
			if i%2==0: row=stack(form_stack,true)
			var name=pool[i]
			menu(note_name(name),pick_replace.bind(name,replace),name==brush,row)

func pick_replace(k,replace):
	if replace and doc.chosen.size()==1: doc.edit(doc.chosen[0],{"type":k})
	else: pick(k)

func place_on_row(kind,point,exact):
	var row=drop_row(point,track_index({"type":kind}))
	if not doc.add(kind,at(point),exact,maxi(0,row),work.ops.sampled): notify(doc.message)

func rows_menu():
	sheet("Ряды событий и FX")
	menu("Разнести пересечения по рядам",doc.pack_rows,true,null,"stack")
	for group in 2:
		var count=doc.rows[group]
		info(("События" if group==0 else "FX")+"   ·   "+str(count),accent)
		if count<Core.MAX_ROWS: menu("Добавить ряд",doc.add_row.bind(group),false,null,"plus")
		var occupied={}
		for item in doc.data.events:
			if Core.group_of(item)==group: occupied[Core.row_of(item)]=true
		for index in count:
			if count>1 and index not in occupied: menu("Удалить пустой ряд "+str(index+1),doc.delete_row.bind(group,index),false,null,"trash")
	info("Перетащите объект за центр в другой ряд его группы. В каждой группе до 8 рядов. Раскладка сохраняется в .swmap.")

func jump_to_issue(obj):
	pause()
	page="editor"
	preview_large=false
	doc.select(obj)
	seek_to(obj.time)
	pan_to(time-span()*0.25)
	queue_redraw()

func show_report():
	sheet("Проверка карты")
	var issues=doc.issues.duplicate()
	var items=doc.issue_items.duplicate()
	if has_sound and doc.last_time>duration:
		for lane in [doc.data.notes,doc.data.events]:
			for item in lane:
				if item.time+item.get("duration",0)>duration:
					issues.append("За концом аудио · "+stamp(item.time))
					items.append(item)
					break
	info("Нот  "+str(doc.data.notes.size())+"     Событий и FX  "+str(doc.data.events.size()))
	info("Замечаний  ·  "+str(issues.size()) if issues else "Ошибок в структуре карты не обнаружено",GOLD if issues else MINT)
	for i in mini(issues.size(),75): menu(issues[i].left(64),jump_to_issue.bind(items[i]))
	if issues.size()>75: info("Показаны первые 75 замечаний")
	menu("Проверка ритма и повторов",work.review.report)
	menu("Плотность и сложность",work.review.graph)

func toggle_look():
	if modules.active: modules.leave()
	if board.working: board.resume({})
	classic=not classic
	spectrum.transform(classic)
	pending_reload=true
	save_prefs()
	notify("Классический вид" if classic else "Постоянное превью")

func settings():
	sheet("Настройки",func():
		if not (num("volume")>=0 and num("volume")<=100): return warn("Громкость от 0 до 100")
		volume=num("volume")/100.0
		audio.volume_db=linear_to_db(volume)
		follow=fields.follow.button_pressed
		if fixed_layout: prefs.reduce_motion=fields.reduce_motion.button_pressed
		save_prefs()
		return true
	)
	if fixed_layout:
		md.section("Тема оформления")
		md.theme_picker()
		md.section("Редактор")
		md.switch_row("follow","Следить за курсором",follow)
		md.switch_row("reduce_motion","Уменьшить анимацию",prefs.get("reduce_motion",false))
		entry("volume","Громкость, %",roundi(volume*100))
		md.section("Другие настройки")
		menu("Команды и поиск",work.palette,false,null,"grid",true)
		menu("Настройки работы",work.options,false,null,"settings",true)
		menu("Запись и привязка к ритму",rhythm,false,null,"music",true)
		menu("Ряды событий и эффектов",rows_menu,false,null,"stack",true)
		menu("Как пользоваться жестами",guide,false,null,"hand",true)
		return
	info("Вид редактора    ·    "+("Классический" if classic else "Постоянное превью"))
	menu("Включить постоянное превью" if classic else "Вернуть классический вид",toggle_look)
	menu("Ритм · запись и привязка",rhythm)
	menu("Ряды событий и FX",rows_menu)
	menu("Краткий гид",guide)
	info("Цвет интерфейса")
	for i in THEMES.size():
		var b=native_button(form_stack,THEMES[i],change_theme.bind(i))
		b.add_theme_color_override("font_color",ACCENTS[i])
	entry("volume","Громкость, %",roundi(volume*100))
	var f=CheckBox.new()
	f.text="Следить за курсором"
	f.button_pressed=follow
	form_stack.add_child(f)
	fields.follow=f
	info("Пробел · пуск и пауза     Home · начало\nCtrl + Z / Y · история     Ctrl + S · экспорт\nCtrl + колесо · масштаб     Shift · выбор нескольких\nF6 · превью     Delete · удалить\nНа телефоне масштаб меняется двумя пальцами.")

func change_theme(i):
	if i==prefs.theme: return
	prefs.theme=i
	# Repaint in place so scrolling, edits and focus survive a theme change.
	save_prefs()
	if not fixed_layout: settings()

func more_menu():
	sheet("Инструменты")
	menu("Команды и поиск",work.palette,true)
	menu("Быстрые команды",work.quick_panel)
	if classic:
		var tools=[
			["palette","Палитра"],["preview","Превью"],
			["inspect","Свойства"],["project","Проект"],
			["pen","Кисть"],["multi","Выделение"],
			["hand","Панорама"],["turn","Сменить ось"],
			["grid","Привязка "+("вкл" if doc.snapping else "выкл")],["division","Шаг  1/"+str(doc.division)],
			["tempo","Карта темпа"],["addBpm","+ BPM"],
			["zin","Приблизить"],["zout","Отдалить"],
			["start","В начало"],["rate","Скорость  "+str(rate)+"×"],
			["audio","Песня…"],["generate","Генератор"],
			["report","Проверка"],["settings","Настройки"],["rows","Ряды FX"],["rhythm","Ритм"]]
		var row
		for i in tools.size():
			if i%2==0: row=stack(form_stack,true)
			menu(tools[i][1],action.bind(tools[i][0]),tools[i][0] in ["palette","preview"],row)
		return
	for pair in [["palette","Палитра"],["inspect","Свойства объекта"],["preview","Игровое превью"],["project","Параметры карты"],["tempo","Карта темпа"],["report","Проверка карты"],["settings","Настройки"],["rate","Скорость   ·   "+str(rate)+"×"],["start","В начало"],["zin","Приблизить"],["zout","Отдалить"]]:
		menu(pair[1],action.bind(pair[0]))

func part_editor(index=-1):
	var creating=index<0
	var obj={"start":0.0,"end":duration,"at":0.0} if creating else assembly.parts[index]
	sheet("Экспорт части" if creating else obj.file.payload.name,func():
		var a=num("start")
		var b=num("end")
		var t=num("at")
		if not (a>=0 and b>a and t>=0 and t+b-a<=86400): return warn("Проверьте границы части")
		if creating:
			if val("name")=="" or val("author")=="" or val("project")=="": return warn("Заполните название, автора и проект")
			last_snapshot=Assembly.extract(doc,a,b,t,val("name"),val("author"),val("project"))
			if not last_snapshot: return warn("В выбранном диапазоне нет объектов")
			file_dialog("partSave")
		else:
			if a<obj.file.payload.start or b>obj.file.payload.end: return warn("Нельзя выходить за исходные границы")
			obj.start=a
			obj.end=b
			obj.at=t
		return true
	,"Экспорт" if creating else "Применить")
	if not creating: sheet_design="Фрагмент"
	if creating:
		entry("project","Проект",doc.data.title)
		entry("name","Название части","Фрагмент")
		entry("author","Автор",doc.data.artist)
	entry("start","Начало, с",obj.start)
	entry("end","Конец, с",obj.end)
	entry("at","Поставить на, с",obj.at)

func layout_file():
	if classic and board.working: return board.ui.duplicate(true)
	var u={"format":"SWME.UI","version":2,"vars":{},"assets":{},"dependencies":[],"settings":{},"breakpoint":940}
	for k in ["wide","compact"]:
		var p=prefs[k]
		var nodes=[{"type":"module","module":"swme.orbit","id":"roll","size":500,"style":{}} if p.vertical else {"type":"timeline","id":"roll","size":500,"style":{}}]
		if p.vertical: u.dependencies=["swme.orbit"]
		if p.palette: nodes.push_front({"type":"library","id":"palette","size":p.left,"style":{}})
		if p.preview: nodes.append({"type":"preview","id":"preview","size":p.right,"style":{}})
		if classic and k=="wide":
			nodes=spectrum.export_columns(p,nodes[1 if p.palette else 0])
		if p.mirror!=(k=="compact"): nodes.reverse()
		u[k]={"type":"group","id":"root","size":1,"axis":"col" if k=="compact" else "row","children":nodes,"style":{"accent":"#"+accent.to_html(false)}}
	return u

func apply_layout(u):
	if not u is Dictionary or u.get("format")!="SWME.UI" or u.get("version")!=2: return false
	var draft=prefs.duplicate(true)
	for k in ["wide","compact"]:
		var tree=u.get(k)
		if not tree is Dictionary or not tree.get("children") is Array: return false
		var p=draft[k]
		p.preview=false
		p.palette=false
		p.vertical=false
		p.mirror=false
		var found=false
		var nodes=tree.children.duplicate()
		var count=0
		while nodes:
			var item=nodes.pop_front()
			count+=1
			if count>200 or not item is Dictionary or not Core.number(item.get("size")): return false
			match item.get("type"):
				"group":
					if not item.get("children") is Array: return false
					nodes=item.children+nodes
				"library","notes":
					p.palette=true
					p.mirror=found if k=="wide" else not found
					if item.size>=150: p.left=clampf(item.size,150,420)
				"preview":
					p.preview=true
					p.mirror=not found if k=="wide" else found
					if item.size>=150: p.right=clampf(item.size,150,420)
				"timeline": found=true
				"module":
					if item.get("module")=="swme.orbit":
						p.vertical=true
						found=true
		if not found: return false
		if k=="wide" and tree.children.any(func(o): return o.get("id") in ["studio_left","studio_right"]):
			if not spectrum.restore_columns(tree,p): return false
		elif k=="wide": p.erase("slots")
		var root_style=tree.get("style",{})
		if root_style is Dictionary:
			var theme_id=theme_from_accent(root_style.get("accent"))
			if theme_id>=0: draft.theme=theme_id
	ui_checkpoint()
	prefs=draft
	save_prefs()
	return true

func ui_checkpoint():
	pref_past.append(prefs.duplicate(true))
	if pref_past.size()>36: pref_past.pop_front()
	pref_future.clear()

func ui_history(redo=false):
	var src=pref_future if redo else pref_past
	var dst=pref_past if redo else pref_future
	if src.is_empty(): return
	dst.append(prefs.duplicate(true))
	prefs=src.pop_back()
	save_prefs()

func ui_toggle(k):
	ui_checkpoint()
	var p=prefs[edit_variant]
	p[k]=not p[k]
	save_prefs()

func layout_menu(section):
	var label_a="Палитра"
	var label_b="Превью"
	if classic:
		label_a="Инспектор и аудио" if edit_variant=="compact" else "Колонка проекта"
		if edit_variant=="wide": label_b="Колонка инспектора"
	var p=prefs[edit_variant]
	match section:
		"layers":
			sheet("Слои")
			menu(label_a+"   ·   "+("скрыть" if p.palette else "показать"),ui_toggle.bind("palette"))
			menu(label_b+"   ·   "+("скрыть" if p.preview else "показать"),ui_toggle.bind("preview"))
			menu("Таймлайн   ·   "+("горизонтально" if p.vertical else "вертикально"),ui_toggle.bind("vertical"))
			info("На телефоне палитра и превью располагаются по вертикали. В низком окне инструменты доступны через меню.")
		"position":
			sheet("Положение")
			sheet_design="Положение колонок"
			menu("Поменять верх и низ" if edit_variant=="compact" else "Поменять местами боковые панели",ui_toggle.bind("mirror"))
			menu("Повернуть таймлайн",ui_toggle.bind("vertical"))
		"props":
			sheet("Свойства",func():
				if not (num("left")>=150 and num("left")<=420 and num("right")>=150 and num("right")<=420): return warn("Ширина от 150 до 420")
				ui_checkpoint()
				p.left=num("left")
				p.right=num("right")
				save_prefs()
				return true
			)
			entry("left",label_a+" · ширина",p.left)
			entry("right",label_b+" · ширина",p.right)
			info("Ширина автоматически ограничивается доступным местом.")
			menu("Цвет интерфейса",settings)
		"layout":
			sheet("Макет")
			sheet_design="Макет колонок"
			if classic: menu("Полный конструктор",board.enter,true)
			menu("Сохранить .swui",file_dialog.bind("layoutSave"))
			menu("Открыть .swui",file_dialog.bind("layoutOpen"))
			menu("Сбросить этот вариант",func():
				ui_checkpoint()
				prefs[edit_variant]=(PALETTE_DEFAULT if edit_variant=="wide" else MOBILE_DEFAULT).duplicate()
				save_prefs()
			)
			info("Поддерживаются палитра, таймлайн, вертикальный Orbit и превью. Вложенные группы упрощаются. Храните исходные макеты отдельно.")

func open_package(id):
	modules.open(id)

func modules_menu():
	sheet("Модули")
	if modules.registry: sheet_design="Установленные модули"
	var cover=TextureRect.new()
	cover.texture=art.texture("phase-banner")
	cover.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.custom_minimum_size.y=66 if not compact else 48
	cover.size_flags_horizontal=SIZE_EXPAND_FILL
	form_stack.add_child(cover)
	if modules.active:
		menu("Выйти из модуля",modules.leave)
	if module_name!="": menu("Отозвать доступ к Core   ·   "+module_name,revoke)
	if modules.requested in modules.registry: menu("Запрос доступа   ·   "+modules.requested,modules.grant.bind(modules.requested))
	if modules.offered and modules.offered.id in modules.registry: menu("Предложенный макет",modules.open.bind(modules.offered.id,modules.offered.layout))
	if "studio.phase" not in modules.registry:
		menu("Установить PHASE",modules.install.bind(modules.ROOT+"PHASE.swmodule"),true,null,"phase",true)
	for id in modules.registry:
		var row=stack(form_stack,true)
		menu(modules.registry[id].name+("   ·   выкл" if not modules.available(id) else ""),modules.open.bind(id),id=="studio.phase",row)
		menu("Параметры",modules.config.bind(id),false,row)
	menu("Установить .swmodule",file_dialog.bind("module"),false,null,"folder",true)
	info("Встроенная библиотека",accent)
	for pair in [["orbit","swme.orbit","Orbit"],["focus","sample.focus","Фокус"],["review","sample.review","Сводка"],["mirror","demo.mirror","Зеркало"],["tempo","example.tempo","Темп"],["youtube","demo.youtube","Внешняя ссылка"]]:
		if pair[1] not in modules.registry: menu(pair[2],modules.install.bind(modules.ROOT+pair[0]+".swmodule"),false,null,"plus")
	info("Расположение",accent)
	menu("Горизонтальный таймлайн" if vertical else "Вертикальный таймлайн",action.bind("turn"),false,null,"turn")
	if OS.get_name()=="Windows" and "demo.dos" not in modules.registry:menu("DOSBox",modules.install.bind(modules.ROOT+"dos.swmodule"))
	if not doc.rules: menu("Зеркало   ·   только правило Core",ask_module.bind("res://examples/mirror.swmodule"))
	info("SWME поддерживает локальные модули QuickJS. Сеть, внешние приложения и DOS не разрешены.")

func revoke():
	modules.dos.close()
	modules.cancel_requests()
	modules.access_hash=""
	modules.requested=""
	modules.generation+=1
	consent={}
	module_name=""
	doc.rules.clear()
	notify("Правила отключены")

func ask_module(path):
	var bytes=Files.read_bytes(path,3000000)
	var pkg=Files.parse_json(bytes)
	if not pkg is Dictionary or pkg.get("format")!="SWME.Module" or pkg.get("api")!=1 or pkg.get("apiMinor")!=3 or not pkg.get("extensions") is Array or pkg.get("dependencies")!=[] or not pkg.get("capabilities") is Array or not pkg.get("id") is String or not pkg.get("version") is String:
		notify("Нужны правила Core API 1.3 без зависимостей")
		return
	var regex=RegEx.create_from_string("^[a-z0-9][a-z0-9._-]{1,62}$")
	if not regex.search(pkg.id) or not RegEx.create_from_string("^[0-9]+[.][0-9]+[.][0-9]+$").search(pkg.version) or "core.extend" not in pkg.capabilities or pkg.extensions.is_empty() or pkg.extensions.size()>8:
		notify("Некорректный манифест")
		return
	for cap in pkg.capabilities:
		if cap not in ["theme","core.extend"]:
			notify("Пакет требует неподдерживаемые права")
			return
	var rules={}
	var lines=[]
	for e in pkg.extensions:
		if not e is Dictionary or rules.has(e.get("hook")):
			notify("Конфликт правил")
			return
		if e.get("hook")=="note.add" and e.get("effect") in ["mirrorX","mirrorY"]:
			rules[e.hook]=e.effect
			lines.append("Отражение новых стрелок "+("по горизонтали" if e.effect=="mirrorX" else "по вертикали"))
		elif e.get("hook")=="fx.duration" and Core.number(e.get("seconds")) and e.seconds>=0.05 and e.seconds<=60:
			rules[e.hook]=e.seconds
			lines.append("Длительность новых FX по умолчанию "+str(e.seconds)+" с")
		else:
			notify("Неподдерживаемое правило")
			return
	var ctx=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	consent={"path":path,"id":pkg.id,"version":pkg.version,"hash":ctx.finish().hex_encode(),"rules":rules,"summary":"\n".join(lines),"step":1,"expires":Time.get_ticks_msec()+180000}
	permit(1)

func permit(n):
	if consent.get("step")!=n: return
	var ticket=consent
	sheet("Доступ к Core   ·   %d / 3"%n,func():
		if not is_same(ticket,consent) or ticket.get("step")!=n or Time.get_ticks_msec()>ticket.expires or FileAccess.get_sha256(ticket.path)!=ticket.hash:
			return warn("Файл изменился или истекло время. Начните заново.")
		if n==2 and not fields.check.button_pressed: return warn("Подтвердите список действий")
		if n==3:
			if fields.id.text!=ticket.id: return warn("ID не совпадает")
			doc.rules=ticket.rules.duplicate()
			module_name=ticket.id
			modules.access_hash=ticket.hash
			modules.requested=""
			consent={}
			notify("Правила Core включены")
			return true
		ticket.step+=1
		permit(n+1)
		return false
	,["Подтверждаю пакет","Подтверждаю права","Разрешить доступ"][n-1],"grant"+str(n))
	sheet_design="Core · "+str(n)
	info("ID модуля",DIM)
	var tag=text_node(ticket.id,21,accent)
	tag.name="ModuleID"
	form_stack.add_child(tag)
	info("Версия   "+ticket.version)
	info(ticket.summary,TXT)
	if n==1: info("SHA-256 файла\n"+ticket.hash+"\n\nСверьте контрольную сумму с источником пакета.")
	if n==2:
		info("Разрешаются только перечисленные действия. Доступ можно отозвать в разделе модулей.")
		var check=CheckBox.new()
		check.text="Разрешаю эти изменения"
		form_stack.add_child(check)
		fields.check=check
	if n==3:
		info("Доступ действует до выхода или отзыва. Уже поставленные объекты сохранятся.")
		entry("id","Введите ID модуля, указанный выше","")


func duplicate_selected():
	if doc.chosen.is_empty(): return
	doc.copy_selection()
	var t=doc.chosen[0].time
	doc.paste(doc.time_at(doc.beat_at(t)+1.0/doc.division))

func action(id:String,v=null):
	if id in ["commands","focusMode","quickPanel","wheelMenu","patterns","clone","history","graph","pastePreview","locks","loop","marks","recordKeys","stretch","soft","similar","review","versions","bindKeys","options"]:
		work.run(id)
		return
	if id=="workUndo":
		if work.undo_rev==doc.revision: work.run("undo")
		return
	if id=="goMark":
		seek_to(v)
		return
	if classic and board.action(id,v):
		queue_redraw()
		return
	if classic and spectrum.action(id,v):
		queue_redraw()
		return
	match id:
		"editor","builder","assembly":
			if id!="editor": pause()
			preview_large=false
			page=id
			if id=="builder": edit_variant="compact" if compact else "wide"
		"files": file_menu()
		"more": more_menu()
		"settings": settings()
		"report": show_report()
		"rows": rows_menu()
		"rhythm": rhythm()
		"modules": modules_menu()
		"revoke": revoke()
		"export","audio","partOpen","asmSave": file_dialog(id)
		"cut": cutter.form()
		"partSave": part_editor()
		"partEdit": part_editor(v)
		"merge":
			if assembly.parts.is_empty(): notify("Сначала добавьте части")
			else:
				confirm("Собрать карту?","Текущие дорожки заменятся результатом. Исходный вариант останется в истории.",func():
					if assembly.merge(doc):
						page="editor"
						seek_to(0)
						notify("Части объединены")
					else: notify(assembly.error)
				,"Собрать")
		"variant": edit_variant="wide" if edit_variant=="compact" else "compact"
		"tile":
			ui_selected=v
			if v=="roll": layout_menu("position")
			else: layout_menu("props")
		"layers","position","props","layout": layout_menu(id)
		"uiUndo","uiRedo": ui_history(id=="uiRedo")
		"project": project_form()
		"inspect": inspect_form()
		"palette": palette_menu()
		"play": playback()
		"start": seek_to(0)
		"preview","backPreview":
			preview_large=not preview_large
			if not preview_large: page="editor"
		"tempo": tempo_form()
		"rate":
			var values=[0.5,0.75,1.0,1.25,1.5,2.0]
			rate=values[(values.find(rate)+1)%values.size()]
			audio.pitch_scale=rate
			work.rhythm.update_pitch()
		"turn":
			ui_checkpoint()
			profile().vertical=not vertical
			save_prefs()
			pan_to(maxf(0,time-0.5))
		"undo","redo": doc.undo(id=="redo")
		"zin","zout": magnify(1.26 if id=="zin" else 1.0/1.26,clampf(time,offset,offset+span()))
		"division":
			if prefs.get("adaptive",false):
				prefs.adaptive=false
				save_prefs()
			doc.division=Core.DIVISIONS[(Core.DIVISIONS.find(doc.division)+1)%Core.DIVISIONS.size()]
		"grid": doc.snapping=not doc.snapping
		"pen","multi","hand":
			hand=id=="hand" and not hand
			multi=id=="multi" and not multi
		"events","fx":
			tab_fx=id=="fx"
			list_scroll=0
		"quick":
			pick(v)
			if not doc.add(brush,time): notify(doc.message)
		"lane": pick(lane_name(v))
		"remove": work.run("remove")
		"duplicate": duplicate_selected()
		_:
			if id.begins_with("pick"): pick(v)
			if id.begins_with("drop"): assembly.parts.remove_at(v)
	queue_redraw()

func _input(e):
	if Engine.is_editor_hint(): return
	if work and work.handle(e):
		get_viewport().set_input_as_handled()
		return
	if sheet_type=="dos" and modules.dos.input(e):get_viewport().set_input_as_handled()

func _unhandled_key_input(e:InputEvent):
	if Engine.is_editor_hint(): return
	if not e is InputEventKey or not e.pressed or dialog.visible: return
	if open_sheet:
		if sheet_type=="record" and e.keycode==KEY_SPACE and not e.echo:
			take_tap()
			get_viewport().set_input_as_handled()
		elif e.keycode==KEY_ESCAPE: dismiss()
		return
	if spectrum.editing(): return
	if e.echo and e.keycode not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]: return
	var mod=e.ctrl_pressed or e.meta_pressed
	if page=="editor" and e.keycode not in [KEY_ESCAPE,KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_BACKSPACE,KEY_KP_ENTER]:
		if mod and e.keycode==KEY_Z and e.shift_pressed: work.run("redo")
		return
	match e.keycode:
		KEY_ESCAPE:
			if close_overlay(): return
			elif preview_large: preview_large=false
			elif board.test_view: board.action("builder",null)
			elif page!="editor": page="editor"
			else:
				doc.chosen.clear()
				multi=false
				hand=false
		KEY_SPACE: playback()
		KEY_F6: action("preview")
		KEY_HOME: seek_to(0)
		KEY_END: seek_to(duration)
		KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
			var dir=1 if e.keycode in [KEY_RIGHT,KEY_DOWN] else -1
			var step=dir*(1.0 if e.shift_pressed else 1.0/doc.division)
			if doc.chosen and page=="editor":
				var t=doc.chosen[0].time
				doc.shift(doc.time_at(doc.beat_at(t)+step)-t)
			else: seek_to(doc.time_at(doc.beat_at(time)+step))
		KEY_DELETE,KEY_BACKSPACE:
			if page=="editor": work.run("remove")
		KEY_ENTER,KEY_KP_ENTER:
			if page=="editor": inspect_form()
		KEY_Z,KEY_Y:
			if mod:
				if page=="builder" and board.working: board.undo(e.shift_pressed or e.keycode==KEY_Y)
				elif page=="builder": ui_history(e.shift_pressed or e.keycode==KEY_Y)
				else: doc.undo(e.shift_pressed or e.keycode==KEY_Y)
		KEY_C:
			if mod: doc.copy_selection()
		KEY_D:
			if mod: duplicate_selected()
		KEY_V:
			if mod: doc.paste(time)
		KEY_S:
			if mod: file_dialog("export")
		KEY_O:
			if mod: protect(file_dialog.bind("open"))
		KEY_A:
			if mod and page=="editor": doc.chosen=doc.data.notes+doc.data.events
		_: return
	get_viewport().set_input_as_handled()
	queue_redraw()

var video
var favorite=[]
var bands=[]
var takes=[]
var tap_times=[]
var delay_ms=0.0
var touch_points={}
var pinch_distance=0.0

func _gui_input(e:InputEvent):
	if Engine.is_editor_hint(): return
	if open_sheet or dialog.visible: return
	if e is InputEventMouse and e.device==InputEvent.DEVICE_ID_EMULATION: return
	if not dragging and modules.event(e): return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_LEFT,MOUSE_BUTTON_WHEEL_RIGHT]:
			if not e.pressed or dragging: return
			var step=-1 if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_LEFT] else 1
			if page=="builder" and board.working: board.tool_scroll=maxi(0,board.tool_scroll+step*2)
			elif page=="assembly": assembly_scroll+=step
			elif sidebar.has_area() and sidebar.has_point(e.position): list_scroll+=step*2
			elif page=="editor":
				if classic and not preview_large:
					var amount=step*clampf(e.factor if e.factor>0 else 1,0.01,4)
					if e.ctrl_pressed: magnify(exp(-amount*0.3),at(e.position))
					else: pan_to(offset+amount*75.0/zoom)
				elif e.ctrl_pressed: magnify(1.22 if step<0 else 1.0/1.22,at(e.position))
				else: pan_to(offset+step*74.0/zoom)
			queue_redraw()
			return
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if e.pressed:
				var item=target(e.position)
				if classic and spectrum.context_menu(e.position,item): return
				if item.get("id")=="object":
					doc.select(item.value)
					doc.remove()
				elif item.get("id")=="ruler":
					seek_to(at(e.position),false)
					tempo_form()
			return
		if e.pressed:
			press(e.position,e.ctrl_pressed,e.shift_pressed,e.button_index==MOUSE_BUTTON_MIDDLE)
			if e.alt_pressed and dragging.get("id")=="object":
				dragging.clone=true
				dragging.grip=""
		else: release_at(e.position,e.ctrl_pressed)
	elif e is InputEventMouseMotion: move_at(e.position,e.ctrl_pressed)
	elif e is InputEventScreenTouch:
		if e.pressed:
			touch_points[e.index]=e.position
			if touch_points.size()==1:
				active_touch=e.index
				press(e.position)
			elif touch_points.size()==2:
				dragging={}
				active_touch=-1
				var pts=touch_points.values()
				pinch_distance=pts[0].distance_to(pts[1])
		else:
			touch_points.erase(e.index)
			if e.index==active_touch and not e.canceled: release_at(e.position)
			else: dragging={}
			active_touch=-1
	elif e is InputEventScreenDrag and touch_points.has(e.index):
		touch_points[e.index]=e.position
		if touch_points.size()==2 and page=="editor":
			var pts=touch_points.values()
			var dist=pts[0].distance_to(pts[1])
			if pinch_distance>5 and dist>5 and not preview_large: magnify(dist/pinch_distance,at((pts[0]+pts[1])*0.5))
			pinch_distance=dist
		elif e.index==active_touch: move_at(e.position)
	elif e is InputEventMagnifyGesture: magnify(e.factor,at(e.position))
	elif e is InputEventPanGesture: pan_to(offset+(e.delta.x+e.delta.y)*32/zoom)

func press(p,ctrl=false,shift=false,middle=false):
	if spectrum.editing(): get_viewport().gui_release_focus()
	pointer=p
	gesture_start=p
	dragging=target(p).duplicate(false)
	drag_delta=0
	drag_ready=false
	before_drag=offset
	if not dragging:
		if page=="assembly": dragging={"id":"asmScroll","r":Rect2(),"value":null}
		else: return
	var id=dragging.id
	if (hand or middle) and id in ["object","plot"]:
		dragging.id="pan"
		return
	if classic and board.start(dragging,p,shift): return
	if classic and spectrum.start_drag(dragging,p,shift): return
	match id:
		"object":
			var o=dragging.value
			if work.ops.picking:
				work.ops.sample(o)
				dragging={}
				return
			if not doc.accepts(o):
				dragging={}
				return
			if fixed_layout and (multi or shift) and doc.index_of(o)>=0:
				# A hold on a selected item should keep the whole group.
				dragging.toggle_off=true
			elif multi or shift: doc.select(o,true)
			elif doc.index_of(o)<0: doc.select_on_timeline(o)
			dragging.grip=""
			dragging.initial_duration=Core.length_of(o)
			var d=dragging.initial_duration*zoom
			if Core.can_stretch(o) and doc.chosen.size()==1:
				var loc=axis(p-plot.position)-(o.time-offset)*zoom
				var edge=minf(13,maxf(6,d*0.34))
				if d<21:
					if loc<d*0.5-4: dragging.grip="start"
					elif loc>d*0.5+4: dragging.grip="end"
				elif loc<=edge: dragging.grip="start"
				elif loc>=d-edge: dragging.grip="end"
			if work.ops.clone_mode:
				dragging.grip=""
				dragging.clone=true
			work.overlay.guide=-1
			work.overlay.cached=[]
			if doc.index_of(o)<0: dragging={}
		"ruler","overview":
			dragging.was_playing=playing
			pause()
			scrub(id,p)
		"resize":
			before_drag=spectrum.width_for(dragging.value) if classic else profile()[dragging.value]
			ui_checkpoint()
		"plot": dragging.exact=ctrl
		"marker": pass
		_:
			if page=="assembly": before_drag=assembly_scroll
			elif sidebar.has_point(p): before_drag=list_scroll
	queue_redraw()

func scrub(id,p):
	if id=="overview": seek_to(duration*(p.x-overview.position.x)/overview.size.x)
	else: seek_to(at(p),false)

func move_at(p,ctrl=false):
	pointer=p
	if not dragging:
		var t=target(p)
		var name=t.get("id","")
		if classic and name=="object":
			mouse_default_cursor_shape=spectrum.object_cursor(t,p)
			hover=name
			queue_redraw()
			return
		if hover!=name:
			hover=name
			mouse_default_cursor_shape=Control.CURSOR_ARROW if not name else (Control.CURSOR_HSIZE if name=="resize" else (Control.CURSOR_CROSS if name=="plot" else Control.CURSOR_POINTING_HAND))
			queue_redraw()
		return
	var delta=p-gesture_start
	if delta.length()>(7 if compact else 4): drag_ready=true
	if not drag_ready: return
	if classic and board.move(dragging,p): return
	if classic and spectrum.move_drag(dragging,p,ctrl): return
	var z=axis(delta)/zoom
	match dragging.id:
		"plot","pan": pan_to(before_drag-z)
		"overview","ruler": scrub(dragging.id,p)
		"resize":
			var dir=1 if (dragging.value=="left")!=profile().mirror else -1
			profile()[dragging.value]=clampf(before_drag+dir*delta.x,160,380)
		"object":
			var n=dragging.value
			if dragging.grip=="end":
				var end=n.time+dragging.initial_duration
				drag_delta=maxf(0.01-dragging.initial_duration,doc.snap(end+z,ctrl)-end)
			else:
				drag_delta=work.overlay.magnet(doc.snap(n.time+z,ctrl),ctrl,n)-n.time
				if dragging.grip=="start": drag_delta=minf(dragging.initial_duration-0.01,drag_delta)
				else:
					dragging.row=drop_row(p,track_index(n)) if doc.chosen.size()==1 else -1
					if dragging.row>=0 and absf(axis(delta))<4: drag_delta=0.0
					for obj in doc.chosen: drag_delta=maxf(-obj.time,drag_delta)
		_:
			if sidebar.has_point(gesture_start): list_scroll=int(before_drag-delta.y/35)
			elif page=="assembly": assembly_scroll=int(before_drag-delta.y/60)
	queue_redraw()

func release_at(p,ctrl=false):
	if not dragging: return
	move_at(p,ctrl)
	var g=dragging
	dragging={}
	var now=Time.get_ticks_msec()
	if classic and board.stop(g,p): return
	if classic and spectrum.stop_drag(g,p): return
	match g.id:
		"object":
			var n=g.value
			if drag_ready:
				if absf(drag_delta)>0.0000001 or g.get("row",-1)>=0:
					match g.grip:
						"start": doc.edit(n,{"time":n.time+drag_delta,"duration":g.initial_duration-drag_delta})
						"end": doc.edit(n,{"duration":g.initial_duration+drag_delta})
						_:
							if g.get("clone",false): work.ops.clone_drag(drag_delta,g.get("row",-1))
							else: doc.shift(drag_delta,g.get("row",-1))
			elif g.get("toggle_off",false): doc.select(n,true)
			elif not multi:
				var key=n.type+str(n.time)
				if key==last_tap and now-tap_ms<380:
					inspect_form()
					last_tap=""
				else:
					last_tap=key
					tap_ms=now
		"marker":
			if drag_ready:
				var pts=doc.points()
				pts[g.value].time=doc.snap(clampf(pts[g.value].time+axis(p-gesture_start)/zoom,0,duration),ctrl)
				if not doc.tempo(pts): notify("Точки темпа должны идти по порядку")
			else: tempo_form([],g.value)
		"ruler","overview":
			if g.was_playing: playback()
		"plot":
			if not drag_ready:
				if multi: doc.chosen.clear()
				else:
					var i=row_kind(row_at(p))
					var kind=lane_name(i)
					place_on_row(kind,p,ctrl or g.exact)
					pick(kind)
		"pan": pass
		"resize": save_prefs()
		_:
			if not drag_ready and g.r.has_point(p): action(g.id,g.value)
	queue_redraw()

func preview_data():
	# The game expects flow events near both kinds of reverse. Synthesize only in the preview.
	var chart=doc.data.duplicate()
	chart.events=doc.data.events.duplicate()
	var pair={"REVERSE":"NOTES_FLOW_RIGHT","REVERSE_BACK":"NOTES_FLOW_LEFT"}
	var times={"NOTES_FLOW_RIGHT":[],"NOTES_FLOW_LEFT":[]}
	for event in chart.events:
		if event.type in times: times[event.type].append(event.time)
	for n in chart.notes:
		if not n.type in pair: continue
		var kind=pair[n.type]
		var arr=times[kind]
		var i=arr.bsearch(n.time-0.05)
		if i==arr.size() or arr[i]>n.time+0.05: chart.events.append({"time":n.time,"type":kind})
	chart.events.sort_custom(Core.earlier)
	return chart

func draw_compact_workspace(body,p):
	var r=body
	if p.preview and not slim and r.size.y>405:
		var h=clampf(float(p.right)*0.72,110,r.size.y*0.28)
		var block=Rect2(r.position.x,r.end.y-h if p.mirror else r.position.y,r.size.x,h)
		box(block,SURFACE,10,BORDER)
		preview_rect=Rect2(block.position.x+5,block.position.y+5,h*0.57,h-10)
		var xx=block.position.x+h*0.57+18
		var ww=block.end.x-xx-10
		label(Rect2(xx,block.position.y+6,ww,32),doc.data.title,15,TXT,true)
		label(Rect2(xx,block.position.y+36,ww,25),stamp(time)+"   ·   "+str(doc.data.notes.size())+" нот",13,DIM)
		button(Rect2(xx,block.end.y-46,ww,36),"preview","Превью","expand",2)
		hit(preview_rect,"preview")
		r.size.y-=h+6
		if not p.mirror: r.position.y+=h+6
	if p.palette and not slim and r.size.y>407:
		var h=clampf(float(p.left)*0.22,39,59)
		var y=r.position.y if p.mirror else r.end.y-h
		var ww=(r.size.x-6)/10.0
		for i in 10:
			var rect=Rect2(r.position.x+3+i*ww,y,ww-2,h)
			var col=DIR_COL[i]
			box(rect,fade(col,0.23 if brush==Core.DIRECTIONS[i] else 0.085),7,col if brush==Core.DIRECTIONS[i] else Color.TRANSPARENT)
			arrow(rect.get_center(),i,col,16)
			hit(rect,"quick",Core.DIRECTIONS[i],"Поставить стрелку на курсоре")
		r.size.y-=h+5
		if p.mirror: r.position.y+=h+5
	draw_roll(r)
func guide():
	sheet("Как собрать карту")
	for item in [
		["01   Фонограмма","Загрузите песню через «Файлы». В «Сдвиг» совместите первую долю с курсором. Нажмите BPM, чтобы задать точки изменения темпа."],
		["02   Ноты","Касание дорожки ставит ноту. Перенос за центр меняет время, за край полосы меняет длительность. Ctrl временно отключает привязку."],
		["03   Запись","В разделе «Ритм» запишите ноты тапами. Одна отмена убирает весь дубль."],
		["04   Проверка","Значок экрана открывает превью. Откройте отчёт перед экспортом. Файл .swmap включает музыку, а JSON хранит только данные карты."],
		["05   Модули","Для PHASE откройте «Модули». Выход, отмена и откат доступны на верхней полосе. Права на сеть проверяйте отдельно."]]:
		info(item[0],accent)
		info(item[1])
func favorite_menu():
	if fixed_layout:
		md.palette_pages(true)
		return
	sheet("Избранное")
	for k in Core.DIRECTIONS+Core.EVENTS+Core.FX: menu(("★  " if k in favorite else "")+note_name(k),toggle_favorite.bind(k),k in favorite)
func toggle_favorite(k):
	if k in favorite:favorite.erase(k)
	else:favorite.append(k)
	save_prefs()
	favorite_menu()
func rhythm():
	sheet("Ритм и запись",func():
		var v=num("delay")
		if not (v>=-500 and v<=500): return warn("Поправка от −500 до 500 мс")
		delay_ms=v
		clicks.metro=fields.metro.button_pressed
		clicks.notes=fields.ticks.button_pressed
		clicks.reset()
		doc.snap_mode=["grid","onset","grid-onset"][fields.mode.selected]
		save_prefs()
		return true)
	menu("Запись направлений",work.rhythm.record,true)
	menu("Калибровка задержки",work.rhythm.calibrate)
	menu("Повтор A–B",work.rhythm.loop_menu)
	menu("Записать ноты тапами",start_take,false,null,"hand",true)
	menu("Определить BPM тапами",tap_form,false,null,"music",true)
	menu("Анализ ударов",attack_form,false,null,"wave",true)
	var choice=OptionButton.new()
	for name in ["Сетка","Ближайшая атака","Сетка и атаки"]: choice.add_item(name)
	choice.select(["grid","onset","grid-onset"].find(doc.snap_mode))
	form_stack.add_child(choice)
	if fixed_layout: md.decorate(choice,"row")
	fields.mode=choice
	for key in ["metro","ticks"]:
		if fixed_layout:
			md.switch_row(key,"Метроном" if key=="metro" else "Щелчки на нотах",clicks.metro if key=="metro" else clicks.notes)
			continue
		var opt=CheckBox.new()
		opt.text="Метроном" if key=="metro" else "Щелчки на нотах"
		opt.button_pressed=clicks.metro if key=="metro" else clicks.notes
		form_stack.add_child(opt)
		fields[key]=opt
	entry("delay","Поправка записи, мс",delay_ms)
	info("Для привязки к звуку редактор ищет атаку рядом с курсором или долей. Если удара рядом нет, используется сетка. Анализируются первые 15 минут.")
func start_take():
	if not has_sound:
		notify("Сначала загрузите песню")
		return
	takes=[]
	sheet("Запись ритма",func():
		if not takes: return warn("Сделайте хотя бы один тап")
		var notes=doc.data.notes.duplicate()
		for t in takes:
			var kind=brush if brush in Core.DIRECTIONS else "DOWN"
			if doc.rules.has("note.add"): kind=Core.reflected(kind,doc.rules["note.add"])
			notes.append({"type":kind,"time":t})
		return doc.replace_tracks(notes,doc.data.events)
	,"Сохранить дубль","record")
	info("Запись в реальном времени. Для точного попадания нажимайте на площадку или пробел в момент удара.")
	var pad=native_button(form_stack,"ТАП",take_tap,true)
	pad.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	pad.focus_mode=Control.FOCUS_NONE
	pad.custom_minimum_size.y=100
	fields.pad=pad
	if time>=duration: seek_to(0)
	if not playing:playback()
func take_tap():
	if not playing or sheet_type!="record":return
	var t=snappedf(clampf(time-delay_ms*rate/1000.0,0,duration),0.001)
	if takes and t-takes[-1]<0.025:return
	for n in doc.data.notes:
		if absf(n.time-t)<0.003:return
	takes.append(t)
	fields.pad.text="ТАП    ·    "+str(takes.size())+"    ·    "+stamp(t)
func tap_form():
	tap_times=[]
	sheet("Темп по тапам",func():
		var pts=doc.points()
		pts[0].bpm=num("rate")
		if not doc.tempo(pts):return warn("Проверьте темп")
		return true)
	var pad=native_button(form_stack,"ТАП",tap_beat,true)
	pad.custom_minimum_size.y=76
	pad.action_mode=BaseButton.ACTION_MODE_BUTTON_PRESS
	entry("rate","Начальный BPM",doc.data.bpm)
	info("Нажмите несколько раз в ритм. Пауза дольше трёх секунд начнёт измерение заново.")
func tap_beat():
	var now=Time.get_ticks_msec()
	if tap_times and now-tap_times[-1]>3000:tap_times=[]
	tap_times.append(now)
	if tap_times.size()>12:tap_times.pop_front()
	if tap_times.size()>=2 and now>tap_times[0]:fields.rate.text=str(snappedf(60000.0*(tap_times.size()-1)/(now-tap_times[0]),0.1))
func attack_form():
	if not bands:
		notify("Дождитесь анализа трека")
		return
	sheet("Ноты по ударам",func():
		var interval=num("interval")/1000
		if not (interval>=0.06 and interval<=5): return warn("Интервал от 60 до 5000 мс")
		var last=-10.0
		var notes=doc.data.notes.duplicate()
		var occupied={}
		for n in notes: occupied[roundi(n.time*1000)]=true
		var added=0
		for t in bands[fields.band.selected]:
			if t<time or t-last<interval or occupied.has(roundi(t*1000)):continue
			var kind=["LEFT","UP","RIGHT","DOWN"][added%4]
			if doc.rules.has("note.add"):kind=Core.reflected(kind,doc.rules["note.add"])
			notes.append({"type":kind,"time":t})
			last=t
			added+=1
			if added>5000:return warn("Увеличьте интервал или перенесите курсор")
		if not added:return warn("Ударов после курсора не найдено")
		return doc.replace_tracks(notes,doc.data.events)
	,"Добавить")
	var choices=OptionButton.new()
	for k in ["Все частоты","Kick · низкие","Snare · средние","Hi-hat · высокие"]:choices.add_item(k)
	form_stack.add_child(choices)
	if fixed_layout: md.decorate(choices,"row")
	fields.band=choices
	entry("interval","Минимальный интервал, мс",180)
	info("Рисунок от курсора до конца анализа. Одной отменой можно убрать сгенерированные ноты.")
