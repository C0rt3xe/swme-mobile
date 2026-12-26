extends Control
## A panel owns one QuickJS process. Only bounded JSON display lists cross the pipe.
const Draw=preload("res://studio/display_list.gd")
const Core=preload("res://studio/core.gd")
var runner={}
var thread=Thread.new()
var busy=false
var since=0
var inbox=[]
var response
var gate=Mutex.new()
var wake=Semaphore.new()
var outbound
var quitting=false
var failure=""
var entry=""
var owner_id=""
var host
var canvas
var revision=-1
var prev_size=Vector2.ZERO
var design_controls={}
var sent_controls={}
var signature=""
var last_play=-1
var last_sent=0
var errors=0
var received=0
var init_pending=true
var paused=false
var security_tag=""
var budget_time=0
var budget=0
var allowed=false
var credits=0
var spent=false
var special=false
var deadline=0
var gesture_revision=-1
var pressed=false

func launch(bridge,node,source,tag):
	host=bridge
	owner_id=node.module
	security_tag=tag
	entry=source
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	clip_contents=true
	canvas=Draw.new()
	canvas.host=host.h
	add_child(canvas)
	canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bootstrap=FileAccess.get_file_as_string("res://runtime/bridge.js")
	if OS.has_feature("android"):
		var bridge_api=Engine.get_singleton("JavaClassWrapper")
		var native=bridge_api.wrap("studio.swme.RuntimeBridge") if bridge_api else null
		if not native or thread.start(mobile_pump.bind(native,bootstrap,source))!=OK: fail("Нет Android-библиотеки модулей")
		return
	var path=ProjectSettings.globalize_path("res://runtime/swme-js.exe")
	if OS.get_name()!="Windows" or FileAccess.get_sha256(path)!=host.BINARY_HASH:
		failure="Нет проверенного движка QuickJS для этой платформы"
		return
	runner=OS.execute_with_pipe(path,[],true)
	if runner.is_empty():
		failure="Не удалось запустить QuickJS"
		return
	if thread.start(pump.bind(runner.stdio,bootstrap,source))!=OK: fail("Нет рабочего потока")

func packet(pipe,value):
	var bytes=value.to_utf8_buffer()
	pipe.store_32(bytes.size())
	pipe.store_buffer(bytes)
	pipe.flush()

func pump(pipe,bootstrap,script):
	packet(pipe,bootstrap)
	packet(pipe,script)
	while true:
		wake.wait()
		gate.lock()
		var close=quitting
		var payload=outbound
		outbound=null
		gate.unlock()
		if close: break
		if payload.length()>14000000: break
		packet(pipe,payload)
		var n=pipe.get_32()
		if n<=0 or n>2097152: break
		var data=PackedByteArray()
		while data.size()<n:
			var buf=pipe.get_buffer(mini(4096,n-data.size()))
			if not buf: return
			data.append_array(buf)
		var v=JSON.parse_string(data.get_string_from_utf8())
		if not v is Dictionary: break
		var done=v.has("error")
		gate.lock()
		response=v
		gate.unlock()
		if done: break

func close():
	gate.lock()
	quitting=true
	gate.unlock()
	wake.post()
	if runner and OS.is_process_running(runner.pid): OS.kill(runner.pid)
	if thread.is_started(): thread.wait_to_finish()
	runner={}
	host=null
func _exit_tree():
	if host: close()
func fail(message):
	failure=message
	close()
	hide()
	if canvas and canvas.host: canvas.host.queue_redraw()

func event(kind,value):
	if failure or not host: return
	if kind=="pointermove" and inbox and inbox.back()[0]==kind: inbox.pop_back()
	if inbox.size()>=96: return
	inbox.append([kind,value,Time.get_ticks_msec(),host.h.doc.revision])

func tick(now):
	if failure or not host: return
	if busy:
		gate.lock()
		var msg=response
		response=null
		gate.unlock()
		if msg==null:
			if not thread.is_alive() or now-since>3000: fail("Модуль остановлен по тайм-ауту")
			return
		busy=false
		if msg.has("error") or not msg.get("calls") is Array or msg.calls.size()>40:
			fail("Ошибка JavaScript или превышен лимит выполнения")
			return
		if msg.get("ops")!=null:
			if not canvas.accept_frame(msg.ops):
				fail("Неверные команды рисования")
				return
			received+=1
		if now-budget_time>1000:
			budget=0
			budget_time=now
		budget+=msg.calls.size()
		if budget>160:
			fail("Превышен лимит запросов")
			return
		for c in msg.calls:
			if not host or not is_visible_in_tree(): return
			if c is Dictionary and c.get("op") is String:
				var result=host.dispatch(self,c)
				if result: event("result",result)
	if not host or not is_visible_in_tree() or host.h.open_sheet or host.h.dialog.visible: return
	var h=host.h
	var batch=[]
	if size!=prev_size or design_controls!=sent_controls:
		prev_size=size
		sent_controls=design_controls
		var metrics={"width":size.x,"height":size.y,"scale":1}
		if design_controls: metrics.controls=design_controls
		batch.append(["resize",metrics])
	var sig=host.state_tag
	var full=init_pending or revision!=h.doc.revision
	if full or signature!=sig or (last_play!=h.time and (not h.playing or now-last_sent>=30)):
		var topic="init" if init_pending else ("chart" if full else ("selection" if signature!=sig else "playback"))
		var state=host.snapshot(owner_id,topic,full)
		if not state: return
		batch.append(["state",state])
		revision=h.doc.revision
		init_pending=false
		signature=sig
		last_play=h.time
		last_sent=now
	if inbox:
		batch.append_array(inbox)
		inbox=[]
	if not batch: return
	# Only a batch containing host input carries authority. Never trust a JS timestamp.
	allowed=false
	for item in batch:
		if item.size()!=4: continue
		var kind=item[0]
		if kind=="pointerdown" or kind=="wheel":
			credits=5
			spent=false
			special=false
			gesture_revision=item[3]
			if kind=="pointerdown": pressed=true
		if kind=="wheel" or (pressed and kind in ["pointerdown","pointermove","pointerup"]):
			deadline=item[2]+850
			allowed=true
		if kind in ["pointerup","pointercancel"]: pressed=false
		if kind=="pointercancel": allowed=false
		item.resize(2)
	# The UI owns the chart. Only immutable text crosses into the pipe thread.
	var payload=JSON.stringify(batch,"",false)
	gate.lock()
	outbound=payload
	gate.unlock()
	since=now
	busy=true
	wake.post()
func mobile_pump(native,bootstrap,script):
	if not native.begin(bootstrap,script): return
	while true:
		wake.wait()
		gate.lock()
		var stop=quitting
		var payload=outbound
		outbound=null
		gate.unlock()
		if stop or not payload is String or payload.length()>14000000: break
		var msg=native.render(payload)
		if not msg is String or msg.is_empty(): break
		var v=JSON.parse_string(msg)
		if not v is Dictionary:break
		gate.lock()
		response=v
		gate.unlock()
	native.shutdown()
