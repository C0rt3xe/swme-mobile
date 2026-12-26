@tool
extends RefCounted
## Only arithmetic is accepted. Never evaluate project or field text as script.
var source=""
var pos=0

static func read(text,base=0.0):
	var s=str(text).strip_edges().replace(",",".").replace("−","-").replace("×","*").replace("÷","/")
	if s.is_empty() or s.length()>128: return NAN
	if s.is_valid_float() and not s.begins_with("+"): return s.to_float() if is_finite(s.to_float()) else NAN
	var parser=load("res://studio/number_input.gd").new()
	parser.source=s
	var result=parser.sum_terms()
	if parser.peek()!="": return NAN
	if s.begins_with("+"): result+=base
	return result if is_finite(result) else NAN

func peek():
	while pos<source.length() and source[pos] in [" ","\t"]: pos+=1
	return source.substr(pos,1)

func sum_terms():
	var value=product()
	while peek() in ["+","-"]:
		var op=source[pos]
		pos+=1
		var other=product()
		value=value+other if op=="+" else value-other
	return value

func product():
	var value=atom()
	while peek() in ["*","/"]:
		var op=source[pos]
		pos+=1
		var other=atom()
		if op=="/" and other==0: return NAN
		value=value*other if op=="*" else value/other
	return value

func atom():
	var token=peek()
	if token in ["-","+"]:
		pos+=1
		return (-1.0 if token=="-" else 1.0)*atom()
	if token=="(":
		pos+=1
		var n=sum_terms()
		if peek()!=")": return NAN
		pos+=1
		return n
	var start=pos
	while pos<source.length() and source[pos] in "0123456789.": pos+=1
	if pos<source.length() and source[pos] in "eE":
		pos+=1
		if pos<source.length() and source[pos] in "+-": pos+=1
		while pos<source.length() and source[pos] in "0123456789": pos+=1
	var part=source.substr(start,pos-start)
	return part.to_float() if part.is_valid_float() else NAN

static func attach(line,initial):
	line.set_meta("base",float(initial))
	line.tooltip_text="120/2, (3+1)*2, +0.25 к прежнему числу. Alt и движение мыши меняют число. Двойной щелчок возвращает исходное."
	line.gui_input.connect(func(e):
		var base=float(line.get_meta("initial",str(line.get_meta("base"))))
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
			line.set_meta("slide",false)
			if e.double_click:
				line.text=str(base)
				line.accept_event()
			elif e.pressed and e.alt_pressed:
				line.set_meta("slide",true)
				line.set_meta("origin",Vector2(e.position.x,base))
				line.accept_event()
		elif e is InputEventMouseMotion and line.get_meta("slide",false) and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
			var origin=line.get_meta("origin")
			line.text=str(snappedf(origin.y+(e.position.x-origin.x)*(0.01 if e.shift_pressed else 0.1),0.001))
			line.accept_event()
	)

static func slider(label,line):
	# Drag the caption, keeping swipes in the input available for text selection.
	label.mouse_filter=Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape=Control.CURSOR_HSIZE
	label.tooltip_text="Ведите по горизонтали для изменения. Двойное нажатие сбрасывает ввод."
	label.gui_input.connect(func(e):
		var origin=line.get_meta("base")
		if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
			if e.double_click:
				line.text=str(origin)
				line.text_changed.emit(line.text)
			var current=read(line.text,origin)
			label.set_meta("origin",current if is_finite(current) else origin)
			label.set_meta("first",e.position)
		elif e is InputEventMouseMotion and e.button_mask&MOUSE_BUTTON_MASK_LEFT and label.has_meta("first"):
			var delta=e.position-label.get_meta("first")
			if absf(delta.x)>5 and absf(delta.x)>absf(delta.y):
				var scale=0.01 if e.shift_pressed else (1.0 if absf(origin)>=50 else 0.05)
				line.text=str(snappedf(label.get_meta("origin")+delta.x*scale,0.001))
				line.text_changed.emit(line.text)
				label.accept_event()
	)
