@tool
extends "res://studio/studio.gd"
## Phone and tablet entry point. Only the editor surface changes. The document,
## clock, preview, undo history and module host live in the shared studio.
const Dock=preload("res://mobile_dock.gd")
const BigNote=preload("res://studio/big_note.gd")
var dock=Dock.new(self)
var tray:=Rect2()
var row_height:=44.0
var track_scroll:=0.0
var tray_scroll:=0.0
var tray_max:=0.0
var landscape:=false
var first_size:=true
var track_bar:=Rect2()
var track_view:=Rect2()
var bar_height:=0.0
var slots_seen:=[]
var reveal_row:=-1
var timeline_actions
var last_sheet_close:=-1

## Размер холста только для просмотра в 2D. Реальные размеры задаёт устройство.
@export_custom(PROPERTY_HINT_ENUM,"Размер сцены,Телефон 844 × 390,Планшет 768 × 1024,Планшет 1024 × 768",PROPERTY_USAGE_EDITOR)
var preview_device:=0:
	set(value):
		preview_device=value
		if Engine.is_editor_hint(): queue_redraw()

## Таймлайн сверху или у последних дорожек, палитра и страницы меню.
@export_custom(PROPERTY_HINT_ENUM,"Таймлайн,Дорожки FX,Палитра,События,Уровень,Справка,Превью",PROPERTY_USAGE_EDITOR)
var preview_page:=0:
	set(value):
		preview_page=value
		if Engine.is_editor_hint(): queue_redraw()

func canvas_size() -> Vector2:
	if Engine.is_editor_hint():
		match preview_device:
			1: return Vector2(844,390)
			2: return Vector2(768,1024)
			3: return Vector2(1024,768)
	return size

func prepare_mobile_preview():
	var view_size=canvas_size()
	prepare_canvas_preview(view_size)
	md.apply_palette()
	landscape=view_size.x>view_size.y
	track_scroll=INF if preview_page==1 else 0.0
	dock.palette=preview_page==2
	dock.drawer=preview_page>=3
	dock.tab=0 if preview_page==6 else maxi(1,preview_page-2)
	dock.reset_motion()

func _ready():
	fixed_layout=true
	tab_fx=true
	if Engine.is_editor_hint():
		super._ready()
		return
	# Preserve game-space coordinates while rendering at half resolution on each axis.
	screen.render_target_update_mode=SubViewport.UPDATE_DISABLED
	screen.size_2d_override=Vector2i(1080,1920)
	screen.size_2d_override_stretch=true
	screen.size=Vector2i(540,960)
	game.background_shrink=2
	super._ready()
	timeline_actions=preload("res://mobile_actions.gd").new(self)
	add_child(timeline_actions)
	doc.changed.connect(_cancel_track_actions)

func default_prefs():
	var defaults=super.default_prefs()
	defaults.theme=1
	return defaults

func load_prefs():
	super.load_prefs()
	md.apply_palette()
	classic=true
	for key in ["wide","compact"]: prefs[key].vertical=false

func note_name(k:String) -> String:
	if spectrum and (k in Core.FX or k in Core.EVENTS): return spectrum.short_name(k)
	return super.note_name(k)

func loaded(path:String):
	super.loaded(path)
	dock.reset_motion()
	if not work or not work.versions.session.get("id")==doc.meta.get("swmeDocument"): track_scroll=0.0
	slots_seen.clear()
	reveal_row=-1
	preview_large=false
	dock.drawer=false
	dock.palette=false

func _resize():
	var resume_playing=dragging.get("was_playing",false)
	super._resize()
	dock.reset_motion()
	if resume_playing and not playing: playback()
	vertical=false
	var wide=size.x>size.y
	if wide!=landscape or first_size:
		first_size=false
		landscape=wide
		preview_large=false
		dock.palette=false
		dock.drawer=false
		dock.transport=true
		dock.tools=true
		if modules:
			if modules.capture in modules.workers:
				modules.workers[modules.capture].event("pointercancel",{"x":0,"y":0,"buttons":0,"pointerId":1})
			modules.capture=""
			modules.touch=-1
	targets.clear()

func editing_tracks():
	return page=="editor" and not preview_large and not board.working

# Only adapt the host's copy of the validated layout. The installed package,
# its hash and the desktop preset stay intact. Removed panels never start.
func mobile_layout(layout):
	for key in ["compact","wide"]:
		var root=layout[key]
		if not keep_panel(root):
			layout[key]={"id":"timeline","type":"timeline","size":1,"style":root.get("style",{})}
	return layout

