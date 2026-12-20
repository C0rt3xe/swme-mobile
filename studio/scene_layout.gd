@tool
extends RefCounted
# The .tscn owns the editable rectangles. Untouched parts follow SWME's
# responsive layout, including collapsible bars and in-app layout presets.
const Part=preload("res://studio/layout_part.gd")
var profiles={}
var panels={}
var current
var source:=Rect2()
var placed:=Rect2()
var ratio:=Vector2.ONE
var visible_parts={}
var previous={}
var floating=[]
var section=""

func attach(host):
	var tree=host.get_node_or_null("Layout")
	if not tree: return
	for group in tree.get_children():
		var index={}
		for frame in group.get_children():
			if not frame is Part: continue
			var items={}
			for child in frame.get_children():
				if child is Part:
					items[child.slot]=child
					child.visible=false
			index[frame.slot]={"node":frame,"items":items}
			frame.visible=false
		profiles[group.name]=index

func begin(key:String,viewport:Vector2,design:Vector2):
	panels=profiles.get(key,{})
	ratio=viewport/design
	current=null
	section=""

func show_part(part):
	if Engine.is_editor_hint():
		visible_parts[part]=true
		if not part.visible: part.visible=true

func panel(key:String,rect:Rect2) -> Rect2:
	section=key
	current=panels.get(key)
	source=rect
	placed=rect
	if current and is_instance_valid(current.node) and current.node.is_inside_tree():
		var part=current.node
		show_part(part)
		if part.changed():
			placed.position+=(part.position-part.home.position)*ratio
			placed.size=(rect.size+(part.size-part.home.size)*ratio).max(part.custom_minimum_size)
	else: current=null
	return placed

# For controls whose natural coordinates are calculated before moving the bar.
func project(rect:Rect2) -> Rect2:
	if source==placed: return rect
	var scale=placed.size/source.size.max(Vector2.ONE)
	return Rect2(placed.position+(rect.position-source.position)*scale,rect.size*scale)

func item(key:String,rect:Rect2) -> Rect2:
	if not current: return rect
	var part=current.items.get(key)
	if not is_instance_valid(part) or not part.is_inside_tree(): return rect
	show_part(part)
	var parent=current.node
	if not part.changed() and parent.size.distance_to(parent.home.size)<0.01:
		return rect
	# Anchors update local rectangles when the parent is resized in 2D.
	var scale=placed.size/parent.size.max(Vector2.ONE)
	return Rect2(placed.position+part.position*scale,(part.size*scale).max(Vector2.ONE))

func moved(key:String) -> bool:
	if not current: return false
	var part=current.items.get(key)
	return is_instance_valid(part) and (part.changed() or current.node.changed())

func flush():
	for draw in floating: draw.call()
	floating.clear()

func finish():
	flush()
	if Engine.is_editor_hint():
		for part in previous:
			if is_instance_valid(part) and not visible_parts.has(part): part.visible=false
		previous=visible_parts
		visible_parts={}
	current=null
	panels={}
	section=""
