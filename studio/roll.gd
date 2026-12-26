extends "res://studio/skin.gd"
const Core=preload("res://studio/core.gd")
const Files=preload("res://studio/files.gd")
const Assembly=preload("res://studio/assembly.gd")
const DIR_COL=[Color("68dfc0"),Color("7ad7ec"),Color("83b6ff"),Color("a991fc"),Color("e88ae1"),Color("ff94ae"),Color("ffb57e"),Color("e8d779"),Color("ffa370"),Color("ffcb89")]
const TITLE={"FLASH":"Вспышка","SHAKE":"Тряска","TEXT":"Текст","BLACKOUT":"Затемнение","NOTE_SPEED":"Скорость нот","BG_COLOR":"Цвет фона","HUD_HIDE":"Скрыть HUD","HUD_SHOW":"Показать HUD","DISCO":"Диско","NOTES_FLOW_LEFT":"Поток влево","NOTES_FLOW_RIGHT":"Поток вправо","REVERSE":"Реверс","REVERSE_BACK":"Возврат","UP_LEFT":"Вверх влево","UP":"Вверх","UP_RIGHT":"Вверх вправо","LEFT":"Влево","RIGHT":"Вправо","DOWN_LEFT":"Вниз влево","DOWN":"Вниз","DOWN_RIGHT":"Вниз вправо"}
var doc=Core.new()
var files=Files.new()
var assembly=Assembly.new()
var time:=0.0
var duration:=24.0
var classic_ink=false
var zoom:=110.0
var offset:=0.0
var vertical:=false
var hand:=false
var multi:=false
var brush:="UP"
var event_tool:="FLASH"
var fx_tool:="FX_WAVE"
var wave:=PackedFloat32Array()
var plot:=Rect2()
var ruler:=Rect2()
var overview:=Rect2()
var dragging:={}
var gesture_start:=Vector2.ZERO
var pointer:=Vector2.ZERO
var drag_delta:=0.0
var last_tap:=""
var tap_ms:=0
var preview_large:=false
var notice_text:=""
var notice_until:=0

func note_name(k:String) -> String:
	return TITLE.get(k,k.trim_prefix("FX_").replace("_"," ").capitalize())

func timeline_arrow(obj,mid:Vector2,i:int,ink:Color,d:float,r:Rect2):
	var count=doc.arrow_count_at(obj.time,obj.type)
	if count==1:
		arrow(mid,i,ink,d)
		return
	# Share one tile for swipes that would otherwise cover each other.
	var w=r.size.x
	var digits=str(count) if count<=9 else "+"
	if w<17:
		center(r,digits,clampi(roundi(w*0.82),8,13),ink,true)
		return
	arrow(r.get_center()-Vector2(w*0.20,0),i,ink,w*0.49)
	center(Rect2(r.position.x+w*0.51,r.position.y,w*0.47,r.size.y),digits,clampi(roundi(w*0.56),10,16),ink,true)

func stamp(t:float,ms=true) -> String:
	var n=roundi(t*1000)
	return "%02d:%02d"%[n/60000,(n/1000)%60]+(".%03d"%(n%1000) if ms else "")

func notify(s:String):
	notice_text=s
	notice_until=Time.get_ticks_msec()+3100
	queue_redraw()

func axis(v:Vector2) -> float:
	return v.y if vertical else v.x

func cross(v:Vector2) -> float:
	return v.x if vertical else v.y

func span() -> float:
	return axis(plot.size)/zoom

func at(p:Vector2) -> float:
	return clampf(offset+axis(p-plot.position)/zoom,0.0,duration)

func xy(t:float,l:float) -> Vector2:
	return plot.position+(Vector2(l,t) if vertical else Vector2(t,l))

func band(t:float,l:float,w:float,h:float) -> Rect2:
	return Rect2(xy(t,l),Vector2(h,w) if vertical else Vector2(w,h))

func pan_to(t):
	offset=clampf(t,0,maxf(0,duration-span()*0.8))
	queue_redraw()

