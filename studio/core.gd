@tool
extends RefCounted
## Pure document operations. External coordinates are always song seconds.
signal changed
const ARROWS = ["UP_LEFT","UP","UP_RIGHT","LEFT","RIGHT","DOWN_LEFT","DOWN","DOWN_RIGHT"]
const DIRECTIONS = ARROWS + ["REVERSE","REVERSE_BACK"]
const EVENTS = ["FLASH","SHAKE","TEXT","BLACKOUT","NOTE_SPEED","BG_COLOR","DISCO","HUD_HIDE","HUD_SHOW","NOTES_FLOW_LEFT","NOTES_FLOW_RIGHT","NOTES_WAVE_ON","NOTES_WAVE_OFF","NOTES_SPIN_ON","NOTES_SPIN_OFF","NOTES_BOUNCE_ON","NOTES_BOUNCE_OFF","CAMERA_BOB_ON","CAMERA_BOB_OFF","NOTE_PUSH_ON","NOTE_PUSH_OFF"]
const FX = ["FX_WAVE","FX_GLITCH","FX_RGB_SPLIT","FX_DUOTONE","FX_POSTERIZE","FX_ZOOM_BLUR","FX_INVERT","FX_OLD_TV","FX_HALFTONE","FX_BW","FX_PIXELATE","FX_ENDING","FX_ASH_WIND","FX_AQUA","FX_DREAD"]
const DIVISIONS = [1,2,3,4,6,8]
var data:Dictionary = {}
var meta:Dictionary = {}
var history:Array = []
var future:Array = []
var chosen:Array = []
var clipboard:Array = []
var segments:Array = []
var division := 2
var snapping := true
var snap_mode="grid"
var transients=PackedFloat32Array()
var revision := 0
var generation=0
var dirty := false
var rules := {}
var message := ""
var issues:Array = []
var issue_items:Array = []
var repeated_arrows:Dictionary = {}
var rows=[1,1]
var selection_filter="all"
var last_action=""
var edit_notice=""

func lane_key(item):
	if item.type in DIRECTIONS: return item.type
	return ("fx" if item.type in FX else "event")+str(row_of(item))

func locked(item):
	return item.get("_locked")==true or lane_key(item) in meta.get("swmeLocks",[])

func editable(items):
	if items.any(locked):
		message="Сначала снимите блокировку"
		edit_notice=message
		return false
	return true

func accepts(item):
	return selection_filter=="all" or selection_filter==("notes" if item.type in DIRECTIONS else ("fx" if item.type in FX else "events"))

func all_items():
	return data.notes+data.events

func expand_groups(items):
	var groups={}
	for n in items:
		if n.has("_group"): groups[n._group]=true
	if groups.is_empty(): return items
	var result=all_items().filter(func(n):return n.get("_group","") in groups)
	for n in items:
		if not n.has("_group"): result.append(n)
	return result

func selected_range(items):
	var a=INF
	var b=-INF
	for n in items:
		a=minf(a,n.time)
		b=maxf(b,n.time+length_of(n))
	# Timeline math needs float64 even in a single-precision Godot build.
	return {"x":a,"y":b}

func insert_batch(items,title):
	if not items or not editable(items): return false
	var a=[]
	var b=[]
	for n in items:
		if n.type in DIRECTIONS: a.append(n)
		else: b.append(n)
	if data.notes.size()+a.size()>250000 or data.events.size()+b.size()>250000:
		message="Слишком много объектов"
		return false
	message=validate({"notes":a,"events":b})
	if message: return false
	checkpoint(title)
	for n in b: rows[group_of(n)]=maxi(rows[group_of(n)],row_of(n)+1)
	data.notes.append_array(a)
	data.events.append_array(b)
	chosen=items.duplicate()
	_sync()
	return true

func fresh_copies(items):
	var batch=items.duplicate(true)
	var groups={}
	for n in batch:
		n.erase("_locked")
		if n.has("_group"):
			if not groups.has(n._group): groups[n._group]=str(Time.get_ticks_usec())+"-"+str(groups.size())
			n._group=groups[n._group]
	return batch

func editor_metadata():
	var result=meta.duplicate(true)
	var flags={}
	for key in ["notes","events"]:
		var arr=data[key]
		for i in arr.size():
			var n=arr[i]
			if n.has("_group") or n.get("_locked")==true:
				flags[key+str(i)]=[n.get("_group",""),n.get("_locked")==true]
	if flags: result.swmeFlags=flags
	return result
