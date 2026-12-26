extends SceneTree
const D=preload("res://studio/design_layout.gd")
var a
var out={}
var mobile=ResourceLoader.exists("res://mobile.tscn")
func _initialize():
	call_deferred("run")
func box(r):
	return [r.position.x,r.position.y,r.size.x,r.size.y]
func snap(f):
	a.dismiss()
	f.call()
	for i in 6: await process_frame
	if not a.open_sheet: print("SKIP ",f);return
	var panel=a.open_sheet
	var growth=maxf(0,a.form_stack.size.y-a.sheet_box.size.y)
	var row={"panel":box(panel.get_rect()),"more":growth,"items":{}}
	for id in D.widgets(a):
		var c=D.widgets(a)[id]
		var rect=Rect2(c.global_position-panel.global_position,c.size)
		if id.begins_with("foot/"): rect.position.y+=growth
		var label=c.text if "text" in c else "PHASE"
		var primary=c is Button and c.get_theme_stylebox("normal") is StyleBoxFlat and c.get_theme_stylebox("normal").bg_color==a.accent
		row.items[id]=[box(rect),c.get_class(),label,primary]
	out[a.sheet_design]=row
	print("MENU ",a.sheet_design," ",panel.size," ",row.items.size())
func run():
	root.size=Vector2i(390,844) if mobile else Vector2i(1366,820)
	a=load("res://mobile.tscn" if mobile else "res://studio/main.tscn").instantiate()
	root.add_child(a)
	for i in 12: await process_frame
	print("app ",a.size," classic ",a.classic)
	var b=a.board
	var m=a.modules
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	await snap(m.install.bind(path))
	for i in [1,2,3]:
		a.consent={"step":i,"id":"sample.module","version":"1.0","summary":"Действия и данные, запрошенные модулем","hash":"SHA-256"}
		await snap(a.permit.bind(i))
	a.consent={}
	m.register(pkg,path,FileAccess.get_sha256(path))
	await snap(m.config.bind(pkg.id))
	await snap(a.modules_menu)
	var other=m.ROOT+"orbit.swmodule"
	var p=JSON.parse_string(FileAccess.get_file_as_string(other))
	m.register(p,other,FileAccess.get_sha256(other))
	await snap(m.config.bind(p.id))
	a.assembly.parts=[{"file":{"payload":{"name":"Фрагмент","start":0.0,"end":4.0}},"at":1.0,"start":0.0,"end":4.0}]
	await snap(a.part_editor.bind(0))
	a.assembly.parts.clear()
	if not mobile:
		await snap(func():
			a.sheet("DOSBox · локальный сеанс")
			a.info("Пакет запрашивает отдельный сеанс DOS. Выберите собственную программу и файлы данных. Доступны только выбранные файлы. Они копируются в оперативную память. При выходе изменения пропадут.")
			a.info("До 48 файлов, не более 64 МиБ. Один файл EXE или COM и данные WAD, DAT или CFG. Имена в формате 8.3.")
			a.menu("Выбрать файлы…",a.dismiss,true)
			a.menu("Проверить DOS без игры",a.dismiss)
			a.menu("Отозвать доступ",a.dismiss))
		a.classic=false
		await snap(a.more_menu)
	await snap(func():
		a.sheet("Модуль отключён")
		a.info("Проверьте версию API и разрешения модуля."))
	a.dismiss()
	var file=FileAccess.open(OS.get_environment("SWME_CAPTURE_DIR")+"/extra-"+("phone" if mobile else "desk")+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