func magnify(factor:float,pivot:float):
	var old=(pivot-offset)*zoom
	zoom=clampf(zoom*factor,minf(zoom,22) if classic_ink else 22,500 if classic_ink else 820)
	pan_to(pivot-old/zoom)

func track_index(obj) -> int:
	var i=Core.DIRECTIONS.find(obj.type)
	return i if i>=0 else (11 if obj.type in Core.FX else 10)

func row_count():
	return 10+doc.rows[0]+doc.rows[1]
func lane_base(kind):
	return 10+doc.rows[0] if kind==11 else kind
func row_kind(index):
	return index if index<10 else (10 if index<10+doc.rows[0] else 11)
func row_at(point):
	return clampi(floori(row_count()*cross(point-plot.position)/maxf(1.0,cross(plot.size))),0,row_count()-1)
func row_region(index,lane):
	return Rect2(plot.position.x,plot.position.y+index*lane,plot.size.x,lane)
func drop_row(point,kind):
	var index=row_at(point)
	return index-lane_base(kind) if kind>=10 and row_kind(index)==kind and plot.has_point(point) else -1
func track_row(obj):
	var kind=track_index(obj)
	if kind<10: return kind
	if dragging.get("id")=="object" and dragging.get("grip","")=="" and doc.chosen.size()==1 and is_same(obj,dragging.value) and dragging.get("row",-1)>=0:
		return lane_base(kind)+dragging.row
	return lane_base(kind)+mini(Core.row_of(obj),doc.rows[kind-10]-1)

func lane_name(i):
	if i<10: return Core.DIRECTIONS[i]
	return fx_tool if i==11 else event_tool

func lane_color(i):
	if classic_ink:
		if i<8: return Color("88deff") if accent==ACCENTS[0] else accent
		if i<10: return Color("fbc06d")
		return Color("62e9cf") if i==10 else Color("baaaff")
	if i<10: return DIR_COL[i]
	return GOLD if i==10 else MINT

func draw_wave(r:Rect2):
	overview=r
	box(r,INSET,7)
	var base=r.get_center().y
	var played=time/duration*r.size.x
	if wave.size()>0:
		for i in range(0,int(r.size.x),3):
			var sample=wave[mini(wave.size()-1,int(i*wave.size()/r.size.x))]
			var h=clampf(sample*1.25,0.04,1.0)*(r.size.y-10)*0.5
			stroke(r.position.x+i,base-h,r.position.x+i,base+h,accent if i<=played else Color("356481"),1.8)
	else:
		stroke(r.position.x,base,r.end.x,base,BORDER)
	var a=r.size.x*offset/duration
	var b=minf(r.size.x-a,r.size.x*span()/duration)
	if b>0: box(Rect2(r.position.x+a,r.position.y,b,r.size.y),fade(accent,0.09),6,fade(accent,0.54))
	stroke(r.position.x+played,r.position.y+1,r.position.x+played,r.end.y-1,TXT,2)
	hit(r,"overview",null,"Перемотка")

