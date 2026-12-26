@tool
extends RefCounted
## Mobile workspace. All coordinates use the host's logical pixels, including hit areas.
const TABS=["Превью","События","Уровень","Справка"]
var h
var tools=true
var transport=true
var drawer=false
var palette=false
var tab=1
var filter=0
var scroll=0.0
var limit=0.0
var row_scale=1.0
var rail=0.0
var floor_y=0.0
var top=0.0
var list_area=Rect2()
var last_query=""
var motion={"drawer":1.0,"palette":1.0,"tab":1.0,"filter":0.0,"press":0.0}
var transitions={}
var last_press=Rect2()
var surface=StyleBoxFlat.new()

func _init(host):
	h=host
	surface.bg_color=h.SURFACE
	surface.set_corner_radius_all(20)
	surface.corner_detail=8
	surface.set_border_width_all(1)
	surface.border_color=h.BORDER
	surface.shadow_color=Color(0.0,0.05,0.04,0.45)
	surface.shadow_size=13
	surface.shadow_offset=Vector2(0,3)

func reset_motion():
	for tween in transitions.values():
		if tween.is_valid(): tween.kill()
	transitions.clear()
	motion={"drawer":1.0,"palette":1.0,"tab":float(tab),"filter":float(filter),"press":0.0}

func _frame(value,key):
	motion[key]=value
	h.queue_redraw()

func glide(key,from,to,seconds):
	if transitions.has(key) and transitions[key].is_valid(): transitions[key].kill()
	if h.prefs.get("reduce_motion",false) or is_equal_approx(from,to):
		_frame(to,key)
		return
	_frame(from,key)
	var tween=h.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	transitions[key]=tween
	tween.tween_method(_frame.bind(key),float(from),float(to),seconds)

func feedback(r):
	last_press=r
	glide("press",1.0,0.0,0.17)

func segments(r,id,labels,key):
	r=h.scene_layout.item(id,r)
	var current=motion[key]
	var cell=r.size.x/labels.size()
	h.box(r,h.INSET,22,h.BORDER)
	var thumb=Rect2(r.position.x+current*cell,r.position.y,cell,r.size.y).grow(-3)
	h.box(thumb,h.accent,20)
	for i in labels.size():
		var part=Rect2(r.position.x+i*cell,r.position.y,cell,r.size.y)
		var selected=absf(i-current)<0.48
		if h.dragging.get("id")==id and h.dragging.get("value")==i:
			h.box(part.grow(-3),Color(h.TXT,0.10),20)
		h.center(part,labels[i],12 if cell<95 else 13,h.INSET if selected else h.TXT,selected)
		h.hit(part,id,i,labels[i])

func close():
	if palette:
		palette=false
		h.get_viewport().gui_release_focus()
	elif drawer: drawer=false
	else: return false
	h.queue_redraw()
	return true

func select_tab(index):
	var opening=not drawer
	tab=index
	drawer=true
	palette=false
	if opening: glide("drawer",0.0,1.0,0.21)
	glide("tab",float(tab) if opening else motion.tab,float(tab),0.16)
	scroll=0
	h.queue_redraw()

func toggle_palette():
	palette=not palette
	if palette: glide("palette",0.0,1.0,0.17)
	if palette and (not h.landscape or h.size.x-rail<630): drawer=false
	scroll=0

func chevron(mid,dir,col):
	var v=dir*4.0
	var n=v.orthogonal()*1.7
	h.draw_polyline(PackedVector2Array([mid-v+n,mid+v,mid-v-n]),col,2.3,true)

func frame(id,r):
	if h.scene_layout.section in ["header","transport","tools"]:
		r=h.scene_layout.project(r)
	return h.scene_layout.item(id,r)

func pill(r,id,title="",icon="",active=false,value=null,tip="",enabled=true):
	var flat=not h.landscape and h.scene_layout.section=="tools"
	if id!="catalogPick":
		r=frame(id,r)
		if h.scene_layout.moved(id):
			h.scene_layout.floating.append(paint_pill.bind(r,id,title,icon,active,value,tip,enabled,flat))
			return
	paint_pill(r,id,title,icon,active,value,tip,enabled,flat)