const MAX_ROWS=8
var last_time := 0.0

static func blank() -> Dictionary:
	return {"title":"Новая карта","artist":"","bpm":120.0,"gridOffset":0.0,"noteTravelTime":1000.0,"notes":[],"events":[]}

static func number(x) -> bool:
	return (x is int or x is float) and is_finite(float(x))

static func earlier(a,b) -> bool:
	return a.time < b.time

static func valid_timing(points) -> bool:
	if not points is Array or points.is_empty() or points.size()>8192: return false
	var prev := -INF
	for pt in points:
		if not pt is Dictionary or not number(pt.get("time")) or not number(pt.get("bpm")): return false
		if pt.time<=prev or pt.time<0 or pt.bpm<=0 or pt.bpm>100000: return false
		prev=pt.time
	return true

static func validate(chart) -> String:
	if not chart is Dictionary: return "Нужен объект chart.json"
	if not chart.has("notes") and not chart.has("events"): return "В файле нет дорожек"
	for k in ["title","artist","audioFile","audioFormat"]:
		if k in chart and not chart[k] is String: return "Ожидается текст в "+k
	for k in ["bpm","gridOffset","noteTravelTime"]:
		if k in chart and (not number(chart[k]) or absf(chart[k])>100000 or (k!="gridOffset" and chart[k]<=0)): return "Проверьте "+k
	if chart.has("timing") and chart.timing!=[] and not valid_timing(chart.timing): return "Проверьте время и BPM каждой точки"
	for key in ["notes","events"]:
		var lane=chart.get(key,[])
		if not lane is Array or lane.size()>250000: return "Повреждена дорожка "+key
		for item in lane:
			if not item is Dictionary or not item.get("type") is String or item.type.is_empty(): return "Не указан тип объекта"
			if not number(item.get("time")) or item.time<0 or item.time>86400: return "Некорректное время"
			for k in ["duration","speed","strength","value","intensity","amount"]:
				if k in item and (not number(item[k]) or (k=="duration" and item[k]<0)): return "Некорректный параметр "+k
			for k in ["text","color"]:
				if k in item and not item[k] is String: return "Проверьте "+k
	return ""

func load_map(chart,metadata={}) -> bool:
	message=validate(chart)
	if message!="" or not metadata is Dictionary: return false
	data=chart.duplicate(true)
	data.merge(blank())
	meta=metadata.duplicate(true)
	meta.merge({"difficulty":5,"menu_color":"#2a0a5e"})
	for k in ["title","artist"]:
		if not chart.has(k) and meta.get(k) is String: data[k]=meta[k]
	if data.get("timing",[]).size()>1:
		data.bpm=data.timing[0].bpm
		data.gridOffset=data.timing[0].time
	generation+=1
	last_action=""
	edit_notice=""
	selection_filter="all"
	if not meta.get("swmeLocks",[]) is Array: meta.erase("swmeLocks")
	elif meta.has("swmeLocks"): meta.swmeLocks=meta.swmeLocks.filter(func(k):return k is String)
	var marks=meta.get("swmeMarks")
	if marks is Array:
		meta.swmeMarks=marks.filter(func(m): return m is Dictionary and m.get("name") is String and number(m.get("time")) and m.time>=0 and m.time<=86400)
	else: meta.erase("swmeMarks")
	var flags=meta.get("swmeFlags",{})
	meta.erase("swmeFlags")
	if flags is Dictionary:
		for key in ["notes","events"]:
			for i in data[key].size():
				var flag=flags.get(key+str(i))
				var n=data[key][i]
				if flag is Array and flag.size()==2:
					if flag[0] is String and flag[0]!="": n._group=flag[0]
					if flag[1]==true: n._locked=true
				if n.has("_group") and not n._group is String: n.erase("_group")
	history.clear()
	future.clear()
	chosen.clear()
	clipboard.clear()
	rows=[1,1]
	var saved=meta.get("swmeEditorRows")
	if saved is Dictionary and saved.get("version")==1:
		meta.erase("swmeEditorRows")
		var counts=saved.get("counts")
		var offsets=saved.get("offsets")
		if counts is Array and counts.size()==2 and offsets is Array and offsets.size()==data.events.size() and number(counts[0]) and number(counts[1]):
			rows=[clampi(int(counts[0]),1,MAX_ROWS),clampi(int(counts[1]),1,MAX_ROWS)]
			for i in data.events.size():
				var obj=data.events[i]
				if number(offsets[i]): set_row(obj,clampi(int(offsets[i]),0,rows[group_of(obj)]-1))
	for obj in data.events:
		var k=group_of(obj)
		var idx=row_of(obj)
		rows[k]=maxi(rows[k],idx+1)
		if obj.has("_l"): set_row(obj,idx)
	_sync(false)
	return true