func keep_panel(node):
	if node.type=="inspector": return false
	if node.type=="module" and node.module=="studio.phase":
		return node.get("part","") not in ["scope","edit"]
	if node.type!="group": return true
	node.children=node.children.filter(keep_panel)
	if node.children.is_empty(): return false
	# Return the former side column's height to the sequencer in portrait.
	for item in node.children:
		if item.type=="module" and item.module=="studio.phase" and item.get("part")=="score" and node.axis=="col":
			item.size=86
	return true

func close_overlay():
	if timeline_actions and timeline_actions.close(): return true
	if dragging.has("hold_until"):
		_cancel_track_actions()
		return true
	return dock.close()

func can_show_actions():
	return editing_tracks() and not dock.drawer and not dock.palette and not open_sheet and not dialog.visible

func _cancel_track_actions():
	if timeline_actions: timeline_actions.close()
	if dragging.has("hold_until"):
		var resume=dragging.get("was_playing",false)
		dragging={}
		if resume and not playing: playback()

func _notification(what):
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT and not Engine.is_editor_hint():
		if timeline_actions: timeline_actions.close()
		touch_points.clear()

func _input(e):
	if Engine.is_editor_hint(): return
	if timeline_actions and timeline_actions.handle_input(e):
		get_viewport().set_input_as_handled()
		return
	super._input(e)

func _process(delta):
	if Engine.is_editor_hint(): return
	super._process(delta)
	check_track_hold()

func check_track_hold():
	if not dragging.has("hold_until") or drag_ready or Time.get_ticks_msec()<dragging.hold_until: return false
	var held=dragging
	dragging={}
	active_touch=-1
	touch_points.clear()
	if can_show_actions(): timeline_actions.open_at(held,gesture_start)
	if held.get("was_playing",false) and not playing: playback()
	return true

func dismiss():
	if is_instance_valid(open_sheet): last_sheet_close=Engine.get_process_frames()
	super.dismiss()

func sheet(title:String,callback=Callable(),ok="Сохранить",kind=""):
	if timeline_actions: timeline_actions.close()
	super.sheet(title,callback,ok,kind)
	md.style_sheet()
	if prefs.get("reduce_motion",false) or last_sheet_close==Engine.get_process_frames(): return
	sheet_back.modulate.a=0
	var entrance=sheet_back.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	entrance.tween_property(sheet_back,"modulate:a",1.0,0.135)

func draw_module_menu(top):
	if not dock.drawer: return false
	# Keep the trusted host bar above the menu, even when a module owns the layout.
	var width=minf(476,size.x-12)
	dock.menu_panel(Rect2((size.x-width)/2,top+4,width,size.y-top-8))
	return true

func begin_layout():
	var view=canvas_size()
	var tablet=minf(view.x,view.y)>=600
	var device="Tablet" if tablet else "Phone"
	var design=Vector2(768,1024) if tablet else Vector2(390,844)
	if landscape:
		device+="Wide"
		design=Vector2(design.y,design.x)
	scene_layout.begin(device if module_name=="" and (not work or not work.focus) else "",view,design)

func _draw():
	if Engine.is_editor_hint():
		if not spectrum or doc.data.is_empty(): return
		prepare_mobile_preview()
	if board.working and page=="editor":
		if timeline_actions: timeline_actions.close()
		super._draw()
		return
	accent=ACCENTS[int(prefs.theme)]
	targets.clear()
	if not dock.palette or page!="editor": spectrum.nodes.visible=false
	if not Engine.is_editor_hint(): modules.finish()
	draw_rect(Rect2(Vector2.ZERO,canvas_size()),BG)
	if doc.data.is_empty(): return
	preview_rect=Rect2()
	sidebar=Rect2()
	if page=="assembly":
		spectrum.chip(Rect2(8,4,116,44),"editor","Редактор","back",3)
		draw_assembly(Rect2(8,52,size.x-16,size.y-60))
	else:
		begin_layout()
		draw_tracks()
		scene_layout.flush()
		if work: work.overlay.draw()
		if not work or not work.focus: dock.overlays()
		scene_layout.finish()
	if not Engine.is_editor_hint():
		timeline_actions.follow_targets()
		update_preview()
	if notice_text!="" and not dock.drawer and not dock.palette:
		# A brush hint must never obscure the row that just scrolled into view.
		var rect=Rect2(dock.rail+12,ruler.get_center().y-20,size.x-dock.rail-24,40)
		box(rect,TXT,16)
		center(rect.grow(-4),notice_text,13,INSET,true)

