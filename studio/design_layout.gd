extends RefCounted
## Stable form keys keep the same control editable when optional rows appear.
static func widgets(h):
	var result={}
	var keys={}
	for key in h.fields:
		if h.fields[key] is Control: keys[h.fields[key]]="field/"+key
	var column=h.open_sheet.get_child(0)
	_collect(column.get_child(0),"head",keys,result)
	_collect(h.form_stack,"body",keys,result)
	if column.get_child_count()>3: _collect(column.get_child(3),"foot",keys,result)
	return result

static func _collect(box,area,keys,result):
	for child in box.get_children():
		if child is Container:
			_collect(child,area,keys,result)
			continue
		if not child is Control: continue
		var key=keys.get(child,"")
		if key=="":
			if area!="body":
				key="title" if child is Label else ("cancel" if child.name not in ["Confirm","Close"] else str(child.name))
			elif child is Label:
				var next=child.get_index()+1
				key="caption/"+keys[box.get_child(next)] if next<box.get_child_count() and box.get_child(next) is LineEdit and keys.has(box.get_child(next)) else "info"
			elif child is Button:
				key=child.text.trim_prefix("★  ").get_slice("   ·   ",0).get_slice(" · ",0).strip_edges()
				if str(child.name).begins_with("Mobile_"): key=str(child.name)
				if key.begins_with("Шаг ") or key.begins_with("Скорость ") or key.begins_with("Привязка "): key=key.get_slice(" ",0)
				if box.has_meta("confirm_template"):
					key="answer"+str(child.get_index())
			else: key=child.get_class()
		var base=area+"/"+key
		var id=base
		var n=1
		while result.has(id):
			n+=1
			id=base+"#"+str(n)
		result[id]=child

# Only keep edited rectangles. Neither a copy of a form nor a module worker
# lives in the scene tree. The same native Control handles drawing and input.
var menus={}
var profiles={}
var loaded=false
var phase_loaded=false
var profile=""
var bounds=Rect2()
var design=Rect2()

func read_menu_scene(scene):
	menus.clear()
	var root=scene.instantiate()
	for panel in root.get_children():
		var items={}
		var floor_y=0.0
		var bottom=0.0
		for child in panel.get_children():
			if child.slot.begins_with("body/"):
				floor_y=maxf(floor_y,child.home.end.y)
				bottom=maxf(bottom,child.get_rect().end.y)
			if child.changed():
				items[child.slot]=Rect2(child.position-child.home.position,child.size-child.home.size)
		if items or panel.changed():
			menus[panel.slot]={"width":panel.home.size.x,"move":panel.position-panel.home.position,"grow":panel.size-panel.home.size,"items":items,"extra":bottom-floor_y}
	root.free()
	loaded=true

func bind_sheet(h,panel):
	if not is_instance_valid(panel) or panel!=h.open_sheet: return
	if not loaded: read_menu_scene(load("res://ui/Menus.tscn"))
	if not menus.has(h.sheet_design): return
	var data=menus[h.sheet_design]
	panel.set_meta("layout",data)
	h.resize_sheet()
	# Consent, package details and revocation stay together, in reading order.
	if h.sheet_type in ["install","grant1","grant2","grant3","dos"]: return
	if not data.items: return
	var controls=widgets(h)
	for key in data.items:
		if not controls.has(key): continue
		var c=controls[key]
		var delta=data.items[key]
		if c is Button and delta.size.y<0 and key!="head/Close":
			c.custom_minimum_size.y=maxf(24,c.custom_minimum_size.y+delta.size.y)
			delta=Rect2(delta.position,Vector2(delta.size.x,0))
		var fit=_fit.bind(c,delta,panel,data.width,h.form_stack if key.begins_with("body/") else null,key=="head/Close")
		# A BoxContainer recomputes the natural rect on each sort, including
		# keyboard reflow. Apply offsets after sorting, never once per frame.
		c.get_parent().sort_children.connect(fit)
		c.get_parent().queue_sort()
	if data.extra>0.01:
		var spacer=Control.new()
		spacer.custom_minimum_size.y=maxf(0,data.extra-9)
		spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE
		h.form_stack.add_child(spacer)