static func group_of(item):
	return 1 if item.type in FX else 0
static func row_of(item):
	var n=item.get("_l",0)
	return clampi(int(n),0,MAX_ROWS-1) if number(n) else 0
static func set_row(item,index):
	if index>0: item["_l"]=index
	else: item.erase("_l")

func game_chart():
	var result=data.duplicate(true)
	for key in ["notes","events"]:
		for x in result[key]:
			x.erase("_l")
			x.erase("_swme2")
			x.erase("_group")
			x.erase("_locked")
	return result

func add_row(group):
	if group not in [0,1] or rows[group]>=MAX_ROWS: return false
	checkpoint("Добавить ряд")
	rows[group]+=1
	_sync()
	return true

func delete_row(group,index):
	if group not in [0,1] or rows[group]<=1 or index<0 or index>=rows[group]: return false
	for item in data.events:
		if group_of(item)==group and row_of(item)==index: return false
	if meta.get("swmeLocks",[]) or not editable(data.events): return false
	checkpoint("Удалить ряд")
	rows[group]-=1
	for item in data.events:
		if group_of(item)==group and row_of(item)>index: set_row(item,row_of(item)-1)
	_sync()
	return true

func pack_rows():
	if meta.get("swmeLocks",[]) or not editable(data.events): return false
	checkpoint("Распределить ряды")
	var ends=[[],[]]
	for obj in data.events:
		var group=ends[group_of(obj)]
		var idx=0
		while idx<group.size() and group[idx]>obj.time+0.000001: idx+=1
		if idx==group.size() and idx<MAX_ROWS: group.append(0.0)
		if idx>=MAX_ROWS: idx=group.find(group.min())
		set_row(obj,idx)
		group[idx]=maxf(group[idx],obj.time+maxf(0.12,length_of(obj)))
	rows=[maxi(1,ends[0].size()),maxi(1,ends[1].size())]
	_sync()

func points() -> Array:
	if data.get("timing",[]).size()>1: return data.timing.duplicate(true)
	return [{"time":data.gridOffset,"bpm":data.bpm}]

func _issue(obj,detail):
	issues.append(detail)
	issue_items.append(obj)

func _sync(modified=true):
	# sort_custom is unstable. Preserve the slot order of simultaneous arrows.
	for lane in [data.notes,data.events]:
		for i in range(1,lane.size()):
			if lane[i].time<lane[i-1].time:
				var order=range(lane.size())
				order.sort_custom(func(a,b): return a<b if lane[a].time==lane[b].time else lane[a].time<lane[b].time)
				lane.assign(order.map(func(index): return lane[index]))
				break
	segments=[]
	var phase:=0.0
	for pt in points():
		if segments:
			var last=segments.back()
			phase+=(pt.time-last.time)*last.bpm/60.0
		segments.append({"time":pt.time,"bpm":pt.bpm,"beat":phase})
	issues.clear()
	issue_items.clear()
	repeated_arrows.clear()
	last_time=0
	var backs:Array=[]
	for note in data.notes:
		if note.type=="REVERSE_BACK": backs.append(note.time)
	for key in ["notes","events"]:
		var seen={}
		for x in data[key]:
			last_time=maxf(last_time,x.time+x.get("duration",0))
			var tag=x.type+"@"+str(roundi(x.time*1000000))
			if seen.has(tag):
				# Equal-time swipes are separate playable notes, even in the same lane.
				if key=="notes" and x.type in ARROWS and seen[tag]==x.time:
					var t=float(x.time)
					if not repeated_arrows.has(t): repeated_arrows[t]={}
					var counts=repeated_arrows[t]
					counts[x.type]=counts.get(x.type,1)+1
				else:
					_issue(x,"Повтор "+tag.get_slice("@",0)+" · "+str(x.time)+" с")
			seen[tag]=x.time
			if x.type=="REVERSE":
				var i=backs.bsearch(x.time,false)
				if i==backs.size() or backs[i]>time_at(beat_at(x.time)+128.0): _issue(x,"Нет REVERSE_BACK после "+str(x.time)+" с")
			if x.type not in DIRECTIONS and x.type not in EVENTS and x.type not in FX: _issue(x,"Неизвестный тип "+x.type)
	revision+=1
	dirty=modified
	changed.emit()

