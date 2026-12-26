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
	a.doc.chosen.clear()
	for f in [a.file_menu,a.settings,a.project_form,a.more_menu,a.modules_menu,a.slots_menu,a.tempo_form.bind([{"time":0.0,"bpm":120.0},{"time":4.0,"bpm":126.0}]),a.rhythm,a.tap_form,a.spectrum.sync_grid,a.spectrum.generator,a.cutter.form,a.guide,a.show_report,a.part_editor,a.video.choose.bind("demo.mp4"),a.palette_menu,a.palette_menu.bind(true),a.favorite_menu,a.rows_menu,a.inspect_form,a.confirm.bind("Заменить открытую карту?","Несохранённые изменения будут заменены. Перед продолжением можно отменить действие и экспортировать карту.",func(): pass)]:
		await snap(f)
	a.bands=[[],[],[],[]]
	await snap(a.attack_form)
	a.bands=[]
	await snap(a.start_take)
	a.dismiss()
	for obj in [a.doc.data.notes[0],{"type":"TEXT","time":1,"text":"SWME","duration":1},{"type":"NOTE_SPEED","time":1,"speed":1},{"type":"BG_COLOR","time":1,"duration":1},{"type":a.Core.FX[0],"time":1,"duration":1}]:
		a.doc.chosen=[obj]
		await snap(a.inspect_form)
	a.doc.chosen=a.doc.data.notes.slice(0,2)
	await snap(a.inspect_form)
	a.doc.chosen.clear()
	await snap(a.spectrum.context_menu.bind(a.ruler.get_center(),{"id":"plot"}))
	await snap(a.spectrum.context_menu.bind(a.ruler.get_center(),{"id":"object","value":a.doc.data.notes[0]}))
	var path=m.ROOT+"PHASE.swmodule"
	var pkg=JSON.parse_string(FileAccess.get_file_as_string(path))
	m.register(pkg,path,FileAccess.get_sha256(path))
	await snap(m.config.bind(pkg.id))
	if mobile:
		await snap(a.action.bind("deleteMenu"))
		m.active=pkg.id
		await snap(a.phase_tools)
		for key in ["fxbrush","eventbrush"]: await snap(a.phase_palette.bind(key))
		m.active=""
	else:
		for s in ["layers","position","props","layout"]: await snap(a.layout_menu.bind(s))
		b.use(pkg.layout.duplicate(true))
		b.mode="wide"
		b.rebuild(b.ui.wide)
		b.selection="btn-files"
		for f in [b.plus,b.choices.bind("action",b.ACTIONS.keys(),"action"),b.choices.bind("field",["title","artist","difficulty","bpm","gridOffset","noteTravelTime"],"bind"),b.choices.bind("readout",b.BINDINGS.readout,"bind"),b.choices.bind("control",b.BINDINGS.control,"bind"),b.position_menu,b.layers,b.properties,b.style_menu,b.style_form.bind("normal"),b.store_preset,b.preset_menu,b.layout_options,b.switch_panel,b.pick_destination,b.pick_edge.bind("right"),b.command_form,b.replace_menu,b.variables_menu,b.variable_form,b.image_menu,b.canvas_width]:
			await snap(f)
	a.dismiss()
	var file=FileAccess.open(OS.get_environment("SWME_CAPTURE_DIR")+"/menus-"+("phone" if mobile else "desk")+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()
