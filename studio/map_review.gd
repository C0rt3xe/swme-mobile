@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
var h
var d
var bins=[]
var scores=[]
var counts={}
var issues=[]
var index=-1
var key=[]
var peak=0
var peak_score=0.0
var density=PackedFloat32Array()

func _init(host):
	h=host
	d=h.doc

func add(t,what,object=null,fix=false):
	issues.append({"time":t,"what":what,"item":object,"fix":fix})

func compute_density():
	var n=clampi(ceili(h.duration),1,86401)
	var histogram=PackedInt32Array()
	histogram.resize(n)
	var max_count=1
	for note in d.data.notes:
		if note.type not in Core.ARROWS: continue
		var idx=mini(n-1,floori(note.time))
		histogram[idx]+=1
		max_count=maxi(max_count,histogram[idx])
	density.resize(mini(400,n))
	density.fill(0)
	for i in n:
		var j=i*density.size()/n
		density[j]=maxf(density[j],float(histogram[i])/max_count)

var density_key=[]
func overview():
	if density_key!=[d.revision,h.duration]:
		compute_density()
		density_key=[d.revision,h.duration]
	return density

func compute():
	var signature=[d.revision,d.division,h.duration]
	if signature==key: return
	key=signature
	bins=[]
	bins.resize(clampi(ceili(h.duration),1,86401))
	bins.fill(0)
	scores=bins.duplicate()
	issues=[]
	counts={}
	index=-1
	var last=-1.0
	var simultaneous=0
	var seen={}
	for n in d.data.notes:
		if n.time>h.duration: add(n.time,"После конца трека",n)
		if n.type not in Core.ARROWS: continue
		var i=mini(bins.size()-1,floori(n.time))
		bins[i]+=1
		counts[n.type]=counts.get(n.type,0)+1
		var delta=n.time-last
		simultaneous=simultaneous+1 if delta==0 else 1
		if simultaneous==9: add(n.time,"Более восьми свайпов одновременно",n)
		if delta>0 and delta<0.065 and last>=0: add(n.time,"Между свайпами %d мс"%roundi(delta*1000),n)
		if delta!=0: seen.clear()
		if seen.get(n.type,0)==1:
			add(n.time,"Повтор направления · возможен двойной свайп",n)
		if delta>8 and last>=0: add(last,"Пауза %.1f с"%delta)
		elif last<0 and n.time>8: add(0,"Вступление без нот %.1f с"%n.time)
		var grid=d.time_at(roundf(d.beat_at(n.time)*d.division)/d.division)
		if absf(n.time-grid)>0.025: add(n.time,"Вне сетки · %+.0f мс"%((n.time-grid)*1000),n,true)
		scores[i]+=1.0+(0.5 if delta<0.125 and last>=0 else 0.0)+(0.5 if simultaneous>1 else 0.0)
		last=n.time
		seen[n.type]=seen.get(n.type,0)+1
	if h.duration-maxf(last,0)>8: add(maxf(0,last),"До конца без нот %.1f с"%(h.duration-maxf(last,0)))
	var ends=[]
	for x in d.data.events:
		if x.time+Core.length_of(x)>h.duration: add(x.time,"Событие выходит за конец",x)
		if x.type not in Core.FX: continue
		ends=ends.filter(func(t):return t>x.time)
		if ends.size()==4: add(x.time,"Пять и более FX одновременно",x)
		if ends.size()<5: ends.append(x.time+Core.length_of(x))
		elif ends.min()<x.time+Core.length_of(x): ends[ends.find(ends.min())]=x.time+Core.length_of(x)
	for i in d.issues.size(): add(d.issue_items[i].time,d.issues[i],d.issue_items[i])
	issues.sort_custom(Core.earlier)
	peak=bins.max()
	peak_score=scores.max()

func graph():
	compute()
	h.sheet("Плотность и сложность")
	h.info("Пик · %d нот/с    Оценка · %.1f"%[peak,peak_score],h.accent)
	var chart=Control.new()
	chart.custom_minimum_size.y=151
	chart.draw.connect(draw_graph.bind(chart))
	chart.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			h.dismiss()
			h.seek_to(h.duration*e.position.x/chart.size.x)
			h.pan_to(h.time-h.span()*0.5))
	h.form_stack.add_child(chart)
	h.info("Столбцы — ноты за секунду. Линия — оценка нагрузки. Короткие интервалы и одновременные свайпы добавляют по 0,5 балла. Коснитесь графика для перехода.")
	h.menu("Проверить карту · "+str(issues.size()),report,true)
	for kind in Core.ARROWS:
		var n=counts.get(kind,0)
		h.info("%s    %d    ·    %.1f %%"%[h.note_name(kind),n,100.0*n/maxi(1,counts.values().reduce(func(a,b):return a+b,0))])

func draw_graph(node):
	node.draw_rect(Rect2(Vector2.ZERO,node.size),h.INSET)
	var top=maxf(1,peak_score)
	var cols=mini(bins.size(),maxi(1,int(node.size.x/3)))
	var points=PackedVector2Array()
	var w=node.size.x/cols
	for j in cols:
		var v=0.0
		var s=0.0
		for i in range(j*bins.size()/cols,(j+1)*bins.size()/cols):
			v=maxf(v,bins[i])
			s=maxf(s,scores[i])
		var height=v*132/top
		node.draw_rect(Rect2(j*w,142-height,maxf(1,w-1),height),Color(h.accent,0.76))
		points.append(Vector2((j+0.5)*w,142-s*132/top))
	if points.size()>1: node.draw_polyline(points,h.PINK,2,true)
	var x=node.size.x*h.time/h.duration
	node.draw_line(Vector2(x,0),Vector2(x,151),h.TXT)

func report(page=0):
	compute()
	h.sheet("Проверка ритма")
	if not issues:
		h.info("Замечаний нет")
		return
	h.info("Подсказки · "+str(issues.size())+". Порог паузы 8 с, интервала 65 мс, отклонения от сетки 25 мс. Двойные свайпы могут быть намеренными.")
	var selected=issues.filter(func(i):return i.fix and d.index_of(i.item)>=0)
	if selected: h.menu("Выровнять выделенные · "+str(selected.size()),h.work.ops.operation.bind("fix",{},selected.map(func(i):return i.item)),true)
	h.menu("Выбрать все вне сетки",select_off_grid)
	var start=page*40
	if start>0: h.menu("Предыдущие",report.bind(page-1))
	for i in range(start,mini(issues.size(),start+40)):
		var item=issues[i]
		h.menu(h.stamp(item.time)+"   "+item.what,jump.bind(i))
	if start+40<issues.size(): h.menu("Следующие",report.bind(page+1))

func select_off_grid():
	d.chosen=issues.filter(func(i):return i.fix).map(func(i):return i.item)
	report()

func jump(i=-1):
	compute()
	if not issues: return h.notify("Замечаний нет")
	index=(index+1)%issues.size() if i<0 else i
	var item=issues[index]
	if item.item: h.jump_to_issue(item.item)
	else: h.seek_to(item.time)
	h.pan_to(h.time-h.span()*0.35)
	h.notify(item.what)