func lane_color(i):
	if not editing_tracks(): return super.lane_color(i)
	if i<8: return spectrum.NOTE
	if i<10: return spectrum.REV
	return spectrum.EV if i==10 else spectrum.FX

func row_region(index,lane):
	if not editing_tracks(): return super.row_region(index,lane)
	var y=plot.position.y+index*row_height-track_scroll
	var r=Rect2(plot.position.x,y,plot.size.x,row_height).intersection(plot)
	if r.size.y<12: return Rect2()
	return r

func row_at(p):
	if not editing_tracks(): return super.row_at(p)
	if not plot.has_point(p): return -1
	var index=floori((p.y-plot.position.y+track_scroll)/row_height)
	if index<0 or index>=row_count() or not row_region(index,row_height).has_point(p): return -1
	return index

func scroll_limit():
	return maxf(0,row_height*row_count()+bar_height-track_view.size.y)

func show_track(index):
	var target=(index+0.5)*row_height-track_view.size.y*0.5
	track_scroll=scroll_limit() if index==row_count()-1 else clampf(target,0,scroll_limit())

func draw_tracks():
	var focused=work and work.focus
	var top=0.0
	if focused:
		dock.rail=0
		dock.floor_y=size.y
		top=work.overlay.focus_header()
	else: top=dock.header()
	var width=canvas_size().x
	var inset=0.0 if landscape else (14.0 if width>=350 else 8.0)
	var edge=dock.rail+inset
	var w=width-inset
	var available=dock.floor_y-top
	# In portrait keep the tray and ruler compact on short phones. Basing
	# their size on leftover space would spend the toolbar savings on chrome.
	var screen_h=canvas_size().y
	var tiny=available<370 if landscape else screen_h<640
	var short_ruler=available<470 if landscape else screen_h<740
	var left=edge+(40.0 if w<600 else 48.0)
	var ruler_h=44.0 if tiny else (56.0 if short_ruler else 68.0)
	var shelf_h=0 if landscape or focused else (54 if screen_h<720 else 102)
	bar_height=40.0 if tiny else 46.0
	var overview_h=36 if landscape or screen_h>=704 else 0
	var room=available-ruler_h-shelf_h-overview_h
	if room-bar_height<80:
		overview_h=0
		room=available-ruler_h-shelf_h
	# The last item in the scrollable content is the tools row, after all FX.
	room=maxf(room,bar_height+1)
	var timeline=scene_layout.panel("timeline",Rect2(edge,top,w-edge,ruler_h+room+overview_h))
	top=timeline.position.y
	edge=timeline.position.x
	w=timeline.end.x
	left=edge+minf(left-(dock.rail+inset),timeline.size.x*0.33)
	room=maxf(bar_height+1,timeline.size.y-ruler_h-overview_h)
	var min_row=36 if tiny else 42
	row_height=maxf((room-bar_height)/row_count(),minf(min_row*dock.row_scale,(room-bar_height)*0.5))
	ruler=Rect2(left,top,w-left,ruler_h)
	track_view=Rect2(left,ruler.end.y,w-left,room)
	overview=Rect2(edge,track_view.end.y,w-edge-(60 if landscape and not dock.transport else 0),overview_h)
	tray=Rect2(0,dock.floor_y-shelf_h,width,shelf_h)
	if slots_seen!=doc.rows:
		if slots_seen and doc.rows[1]>slots_seen[1]: reveal_row=row_count()-1
		elif slots_seen and doc.rows[0]>slots_seen[0]: reveal_row=9+doc.rows[0]
		slots_seen=doc.rows.duplicate()
	if reveal_row>=0:
		show_track(reveal_row)
		reveal_row=-1
	track_scroll=clampf(track_scroll,0,scroll_limit())
	var rows_end=track_view.position.y+row_count()*row_height-track_scroll
	plot=track_view
	plot.end.y=minf(rows_end,track_view.end.y)
	track_bar=Rect2(edge,rows_end,w-edge,bar_height).intersection(Rect2(edge,track_view.position.y,w-edge,room))
	if playing and follow and dragging.is_empty():
		offset=time-span()*0.35
	offset=clampf(offset,0,maxf(0,duration-span()*0.8))
	box(Rect2(edge,top,w-edge,ruler_h),INSET,10)
	hit(ruler,"ruler",null,"Перемотка по волне")
	var tempo=scene_layout.item("tempo",Rect2(edge,top,left-edge,ruler_h))
	hit(tempo,"tempo",null,"Карта темпа")
	center(Rect2(tempo.position+Vector2(0,3),Vector2(tempo.size.x,19)),str(doc.segment(time).bpm).trim_suffix(".0"),12,accent,true)
	center(Rect2(tempo.position+Vector2(0,20),Vector2(tempo.size.x,17)),"BPM",10,DIM,true)
	draw_rect(Rect2(edge,plot.position.y,w-edge,plot.size.y),INSET)
	for index in row_count():
		var r=row_region(index,row_height)
		if not r.has_area(): continue
		var kind=row_kind(index)
		var mark=Rect2(edge,r.position.y,left-edge,r.size.y)
		var band_rect=Rect2(edge,r.position.y,w-edge,r.size.y)
		draw_rect(band_rect,INSET if index%2 else SURFACE)
		if kind>=10: draw_rect(band_rect,SURFACE.lerp(spectrum.EV if kind==10 else spectrum.FX,0.12))
		if r.size.y>=22:
			if kind<10:
				var d=minf(28,r.size.y-4)
				arrow(mark.get_center(),kind,spectrum.NOTE if kind<8 else spectrum.REV,minf(17,d))
			else:
				center(mark,("FX" if kind==11 else "EV")+str(index-lane_base(kind)+1),11,spectrum.FX if kind==11 else spectrum.EV,true)
			hit(mark,"lane",kind,note_name(lane_name(kind)))
		hit(r,"plot")
		stroke(edge,r.end.y,w,r.end.y,Color(BORDER,0.44))
	spectrum.timeline_grid(top,ruler_h,left,w,plot.end.y,plot.size.y)
	spectrum.timeline_objects(row_height)
	scroll_mark(track_view,track_scroll,row_count()*row_height+bar_height)
	if overview_h:
		overview=scene_layout.item("overview",overview)
		dock.paint_slider(overview,"overview",time/duration)
	if track_bar.has_area(): draw_track_tools(edge,w)
	if shelf_h: draw_tray()
	if dragging.get("id")=="trayItem" and dragging.get("mode")=="drop": draw_drop()

