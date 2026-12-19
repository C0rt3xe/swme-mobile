extends RefCounted
## SWME only passes a bounded set of bytes chosen by the user. The module never sees the filenames or the output.
const DIGESTS=["b0eb10b444cabf6cd2027df7d6c077843b41ff3626c77a8a1e9813ab935b9fac","63938513432e59357d581525e937499bda6ac2ef8bee85cff9b142a445ed1891","48d1892809ac34d21aed7b21b3fbf6d6a4273b34a6637215e02f2d8fcefcb38e"]
const Files=preload("res://studio/files.gd")
var h
var owner_id=""
var digest=""
var proc={}
var worker=Thread.new()
var gate=Mutex.new()
var pending=[]
var audio=[]
var ack=false
var keyboard_ok=false
var player
var target
var indicator
var texture
var frames=0
var rate=0
var stopping=false
var chooser
var started=0

func _init(app): h=app
func granted():
	var m=h.modules
	return owner_id!="" and m.available(owner_id) and h.module_name==owner_id and m.hashes[owner_id]==digest and m.access_hash==digest and "apps.dos" in m.registry[owner_id].capabilities and OS.get_name()=="Windows"
func offer(id):
	h.sheet("DOSBox · локальный сеанс",Callable(),"","dos")
	owner_id=id
	digest=h.modules.hashes[id]
	if not granted():
		h.dismiss()
		return
	h.info("Пакет "+id+" запрашивает отдельный сеанс DOS. Выберите собственную программу и файлы данных. Доступны только выбранные файлы. Они копируются в оперативную память. При выходе изменения пропадут.")
	h.info("До 48 файлов, не более 64 МиБ. Один файл EXE или COM и данные WAD, DAT или CFG. Имена в формате 8.3.")
	h.native_button(h.form_stack,"Выбрать файлы…",choose,true)
	h.native_button(h.form_stack,"Проверить DOS без игры",start.bind([]))
	h.native_button(h.form_stack,"Отозвать доступ",revoke)
func revoke():
	h.dismiss()
	h.revoke()
func choose():
	if not granted():return
	if not is_instance_valid(chooser):
		chooser=FileDialog.new()
		chooser.use_native_dialog=true
		chooser.access=FileDialog.ACCESS_FILESYSTEM
		chooser.file_mode=FileDialog.FILE_MODE_OPEN_FILES
		chooser.filters=PackedStringArray(["*.com,*.exe,*.dat,*.cfg,*.wad"])
		h.sheet_back.add_child(chooser)
		chooser.files_selected.connect(selected)
	chooser.popup_centered_ratio(0.8)
func selected(paths):
	if not paths.is_empty():start(paths)
func pack(paths):
	if paths.size()>48:return PackedByteArray()
	var buffer=StreamPeerBuffer.new()
	buffer.put_u8(paths.size())
	var names={}
	var exe=0
	var total=0
	var pattern=RegEx.create_from_string("^[A-Z0-9_]{1,8}[.](EXE|COM|DAT|CFG|WAD)$")
	for path in paths:
		if not path is String or not path.is_absolute_path() or path.replace("\\","/").begins_with("//"):return PackedByteArray()
		var name=path.get_file().to_upper()
		if not pattern.search(name) or names.has(name):return PackedByteArray()
		if name.get_extension() in ["COM","EXE"]:exe+=1
		names[name]=true
		var bytes=Files.read_bytes(path,67108864-total)
		if not bytes:return PackedByteArray()
		total+=bytes.size()
		buffer.put_u8(name.length())
		buffer.put_data(name.to_ascii_buffer())
		buffer.put_u32(bytes.size())
		buffer.put_data(bytes)
	if paths.size()>0 and exe!=1:return PackedByteArray()
	return buffer.data_array