func paint_pill(r,id,title,icon,active,value,tip,enabled,flat):
	var on=h.dragging.get("id")==id and h.dragging.get("value")==value and r.has_point(h.pointer)
	var selected=active and id in ["pen","hand","catalog","catalogPick"] or (id=="grid" and h.doc.snapping)
	var bg=h.md.tint if selected else (h.accent if active else (h.BORDER if on else h.RAISED))
	if on and active: bg=bg.darkened(0.16)
	var fg=h.accent if selected else (h.INSET if active else (h.TXT if enabled else Color(h.DIM,0.45)))
	var frame=Rect2(r.position+Vector2(2,3),r.size-Vector2(4,6))
	var press=1.0 if on else (motion.press if last_press==r else 0.0)
	frame=frame.grow(-1.5*press)
	var radius=roundi(lerpf(9.0 if selected or active and id!="play" else 20.0,5.0,press))
	var edge=Color(h.accent,0.35) if selected else Color.TRANSPARENT
	if press>0.0 and not active: bg=bg.lerp(h.accent,0.13*press)
	if flat:
		if active or on or press>0.0: h.box(frame.grow(-2),bg,radius,edge)
		if id=="deleteMenu": fg=Color("ffb4ab")
	else:
		h.box(frame,bg,mini(radius,int(frame.size.y/2)),edge)
	var mid=r.get_center()
	var label_r=r
	if flat and id=="take" and not icon: fg=Color("ff85b5")
	if icon and title:
		var font=h.font_bold if active else h.font_normal
		var label_w=minf(r.size.x-28,ceilf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,12 if r.size.x<82 else 13).x)+2)
		mid.x=r.get_center().x-label_w*0.5-3
		label_r=Rect2(mid.x+12,r.position.y,label_w,r.size.y)
	if icon=="rec": h.draw_circle(mid,3.5,Color("ff85b5"),true,-1,true)
	elif icon=="end":
		h.draw_set_transform(mid,PI)
		h.symbol(Vector2.ZERO,"start",fg,19)
		h.draw_set_transform(Vector2.ZERO)
	elif icon in ["up","down","left","right"]:
		chevron(mid,{"up":Vector2.UP,"down":Vector2.DOWN,"left":Vector2.LEFT,"right":Vector2.RIGHT}[icon],fg)
	elif icon: h.symbol(mid,icon,fg,17 if title else 20)
	if title: h.center(label_r,title,12 if r.size.x<82 else 13,fg,active)
	if id=="grid" and h.doc.snapping: h.draw_circle(Vector2(r.get_center().x,r.end.y-10),2,h.accent)
	if enabled: h.hit(r,id,value,tip if tip else title)

func slider(r,id,value):
	r=frame(id,r)
	if h.scene_layout.moved(id):
		h.scene_layout.floating.append(paint_slider.bind(r,id,value))
	else: paint_slider(r,id,value)

func paint_slider(r,id,value):
	var mid=r.get_center().y
	var x=r.position.x+9
	var width=maxf(1,r.size.x-18)
	var pos=width*clampf(value,0,1)
	h.box(Rect2(x,mid-3,width,6),h.BORDER,3,Color(h.DIM,0.45))
	h.box(Rect2(x,mid-3,pos,6),h.accent,3)
	h.draw_circle(Vector2(x+pos,mid),7,h.accent,true,-1,true)
	h.hit(r,id)

func playback_keys(x,y,step):
	var rate_w=step+6 if h.landscape else step
	var sync_w=step+8 if h.landscape else step
	pill(Rect2(x,y,step,48),"start","","start",false,null,"В начало")
	pill(Rect2(x+step,y,step,48),"play","","pause" if h.playing else "play",true,null,"Пауза" if h.playing else "Пуск")
	pill(Rect2(x+2*step,y,step,48),"toEnd","","end",false,null,"В конец")
	pill(Rect2(x+3*step,y,rate_w,48),"rate",str(h.rate).trim_suffix(".0")+"×")
	pill(Rect2(x+3*step+rate_w,y,sync_w,48),"sync","Синк")
	return x+3*step+rate_w+sync_w

func edit_keys(x,y,width,side):
	# Portrait has a single row. The landscape rail keeps its five rows.
	var ht=mini(46,floori((floor_y-47)/5.0)) if side else 48
	var cell=width/(2.0 if side else 8.0)
	var pen_w=width if side else cell
	pill(Rect2(x,y,pen_w,ht),"pen","Правка" if pen_w>=86 else "","pen",not h.hand and not h.multi,null,"Правка")
	var next=x+pen_w
	if side:
		y+=ht
		next=x
	pill(Rect2(next,y,cell,ht),"hand","","hand",h.hand,null,"Панорама")
	pill(Rect2(next+cell,y,cell,ht),"take","REC","rec" if cell>=55 else "",false,null,"Записать ноты")
	if side: y+=ht
	else: next+=2*cell
	pill(Rect2(next,y,cell,ht),"undo","","undo",false,null,"Отменить",not h.doc.history.is_empty())
	pill(Rect2(next+cell,y,cell,ht),"redo","","redo",false,null,"Повторить",not h.doc.future.is_empty())
	if side: y+=ht
	else: next+=2*cell
	pill(Rect2(next,y,cell,ht),"selectAll","Все","",false,null,"Выбрать всё")
	pill(Rect2(next+cell,y,cell,ht),"deleteMenu","","trash",false,null,"Удаление")
	if side:
		y+=ht
		next=x
	else: next+=2*cell
	pill(Rect2(next,y,width if side else cell,ht),"generate","Авто","fx" if side or cell>=72 else "",false,null,"Генератор нот")