func draw_roll(frame:Rect2):
	box(frame,Color("0c1930") if classic_ink else SURFACE,10,Color("233c58") if classic_ink else BORDER)
	var x=frame.position.x+10
	var y=frame.position.y+8
	var width=frame.size.x-20
	var h=32 if slim else 36
	var controls=[["pen","pen","Кисть"],["hand","hand","Панорама"],["multi","multi","Выделить несколько"]]
	for i in controls.size():
		var a=controls[i]
		var active=[not hand and not multi,hand,multi][i]
		button(Rect2(x+i*(h+3),y,h,h),a[0],"",a[1],2 if active else 3,a[2])
	var right=x+width
	button(Rect2(right-h,y,h,h),"turn","","turn",2 if vertical else 3,"Развернуть таймлайн")
	right-=h+5
	if width>338:
		button(Rect2(right-h,y,h,h),"zin","","plus",3,"Приблизить")
		right-=h+2
		button(Rect2(right-h,y,h,h),"zout","","minus",3,"Отдалить")
		right-=h+7
	button(Rect2(right-55,y,55,h),"division","1/"+str(doc.division),"",0,"Деление доли")
	right-=59
	button(Rect2(right-h,y,h,h),"grid","","grid",2 if doc.snapping else 3,"Привязка")
	if width>530:
		center(Rect2(x+124,y,right-x-h-132,h),"Таймлайн",14,TXT,true)
	y+=h+7
	var content=Rect2(frame.position.x+6,y,frame.size.x-12,frame.end.y-y-6)
	var ow=34 if compact else 46
	var oh=(22 if slim else 28) if compact else 35
	var ww=0 if slim else (32 if compact else 49)
	plot=Rect2(content.position+Vector2(ow,oh+ww),content.size-Vector2(ow,oh+ww))
	if vertical: plot=Rect2(content.position+Vector2(49,oh+ww),content.size-Vector2(49,oh+ww))
	if plot.size.x<70 or plot.size.y<48: return
	offset=clampf(offset,0,maxf(0,duration-span()*0.8))
	if ww: draw_wave(Rect2(content.position.x+3,y,content.size.x-6,ww-4))
	else: overview=Rect2()
	ruler=band(0,-(49 if vertical else oh),axis(plot.size),49 if vertical else oh)
	var length=axis(plot.size)
	var lane=cross(plot.size)/row_count()
	box(plot,Color("07132a") if classic_ink else INSET,6)
	hit(plot,"plot")
	hit(ruler,"ruler",null,"Нажмите для перемотки")
	var active=track_index({"type":brush})
	for i in row_count():
		var kind=row_kind(i)
		var col=lane_color(kind)
		var r=band(0,i*lane,length,lane)
		if i%2: draw_rect(r,fade(TXT,0.018))
		if kind==active: draw_rect(r,fade(col,0.063))
		if i>=10: draw_rect(r,fade(col,0.036))
		draw_line(xy(0,i*lane),xy(length,i*lane),BORDER if i>=8 else fade(BORDER,0.59),1)
		var side=band(-oh if vertical else -ow,i*lane,oh if vertical else ow,lane)
		if kind==active: box(side.grow(-1.5),fade(col,0.16),6)
		var sz=minf(17,lane*0.71)
		if i<10: arrow(side.get_center(),i,col,sz)
		else: symbol(side.get_center(),"fx" if kind==11 else "event",col,sz)
		hit(side,"lane",kind,note_name(lane_name(kind)))
	# Walk only visible subdivisions. The upper bound prevents a malformed high BPM from hanging a frame.
	var b=floor(doc.beat_at(offset)*doc.division)
	var prev_label=-100.0
	var end_t=offset+span()
	var prev_x=-5.0
	for j in 3000:
		var beat=(b+j)/doc.division
		var t=doc.time_at(beat)
		if t>end_t: break
		var px=(t-offset)*zoom
		if px<0 or px-prev_x<3: continue
		prev_x=px
		var main=posmod(int(b+j),4*doc.division)==0
		var whole=posmod(int(b+j),doc.division)==0
		var color=Color("365576") if main else (Color("214061") if whole else Color("142747"))
		draw_line(xy(px,0),xy(px,cross(plot.size)),color,1)
		if whole and px-prev_label>(44 if vertical else 63) and px<length-20 and (absf(t-roundf(t))<0.01 or px-prev_label>98 and j>2):
			if vertical: center(band(px-10,-49,20,48),stamp(t,false) if absf(t-roundf(t))<0.01 else "%.2f"%t,11,TXT if main else DIM)
			else: label(band(px+4,-oh,55,oh),stamp(t,false) if absf(t-roundf(t))<0.01 else "%.2f"%t,12,TXT if main else DIM)
			prev_label=px
		if whole: draw_line(xy(px,-4),xy(px,0),DIM,1)
	if doc.segments.size()>1:
		for idx in range(1,doc.segments.size()):
			var s=doc.segments[idx]
			var pos=(s.time-offset)*zoom
			if pos<0 or pos>length: continue
			draw_dashed_line(xy(pos,0),xy(pos,cross(plot.size)),GOLD,1.5,4)
			var flag=band(clampf(pos-9,0,length-18),-46 if vertical else -26,18 if vertical else 43,42 if vertical else 23).intersection(ruler)
			box(flag,GOLD,5)
			center(flag,str(s.bpm).trim_suffix(".0"),11,DARK,true)
			hit(flag,"marker",idx,"Смена BPM")
	var top_item=doc.chosen[0] if doc.chosen.size()==1 else null
	for key in ["notes","events"]:
		var objects=doc.data[key]
		var first=0
		if key=="notes": first=objects.bsearch_custom({"time":offset-0.6},Core.earlier)
		for i in range(first,objects.size()):
			var obj=objects[i]
			if obj.time>end_t+0.6 and dragging.is_empty(): break
			if obj.time+Core.length_of(obj)<offset-0.65 and dragging.is_empty(): continue
			if not is_same(obj,top_item): draw_object(obj,lane,length)
	if top_item: draw_object(top_item,lane,length)
	var pos=(time-offset)*zoom
	if pos>=0 and pos<=length:
		draw_line(xy(pos,0),xy(pos,cross(plot.size)),accent,2)
		draw_colored_polygon(PackedVector2Array([xy(pos-6,-7),xy(pos+6,-7),xy(pos,2)]),accent)
	if dragging.get("id")=="marker":
		var mp=clampf((doc.segments[dragging.value].time-offset)*zoom+axis(pointer-gesture_start),0,length)
		draw_line(xy(mp,0),xy(mp,cross(plot.size)),GOLD,2)

