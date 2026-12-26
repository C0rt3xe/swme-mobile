extends Panel
## Floating quick actions for the scrolling mobile timeline. The document owns the selection.
const Core=preload("res://studio/core.gd")
const MARGIN=8
const HOLD_MS=480
const GLYPHS={
	"duplicate":[[5,15,3,15,3,3,15,3,15,5],[8,8,21,8,21,21,8,21,8,8],[11,14.5,18,14.5],[14.5,11,14.5,18]],
	"paste":[[8,5,5,5,5,21,19,21,19,5,16,5],[8,3,16,3,16,7,8,7,8,3],[9,12,15,12],[9,16,13,16]],
	"selectAll":[[3,7,3,3,7,3],[10,3,14,3],[17,3,21,3,21,7],[21,10,21,14],[21,17,21,21,17,21],[14,21,10,21],[7,21,3,21,3,17],[3,14,3,10],[7,12,11,16,17,9]],
	"earlier":[[5,5,5,19],[19,5,10,12,19,19,19,5]],
	"later":[[19,5,19,19],[5,5,14,12,5,19,5,5]],
	"mirrorX":[[12,2,12,22],[8,6,3,18,8,18,8,6],[16,6,21,18,16,18,16,6]],
	"mirrorY":[[2,12,22,12],[6,8,18,3,18,8,6,8],[6,16,18,21,18,16,6,16]],
	"tempo":[[5,21,9,4,15,4,19,21,5,21],[12,16,20,3],[9,17,15,17]],
	"rows":[[3,5,21,5],[3,12,21,12],[3,19,21,19],[7,2,7,8],[16,9,16,15],[11,16,11,22]]
}
var h
var item
var marker=-1
var cursor={}
var layers=[]
var layer_index=0
var buttons=[]
var anchor=Rect2()
var touch_button:Button
var touch_id=-1
var touch_start=0
var hint:Label

func _init(host):
	h=host
	name="TimelineActions"
	hide()
	mouse_filter=MOUSE_FILTER_STOP
	hint=Label.new()
	hint.hide()
	hint.mouse_filter=MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size",13)
	add_child(hint)
	refresh_palette()
	set_process(false)

func refresh_palette():
	var surface=h.style(h.SURFACE,h.BORDER,14)
	surface.set_content_margin_all(0)
	surface.shadow_color=Color(0,0,0,0.38)
	surface.shadow_size=9
	surface.shadow_offset=Vector2(0,4)
	add_theme_stylebox_override("panel",surface)
	hint.add_theme_color_override("font_color",h.TXT)
	hint.add_theme_stylebox_override("normal",h.style(h.RAISED,h.BORDER,9))

func close():
	if not visible: return false
	hide()
	_cancel_touch()
	item=null
	marker=-1
	cursor={}
	layers.clear()
	return true

func open_at(hit,pos):
	close()
	if h.spectrum.editing(): h.get_viewport().gui_release_focus()
	h.last_tap=""
	if hit.id in ["plot","ruler"]:
		# Store chart coordinates so scrolling or resizing cannot retarget an action.
		cursor={"time":h.at(pos),"fraction":h.cross(pos-hit.r.position)/h.cross(hit.r.size)}
		if hit.id=="plot":
			var track=h.row_at(pos)
			if track<0:
				cursor={}
				return
			cursor.track=track
			cursor.fraction=(pos.y-h.plot.position.y+h.track_scroll)/h.row_height-track
			var lane=h.row_kind(track)
			cursor.kind=h.lane_name(lane)
			cursor.row=track-h.lane_base(lane)
		h.seek_to(cursor.time,false)
	elif hit.id=="marker":
		marker=hit.value
	else:
		item=hit.value
		if h.doc.index_of(item)<0: h.doc.select_on_timeline(item)
		layers=[item]
		layer_index=0
		for other in h.targets:
			if other.id=="object" and other.r.has_point(pos) and not is_same(other.value,item):
				layers.append(other.value)
	show()
	_build()
	follow_targets()
	h.queue_redraw()

func _build(more=false):
	for b in buttons:
		remove_child(b)
		b.queue_free()
	buttons.clear()
	if cursor:
		if cursor.has("kind"): _button("add","Добавить · "+h.note_name(cursor.kind),"plus")
		if h.doc.clipboard: _button("paste","Вставить","paste")
		_timeline_buttons()
	elif marker>=0:
		_button("editTempo","Изменить BPM","pen")
		_button("addTempo","Добавить смену BPM","plus")
		if marker>0: _button("deleteTempo","Удалить смену BPM","trash")
	elif more:
		_button("back","Назад","back")
		for axis in ["mirrorX","mirrorY"]:
			if h.doc.chosen.any(func(n): return n.type in Core.DIRECTIONS and Core.reflected(n.type,axis)!=n.type):
				_button(axis,"Отразить по горизонтали" if axis=="mirrorX" else "Отразить по вертикали",axis)
		_timeline_buttons()
	else:
		_button("inspect","Свойства","pen")
		_button("copy","Копировать","copy")
		_button("duplicate","Дублировать","duplicate")
		if h.doc.clipboard: _button("paste","Вставить","paste")
		if h.doc.chosen.all(func(n): return n.time>0): _button("earlier","На шаг назад","earlier")
		if h.doc.chosen.all(func(n): return n.time<86400): _button("later","На шаг вперёд","later")
		if layers.size()>1:
			var next=layers[(layer_index+1)%layers.size()]
			_button("layer","Выбрать · "+h.note_name(next.type)+" · "+h.stamp(next.time),"multi")
		_button("remove","Удалить","trash")
		_button("more","Другие действия","more")
	_place()
	queue_redraw()