func portrait_transport(x,y,width):
	var show_bpm=width>=480
	var cell=width/(8.0 if show_bpm else 7.0)
	h.scene_layout.panel("transport",Rect2(x,y,width,48))
	playback_keys(x,y,cell)
	if show_bpm:
		pill(Rect2(x+5*cell,y,cell,48),"tempo",str(h.doc.segment(h.time).bpm).trim_suffix(".0")+" BPM")
	pill(Rect2(x+width-2*cell,y,cell,48),"grid","Сетка" if cell>=52 else "","" if cell>=52 else "grid",false,null,"Привязка")
	pill(Rect2(x+width-cell,y,cell,48),"division","1/"+str(h.doc.division))

func portrait(w,height):
	rail=0
	floor_y=height-6
	var x=8 if w>=376 else 4
	var usable=w-2*x
	# Title and time share a column. The zoom slider stays available while
	# editing without consuming a dedicated row above the waveform.
	h.scene_layout.panel("header",Rect2(x,6,usable,48))
	var files_w=102 if w>=460 else 48
	var files_x=w-x-files_w
	var zoom_w=minf(216,floorf(usable*0.30))
	var zoom_x=files_x-8-zoom_w
	var title_w=zoom_x-24-(x+56)
	pill(Rect2(x,6,48,48),"settings","","settings",false,null,"Настройки")
	h.label(frame("title",Rect2(x+56,8,title_w,21)),h.doc.data.get("title","Карта"),14,h.TXT,true)
	h.spectrum.draw_text(frame("clock",Rect2(x+56,29,title_w,20)),h.stamp(h.time),13,h.accent,true,false,h.spectrum.mono_bold)
	h.symbol(frame("zoomLabel",Rect2(zoom_x-22,6,22,48)).get_center(),"zoom",h.DIM,18)
	slider(Rect2(zoom_x,6,zoom_w,48),"zoomBar",(h.zoom-22)/478.0)
	pill(Rect2(files_x,6,files_w,48),"files","Файлы" if files_w>48 else "","folder",true,null,"Файлы")
	h.box(Rect2(0,56,w,height-56),h.SURFACE,18,h.BORDER)
	portrait_transport(x,60,usable)
	var tools_box=h.scene_layout.panel("tools",Rect2(x,108,usable,48))
	h.box(tools_box,h.INSET,16)
	edit_keys(x,108,usable,false)
	return 162

func wide(w,height):
	rail=clampf(floorf(w*0.15),108,142) if tools else 0
	floor_y=height-(56 if transport else 0)
	if tools:
		h.box(h.scene_layout.panel("tools",Rect2(0,0,rail,floor_y)),h.SURFACE,0,h.BORDER)
		pill(Rect2(5,3,rail-10,44),"rail","","left",false,null,"Свернуть инструменты")
		edit_keys(5,47,rail-10,true)
	if transport:
		h.box(h.scene_layout.panel("transport",Rect2(0,floor_y,w,56)),h.SURFACE,16,h.BORDER)
		var y=floor_y+4
		pill(Rect2(6,y,48,48),"settings","","settings",false,null,"Настройки")
		pill(Rect2(54,y,48,48),"files","","folder",true,null,"Файлы")
		pill(Rect2(102,y,48,48),"catalog","","down" if palette else "up",palette,null,"Эффекты и события")
		var clock_x=playback_keys(clampf(w*0.24,151,280),y,48)
		h.spectrum.draw_text(frame("clock",Rect2(clock_x,y,94,48)),h.stamp(h.time),14,h.TXT,true,true,h.spectrum.mono_bold)
		var end=clock_x+94
		var remaining=w-52-end
		if remaining>=57:
			pill(Rect2(end,y,57,48),"division","1/"+str(h.doc.division))
			end+=57
			remaining-=57
		if remaining>=90:
			var axes=2 if remaining>=180 else 1
			var length=minf(164,remaining/axes)
			for i in axes:
				h.center(frame("axis"+str(i),Rect2(end,y,18,48)),"X" if i==0 else "Y",12,h.DIM)
				slider(Rect2(end+18,y,length-18,48),"zoomBar" if i==0 else "heightBar",(h.zoom-22)/478.0 if i==0 else (row_scale-0.75)/1.25)
				end+=length
		pill(Rect2(w-51,y,48,48),"bar","","down",false,null,"Скрыть транспорт")
	return 0

