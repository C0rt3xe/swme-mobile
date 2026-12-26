@tool
extends Control
## Вкладка 2D. Выберите окно здесь или в дереве и двигайте рамки инструментом Q.
## Ctrl+S сохраняет геометрию. Содержимое длинных форм показано без прокрутки.
@export_storage var mobile=false
@export_storage var phase=false
var page=0
var state=0
var art
var spectrum={}
var samples={}

func _get_property_list() -> Array[Dictionary]:
	var pages=PackedStringArray()
	for panel in get_children(): pages.append(panel.name)
	var options:Array[Dictionary]=[{"name":"Макет","type":TYPE_INT,"hint":PROPERTY_HINT_ENUM,"hint_string":",".join(pages),"usage":PROPERTY_USAGE_EDITOR}]
	if phase and not mobile:
		options.append({"name":"Инспектор PHASE","type":TYPE_INT,"hint":PROPERTY_HINT_ENUM,"hint_string":"Нет выделения,Нота,Палитра","usage":PROPERTY_USAGE_EDITOR})
	return options

func _get(prop):
	if prop=="Макет": return page
	if prop=="Инспектор PHASE": return state
	return null

func _set(prop,value):
	if prop=="Инспектор PHASE":
		state=value
		show_page(page)
		return true
	if prop!="Макет": return false
	show_page(value)
	return true

func _ready():
	if not Engine.is_editor_hint(): return
	art=preload("res://studio/art.gd").new(self)
	for key in ["regular","bold","mono","mono_bold"]:
		var f=SystemFont.new()
		f.font_names=PackedStringArray(["Consolas","DejaVu Sans Mono","Courier New"] if key.begins_with("mono") else ["Segoe UI","Roboto","Noto Sans","Arial"])
		f.font_weight=600 if key.ends_with("bold") else 400
		spectrum[key]=f
	if phase:
		samples=load("res://ui/phase_preview.json").data
	show_page(page)
	notify_property_list_changed()
	var selection=Engine.get_singleton("EditorInterface").get_selection()
	if not selection.selection_changed.is_connected(selected): selection.selection_changed.connect(selected)

func selected():
	if not is_inside_tree(): return
	var nodes=Engine.get_singleton("EditorInterface").get_selection().get_selected_nodes()
	if nodes.size()!=1 or not is_ancestor_of(nodes[0]): return
	var part=nodes[0]
	if phase and part.get_parent()!=self and part.get_parent().slot=="edit" and not part.slot.begins_with("tab-"):
		state=edit_state(part.slot)
		show_page(page)
	while part.get_parent()!=self: part=part.get_parent()
	if page!=part.get_index(): show_page(part.get_index())

func show_page(index):
	if not is_inside_tree() or get_child_count()==0: return
	page=clampi(index,0,get_child_count()-1)
	for part in get_children():
		part.visible=part.get_index()==page
		if not part.visible: continue
		part.queue_redraw()
		if phase:
			for panel in part.get_children():
				if panel.slot!="edit": continue
				for key in panel.get_children():
					key.visible=key.slot.begins_with("tab-") or edit_state(key.slot)==state
				panel.update_state()
	queue_redraw()

func edit_state(key):
	if key=="Добавить объект": return 0
	if key.begins_with("add") or key in ["Ноты","События","FX"]: return 2
	return 1

func _draw():
	if not Engine.is_editor_hint() or page>=get_child_count(): return
	var target=get_child(page)
	var canvas=target.home.end+Vector2.ONE*target.home.position.x if phase else size
	draw_rect(Rect2(Vector2.ZERO,canvas),Color("0d1016") if phase else Color("071512" if mobile else "040b1d"))
	if phase and spectrum:
		var top=target.home.position.y
		draw_string(spectrum.bold,Vector2(14,top*0.5+4),"PHASE",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("c0fc64"))
		draw_string(spectrum.regular,Vector2(92,top*0.5+4),"Панель SWME",HORIZONTAL_ALIGNMENT_RIGHT,canvas.x-108,13,Color("99a4b1"))