func start(paths):
	if proc or not granted() or h.sheet_type!="dos": return
	var data=pack(paths)
	if not data:
		h.warn("Проверьте имена, количество программ и размер файлов.")
		return
	var base=ProjectSettings.globalize_path("res://runtime/dos/")
	var list=["host.cjs","dos.gz","node.exe"]
	for i in list.size():
		if FileAccess.get_sha256(base.path_join(list[i]))!=DIGESTS[i]:
			h.warn("Состав DOSBox изменён. Нужна исходная сборка.")
			return
	h.pause()
	proc=OS.execute_with_pipe(base.path_join("node.exe"),["--permission","--no-addons","--allow-fs-read="+base.path_join("host.cjs"),"--allow-fs-read="+base.path_join("dos.gz"),base.path_join("host.cjs")],true)
	if not proc:
		h.warn("Не удалось запустить DOSBox")
		return
	for child in h.form_stack.get_children():child.queue_free()
	indicator=h.text_node("Запуск DOSBox…",13,h.accent)
	h.form_stack.add_child(indicator)
	target=TextureRect.new()
	target.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	target.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	target.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	target.custom_minimum_size=Vector2(100,clampf(h.size.y*0.43,120,310))
	h.form_stack.add_child(target)
	for row in [[["←",263],["↑",265],["↓",264],["→",262]],[["Ctrl",341],["Space",32],["Enter",257],["Esc",256]]]:
		var line=h.stack(h.form_stack,true)
		for k in row:
			var key_button=h.native_button(line,k[0],func():pass)
			key_button.focus_mode=Control.FOCUS_NONE
			key_button.button_down.connect(key.bind(k[1],true))
			key_button.button_up.connect(key.bind(k[1],false))
	h.native_button(h.form_stack,"Отозвать доступ и остановить",revoke)
	player=AudioStreamPlayer.new()
	h.sheet_back.add_child(player)
	started=Time.get_ticks_msec()
	stopping=false
	keyboard_ok=false
	frames=0
	if worker.start(pump.bind(proc.stdio,data))!=OK:close()
func pump(pipe,bytes):
	pipe.store_32(bytes.size())
	pipe.store_buffer(bytes)
	pipe.flush()
	while not stopping:
		var op=pipe.get_32()
		if op not in [1,2,3]:return
		var a=pipe.get_32()
		var b=pipe.get_32()
		var size=pipe.get_32()
		if op==1 and (a<=0 or b<=0 or a>2048 or b>1536 or size!=a*b*3):return
		if op==2 and (a<8000 or a>96000 or size>65536 or size%4):return
		if op==3 and size!=0:return
		var raw=PackedByteArray()
		while raw.size()<size and not stopping:
			var buf=pipe.get_buffer(mini(4096,size-raw.size()))
			if not buf:return
			raw.append_array(buf)
		if stopping:return
		gate.lock()
		if op==1:pending=[a,b,raw]
		if op==2 and audio.size()<12: audio.append([a,raw])
		if op==3:ack=true
		gate.unlock()
func tick():
	if not proc:return
	if not granted() or h.sheet_type!="dos":
		close()
		return
	gate.lock()
	var frame=pending
	pending=[]
	var samples=audio
	audio=[]
	keyboard_ok=ack
	gate.unlock()
	if frame:
		var img=Image.create_from_data(frame[0],frame[1],false,Image.FORMAT_RGB8,frame[2])
		if not texture or texture.get_size()!=Vector2(img.get_size()):
			texture=ImageTexture.create_from_image(img)
			target.texture=texture
		else: texture.update(img)
		frames+=1
		indicator.text="DOSBox · Shift + Esc для выхода"
	if keyboard_ok:indicator.text="DOSBox · клавиатура работает"
	for chunk in samples:
		if chunk[0]!=rate:
			rate=chunk[0]
			var gen=AudioStreamGenerator.new()
			gen.mix_rate=rate
			gen.buffer_length=0.35
			player.stream=gen
			player.play()
		var output=player.get_stream_playback()
		if output:
			var values=chunk[1].to_float32_array()
			if output.can_push_buffer(values.size()):
				for value in values:output.push_frame(Vector2(value,value))
	if not worker.is_alive() or (frames==0 and Time.get_ticks_msec()-started>15000):
		indicator.text="Сеанс завершён"
		close()
func key(code,pressed):
	if not proc or not worker.is_alive():return
	proc.stdio.store_32(code)
	proc.stdio.store_32(int(pressed))
	proc.stdio.flush()
func input(e):
	if not proc or not e is InputEventKey:return false
	if e.shift_pressed and e.keycode==KEY_ESCAPE:
		h.dismiss()
		return true
	var map={KEY_LEFT:263,KEY_UP:265,KEY_DOWN:264,KEY_RIGHT:262,KEY_ESCAPE:256,KEY_ENTER:257,KEY_KP_ENTER:257,KEY_SPACE:32,KEY_CTRL:341,KEY_ALT:342,KEY_SHIFT:340,KEY_BACKSPACE:259,KEY_TAB:258}
	var code=map.get(e.keycode,e.keycode)
	if code>=KEY_F1 and code<=KEY_F12: code=290+code-KEY_F1
	if code>0 and code<350 and not e.echo:key(code,e.pressed)
	return true
func close():
	stopping=true
	if proc and OS.is_process_running(proc.pid):OS.kill(proc.pid)
	if worker.is_started():worker.wait_to_finish()
	if is_instance_valid(player):player.stop()
	proc={}
	owner_id=""
	pending=[]
	audio=[]
	ack=false
	chooser=null
	rate=0
	texture=null