func header():
	var view_size=h.canvas_size()
	var w=view_size.x
	top=wide(w,view_size.y) if h.landscape else portrait(w,view_size.y)
	if h.module_name:
		h.draw_rect(Rect2(rail,top,w-rail,42),Color("332332"))
		h.label(Rect2(rail+10,top,w-rail-124,42),"Core · "+h.module_name,13,h.PINK,true)
		pill(Rect2(w-112,top,110,42),"revoke","Отозвать","x")
		top+=42
	return top

func overlays():
	h.scene_layout.panel("",Rect2())
	var view_size=h.canvas_size()
	var w=view_size.x
	var landscape=h.landscape
	var x=rail
	if landscape and not tools:
		pill(Rect2(0,top+4,46,48),"rail","","right",true,null,"Инструменты")
		x=46
	if landscape and not transport:
		pill(Rect2(w-60,view_size.y-46,56,46),"bar","","up",true,null,"Показать транспорт")
	var right=w
	var y=top if landscape else maxf(66,view_size.y*0.38)
	if h.module_name: y=maxf(y,top)
	var bottom=floor_y if landscape else view_size.y-4
	if drawer:
		var width=clampf(w*0.42,310,490) if landscape else w-12
		right=w-width-(0 if landscape else 6)
		var shift=Vector2.RIGHT if landscape else Vector2.DOWN
		var origin=Vector2(right,y)+shift*roundf(22*(1.0-motion.drawer))
		menu_panel(Rect2(origin,Vector2(width,bottom-y)))
		h.scene_layout.flush()
		h.scene_layout.panel("",Rect2())
	if landscape and (not palette or drawer):
		var handle=h.scene_layout.panel("handle",Rect2(right-44,minf((y+bottom)*0.5,h.plot.end.y-27)-27,44,54))
		pill(handle,"drawer","","right" if drawer else "left",true,null,"Меню")
	if palette:
		var gap=8 if landscape else 6
		var width=minf(490,right-x-2*gap-(42 if drawer else 0))
		var panel_top=y if landscape or h.module_name else 66.0
		catalog_panel(Rect2(x+gap,panel_top+3+roundf(14*(1.0-motion.palette)),width,bottom-panel_top-8))

func menu_panel(r):
	r=h.scene_layout.panel("menu",r)
	h.draw_style_box(surface,r)
	h.hit(r,"dock")
	var x=r.position.x+6
	var y=r.position.y+6
	var width=r.size.x-12
	segments(Rect2(x,y+1,width-46,44),"dockTab",TABS,"tab")
	pill(Rect2(x+width-44,y,44,46),"closeDock","","x",false,null,"Закрыть меню")
	y+=52
	var body=Rect2(x,y,width,r.end.y-y-6)
	match tab:
		0:
			var height=minf(body.size.y-54,width*16.0/9.0)
			var mid=body.get_center()
			var pw=height*9.0/16.0
			h.preview_rect=h.scene_layout.item("game",Rect2(mid.x-pw*0.5,mid.y-height*0.5-26,pw,height))
			h.box(h.preview_rect.grow(2),h.INSET,4,h.BORDER)
			if Engine.is_editor_hint():
				h.center(h.preview_rect,"F5",14,h.DIM,true)
			h.hit(h.preview_rect,"play",null,"Пуск / пауза")
			pill(Rect2(x,body.end.y-48,48,48),"start","","start",false,null,"В начало")
			pill(Rect2(x+48,body.end.y-48,48,48),"play","","pause" if h.playing else "play",true,null,"Пуск / пауза")
			slider(Rect2(x+100,body.end.y-48,width-100,48),"dockSeek",h.time/h.duration)
		1:
			pill(Rect2(x,y,width*0.54,48),"catalog","Палитра","fx",true)
			pill(Rect2(x+width*0.54,y,width*0.46,48),"rows","Дорожки","stack")
			if not palette: event_list(Rect2(x,y+54,width,body.size.y-54))
			else: h.center(Rect2(x,y+54,width,body.size.y-54),"Выберите эффект или событие",13,h.DIM)
		2,3:
			var items=[
				["project","Карта","inspect"],["audio","Музыка","music"],["tempo","Темп","wave"],
				["rhythm","Ритм","roll"],["assembly","Сборка","stack"],["export","Экспорт","export"]
			] if tab==2 else [
				["helpMobile","Жесты","hand"],["report","Проверка","check"],["modules","Модули","modules"],
				["settings","Настройки","settings"],["more","Инструменты","more"],["files","Файлы","folder"]
			]
			var step=clampf(body.size.y/3,42,56)
			for i in items.size():
				pill(Rect2(x+i%2*width/2,y+floori(i/2.0)*step,width/2,step),items[i][0],items[i][1],items[i][2] if width>=266 else "")