func draw_object(obj,lane,length):
	var i=track_row(obj)
	var selected=(doc.chosen.size()==doc.data.notes.size()+doc.data.events.size()) or doc.index_of(obj)>=0
	var col=lane_color(row_kind(i))
	var t=obj.time
	var dur=Core.length_of(obj)
	var grip=dragging.get("grip","")
	if dragging.get("id")=="object" and selected:
		if grip=="" or is_same(dragging.value,obj):
			if grip!="end": t+=drag_delta
			if grip=="end": dur+=drag_delta
			if grip=="start": dur-=drag_delta
	var pos=(t-offset)*zoom
	var d=minf(30,lane*(0.92 if slim else 0.78))
	var r:Rect2
	if dur>0:
		var pad=maxf(0.0,(22.0-dur*zoom)*0.5)
		r=band(pos-pad,i*lane+(lane-d)*0.5,dur*zoom+2*pad,d).intersection(plot)
		if not r.has_area(): return
		box(r,INSET,6)
		box(r,fade(col,0.28),6,TXT if selected else col)
		if not vertical and r.size.x>54 and d>12: center(r.grow_individual(-7,0,-7,0),note_name(obj.type),int(minf(12,d-1)),col,true)
		for z in [0,1]:
			var a=pos+(dur*zoom+pad-4 if z else 4-pad)
			if a>0 and a<length:
				draw_line(xy(a,(i+0.5)*lane-d*0.24),xy(a,(i+0.5)*lane+d*0.24),col,2.5,true)
	else:
		if pos<0 or pos>length: return
		var mid=xy(clampf(pos,d*0.5,length-d*0.5),(i+0.5)*lane)
		r=Rect2(mid-Vector2.ONE*d*0.5,Vector2.ONE*d)
		box(r,col,roundi(d*0.27))
		if i<10: timeline_arrow(obj,mid,i,DARK,d*0.66,r)
		else: symbol(mid,"event",DARK,d*0.62)
	if selected: box(r.grow(2),Color.TRANSPARENT,7,TXT)
	var area=r.grow(2)
	if Core.can_stretch(obj) and dur==0:
		area=band(pos-14,i*lane,28,lane)
	hit(area.intersection(plot),"object",obj,note_name(obj.type)+"   "+stamp(obj.time))