func draw_track_tools(edge,w):
	if track_bar.size.y>=bar_height-0.1:
		track_bar=scene_layout.panel("trackTools",track_bar)
		edge=track_bar.position.x
		w=track_bar.end.x
	else:
		scene_layout.panel("",track_bar)
	draw_rect(track_bar,SURFACE)
	hit(track_bar,"trackTools")
	var strip_h=track_bar.size.y
	if strip_h<28: return
	var y=track_bar.position.y
	var can_add=doc.rows[1]<Core.MAX_ROWS
	dock.pill(Rect2(edge,y,78,strip_h),"addFX","+ FX" if can_add else "8 FX","down",false,null,"Добавить ряд эффектов",can_add)
	var last=w
	if landscape:
		last-=48
		dock.pill(Rect2(last,y,48,strip_h),"more","","more",false,null,"Инструменты")
	dock.pill(Rect2(last-88,y,88,strip_h),"rows","Дорожки")
	dock.pill(Rect2(edge+78,y,last-edge-166,strip_h),"catalog","Палитра","fx",dock.palette)

func scroll_mark(r,off,total):
	if total<=r.size.y+0.5: return
	var hh=maxf(12,r.size.y*r.size.y/total)
	box(Rect2(r.end.x-4,r.position.y+off*(r.size.y-hh)/(total-r.size.y),3,hh),Color(DIM,0.65),2)

