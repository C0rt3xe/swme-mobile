@tool
extends RefCounted
const Core=preload("res://studio/core.gd")
const MAX_BYTES=160*1024*1024
var error:=""
var entries:Dictionary={}
var stream:AudioStream
var picture:Texture2D

static func read_bytes(path:String,limit=MAX_BYTES) -> PackedByteArray:
	var f=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()>limit: return PackedByteArray()
	return f.get_buffer(f.get_length())

static func parse_json(bytes:PackedByteArray):
	if bytes.is_empty(): return null
	var doc=JSON.new()
	if doc.parse(bytes.get_string_from_utf8().trim_prefix("﻿"))!=OK: return null
	return doc.data

static func safe_name(n:String) -> bool:
	return not n.is_empty() and not n.is_absolute_path() and not n.contains("\\") and not n.contains(":") and not ".." in n.split("/") and n.length()<512

static func zip_safe(path:String) -> bool:
	var f=FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()<22 or f.get_length()>MAX_BYTES: return false
	var n=mini(f.get_length(),65557)
	f.seek_end(-n)
	var tail=f.get_buffer(n)
	var index=n-22
	while index>=0 and tail.decode_u32(index)!=0x06054b50: index-=1
	if index<0: return false
	var count=tail.decode_u16(index+10)
	var pos=tail.decode_u32(index+16)
	if count<1 or count>4096 or pos>=f.get_length(): return false
	var size=0
	for i in count:
		if pos+46>f.get_length(): return false
		f.seek(pos)
		var head=f.get_buffer(46)
		if head.decode_u32(0)!=0x02014b50 or head.decode_u16(8)&1: return false
		size+=head.decode_u32(24)
		if size>MAX_BYTES: return false
		pos+=46+head.decode_u16(28)+head.decode_u16(30)+head.decode_u16(32)
	return true

func open(path:String,doc) -> bool:
	error="Не удалось прочитать карту"
	var raw
	var metadata={}
	var cache={}
	var next_stream:AudioStream
	var image:Texture2D
	if path.get_extension().to_lower()=="json":
		raw=parse_json(read_bytes(path,32*1024*1024))
	else:
		if not zip_safe(path):
			error="Повреждённый или слишком большой ZIP"
			return false
		var z=ZIPReader.new()
		if z.open(path)!=OK: return false
		var used=0
		for key in z.get_files():
			if not safe_name(key) or cache.has(key):
				z.close()
				return false
			if key.ends_with("/"): continue
			var bytes=z.read_file(key)
			used+=bytes.size()
			if used>MAX_BYTES:
				z.close()
				return false
			cache[key]=bytes
		z.close()
		if not cache.has("chart.json"): return false
		raw=parse_json(cache["chart.json"])
		cache.erase("chart.json")
		if cache.has("meta.json"):
			metadata=parse_json(cache["meta.json"])
			if not metadata is Dictionary: return false
			cache.erase("meta.json")
	error=Core.validate(raw)
	if error!="": return false
	var name=raw.get("audioFile","")
	for k in cache:
		if not cache.has(name) and k.get_extension().to_lower() in ["mp3","ogg"]: name=k
		if not image and k.get_file().get_basename().to_lower() in ["bg","background","cover"]:
			var img=Image.new()
			var e=ERR_INVALID_DATA
			if k.get_extension().to_lower()=="png": e=img.load_png_from_buffer(cache[k])
			elif k.get_extension().to_lower() in ["jpg","jpeg"]: e=img.load_jpg_from_buffer(cache[k])
			if e==OK and img.get_width()*img.get_height()<=16000000: image=ImageTexture.create_from_image(img)
	if cache.has(name):
		next_stream=decode(name,cache[name])
		if next_stream==null:
			error="Не удалось декодировать звук"
			return false
		raw.audioFile=name
		raw.audioFormat=name.get_extension().to_lower()
	if not doc.load_map(raw,metadata): return false
	entries=cache
	stream=next_stream
	picture=image
	error=""
	return true

static func decode(name,bytes):
	if bytes.is_empty(): return null
	match name.get_extension().to_lower():
		"mp3": return AudioStreamMP3.load_from_buffer(bytes)
		"ogg": return AudioStreamOggVorbis.load_from_buffer(bytes)
	return null

func audio(path:String,doc) -> bool:
	var bytes=read_bytes(path,120*1024*1024)
	var snd=decode(path,bytes)
	if not snd or snd.get_length()<=0:
		error="Нужен аудиофайл MP3 или OGG"
		return false
	var name="audio."+path.get_extension().to_lower()
	var prev=doc.data.get("audioFile","")
	if prev.get_extension().to_lower() in ["ogg","mp3"]: entries.erase(prev)
	entries[name]=bytes
	stream=snd
	doc.data.audioFile=name
	doc.data.audioFormat=name.get_extension()
	doc.dirty=true
	doc.history.clear()
	doc.future.clear()
	return true

static func staging(path:String)->String:
	if path.begins_with("content://"):return "user://out-"+str(Time.get_ticks_usec())+".tmp"
	return path+".part-"+str(Time.get_ticks_usec())