static func place(panel,natural,available):
	if not panel.has_meta("layout"): return natural
	var d=panel.get_meta("layout")
	var extent=(natural.size+d.grow).clamp(Vector2(250,200).min(available-Vector2(8,8)),available-Vector2(8,8))
	var pos=(natural.position+d.move).clamp(Vector2(4,4),available-extent-Vector2(4,4))
	return Rect2(pos,extent)

static func _fit(c,delta,panel,width,content,close):
	if not is_instance_valid(c) or not c.is_inside_tree(): return
	var ratio=Vector2(panel.size.x/width,1)
	var limit=content if content!=null else panel
	var origin=limit.global_position-c.get_parent().global_position
	var rect=c.get_rect()
	var minimum=Vector2(42,36) if close else Vector2(22,18)
	var extent=(rect.size+delta.size*ratio).max(minimum).min(limit.size)
	c.size=extent
	c.position=rect.position.clamp(origin,origin+(limit.size-c.size).max(Vector2.ZERO))+delta.position*ratio

static func anchored(child,size):
	# Detached Controls have no viewport to resolve proportional anchors.
	var start=Vector2(child.anchor_left,child.anchor_top)*size+Vector2(child.offset_left,child.offset_top)
	var end=Vector2(child.anchor_right,child.anchor_bottom)*size+Vector2(child.offset_right,child.offset_bottom)
	return Rect2(start,end-start)

func read_phase_scene(scene):
	profiles.clear()
	var root=scene.instantiate()
	for group in root.get_children():
		var panels={}
		for panel in group.get_children():
			var buttons={}
			var size=panel.size.max(Vector2.ONE)
			for child in panel.get_children():
				var rect=anchored(child,size)
				var xy=rect.position/size
				var wh=rect.size/size
				if (xy*panel.home.size).distance_to(child.home.position)<0.01 and (wh*panel.home.size).distance_to(child.home.size)<0.01: continue
				var extent=wh.clamp(Vector2(0.005,0.005),Vector2.ONE)
				var point=xy.clamp(Vector2.ZERO,Vector2.ONE-extent)
				buttons[child.slot]=[point.x,point.y,extent.x,extent.y]
			if buttons or panel.changed():
				panels[panel.slot]={"controls":buttons,"move":panel.position-panel.home.position,"grow":panel.size-panel.home.size}
		profiles[group.slot]={"size":group.home.size,"panels":panels}
	root.free()
	phase_loaded=true

func begin_phase(h,area,compact):
	profile=""
	if h.modules.active!="studio.phase" or h.board.test_view: return
	if not phase_loaded: read_phase_scene(load("res://ui/PHASE.tscn"))
	if h.fixed_layout:
		profile="Tablet" if minf(h.size.x,h.size.y)>=600 else "Phone"
		if h.size.x>h.size.y: profile+="Wide"
	else: profile="Compact" if compact else "Desktop"
	if not profiles.has(profile):
		profile=""
		return
	bounds=area
	design=Rect2(Vector2.ZERO,profiles[profile].size)

func phase_part(id,rect):
	if not profile or not profiles[profile].panels.has(id): return rect
	var part=profiles[profile].panels[id]
	if part.move==Vector2.ZERO and part.grow==Vector2.ZERO: return rect
	var ratio=bounds.size/design.size
	var extent=(rect.size+part.grow*ratio).clamp(Vector2(36,32).min(bounds.size),bounds.size)
	# Module canvases and host actions must stay below the system controls.
	var point=(rect.position+part.move*ratio).clamp(bounds.position,bounds.end-extent)
	return Rect2(point,extent)

func controls_for(id):
	if profile and profiles[profile].panels.has(id): return profiles[profile].panels[id].controls
	return {}
