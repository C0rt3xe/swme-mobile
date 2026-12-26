@tool
extends RefCounted
var h
var d
var w
var guide=-1.0
var cached=[]
var times=PackedFloat64Array()
var undo_area=Rect2()

func _init(host,work):
	h=host
	d=h.doc
	w=weakref(work)

func auto_scroll(dt):
	if not h.drag_ready or h.dragging.get("id") not in ["object","paletteDrag","trayItem","boxSelect"]: return
	var x=h.axis(h.pointer-h.plot.position)
	var extent=h.axis(h.plot.size)
	if x< -30 or x>extent+30: return
	var speed=clampf((x-extent+18)/18,0,1)-clampf((18-x)/18,0,1)
	if speed==0: return
	var old=h.offset
	h.pan_to(old+speed*dt*minf(410,extent*0.7)/h.zoom)
	if old==h.offset: return
	if h.dragging.id in ["object","boxSelect"]:
		h.gesture_start-=Vector2.DOWN*(h.offset-old)*h.zoom if h.vertical else Vector2.RIGHT*(h.offset-old)*h.zoom
		h.move_at(h.pointer,Input.is_key_pressed(KEY_CTRL))

func division():
	if not h.prefs.get("adaptive",false): return d.division
	var px=h.zoom*60.0/d.segment(h.time).bpm
	for n in [8,4,2]:
		if px/n>=14: return n
	return 1

func magnet(t,ctrl,object):
	guide=-1
	if ctrl or not h.prefs.get("guides",true): return t
	if not cached or cached[0]!=d.revision:
		cached=[d.revision]
		times.clear()
		var selected={}
		for n in d.chosen: selected[n.time]=true
		for n in d.all_items():
			if selected.has(n.time): continue
			times.append(n.time)
			if d.length_of(n)>0: times.append(n.time+d.length_of(n))
		times.sort()
	var start=t
	var threshold=0.25/h.zoom if d.snapping else minf(0.04,5.0/h.zoom)
	for delta in [0.0,d.length_of(object)]:
		var index=times.bsearch(start+delta)
		for i in [index-1,index]:
			if i<0 or i>=times.size(): continue
			var gap=absf(times[i]-start-delta)
			if gap<=threshold:
				t=times[i]-delta
				guide=times[i]
				threshold=gap
	return maxf(0,t)

func lane_area(idx):
	if h.fixed_layout: return h.row_region(idx,h.get("row_height"))
	var step=h.cross(h.plot.size)/h.row_count()
	return h.band(0,idx*step,h.axis(h.plot.size),step)

func mark(n,col,filled=false):
	var x=(n.time-h.offset)*h.zoom
	var len=d.length_of(n)*h.zoom
	if x+len<0 or x>h.axis(h.plot.size): return
	var k=h.track_index(n)
	var r=lane_area(h.lane_base(k)+(d.row_of(n) if k>=10 else 0))
	if not r.has_area(): return
	var half=minf(12,h.cross(r.size)*0.41)
	var y=h.cross(r.get_center()-h.plot.position)
	var rect=h.band(x-half if len<1 else x,y-half,maxf(half*2,len),half*2).intersection(h.plot)
	if not rect.has_area(): return
	h.box(rect,col if filled else Color(col,0.12),4,col)
	if filled and k<10 and minf(rect.size.x,rect.size.y)>10: h.arrow(rect.get_center(),k,h.TXT,half)

func line(t,color,width=1):
	var x=(t-h.offset)*h.zoom
	if x>=0 and x<h.axis(h.plot.size): h.draw_line(h.xy(x,0),h.xy(x,h.cross(h.plot.size)),color,width)