static func write_uri(temp:String,path:String)->bool:
	var src=FileAccess.open(temp,FileAccess.READ)
	if not src or not src.get_length():return false
	var dst=FileAccess.open(path,FileAccess.WRITE)
	if not dst:return false
	var remaining=src.get_length()
	while remaining>0:
		var buf=src.get_buffer(mini(remaining,262144))
		if not buf or not dst.store_buffer(buf):return false
		remaining-=buf.size()
	dst.flush()
	var ok=dst.get_error()==OK and dst.get_position()==src.get_length()
	dst.close()
	return ok

static func atomic_replace(temp:String,path:String) -> bool:
	var a=ProjectSettings.globalize_path(temp)
	if path.begins_with("content://"):
		var ok=write_uri(temp,path)
		DirAccess.remove_absolute(a)
		return ok
	var b=ProjectSettings.globalize_path(path)
	if DirAccess.rename_absolute(a,b)==OK: return true
	if FileAccess.file_exists(a): DirAccess.remove_absolute(a)
	return false

static func save_text(path:String,text:String) -> bool:
	var temp=staging(path)
	var f=FileAccess.open(temp,FileAccess.WRITE)
	if not f: return false
	f.store_string(text)
	var good=f.get_error()==OK
	f.close()
	return good and atomic_replace(temp,path)

func save(path:String,doc) -> bool:
	error="Ошибка записи. Проверьте место и права на папку"
	var chart=doc.game_chart()
	var metadata=doc.meta.duplicate(true)
	if doc.rows!=[1,1]:
		metadata.swmeEditorRows={"version":1,"counts":doc.rows,"offsets":doc.data.events.map(func(o):return doc.row_of(o))}
	metadata.title=chart.title
	metadata.artist=chart.artist
	var json=JSON.stringify(chart,"",false,true)
	if path.get_extension().to_lower()=="json":
		return save_text(path,json)
	var temp=staging(path)
	var z=ZIPPacker.new()
	if z.open(temp)!=OK: return false
	var all=entries.duplicate()
	all["chart.json"]=json.to_utf8_buffer()
	all["meta.json"]=JSON.stringify(metadata,"",false,true).to_utf8_buffer()
	var total=0
	for key in all:
		total+=all[key].size()
		if total>MAX_BYTES or not safe_name(key) or z.start_file(key)!=OK or z.write_file(all[key])!=OK or z.close_file()!=OK:
			z.close()
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
			return false
	if z.close()!=OK or not zip_safe(temp): return false
	if not atomic_replace(temp,path): return false
	error=""
	return true

static func waveform(sound:AudioStream) -> PackedFloat32Array:
	var result=PackedFloat32Array()
	if not sound: return result
	var play=sound.instantiate_playback()
	if not play: return result
	var length=sound.get_length()
	var frames=clampi(roundi(length*AudioServer.get_mix_rate()),1,AudioServer.get_mix_rate()*900)
	var step=maxi(128,ceili(float(frames)/2400))
	play.start()
	for i in range(0,frames,step):
		var samples=play.mix_audio(1.0,step)
		var peak=0.0
		for j in range(0,samples.size(),4):
			peak=maxf(peak,absf(samples[j].x))
		result.append(peak)
		if not play.is_playing(): break
	play.stop()
	return result
static func analyze(sound):
	# Three envelope followers for attacks. 5 ms bins, a short hold after a peak.
	var bins=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	var rate=AudioServer.get_mix_rate()
	var play=sound.instantiate_playback()
	var wave=PackedFloat32Array()
	var peaks=[PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array(),PackedFloat32Array()]
	if not play:return [wave,peaks]
	var count=minf(900.0,sound.get_length())*rate
	var hop=maxi(8,roundi(rate*0.005))
	var step=maxi(1,ceili(count/2400.0/hop))
	var low=0.0
	var mid=0.0
	var peak=0.0
	var a=1.0-exp(-TAU*170*3/rate)
	var b=1.0-exp(-TAU*2600*3/rate)
	play.start()
	for pos in range(0,int(count),hop*40):
		var frames=play.mix_audio(1.0,mini(hop*40,int(count)-pos))
		for start in range(0,frames.size(),hop):
			var env=[0.0,0.0,0.0,0.0]
			for i in range(start,mini(frames.size(),start+hop),3):
				var v=(frames[i].x+frames[i].y)*0.5
				low+=a*(v-low)
				mid+=b*(v-mid)
				env[0]=maxf(env[0],absf(v))
				env[1]=maxf(env[1],absf(low))
				env[2]=maxf(env[2],absf(mid-low))
				env[3]=maxf(env[3],absf(v-mid))
			for k in 4: bins[k].append(env[k])
			peak=maxf(peak,env[0])
			if bins[0].size()%step==0:
				wave.append(peak)
				peak=0
		if not play.is_playing():break
	play.stop()
	if bins[0].size()%step:wave.append(peak)
	for k in 4:
		var values=bins[k]
		var avg=0.0
		var last=-80
		for i in range(1,values.size()-1):
			var v=values[i]
			if v>maxf(0.035,avg*1.38) and v>=values[i+1] and v>values[i-1] and i-last>=13:
				peaks[k].append(float(i*hop)/rate)
				last=i
			avg+=0.12*(v-avg)
	return [wave,peaks]