func _timeline_buttons():
	if h.doc.chosen.size()<h.doc.data.notes.size()+h.doc.data.events.size(): _button("selectAll","Выбрать всё","selectAll")
	_button("addTempo","Смена BPM","tempo")
	_button("palette","Палитра","stack")
	_button("rows","Ряды событий и FX","rows")

func _button(id,title,icon):
	var b=Button.new()
	b.name=id
	b.tooltip_text=title
	b.accessibility_name=title
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus"]:
		var bg={"normal":Color.TRANSPARENT,"hover":h.RAISED,"pressed":Color(h.accent,0.2),"focus":Color.TRANSPARENT}[state]
		if id=="add" and state=="normal": bg=Color(h.accent,0.12)
		var style=h.style(bg,h.accent if state=="focus" else Color.TRANSPARENT,10)
		style.set_content_margin_all(0)
		b.add_theme_stylebox_override(state,style)
	add_child(b)
	b.draw.connect(_icon.bind(b,icon))
	b.pressed.connect(_activate.bind(id))
	buttons.append(b)

func _icon(b,icon):
	var color=h.PINK if icon=="trash" else (h.accent if b.name=="add" or b.is_hovered() or b.button_pressed or touch_button==b else h.TXT)
	var mid=b.size*0.5
	var side=16
	if h.art.library.has(icon):
		b.draw_texture_rect(h.art.texture(icon),Rect2((mid-Vector2.ONE*side/2).round(),Vector2.ONE*side),false,color)
		return
	draw_glyph(b,icon,mid,side,color)

func draw_glyph(b,icon,mid,side,color):
	for path in (h.ICONS.copy if icon=="copy" else GLYPHS[icon]):
		var pts=PackedVector2Array()
		for i in range(0,path.size(),2): pts.append(mid+(Vector2(path[i],path[i+1])-Vector2.ONE*12)*side/22.0)
		b.draw_polyline(pts,color,1.6,true)

# Use the visible part of the scrolled row, including after rotation.
func follow_targets():
	if not visible: return
	if not h.can_show_actions():
		close()
		return
	anchor=Rect2()
	if cursor:
		var px=(cursor.time-h.offset)*h.zoom
		if not h.plot.has_area() or px<0 or px>h.axis(h.plot.size):
			close()
			return
		var y=h.ruler.position.y+cursor.fraction*h.ruler.size.y
		if cursor.has("track"):
			var row=h.row_region(cursor.track,h.row_height)
			if not row.has_area():
				close()
				return
			y=clampf(h.plot.position.y+(cursor.track+cursor.fraction)*h.row_height-h.track_scroll,row.position.y,row.end.y)
		anchor=Rect2(Vector2(h.plot.position.x+px,y),Vector2.ZERO)
		_place()
		return
	var all_selected=h.doc.chosen.size()==h.doc.data.notes.size()+h.doc.data.events.size()
	for t in h.targets:
		if marker>=0:
			if t.id!="marker" or t.value!=marker: continue
		elif t.id!="object" or (not all_selected and h.doc.index_of(t.value)<0): continue
		var r=t.r.intersection(Rect2(Vector2.ZERO,h.size))
		if r.has_area(): anchor=anchor.merge(r) if anchor.has_area() else r
	if not anchor.has_area(): close()
	else: _place()

func _draw():
	if not cursor: return
	var font=h.spectrum.mono_bold
	var fs=12
	var right=buttons[0].position.x-4
	var baseline=roundf((size.y+font.get_ascent(fs)-font.get_descent(fs))*0.5)
	draw_string(font,Vector2(0,baseline),h.stamp(cursor.time),HORIZONTAL_ALIGNMENT_CENTER,right,fs,h.accent)
	draw_line(Vector2(right,size.y*0.25),Vector2(right,size.y*0.75),h.BORDER,1)