func segment(v:float,key="time") -> Dictionary:
	var low:=0
	var high:=segments.size()
	while low+1<high:
		var mid:=(low+high)>>1
		if segments[mid][key]<=v: low=mid
		else: high=mid
	return segments[low]

func beat_at(t:float) -> float:
	var s=segment(t)
	return s.beat+(t-s.time)*s.bpm/60.0

func time_at(b:float) -> float:
	var s=segment(b,"beat")
	return s.time+(b-s.beat)*60.0/s.bpm

func snap(t:float,exact=false) -> float:
	if exact or not snapping: return maxf(t,0.0)
	var b:=floorf(beat_at(t)*division)/division
	var prev:=time_at(b)
	var nxt:=time_at(b+1.0/division)
	var grid=maxf(0.0,prev if t-prev<nxt-t else nxt)
	if snap_mode=="grid" or not transients: return grid
	var center=t if snap_mode=="onset" else grid
	var radius=0.04 if snap_mode=="onset" else minf(0.075,(nxt-prev)*0.32)
	var index=transients.bsearch(center)
	var best=grid
	for i in [index-1,index]:
		if i<0 or i>=transients.size(): continue
		var dt=absf(transients[i]-center)
		if dt<=radius:
			best=transients[i]
			radius=dt
	return best

func _state() -> Array:
	return [data.duplicate(true),meta.duplicate(true),rows.duplicate()]

func checkpoint(title="Изменение карты"):
	last_action=title
	history.append(_state()+[title])
	while history.size()>min(64,maxi(2,roundi(240000.0/(1+data.notes.size()+data.events.size())))):
		history.pop_front()
	future.clear()

func undo(redo=false) -> bool:
	var source=future if redo else history
	var other=history if redo else future
	if source.is_empty(): return false
	var old=source.pop_back()
	last_action=old[3]
	other.append(_state()+[last_action])
	data=old[0]
	meta=old[1]
	rows=old[2]
	chosen.clear()
	_sync()
	return true

func tempo(pts:Array) -> bool:
	if not valid_timing(pts): return false
	checkpoint("Карта темпа")
	data.bpm=pts[0].bpm
	data.gridOffset=pts[0].time
	data.timing=pts.duplicate(true)
	_sync()
	return true

func project(title:String,artist:String,travel:float,difficulty:float):
	checkpoint("Параметры проекта")
	data.title=title
	data.artist=artist
	meta.title=title
	meta.artist=artist
	meta.difficulty=difficulty
	data.noteTravelTime=travel
	_sync()

static func held(type:String) -> bool:
	return type in FX or type in ["TEXT","DISCO","BLACKOUT"]

static func can_stretch(obj:Dictionary) -> bool:
	return obj.has("duration") or held(obj.type) or obj.type in ["FLASH","BG_COLOR"]

static func length_of(obj:Dictionary) -> float:
	if obj.has("duration"): return obj.duration
	if obj.type=="TEXT": return 2.0
	if obj.type=="BLACKOUT": return 1.0
	return 0.5 if held(obj.type) else 0.0

static func reflected(type:String,axis:String) -> String:
	var a="LEFT" if axis=="mirrorX" else "UP"
	var b="RIGHT" if axis=="mirrorX" else "DOWN"
	if type.contains(a): return type.replace(a,b)
	return type.replace(b,a)

func added_direction(type:String) -> String:
	return reflected(type,rules["note.add"]) if rules.has("note.add") else type

func add(type:String,t:float,exact=false,row=0,style={}) -> bool:
	message=""
	if type not in DIRECTIONS and type not in EVENTS and type not in FX: return false
	t=snap(t,exact)
	if t>86400: return false
	var lane=data.notes if type in DIRECTIONS else data.events
	if type in DIRECTIONS: type=added_direction(type)
	for x in lane:
		if x.type==type and absf(x.time-t)<0.000001:
			chosen=[x]
			message="Такой объект уже есть"
			return false
	var obj={"time":t,"type":type}
	if held(type):
		obj.duration=maxf(0.01,time_at(beat_at(t)+1)-t)
		if type in FX and rules.has("fx.duration"): obj.duration=rules["fx.duration"]
	if type=="TEXT": obj.merge({"text":"Текст","color":"#ffffff"})
	if type=="BG_COLOR": obj.color="#a993ff"
	if type=="NOTE_SPEED": obj.speed=1.0
	if style.get("type")==type: obj.merge(style,true)
	if type not in DIRECTIONS: set_row(obj,clampi(row,0,rows[group_of(obj)]-1))
	if not editable([obj]): return false
	checkpoint("Добавить объект")
	lane.append(obj)
	chosen=[obj]
	_sync()
	return true