func event_list(r):
	list_area=r
	h.hit(r,"listScroll")
	var events=h.doc.data.events
	limit=maxf(0,events.size()*48-r.size.y)
	scroll=clampf(scroll,0,limit)
	if not events:
		h.center(r,"На карте пока нет событий",13,h.DIM)
	for i in range(floori(scroll/48),mini(events.size(),ceili((scroll+r.size.y)/48))):
		var row=Rect2(r.position.x,r.position.y+48*i-scroll,r.size.x-6,48).intersection(r)
		if row.size.y<28: continue
		var obj=events[i]
		var color=h.spectrum.FX if obj.type in h.Core.FX else h.accent
		h.box(row.grow(-2),h.INSET,10)
		h.label(Rect2(row.position.x+12,row.position.y,90,row.size.y),h.stamp(obj.time),12,color,true)
		h.label(Rect2(row.position.x+105,row.position.y,row.size.x-114,row.size.y),h.note_name(obj.type),13,h.TXT)
		h.hit(row,"eventJump",obj)
	h.scroll_mark(r,scroll,events.size()*48)

func catalog_panel(r):
	r=h.scene_layout.panel("catalog",r)
	h.draw_style_box(surface,r)
	h.hit(r,"dock")
	var x=r.position.x+8
	var w=r.size.x-16
	var y=r.position.y+6
	h.spectrum.nodes.visible=true
	for id in h.spectrum.fields:
		if id!="search": h.spectrum.fields[id].visible=false
	h.spectrum.field("search",frame("search",Rect2(x,y+2,w-49,42)),h.spectrum.query,"",null,"Поиск эффектов и событий")
	pill(Rect2(x+w-45,y,45,46),"closeDock","","x",false,null,"Закрыть палитру")
	y+=48
	segments(Rect2(x,y,w,44),"filter",["Все","Эффекты","Ивенты"],"filter")
	y+=50
	list_area=Rect2(x,y,w,r.end.y-y-6)
	h.hit(list_area,"listScroll")
	var query=h.spectrum.query.strip_edges().to_lower()
	if query!=last_query:
		scroll=0
		last_query=query
	var items=[]
	var dy=0
	for i in 2:
		if filter!=0 and filter!=i+1: continue
		var pool=h.Core.FX if i==0 else h.spectrum.EVENTS
		var dx=0.0
		var first=true
		for key in pool:
			var title=h.spectrum.short_name(key)
			if query and not (title+" "+key).to_lower().contains(query): continue
			if first and filter==0:
				items.append([Rect2(x,y+dy,w-5,34),null,i])
				dy+=34
				first=false
			var length=minf(w-4,ceilf(h.font_normal.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x)+29)
			if dx+length>w-4:
				dy+=48
				dx=0
			items.append([Rect2(x+dx,y+dy,length,48),key,title])
			dx+=length
		if dx>0: dy+=48
	limit=maxf(0,dy-list_area.size.y)
	scroll=clampf(scroll,0,limit)
	if not items: h.center(list_area,"Ничего не найдено",13,h.DIM)
	for item in items:
		var cell=item[0]
		cell.position.y-=scroll
		cell=cell.intersection(list_area)
		if cell.size.y<28: continue
		if item[1]==null:
			var fx=item[2]==0
			var tint=h.spectrum.FX if fx else h.accent
			var cy=cell.get_center().y
			h.symbol(Vector2(x+13,cy),"fx" if fx else "event",tint,16)
			h.label(Rect2(x+29,cell.position.y,82,cell.size.y),"ЭФФЕКТЫ" if fx else "СОБЫТИЯ",11,tint,true)
			h.stroke(x+104,cy,cell.end.x-3,cy,h.BORDER)
			continue
		pill(cell,"catalogPick",item[2],"",h.brush==item[1],item[1])
	h.scroll_mark(list_area,scroll,dy)