func _place():
	var pad=4
	var height=34 if cursor else 32
	var step=height
	var clock=76 if cursor else 0
	var bounds=Rect2(Vector2.ZERO,h.size).grow(-MARGIN)
	if h.landscape:
		bounds.position.x+=h.dock.rail
		bounds.size.x-=h.dock.rail
	if cursor:
		var timeline=h.plot.merge(h.ruler).grow(-4).intersection(bounds)
		if timeline.size.x>=clock+2*pad+step*buttons.size():
			bounds.position.x=timeline.position.x
			bounds.size.x=timeline.size.x
		if timeline.size.y>=2*pad+height:
			bounds.position.y=timeline.position.y
			bounds.size.y=timeline.size.y
	step=minf(step,floorf((bounds.size.x-2*pad-clock)/buttons.size()))
	size=Vector2(clock+2*pad+buttons.size()*step,2*pad+height)
	for i in buttons.size():
		buttons[i].position=Vector2(clock+pad+i*step,pad)
		buttons[i].size=Vector2(step,height)
	var x=anchor.get_center().x-size.x/2
	var y=anchor.position.y-size.y-10
	if y<bounds.position.y: y=anchor.end.y+10
	position=Vector2(x,y).clamp(bounds.position,bounds.end-size).round()

func _activate(id):
	if not visible: return
	_cancel_touch()
	if id in ["more","back"]:
		_build(id=="more")
		return
	if id=="layer":
		layer_index=(layer_index+1)%layers.size()
		item=layers[layer_index]
		h.doc.select(item)
		_build()
		h.queue_redraw()
		return
	var index=marker
	var point=cursor
	var t=point.time if point else (h.doc.segments[index].time if index>=0 else item.time)
	close()
	match id:
		"add":
			if not h.doc.add(point.kind,t,false,point.row): h.notify(h.doc.message)
		"inspect": h.inspect_form()
		"selectAll": h.action("selectAll")
		"copy": h.doc.copy_selection()
		"duplicate": h.duplicate_selected()
		"paste":
			if h.prefs.get("preview_paste",false): h.work.ops.operation("pastePreview",{"at":t})
			elif not h.doc.paste(t): h.notify("Не удалось вставить выделение")
		"remove": h.work.run("remove")
		"earlier","later":
			var step=(-1.0 if id=="earlier" else 1.0)/h.doc.division
			var start=h.doc.chosen[0].time
			h.doc.shift(h.doc.time_at(h.doc.beat_at(start)+step)-start)
		"mirrorX","mirrorY": h.doc.mirror_selection(id)
		"editTempo": h.tempo_form([],index)
		"deleteTempo":
			var points=h.doc.points()
			points.remove_at(index)
			if not h.doc.tempo(points): h.notify("Не удалось удалить смену BPM")
		"addTempo": h.spectrum.add_tempo(t)
		"palette": h.action("catalog")
		"rows": h.rows_menu()
	h.queue_redraw()

# Intercept touch before Button turns release into a click. A hold only shows the tip.
func handle_input(e):
	if not visible: return false
	if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE: return close()
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseButton): return false
	var p=make_input_local(e).position
	var inside=Rect2(Vector2.ZERO,size).has_point(p)
	if e is InputEventMouseButton:
		if e.device==InputEvent.DEVICE_ID_EMULATION: return inside
		if inside or not e.pressed or e.button_index>MOUSE_BUTTON_MIDDLE: return false
	elif touch_id>=0:
		if e.index!=touch_id or not touch_button.get_rect().has_point(p):
			_cancel_touch()
		elif e is InputEventScreenTouch and not e.pressed:
			var b=touch_button
			var run=not e.canceled and Time.get_ticks_msec()-touch_start<HOLD_MS
			_cancel_touch()
			if run: b.pressed.emit()
		return true
	elif e is InputEventScreenDrag or not e.pressed: return false
	elif inside:
		for b in buttons:
			if not b.get_rect().has_point(p): continue
			touch_button=b
			touch_id=e.index
			touch_start=Time.get_ticks_msec()
			b.queue_redraw()
			set_process(true)
			break
		return true
	var outside=h.target(p+position).get("id")
	var primary=e is InputEventScreenTouch or e.button_index==MOUSE_BUTTON_LEFT
	# Let the plot start a pan, pinch or box selection. press() suppresses the tap.
	if primary and outside=="plot": return false
	close()
	return primary and outside=="ruler"

func _process(_dt):
	if not touch_button:
		set_process(false)
		return
	if Time.get_ticks_msec()-touch_start<HOLD_MS: return
	set_process(false)
	hint.text=touch_button.tooltip_text
	hint.reset_size()
	hint.position=Vector2(clampf(touch_button.position.x+(touch_button.size.x-hint.size.x)/2,MARGIN-position.x,h.size.x-position.x-hint.size.x-MARGIN),-hint.size.y-4 if position.y>=hint.size.y+MARGIN else size.y+4)
	hint.show()

func _cancel_touch():
	set_process(false)
	if touch_button: touch_button.queue_redraw()
	touch_button=null
	touch_id=-1
	hint.hide()