func draw_tray():
	tray=scene_layout.panel("tray",tray)
	var origin=tray.position.x
	var y=tray.position.y
	var w=tray.end.x
	var compact_tray=tray.size.y<80
	draw_rect(tray,SURFACE)
	stroke(origin,y,w,y,BORDER)
	if not compact_tray:
		for i in 2:
			var active=tab_fx==(i==0)
			var r=scene_layout.item("fx" if i==0 else "events",Rect2(origin+8+i*96,y,96,48))
			center(r,"Эффекты" if i==0 else "События",14,accent if active else DIM,active)
			if active: box(Rect2(r.position.x+12,r.end.y-4,maxf(1,r.size.x-24),3),accent,2)
			hit(r,"fx" if i==0 else "events")
	else:
		spectrum.chip(Rect2(origin+4,y+6,56,44),"events" if tab_fx else "fx","FX" if tab_fx else "EV","",2)
	var menu_width=48 if compact_tray else 80
	dock.pill(Rect2(w-52,y+2,48,48),"more","","more",false,null,"Инструменты")
	dock.pill(Rect2(w-52-menu_width,y+2,menu_width,48),"drawer","" if compact_tray else "Меню","up",true,null,"Меню")
	var x=origin+(64.0 if compact_tray else 8.0)
	var end=w-104 if compact_tray else w-8
	y+=6 if compact_tray else tray.size.y-50
	var pool=Core.FX if tab_fx else spectrum.EVENTS
	var tint=spectrum.FX if tab_fx else spectrum.EV
	var width=0.0
	var lengths=[]
	for key in pool:
		var length=clampf(ceilf(font_bold.get_string_size(spectrum.short_name(key),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+46,94,204)
		lengths.append(length)
		width+=length+8
	tray_max=maxf(0,width-8-(end-x))
	tray_scroll=clampf(tray_scroll,0,tray_max)
	var clip=Rect2(x,y,end-x,44)
	var px=x-tray_scroll
	for i in pool.size():
		var key=pool[i]
		var full=Rect2(px,y,lengths[i],44)
		px+=lengths[i]+8
		var r=full.intersection(clip)
		if r.size.x<36: continue
		var selected=key==(fx_tool if tab_fx else event_tool)
		box(r,INSET.lerp(tint,0.14) if selected else INSET,12,Color(tint,0.62) if selected else Color.TRANSPARENT)
		symbol(Vector2(r.position.x+18,y+22),"fx" if tab_fx else "event",tint,18)
		if r.size.x>=80:
			label(Rect2(r.position.x+32,y,r.size.x-38,44),spectrum.short_name(key),13,TXT,selected)
		hit(r,"trayItem",key,spectrum.short_name(key))
	if tray_max>0:
		var thumb=maxf(28,clip.size.x*clip.size.x/width)
		box(Rect2(x+tray_scroll/tray_max*(clip.size.x-thumb),y+47,thumb,2),Color(DIM,0.47),1)

func draw_drop():
	var key=dragging.value
	var kind=track_index({"type":key})
	var col=spectrum.FX if kind==11 else spectrum.EV
	var row=drop_row(pointer,kind)
	var text="На дорожку FX" if kind==11 else "На дорожку EV"
	if row>=0:
		var t=doc.snap(at(pointer),false)
		var tr=row_region(lane_base(kind)+row,row_height)
		var x=clampf(plot.position.x+(t-offset)*zoom,plot.position.x,plot.end.x)
		draw_rect(tr,Color(col,0.13))
		stroke(x,tr.position.y,x,tr.end.y,col,2)
		draw_circle(Vector2(x,tr.get_center().y),5,col,true,-1,true)
		text=stamp(t)+"   ·   "+("FX " if kind==11 else "EV ")+str(row+1)
	var tip=Rect2(clampf(pointer.x-76,8,size.x-160),maxf(8,pointer.y-64),152,36)
	box(tip,RAISED,10,col)
	center(tip,text,13,TXT,true)

func press(p,ctrl=false,shift=false,middle=false):
	var dismissed=timeline_actions.close()
	super.press(p,ctrl,shift,middle)
	if dragging:
		match dragging.id:
			"dockSeek","heightBar": slider_move(p)
			"listScroll","eventJump","catalogPick": dragging.scroll=dock.scroll
		queue_redraw()
	if not editing_tracks() or not dragging: return
	if dismissed and dragging.id=="plot": dragging.dismiss_only=true
	elif not middle and not hand and can_show_actions() and dragging.id in ["object","marker","plot","ruler"]:
		dragging.hold_until=Time.get_ticks_msec()+timeline_actions.HOLD_MS
	if track_bar.has_point(p) and dragging.id in ["addFX","rows","catalog","more","trackTools"]:
		dragging.track_tool=true
		dragging.scroll=track_scroll
		return
	match dragging.id:
		"plot","pan","lane":
			dragging.scroll=track_scroll
		"trayItem":
			dragging.scroll=tray_scroll
			dragging.mode=""
			dragging.revealed=false

func _gui_input(e:InputEvent):
	if Engine.is_editor_hint(): return
	if e is InputEventMouseMotion and active_touch>=0 and dragging.has("hold_until"): return
	# A cancelled scrub or a second finger must not leave playback paused.
	var resume_playing=dragging.get("was_playing",false)
	var cancel=e is InputEventScreenTouch and (e.canceled or (e.pressed and not touch_points.is_empty()))
	super._gui_input(e)
	if cancel:
		if resume_playing and not playing: playback()
		queue_redraw()

func slider_move(p):
	var r=dragging.r
	var k=clampf((p.x-r.position.x-9)/maxf(1,r.size.x-18),0,1)
	if dragging.id=="heightBar": dock.row_scale=0.75+k*1.25
	else: seek_to(k*duration)
	queue_redraw()

func scrub(id,p):
	if id=="overview": slider_move(p)
	else: super.scrub(id,p)

func move_at(p,ctrl=false):
	if dragging and dragging.id in ["dockSeek","heightBar","listScroll","eventJump","catalogPick"]:
		pointer=p
		if p.distance_to(gesture_start)>6: drag_ready=true
		if dragging.has("scroll"):
			dock.scroll=clampf(dragging.scroll+gesture_start.y-p.y,0,dock.limit)
			queue_redraw()
		else: slider_move(p)
		return
	if editing_tracks() and dragging:
		var diff=p-gesture_start
		pointer=p
		if diff.length()>7: drag_ready=true
		if drag_ready:
			if dragging.get("track_tool",false):
				track_scroll=clampf(dragging.scroll-diff.y,0,scroll_limit())
				queue_redraw()
				return
			match dragging.id:
				"plot","pan","lane":
					track_scroll=clampf(dragging.scroll-diff.y,0,scroll_limit())
					if dragging.id!="lane": pan_to(before_drag-diff.x/zoom)
					queue_redraw()
					return
				"trayItem":
					if dragging.mode=="": dragging.mode="scroll" if absf(diff.x)>absf(diff.y) else "drop"
					if dragging.mode=="scroll" and p.y<tray.position.y-4:
						dragging.mode="drop"
						tray_scroll=dragging.scroll
					if dragging.mode=="scroll": tray_scroll=clampf(dragging.scroll-diff.x,0,tray_max)
					elif not dragging.revealed:
						var kind=track_index({"type":dragging.value})
						var first=lane_base(kind)
						var visible=false
						for i in doc.rows[kind-10]:
							if row_region(first+i,row_height).size.y>=row_height-1: visible=true
						if not visible: show_track(first)
						dragging.revealed=true
					queue_redraw()
					return
	super.move_at(p,ctrl)

func release_at(p,ctrl=false):
	if not drag_ready and p.distance_to(gesture_start)<=7:
		if check_track_hold(): return
		if dragging.get("dismiss_only",false):
			dragging={}
			return
	if dragging and not drag_ready and dragging.r.has_point(p) and dragging.r.size.y<=56 and dragging.id not in ["object","plot","lane","trayItem","ruler","overview","dockSeek"]:
		dock.feedback(dragging.r)
	if editing_tracks() and dragging:
		var g=dragging
		if g.get("track_tool",false) and (drag_ready or p.distance_to(gesture_start)>7):
			move_at(p,ctrl)
			dragging={}
			queue_redraw()
			return
		if g.id=="object" and g.get("grip","")=="" and (p-gesture_start).length()>7:
			var kind=track_index(g.value)
			if not plot.has_point(p) or (kind>=10 and drop_row(p,kind)<0):
				dragging={}
				queue_redraw()
				return
		if g.id in ["trayItem","more","fx","events"] or (g.id=="plot" and row_at(p)<0):
			move_at(p,ctrl)
			dragging={}
			if g.id=="trayItem":
				var kind=track_index({"type":g.value})
				if not drag_ready and g.r.has_point(p):
					pick(g.value)
					reveal_row=lane_base(kind)
				elif g.mode=="drop" and drop_row(p,kind)>=0:
					pick(g.value)
					place_on_row(g.value,p,ctrl)
			elif g.id!="plot":
				if p.y<gesture_start.y-28: more_menu()
				elif not drag_ready and g.r.has_point(p): action(g.id,g.value)
			queue_redraw()
			return
	super.release_at(p,ctrl)

func action(id:String,v=null):
	if timeline_actions: timeline_actions.close()
	match id:
		"preview":
			page="editor"
			dock.select_tab(0)
		"backPreview","closeDock": dock.close()
		"drawer":
			if dock.drawer: dock.close()
			else: dock.select_tab(dock.tab)
		"dockTab": dock.select_tab(v)
		"rail": dock.tools=not dock.tools
		"bar": dock.transport=not dock.transport
		"take": start_take()
		"bigNote","editBigNote":
			dock.drawer=false
			dock.palette=false
			var t=doc.chosen[0].time if id=="editBigNote" and doc.selected_big_note() else doc.snap(time)
			BigNote.new().open(self,t)
		"toEnd":
			pause()
			seek_to(duration)
		"selectAll":
			var objects=doc.all_items().filter(doc.accepts)
			if doc.chosen.size()==objects.size(): doc.chosen.clear()
			else: doc.chosen=objects
			hand=false
		"deleteMenu":
			sheet("Удаление")
			if doc.chosen: menu("Удалить выделенное · "+str(doc.chosen.size()),doc.remove,true,null,"trash")
			else: info("Сначала выберите объекты на таймлайне.")
			menu("Выделить все объекты",action.bind("selectAll"),false,null,"check")
			menu("Выделить область",action.bind("multi"),false,null,"multi")
		"catalog":
			if board.working:
				dock.close()
				more_menu()
			else: dock.toggle_palette()
		"filter":
			dock.glide("filter",dock.motion.filter,float(v),0.15)
			dock.filter=v
			dock.scroll=0
		"catalogPick":
			pick(v)
			tab_fx=v in Core.FX
			reveal_row=lane_base(11 if tab_fx else 10)
			tray_scroll=0
			dock.palette=false
			dock.drawer=false
			notify(note_name(v)+" · коснитесь дорожки "+("FX" if tab_fx else "EV"))
		"eventJump":
			dock.drawer=false
			jump_to_issue(v)
		"assembly","leaveUI","restoreUI":
			dock.drawer=false
			dock.palette=false
			super.action(id,v)
		"turn","builder","advanced","layout","layoutOpen","layoutSave","layers","props","position","variant","testUI","addNode","editNode","uiUndo","uiRedo":
			return
		"addFX":
			if doc.add_row(1):
				if not tab_fx: tray_scroll=0
				tab_fx=true
				reveal_row=row_count()-1
			else: notify("Уже 8 дорожек FX")
		"fx","events":
			tray_scroll=0.0
			reveal_row=lane_base(11 if id=="fx" else 10)
			super.action(id,v)
		"copySelection": doc.copy_selection()
		"pasteSelection": work.run("paste")
		"helpMobile": guide()
		_: super.action(id,v)
	queue_redraw()

func more_menu():
	if modules.active=="studio.phase":
		phase_tools()
		return
	sheet("Инструменты",Callable(),"","mobileMenu")
	var pages=md.pages(["Карта","Правка","Ритм","Вид"])
	var selected=not doc.chosen.is_empty()
	var project=pages[0]
	tool(project,"commands","Команды и поиск","grid",true)
	tool(project,"quickPanel","Быстрые команды","stack",true)
	md.section("Проект",project)
	tool(project,"files","Файлы и черновики","folder",true)
	tool(project,"project","Параметры карты","inspect",true)
	tool(project,"assembly","Собрать карту из частей","stack",true)
	md.section("Проверка и экспорт",project)
	tool(project,"preview","Игровое превью","play",true)
	tool(project,"report","Проверить карту","check",true)
	tool(project,"export","Экспортировать .swmap","export",true)
	md.section("Расширения",project)
	tool(project,"modules","Модули","modules",true)

	var edit=pages[1]
	tool(edit,"bigNote","Большая нота","music",true)
	if doc.selected_big_note(): tool(edit,"editBigNote","Изменить стрелки","pen",true)
	tool(edit,"patterns","Паттерны","stack",true)
	tool(edit,"clone","Тянуть копию","duplicate",false,work.ops.clone_mode)
	tool(edit,"commands","Все команды","grid",true)
	md.section("История",edit)
	tool(edit,"undo","Отменить действие","undo").disabled=doc.history.is_empty()
	tool(edit,"redo","Повторить действие","redo").disabled=doc.future.is_empty()
	tool(edit,"history","История действий","undo",true)
	md.section("Выделено объектов · "+str(doc.chosen.size()),edit)
	tool(edit,"multi","Выделение рамкой","multi",false,multi)
	tool(edit,"selectAll","Снять выделение" if selected and doc.chosen.size()==doc.data.notes.size()+doc.data.events.size() else "Выбрать всё","check")
	tool(edit,"inspect","Свойства выделения","pen",true).disabled=not selected
	tool(edit,"copySelection","Копировать","copy").disabled=not selected
	tool(edit,"pasteSelection","Вставить на курсоре","paste").disabled=not doc.clipboard
	tool(edit,"duplicate","Дублировать","duplicate").disabled=not selected
	tool(edit,"remove","Удалить выделение","trash").disabled=not selected

	tool(edit,"pastePreview","Предпросмотр вставки","paste",true).disabled=not doc.clipboard
	tool(edit,"similar","Выбрать похожие","multi")
	tool(edit,"stretch","Растянуть выделение","zoom",true)
	tool(edit,"soft","Мягкая квантизация","grid",true)
	var beat=pages[2]
	tool(beat,"loop","Повтор A–B","play",true)
	tool(beat,"recordKeys","Запись направлений","music",true)
	tool(beat,"graph","График сложности","wave",true)
	md.section("Музыка и темп",beat)
	tool(beat,"audio","Загрузить музыку","music",true)
	tool(beat,"tempo","Карта темпа","wave",true)
	tool(beat,"addBpm","Смена BPM на курсоре","plus",true)
	tool(beat,"rhythm","Запись и анализ ударов","roll",true)
	md.section("Сетка и ноты",beat)
	tool(beat,"sync","Сдвинуть начало сетки","start",true)
	tool(beat,"grid","Привязка к сетке · "+("вкл" if doc.snapping else "выкл"),"grid",false,doc.snapping)
	tool(beat,"division","Шаг сетки · 1/"+str(doc.division),"grid")
	tool(beat,"generate","Генератор нот","fx",true)

	var view=pages[3]
	tool(view,"focusMode","Режим фокуса","screen")
	tool(view,"marks","Закладки","stack",true)
	tool(view,"locks","Блокировки","hand",true)
	tool(view,"bindKeys","Горячие клавиши","grid",true)
	md.section("Таймлайн",view)
	tool(view,"rows","Ряды событий и эффектов","stack",true)
	tool(view,"palette","Палитра объектов","event",true)
	tool(view,"hand","Панорама","hand",false,hand)
	tool(view,"zin","Приблизить","zoom")
	tool(view,"zout","Отдалить","minus")
	tool(view,"fitAll","Показать всю карту","screen")
	tool(view,"rate","Скорость · "+str(rate).trim_suffix(".0")+"×","play")
	md.section("Приложение",view)
	tool(view,"settings","Темы и настройки","settings",true)
	tool(view,"helpMobile","Жесты и управление","inspect",true)

func tool(parent,id,title,icon,opens=false,active=false):
	var b=menu(title,action.bind(id),active,parent,icon,opens)
	b.name="Mobile_"+id
	return b

func phase_tools():
	sheet("PHASE",Callable(),"","phaseTools")
	menu("Превью",action.bind("preview"),false,null,"screen",true)
	if doc.chosen:
		menu("Изменить выделенное",inspect_form,true,null,"pen",true)
		var row=stack(form_stack,true)
		menu("Дубликат",duplicate_selected,false,row)
		menu("Удалить",doc.remove,false,row)
	for key in ["fxbrush","eventbrush"]:
		var cfg=modules.registry["studio.phase"].get("settings",{}).get(key,{})
		if cfg.get("type")=="enum":
			menu("Эффекты" if key=="fxbrush" else "События",phase_palette.bind(key),false,null,"fx" if key=="fxbrush" else "event",true)
	menu("Карта темпа",tempo_form,false,null,"wave",true)
	menu("Параметры PHASE",modules.config.bind("studio.phase"),false,null,"settings",true)

func phase_palette(key):
	var id="studio.phase"
	if modules.active!=id: return
	var cfg=modules.registry[id].settings[key]
	sheet("Эффекты" if key=="fxbrush" else "События")
	for k in cfg.options:
		if k in Core.FX or k in Core.EVENTS:
			menu(note_name(k),phase_brush.bind(key,k),modules.options[id].get(key,cfg.default)==k,null,"fx" if key=="fxbrush" else "event")

func phase_brush(key,k):
	var id="studio.phase"
	if modules.active!=id or not modules.check_value(modules.registry[id].settings[key],k): return
	modules.options[id][key]=k
	modules.generation+=1
	modules.save()
	notify("Кисть · "+note_name(k))

func jump_to_issue(obj):
	super.jump_to_issue(obj)
	reveal_row=track_row(obj)

func guide():
	sheet("Жесты")
	for pair in [
		["Сетка","Коснитесь пустой клетки, чтобы поставить стрелку. Сдвигайте таймлайн по горизонтали и вертикали. Под нотами идут EV и FX. Два пальца меняют масштаб."],
		["Эффекты и события","Листайте ленту вбок. Потяните эффект вверх на FX, событие на EV. Кнопка со стрелкой вниз добавляет ряд FX."],
		["Правка","Тяните за середину для переноса, за край для изменения длины. Дважды коснитесь объекта, чтобы открыть свойства."],
		["Превью","Откройте «Меню» и выберите «Превью». В горизонтальном режиме меню открывается стрелкой справа. При повороте остаётся монтаж."]]:
		info(pair[0],accent)
		info(pair[1])