func draw():
	var work=w.get_ref()
	if not work or not h.plot.has_area() or h.page!="editor" or h.preview_large or h.board.working: return
	var beat=work.rhythm
	var size=h.axis(h.plot.size)
	if h.plot.has_point(h.pointer) and not h.fixed_layout:
		var idx=h.row_at(h.pointer)
		if idx>=0 and idx<h.row_count(): h.draw_rect(lane_area(idx),Color(h.accent,0.05))
	for i in h.row_count():
		var kind=h.row_kind(i)
		var key=d.lane_key({"type":h.lane_name(kind),"_l":i-h.lane_base(kind)})
		if key not in d.meta.get("swmeLocks",[]): continue
		var area=lane_area(i)
		if area.has_area():
			h.draw_rect(area,Color(h.DIM,0.16))
			h.draw_rect(area,Color(h.DIM,0.6),false,1)
	for target in h.targets:
		if target.id=="object" and target.value.get("_locked")==true: mark(target.value,h.PINK)
	for n in work.versions.ghost: mark(n,Color(h.DIM,0.50),true)
	for change in work.versions.diff: mark(change.item,[h.PINK,h.GOLD,Color("71f5af")][change.mode+1])
	if h.prefs.get("show_issues",false):
		work.review.compute()
		for issue in work.review.issues:
			if issue.item: mark(issue.item,h.PINK)
	if beat.active:
		var a=clampf((beat.start-h.offset)*h.zoom,0,size)
		var b=clampf((beat.end-h.offset)*h.zoom,0,size)
		if b>a: h.draw_rect(h.band(a,0,b-a,h.cross(h.plot.size)),Color(h.accent,0.06))
		line(beat.start,h.accent,2)
		line(beat.end,h.accent,2)
	for m in d.meta.get("swmeMarks",[]):
		var x=(m.time-h.offset)*h.zoom
		if x<0 or x>size: continue
		line(m.time,Color(h.GOLD,0.57))
		var label=h.band(x,-18,minf(102,size-x),18).intersection(h.ruler)
		if h.vertical: label=h.band(x,-48,18,48).intersection(h.ruler)
		if not label.has_area(): continue
		h.box(label,h.GOLD,4)
		h.center(label,m.name,11,h.DARK,true)
		h.hit(label,"goMark",m.time,m.name)
	if h.overview.has_area() and h.prefs.get("show_density",true):
		var bins=work.review.overview()
		for i in bins.size():
			if bins[i]==0: continue
			var width=h.overview.size.x/bins.size()
			var ht=clampf(bins[i]*12,1,h.overview.size.y)
			h.draw_rect(Rect2(h.overview.position.x+width*i,h.overview.end.y-ht,width,ht),Color(h.accent.lerp(h.PINK,bins[i]),0.75))
	if h.dragging.get("id")=="object" and h.drag_ready:
		for n in d.chosen: mark(n,Color(h.DIM,0.46),true)
		if guide>=0: line(guide,h.GOLD,2)
		var pt=Rect2(clampf(h.pointer.x-70,4,h.size.x-144),maxf(4,h.pointer.y-58),140,30)
		h.box(pt,h.INSET,6,h.accent)
		h.center(pt,("Копия " if h.dragging.get("clone",false) else "")+"%+.3f с"%h.drag_delta,13,h.accent,true)
	var dirty=d.dirty
	if dirty:
		h.draw_circle(h.ruler.position+Vector2(6,6),3.5,h.GOLD)
	if d.chosen.size()>1 or work.ops.clone_mode or beat.active:
		var span=d.selected_range(d.chosen)
		var text=""
		if d.chosen.size()>1: text="%d шт. · %.2f с · %.2f доли"%[d.chosen.size(),span.y-span.x,d.beat_at(span.y)-d.beat_at(span.x)]
		if work.ops.clone_mode: text="Копия · "+text
		if beat.active: text="A–B   "+text
		var width=minf(h.ruler.size.x-4,clampf(text.length()*7,49,264))
		if width>=45:
			var r=Rect2(h.ruler.end.x-width-2,h.ruler.position.y+2,width,18)
			h.box(r,Color(h.INSET,0.88),5)
			h.center(r,text,11,h.accent,true)
	if work.undo_rev==d.revision and h.notice_text.begins_with("Удалено ·"):
		undo_area=Rect2(0,h.ruler.get_center().y-23,h.size.x,46) if h.fixed_layout else Rect2(h.size.x/2-135,h.size.y-90,270,66)
		h.hit(undo_area,"workUndo",null,"Отменить удаление")

func focus_header():
	var wdt=h.size.x
	var labels=[["focusMode","Выйти"],["play","Пауза" if h.playing else "Пуск"],["commands","Команды"],["quickPanel","Быстрые"]]
	var wide=wdt>560
	if wide: labels.append_array([["undo","Отменить"],["redo","Вернуть"]])
	var step=minf(120,(wdt-8)/labels.size())
	for i in labels.size():
		h.button(Rect2(4+i*step,4,step-4,42),labels[i][0],labels[i][1],"",2 if i==0 else 0,"",12)
	return 50
