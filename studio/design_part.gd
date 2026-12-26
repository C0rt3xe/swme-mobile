@tool
extends "res://studio/layout_part.gd"
## В макете меняются положение и размер. Текст и действия берутся из текущей карты.
@export_storage var kind=""
@export_storage var caption=""
@export_storage var primary=false
var sample

func _ready():
	super._ready()
	if Engine.is_editor_hint():
		item_rect_changed.connect(queue_redraw)
		visibility_changed.connect(queue_redraw)

func _draw():
	if not Engine.is_editor_hint() or not owner or not owner.get("spectrum"): return
	if kind=="profile": return
	var mobile=owner.mobile
	var accent=Color("3bd3c0" if mobile else "88deff")
	var ink=Color("e5f7f4" if mobile else "edf5ff")
	var field=Color("173633" if mobile else "1c2b40")
	var border=Color("243c39" if mobile else "2b4058")
	var panel=Color("0d211f" if mobile else "101a2a")
	var font=owner.spectrum.bold
	var frame=Rect2(Vector2.ZERO,size)
	var style=StyleBoxFlat.new()
	style.bg_color=field
	style.set_corner_radius_all(20 if mobile else 10)
	if kind=="sheet":
		style.bg_color=panel
		style.set_border_width_all(1)
		style.border_color=border
		style.set_corner_radius_all(20)
		draw_style_box(style,frame)
		return
	if kind=="TextureRect":
		var texture=owner.art.texture("phase-banner")
		var fit=texture.get_size()*minf(size.x/texture.get_width(),size.y/texture.get_height())
		draw_texture_rect(texture,Rect2((size-fit)/2,fit),false)
		return
	if kind=="Label":
		var title=slot=="head/title"
		if not title: font=owner.spectrum.regular
		draw_multiline_string(font,Vector2(0,17 if title else 14),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x,17 if title else 14,maxi(1,int(size.y/18)),ink if title else Color("a8becd"))
		return
	if kind=="phase":
		if not sample: create_sample.call_deferred()
		elif is_instance_valid(sample): sample.scale=size/home.size
		return
	var left=kind in ["LineEdit","CheckBox","OptionButton"]
	if kind=="LineEdit":
		style.bg_color=Color("081816" if mobile else "0a1424")
		style.border_color=border
		style.set_border_width_all(1)
		style.set_corner_radius_all(9)
	if owner.phase:
		accent=Color("c0fc64")
		style.bg_color=Color("181c22")
	if primary: style.bg_color=accent
	if kind!="CheckBox": draw_style_box(style,frame)
	var fs=16 if kind=="LineEdit" else 14
	if left: font=owner.spectrum.regular
	var label=("☐  " if kind=="CheckBox" else "")+caption+("  ▾" if kind=="OptionButton" else "")
	if owner.phase and slot.begins_with("btn-"):
		var tint=Color("0d1618") if primary else ink
		var icon={"btn-files":"folder","btn-preview":"screen","btn-export":"export"}[slot]
		var width=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
		var vertical=size.y>55 and size.x<120
		var show_text=vertical or size.x>=width+30
		var offset=Vector2(0,-11) if vertical else (Vector2(-width*0.5-3,0) if show_text else Vector2.ZERO)
		draw_texture_rect(owner.art.texture(icon),Rect2(size/2+offset-Vector2(9,9),Vector2(18,18)),false,tint)
		if show_text:
			draw_string(font,Vector2(0 if vertical else 20,size.y*0.5+(17 if vertical else 5)),label,HORIZONTAL_ALIGNMENT_CENTER,size.x-(0 if vertical else 20),13,tint)
		return
	draw_string(font,Vector2(9 if left else 3,(size.y+font.get_ascent(fs)-font.get_descent(fs))*0.5),label,HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER,maxf(1,size.x-(18 if left else 6)),fs,Color("081816") if primary else ink)

func create_sample():
	if sample or not owner or not is_inside_tree(): return
	sample=preload("res://studio/display_list.gd").new()
	sample.host=owner
	sample.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sample.size=home.size
	sample.scale=size/home.size
	add_child(sample,false,Node.INTERNAL_MODE_FRONT)
	sample.show_behind_parent=true
	update_state()

func update_state():
	if not sample: return
	var key=String(get_parent().slot)+"/"+slot
	if get_parent().kind=="phase": key=String(get_parent().get_parent().slot)+"/"+key
	if slot=="edit": key+=["","/@note","/@library"][owner.state]
	sample.accept_frame(owner.samples.get(key,[]))
