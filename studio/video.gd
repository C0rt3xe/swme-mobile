extends RefCounted
## Media from the active map. The audio clock remains authoritative.
const Files=preload("res://studio/files.gd")
const FFMPEG="3256173f3f8bffd7df12227c68adf68025edb1832273a9530688a7bb1ed8edec"
const MAX=112*1024*1024
var h
var player
var temp=""
var job
var nonce=""
var with_audio=false
var generation=0
var snapshot=""
var pending=0
var movie=""
var failed=false
var source=""
func _init(app):h=app
func binary():
	return ProjectSettings.globalize_path("res://project.godot").get_base_dir().get_base_dir().path_join("Engine/tools/ffmpeg.exe")
static func pages(bytes):
	var pos=0
	var serial=-1
	var video=false
	var track=PackedByteArray()
	var count=0
	while pos+27<=bytes.size():
		if bytes.decode_u32(pos)!=0x5367674f or bytes[pos+4]!=0: return {}
		var n=int(bytes[pos+26])
		var body=pos+27+n
		if body>bytes.size():return {}
		var end=body
		for i in n:end+=bytes[pos+27+i]
		if end>bytes.size():return {}
		var tag=bytes.decode_u32(pos+14)
		if bytes[pos+5]&2 and end>=body+7:
			var sig=bytes.slice(body,body+7).hex_encode()
			if sig=="01766f72626973" and serial==-1:serial=tag
			if sig=="807468656f7261":
				if end<body+42:return {}
				var w=bytes[body+10]*256+bytes[body+11]
				var ht=bytes[body+12]*256+bytes[body+13]
				if w<=0 or ht<=0 or w>240 or ht>240 or w*ht>33000:return {}
				video=true
		if serial==tag:track.append_array(bytes.slice(pos,end))
		pos=end
		count+=1
		if count>80000:return {}
	return {"audio":track} if video and pos==bytes.size() else {}
func reset():
	generation+=1
	if is_instance_valid(player):
		player.stop()
		player.stream=null
		player.queue_free()
	player=null
	remove_temp(temp)
	temp=""
	movie=""
func remove_temp(path):
	if path.begins_with("user://swme-video-") and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
func open_map():
	reset()
	var key=h.doc.data.get("backgroundFile","")
	if not key is String or not h.files.entries.has(key) or key.get_extension().to_lower()!="ogv": return
	var data=h.files.entries[key]
	if pages(data).is_empty():
		h.notify("Фон OGV повреждён или превышает лимит")
		return
	temp="user://swme-video-"+str(Time.get_ticks_usec())+".ogv"
	var out=FileAccess.open(temp,FileAccess.WRITE)
	if not out or not out.store_buffer(data):
		h.notify("Недостаточно места для фонового видео")
		reset()
		return
	out.close()
	movie=key
func texture():
	if not movie:return h.files.picture
	if not is_instance_valid(player):
		player=VideoStreamPlayer.new()
		player.position=Vector2(-12000,-12000)
		player.expand=true
		player.mouse_filter=Control.MOUSE_FILTER_IGNORE
		player.volume_db=-100
		var clip=VideoStreamTheora.new()
		clip.file=temp
		player.stream=clip
		h.add_child(player)
		player.play()
		player.paused=true
		sync(true)
	var tex=player.get_video_texture()
	return tex if tex else h.files.picture
func sync(force=false):
	if not is_instance_valid(player): return
	if not h.game_panel.visible:
		player.paused=true
		return
	var sec=h.time+float(h.doc.data.get("backgroundStart",0))
	var length=player.get_stream_length()
	if length>0:sec=fposmod(sec,length)
	if not player.is_playing():player.play()
	if force or absf(player.stream_position-sec)>0.11 or not h.playing and absf(player.stream_position-sec)>0.01:player.stream_position=sec
	player.paused=not h.playing
func choose(path):
	h.sheet("Видео карты")
	h.info("Сохранить фон в OGV. Музыку можно оставить или заменить звуком из видео. Замена фонограммы очистит историю правок.")
	h.menu("Только фон",import_media.bind(path,false),true)
	h.menu("Фон и музыка",import_media.bind(path,true))
func import_media(path,use_audio):
	if job:
		h.notify("Дождитесь текущего преобразования")
		return
	if path.get_extension().to_lower()=="ogv":
		apply(Files.read_bytes(path,MAX),use_audio)
		return
	var exe=binary()
	if OS.get_name()!="Windows" or not FileAccess.file_exists(exe) or FileAccess.get_sha256(exe)!=FFMPEG:
		h.notify("Нужен кодировщик Windows. Выберите OGV.")
		return
	if not path.is_absolute_path() or path.replace("\\","/").begins_with("//"):return
	nonce="user://swme-video-convert-"+str(Time.get_ticks_usec())+".ogv"
	source=path
	with_audio=use_audio
	pending=generation
	snapshot=str(h.doc.revision)
	job=Thread.new()
	var args=["-nostdin","-loglevel","error","-protocol_whitelist","file","-format_whitelist","mov,matroska,webm,avi","-i",path,"-map","0:v:0","-map","0:a:0?","-t","900","-threads","2","-vf","scale=720:1280:force_original_aspect_ratio=decrease:force_divisible_by=2","-pix_fmt","yuv420p","-c:v","libtheora","-q:v","6","-c:a","libvorbis","-q:a","5","-fs",str(MAX),"-f","ogv",ProjectSettings.globalize_path(nonce)]
	if not use_audio:args.insert(args.size()-1,"-an")
	if job.start(convert.bind(exe,args),Thread.PRIORITY_LOW)!=OK:
		job=null
		h.notify("Не удалось запустить обработку")
		return
	h.notify("Преобразую видео…")
static func convert(exe,args):
	return OS.execute(exe,args,[],false,false)
func tick():
	if job and not job.is_alive():
		var code=job.wait_to_finish()
		job=null
		if generation!=pending or snapshot!=str(h.doc.revision):h.notify("Карта изменилась, импорт отменён")
		elif code!=0:h.notify("Не удалось преобразовать видео")
		else:apply(Files.read_bytes(nonce,MAX),with_audio)
		remove_temp(nonce)
	sync()
func apply(data,use_audio):
	var media=pages(data)
	if not media:
		h.notify("Выберите корректное видео OGV Theora до 112 МиБ")
		return false
	var stream
	if use_audio:
		stream=Files.decode("audio.ogg",media.audio)
		if not stream:
			h.notify("Не найдена звуковая дорожка Vorbis")
			return false
	var entries=h.files.entries.duplicate()
	var old=h.doc.data.get("backgroundFile","")
	if old is String and old.get_extension().to_lower()=="ogv":entries.erase(old)
	entries["bg.ogv"]=data
	if use_audio:
		entries.erase(h.doc.data.get("audioFile",""))
		entries["video-audio.ogg"]=media.audio
	var total=0
	for key in entries: total+=entries[key].size()
	if total>Files.MAX_BYTES-4194304:
		h.notify("Слишком много данных для карты")
		return false
	h.pause()
	h.files.entries=entries
	h.doc.data.backgroundFile="bg.ogv"
	h.doc.data.erase("backgroundStart")
	if use_audio:
		h.files.stream=stream
		h.doc.data.audioFile="video-audio.ogg"
		h.doc.data.audioFormat="ogg"
		h.time=0.0
		h.use_sound()
	h.doc.history.clear()
	h.doc.future.clear()
	h.doc._sync()
	open_map()
	h.notify("Видео добавлено")
	return true
func close():
	reset()
	if job:job.wait_to_finish()
	job=null
	remove_temp(nonce)
