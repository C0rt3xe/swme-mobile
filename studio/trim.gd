extends RefCounted
## Render a new, independent .swmap from a time range. The open document is never modified.
const Files=preload("res://studio/files.gd")
const Core=preload("res://studio/core.gd")
const HASH="7e4bad1c3f0bbb3ea8fe5096282b9464aca1c677177c03bd49eb00c5317b0730"
var h
var thread:Thread
var begin=0.0
var end=0.0
var proc={}
var output=""
var abort=false
func _init(app): h=app
func form():
	if thread:
		h.notify("Запись фрагмента ещё идёт")
		return
	if not h.has_sound:
		h.notify("Сначала загрузите MP3 или OGG")
		return
	h.sheet("Обрезать аудио и карту",func():
		begin=h.num("a")
		end=h.num("b")
		if not (begin>=0 and end<=h.duration+0.001 and end-begin>=0.1 and end-begin<=900):
			return h.warn("Выберите от 0,1 с до 15 минут внутри песни.")
		h.file_dialog("cut")
		return true
	,"Сохранить копию")
	h.info("Будет создана отдельная карта .swmap со звуком OGG. Ноты, события и точки темпа сдвинутся к новому началу. Открытая карта останется без изменений.")
	h.entry("a","От, с",String.num(h.time,6))
	h.entry("b","До, с",String.num(minf(h.duration,h.time+900.0),6))
func segment(d,a,b):
	var chart=d.data.duplicate(true)
	for lane in ["notes","events"]:
		chart[lane]=[]
		for o in d.data[lane]:
			var length=Core.length_of(o)
			if o.time>=b or (o.time<a and o.time+length<=a): continue
			var copy=o.duplicate(true)
			copy.time=maxf(0,o.time-a)
			if length>0 and (o.time<a or o.time+length>b):
				copy.duration=snappedf(minf(o.time+length,b)-maxf(o.time,a),0.000001)
				if copy.duration<=0: continue
			chart[lane].append(copy)
	var first=d.segment(a)
	var next=d.time_at(ceil(d.beat_at(a)-0.0000001))
	var pts=[]
	for pt in d.points():
		if pt.time>a and pt.time<b: pts.append({"time":pt.time-a,"bpm":pt.bpm})
	chart.gridOffset=maxf(0,next-a) if next<b and (not pts or next-a<pts[0].time-0.000001) else 0.0
	chart.bpm=first.bpm
	pts.push_front({"time":chart.gridOffset,"bpm":first.bpm})
	chart.timing=pts
	if chart.get("backgroundFile","") is String and chart.get("backgroundFile","").get_extension()=="ogv":chart.backgroundStart=a+(chart.get("backgroundStart",0) if Core.number(chart.get("backgroundStart")) else 0)
	chart.audioFile="swme-cut.ogg"
	chart.audioFormat="ogg"
	return chart
func start(path):
	if thread or not h.has_sound or not (begin>=0 and end<=h.duration+0.001 and end-begin>=0.1 and end-begin<=900): return false
	if h.path_now and path.simplify_path().to_lower()==h.path_now.simplify_path().to_lower():
		h.notify("Выберите другое имя для копии")
		return false
	var exe=ProjectSettings.globalize_path("res://runtime/swme-ogg.exe")
	var mobile=OS.has_feature("android")
	if not mobile and FileAccess.get_sha256(exe)!=HASH:
		h.notify("Кодировщик OGG недоступен")
		return false
	var d=Core.new()
	var metadata=h.doc.meta.duplicate(true)
	metadata.erase("swmeDocument")
	if metadata.has("swmeMarks"):
		metadata.swmeMarks=metadata.swmeMarks.filter(func(m):return m.time>=begin and m.time<end)
		for mark in metadata.swmeMarks: mark.time-=begin
	if not d.load_map(segment(h.doc,begin,end),metadata):
		h.notify("Ошибка границ карты")
		return false
	var files=Files.new()
	files.entries=h.files.entries.duplicate()
	files.entries.erase(h.doc.data.get("audioFile",""))
	var pipe
	if mobile:
		var api=Engine.get_singleton("JavaClassWrapper")
		pipe=api.wrap("studio.swme.RuntimeBridge") if api else null
		if not pipe: return false
	else:
		proc=OS.execute_with_pipe(exe,[],true)
		if not proc: return false
		pipe=proc.stdio
	output=path
	abort=false
	thread=Thread.new()
	if thread.start(render.bind(h.audio.stream,pipe,d,files,begin,end,path),Thread.PRIORITY_LOW)!=OK:
		close()
		return false
	h.notify("Записываю фрагмент…")
	return true
func render(stream,pipe,d,files,a,b,path):
	var play=stream.instantiate_playback()
	var rate=AudioServer.get_mix_rate()
	if not play or rate<16000 or rate>96000: return false
	var mobile=OS.has_feature("android")
	if mobile:
		if not pipe.startAudio(rate):return false
	else:pipe.store_32(rate)
	var left=roundi((b-a)*rate)
	play.start(a)
	while left>0 and not abort:
		var count=mini(4096,left)
		var samples=play.mix_audio(1.0,count)
		if samples.size()!=count:
			abort=true
			break
		if mobile:
			if not pipe.appendAudio(Marshalls.raw_to_base64(samples.to_byte_array())):
				abort=true
				break
		else:
			pipe.store_32(count)
			pipe.store_buffer(samples.to_byte_array())
		left-=count
	play.stop()
	var encoded=PackedByteArray()
	if mobile:
		var result=pipe.endAudio(abort)
		if not result or abort:return false
		encoded=Marshalls.base64_to_raw(result)
	else:
		if abort: return false
		pipe.store_32(0)
		pipe.flush()
		var n=pipe.get_32()
		if n<32 or n>115343360: return false
		while encoded.size()<n and not abort:
			var data=pipe.get_buffer(mini(4096,n-encoded.size()))
			if not data: return false
			encoded.append_array(data)
	if abort: return false
	var track=Files.decode("swme-cut.ogg",encoded)
	if not track or absf(track.get_length()-(b-a))>0.08: return false
	files.entries["swme-cut.ogg"]=encoded
	return files.save(path,d)
func tick():
	if not thread or thread.is_alive(): return
	var ok=thread.wait_to_finish()
	thread=null
	if proc and OS.is_process_running(proc.pid): OS.kill(proc.pid)
	proc={}
	h.notify("Сохранена копия   ·   "+output.get_file() if ok else "Не удалось записать фрагмент")
func close():
	abort=true
	if proc and OS.is_process_running(proc.pid): OS.kill(proc.pid)
	if thread and thread.is_started(): thread.wait_to_finish()
	thread=null
	proc={}