# The game groups arrows by time. Reverse controls at that time stay independent.
func arrows_at(t:float) -> Array:
	var result=[]
	var i=data.notes.bsearch_custom({"time":t},earlier)
	while i<data.notes.size() and data.notes[i].time==t:
		if data.notes[i].type in ARROWS: result.append(data.notes[i])
		i+=1
	return result

func arrow_count_at(t:float,kind:String) -> int:
	return repeated_arrows[t].get(kind,1) if repeated_arrows.has(t) else 1

func select_on_timeline(item):
	if not accepts(item): return
	if item.has("_group"):
		chosen=expand_groups([item])
		return
	if item.type in ARROWS:
		var group=arrows_at(item.time)
		if group.size()>1 and group.size()<=ARROWS.size():
			chosen=group
			return
	select(item)

func selected_big_note() -> bool:
	if chosen.size()<2 or chosen.size()>ARROWS.size(): return false
	var t=chosen[0].time
	return chosen.all(func(n): return n.time==t and n.type in ARROWS) and arrows_at(t).size()==chosen.size()

func set_big_note(t:float,types:Array) -> bool:
	message="Выберите от 2 до 8 стрелок"
	if types.size()<2 or types.size()>ARROWS.size() or not types.all(func(k): return k in ARROWS): return false
	message="Недопустимая позиция"
	if not is_finite(t) or t<0 or t>86400: return false
	var current=arrows_at(t)
	message="В этой позиции больше 8 стрелок"
	if current.size()>ARROWS.size(): return false
	var previous=current.map(func(n): return n.type)
	# Match add()'s duplicate tolerance without changing the time of a nearby note.
	var near=data.notes.bsearch_custom({"time":t-0.000001},earlier)
	while near<data.notes.size() and data.notes[near].time<t+0.000001:
		var other=data.notes[near]
		if other.time!=t and other.type in types and absf(other.time-t)<0.000001:
			message="Такая стрелка уже есть рядом с этой позицией"
			return false
		near+=1
	message="Слишком много нот на карте"
	if data.notes.size()-current.size()+types.size()>250000: return false
	message=""
	if previous==types:
		chosen=current
		return true
	if not editable(current+types.map(func(k): return {"type":k})): return false
	checkpoint("Большая нота")
	# Keep imported properties on existing slots and record a single undo step.
	# erase() compares values and can remove an identical slot we need to keep.
	var last=data.notes.bsearch_custom({"time":t},earlier,false)-1
	while current.size()>types.size():
		while not is_same(data.notes[last],current.back()): last-=1
		data.notes.remove_at(last)
		current.pop_back()
		last-=1
	for i in current.size(): current[i].type=types[i]
	var insert_at=data.notes.bsearch_custom({"time":t},earlier,false)
	for i in range(current.size(),types.size()):
		var note={"time":t,"type":types[i]}
		current.append(note)
		data.notes.insert(insert_at,note)
		insert_at+=1
	chosen=current
	_sync()
	return true

# The original "fromtaps" pattern uses elapsed seconds between anchors, independent of the grid.
func fill_selected_gaps() -> int:
	var anchors=chosen.filter(func(n): return n.type in DIRECTIONS)
	if anchors.size()<3:
		message="Выделите хотя бы три ноты"
		return 0
	anchors.sort_custom(earlier)
	var difficulty=meta.get("difficulty",8)
	if not number(difficulty): difficulty=8
	var interval=0.2 if difficulty<5 else (0.175 if difficulty<=10 else 0.15)
	var cycle=["UP","DOWN_LEFT","UP","DOWN_RIGHT"]
	if rules.has("note.add"):
		for i in cycle.size(): cycle[i]=reflected(cycle[i],rules["note.add"])
	var cursor=0
	var batch=[]
	var has_gap=false
	for i in range(1,anchors.size()):
		var start=anchors[i-1]
		var gap=anchors[i].time-start.time
		if gap<=0.4: continue
		has_gap=true
		var parts=floori(gap/interval)
		var step=gap/parts
		var previous=start.type
		for j in range(1,parts):
			var kind=cycle[cursor%cycle.size()]
			cursor+=1
			if kind==previous:
				kind=cycle[cursor%cycle.size()]
				cursor+=1
			previous=kind
			var t=roundf((start.time+step*j)*1000.0)/1000.0
			if _near_note(t,kind): continue
			if batch.size()>=5000 or data.notes.size()+batch.size()>=250000:
				message="Слишком много нот. Сократите выделение"
				return 0
			batch.append({"time":t,"type":kind})
	if batch.is_empty():
		message="Все позиции заняты" if has_gap else "Нет пауз длиннее 0,4 с"
		return 0
	if not editable(batch): return 0
	checkpoint("Заполнить паузы")
	data.notes.append_array(batch)
	chosen=batch
	_sync()
	message="Добавлено нот · "+str(batch.size())
	return batch.size()

