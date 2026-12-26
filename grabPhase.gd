extends SceneTree
var mobile=ResourceLoader.exists("res://mobile.tscn")
var a
var data={}
func _initialize():
	call_deferred("run")
func box(r): return [r.position.x,r.position.y,r.size.x,r.size.y]
func frames(n):
	for i in n: await process_frame
func run():
	a=load("res://mobile.tscn" if mobile else "res://studio/main.tscn").instantiate()
	root.add_child(a)
	await frames(7)
	var m=a.modules
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not m.validate(pkg):
		print(m.error)
		quit(1)
		return
	for k in pkg.files:
		pkg.files[k]=pkg.files[k].replace("if(!slot || w<=0 || h<=0){paint();return}", "if(!slot){g.fillText('PART'+JSON.stringify([id,x,y,w,h]),0,0);paint();g.fillText('ENDPART',0,0);return}")
	m.register(pkg,path,FileAccess.get_sha256(path))
	m.open(pkg.id)
	a.seek_to(1.6)
	var profiles={"Phone":[390,844],"PhoneWide":[844,390],"Tablet":[768,1024],"TabletWide":[1024,768]} if mobile else {"Desktop":[1366,820],"Compact":[768,860]}
	for tag in profiles:
		var v=profiles[tag]
		root.size=Vector2i(v[0],v[1])
		a.doc.chosen.clear()
		a.queue_redraw()
		await frames(23)
		var b=a.board
		var margin=5 if a.size.x<670 or a.slim else 10
		var d={"rect":[margin,b.top+margin,a.size.x-2*margin,a.size.y-b.top-2*margin],"boxes":{},"workers":{}}
		for key in b.boxes:
			if key.begins_with("btn-"): d.boxes[key]=box(b.boxes[key])
		for key in m.workers:
			var w=m.workers[key]
			if not w.visible: continue
			print(tag," ",key," ",w.size," ",w.failure," ",w.canvas.ops.size())
			d.boxes[key]=box(b.boxes[key])
			d.workers[key]={"ops":w.canvas.ops,"rect":box(w.get_rect())}
		if d.workers.has("edit"):
			var edit=m.workers.edit
			a.doc.select(a.doc.data.notes[0])
			a.queue_redraw()
			await frames(12)
			d.workers.edit.note=edit.canvas.ops
			edit.event("pointerdown",{"button":0,"x":edit.size.x*0.75,"y":12})
			await frames(10)
			d.workers.edit.library=edit.canvas.ops
			edit.event("pointerdown",{"button":0,"x":edit.size.x*0.25,"y":12})
			await frames(8)
		data[tag]=d
	var f=FileAccess.open(OS.get_environment("SWME_CAPTURE_DIR")+"/phase-"+("phone" if mobile else "desk")+".json",FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	m.leave()
	await frames(3)
	quit()
