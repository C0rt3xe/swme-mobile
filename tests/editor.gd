extends SceneTree
const Files=preload("res://studio/files.gd")
var app
var passed=[]
var errors=[]
var name=""
func _initialize():
	call_deferred("test")

func check(v,label):
	if v: passed.append(name+" · "+label)
	else:
		errors.append(name+" · "+label)
		push_error(errors.back())

func frames(n=3):
	for i in n: await process_frame

func region(id,v=null):
	for t in app.targets:
		if t.id==id and (v==null or t.value==v): return t.r
	print("missing: ",id," ",v)
	return Rect2()

func mouse(p,down,which=1,ctrl=false):
	var e=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=which
	e.ctrl_pressed=ctrl
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and which==1 else 0
	e.pressed=down
	root.push_input(e,true)

func tap_at(p,touch=true):
	if touch:
		for down in [true,false]:
			var e=InputEventScreenTouch.new()
			e.position=p
			e.pressed=down
			root.push_input(e,true)
	else:
		mouse(p,true)
		mouse(p,false)
	await frames()

func tap(id,touch=true):
	var r=region(id)
	await tap_at(r.get_center(),touch)

func drag(a,b,precise=true):
	mouse(a,true)
	for i in range(1,6):
		var e=InputEventMouseMotion.new()
		e.position=a.lerp(b,i*0.2)
		e.global_position=e.position
		e.button_mask=MOUSE_BUTTON_MASK_LEFT
		e.relative=(b-a)/5
		e.ctrl_pressed=precise
		root.push_input(e,true)
	mouse(b,false,1,precise)
	await frames()

func button(node):
	if not is_instance_valid(node):
		check(false,"Нет кнопки")
		return
	await tap_at(node.get_global_rect().get_center(),false)

func submit():
	await button(app.open_sheet.find_child("Confirm",true,false))

func test():
	quit(1)
