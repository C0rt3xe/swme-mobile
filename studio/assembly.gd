@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
var parts:Array=[]
var error:=""
var project:=""

# Convert integral floats after JSON.parse to match the web format's checksum.
static func clean(v):
	if v is float and v==floor(v) and absf(v)<9007199254740992.0: return int(v)
	if v is Dictionary:
		var d={}
		for k in v: d[k]=clean(v[k])
		return d
	if v is Array:
		var a=[]
		for x in v: a.append(clean(x))
		return a
	return v

static func canonical(v) -> String:
	return JSON.stringify(clean(v),"",false,true)

static func seal(v:Dictionary) -> Dictionary:
	return {"payload":v,"sha256":canonical(v).sha256_text()}

static func verified(f) -> bool:
	return f is Dictionary and f.get("payload") is Dictionary and f.get("sha256")==canonical(f.payload).sha256_text()

static func uid() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func extract(doc,start:float,end:float,at:float,name:String,author:String,project_id:String):
	var c=doc.data
	var items=[]
	var links=[]
	var clock={"unit":"s","bpm":c.bpm,"offset":c.gridOffset,"travelMs":c.noteTravelTime,"division":doc.division}
	if c.get("timing",[]).size()>1: clock.timing=c.timing.duplicate(true)
	var next_back=null
	for key in ["notes","events"]:
		for n in c[key]:
			if n.time<start or n.time>=end: continue
			var kind="note" if key=="notes" else ("fx" if n.type in Core.FX else "event")
			var item={"id":uid(),"kind":kind,"data":n.duplicate(true)}
			item.data.erase("_l")
			item.data.erase("_locked")
			item.data.erase("_group")
			items.append(item)
	if items.is_empty() or at<0 or start<0 or end<=start: return {}
	var until=INF
	for i in range(items.size()-1,-1,-1):
		var n=items[i]
		if n.data.type=="REVERSE_BACK":
			next_back=n.id
			until=n.data.time
		if n.data.type=="REVERSE":
			var linked=until>n.data.time and doc.beat_at(until)-doc.beat_at(n.data.time)<=128.0
			links.append({"from":n.id,"to":next_back if linked else null})
	return seal({"format":"SWME.Part","version":2 if clock.has("timing") else 1,"id":uid(),"revision":1,"modified":Time.get_datetime_string_from_system(true)+"Z","project":project_id,"author":author,"name":name,"origin":{"title":c.title if c.title else "Untitled","artist":c.artist},"start":start,"end":end,"at":at,"clock":clock,"audio":null,"items":items,"links":links})

static func good_part(f) -> bool:
	if not verified(f): return false
	var d=f.payload
	if d.get("format")!="SWME.Part" or (d.get("version")!=1 and d.get("version")!=2) or not d.get("items") is Array or not d.get("clock") is Dictionary: return false
	for k in ["name","project","author","id"]:
		if not d.get(k) is String or d[k].strip_edges()=="": return false
	for k in ["start","end","at"]:
		if not Core.number(d.get(k)) or d[k]<0: return false
	if d.end<=d.start or d.clock.get("unit")!="s": return false
	for k in ["bpm","offset","travelMs"]:
		if not Core.number(d.clock.get(k)): return false
	if d.clock.bpm<=0 or d.clock.travelMs<=0: return false
	if d.version==2 and (not Core.valid_timing(d.clock.get("timing")) or d.clock.timing[0].time!=d.clock.offset or d.clock.timing[0].bpm!=d.clock.bpm): return false
	if d.version==1 and d.clock.has("timing"): return false
	for item in d.items:
		if not item is Dictionary or not item.get("kind") in ["note","event","fx"] or Core.validate({"notes":[item.get("data")]})!="": return false
		if item.data.time<d.start or item.data.time>=d.end: return false
		if (item.kind=="note")!=(item.data.type in Core.DIRECTIONS): return false
	return true

func include(f) -> bool:
	error="Неверный формат или контрольная сумма"
	if not verified(f): return false
	var d=f.payload
	if d.get("format")=="SWME.Assembly" and d.get("version")==1:
		if not d.get("parts") is Array or not d.get("project") is String: return false
		for row in d.parts:
			if not row is Dictionary or not good_part(row.get("file")): return false
			for k in ["start","end","at"]:
				if not Core.number(row.get(k)) or row[k]<0: return false
			if row.end<=row.start or row.start<row.file.payload.start or row.end>row.file.payload.end: return false
		parts=d.parts.duplicate(true)
		project=d.project
	elif good_part(f):
		for p in parts:
			if p.file.payload.id==d.id:
				error="Эта часть уже добавлена"
				return false
		if parts.is_empty(): project=d.project
		parts.append({"file":f,"start":d.start,"end":d.end,"at":d.at})
	else: return false
	error=""
	return true

func package() -> Dictionary:
	return seal({"format":"SWME.Assembly","version":1,"project":project,"parts":parts,"log":[]})

func merge(doc) -> bool:
	if parts.is_empty():
		error="Добавьте части"
		return false
	var notes=[]
	var events=[]
	var unique={}
	var audio_hash=""
	var clock=parts[0].file.payload.clock
	for row in parts:
		var d=row.file.payload
		if d.get("audio") is Dictionary:
			var h=d.audio.get("sha256","")
			if audio_hash and h!=audio_hash:
				error="У частей разные фонограммы"
				return false
			audio_hash=h
		for k in ["bpm","offset","travelMs","timing"]:
			if d.clock.get(k)!=clock.get(k):
				error="Не совпадают параметры сетки или время полёта"
				return false
		for it in d.items:
			var obj=it.data.duplicate(true)
			if obj.time<row.start or obj.time>=row.end: continue
			obj.time+=row.at-row.start
			var tag=obj.type+"@"+str(roundi(obj.time*1000000))
			if unique.has(tag):
				error="Пересечение "+obj.type+" · "+str(obj.time)+" с"
				return false
			unique[tag]=true
			if it.kind=="note": notes.append(obj)
			else: events.append(obj)
	if not doc.replace_tracks(notes,events):
		error="Часть выходит за границы карты"
		return false
	doc.data.bpm=clock.bpm
	doc.data.gridOffset=clock.offset
	doc.data.noteTravelTime=clock.travelMs
	doc.data.timing=clock.get("timing",[]).duplicate(true)
	doc._sync()
	error=""
	return true