func _near_note(t:float,kind:String) -> bool:
	var index=data.notes.bsearch_custom({"time":t-0.04},earlier)
	while index<data.notes.size():
		var n=data.notes[index]
		if n.time>t+0.04: break
		var delta=absf(n.time-t)
		if delta<0.003 or (kind==n.type and delta<0.04): return true
		index+=1
	return false

func index_of(item) -> int:
	for i in chosen.size():
		if is_same(chosen[i],item): return i
	return -1

func select(item,extend=false):
	if extend and not accepts(item): return
	var i=index_of(item)
	if not extend: chosen=[item]
	elif i>=0: chosen.remove_at(i)
	else: chosen.append(item)

func remove():
	if chosen.is_empty(): return
	if not editable(chosen): return
	checkpoint("Удалить выделение")
	if chosen.size()==data.notes.size()+data.events.size():
		data.notes.clear()
		data.events.clear()
	else:
		for key in ["notes","events"]:
			data[key]=data[key].filter(func(v): return index_of(v)<0)
	chosen.clear()
	_sync()

func copy_selection():
	if chosen: clipboard=chosen.duplicate(true)

func paste(t:float) -> bool:
	if clipboard.is_empty(): return false
	var start:float=INF
	for x in clipboard: start=minf(x.time,start)
	var batch=fresh_copies(clipboard)
	var anchor=snap(t)
	for x in batch: x.time=anchor+(x.time-start)
	return insert_batch(batch,"Вставить")

func shift(dt:float,row=-1):
	if chosen.is_empty() or not is_finite(dt): return
	for n in chosen: dt=clampf(dt,-n.time,86400.0-n.time)
	var change_row=chosen.size()==1 and chosen[0].type not in DIRECTIONS and row>=0 and row<rows[group_of(chosen[0])] and row!=row_of(chosen[0])
	if absf(dt)<0.00000001 and not change_row: return
	if not editable(chosen): return
	if change_row and not editable([{"type":chosen[0].type,"_l":row}]): return
	checkpoint("Переместить")
	if change_row: set_row(chosen[0],row)
	for n in chosen: n.time+=dt
	_sync()

func mirror_selection(axis:String):
	var changed_notes=chosen.filter(func(n): return n.type in DIRECTIONS and reflected(n.type,axis)!=n.type)
	if not changed_notes: return
	if not editable(changed_notes+changed_notes.map(func(n): return {"type":reflected(n.type,axis)})): return
	checkpoint("Отразить")
	for n in changed_notes: n.type=reflected(n.type,axis)
	_sync()

func edit(item:Dictionary,patch:Dictionary) -> bool:
	if index_of(item)<0: return false
	var candidate=item.merged(patch,true)
	if validate({"events":[candidate]})!="": return false
	if candidate.type in DIRECTIONS and item.type not in DIRECTIONS: return false
	if item.type in DIRECTIONS and candidate.type not in DIRECTIONS: return false
	if not editable([item,candidate]): return false
	checkpoint("Свойства объекта")
	item.merge(patch,true)
	if item.has("_l"): set_row(item,mini(row_of(item),rows[group_of(item)]-1))
	_sync()
	return true

func replace_tracks(notes:Array,events:Array):
	if validate({"notes":notes,"events":events})!="": return false
	if not editable(all_items()) or not editable(notes+events): return false
	checkpoint("Заменить дорожки")
	data.notes=notes.duplicate(true)
	data.events=events.duplicate(true)
	for obj in data.events:
		if obj.has("_l"): set_row(obj,mini(row_of(obj),rows[group_of(obj)]-1))
	chosen.clear()
	_sync()
	return true
