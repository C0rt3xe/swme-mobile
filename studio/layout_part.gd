@tool
extends Control
## Рамка редактирует геометрию SWME. Рисование и ввод остаются у редактора.
@export_storage var slot:String
@export_storage var home:Rect2
@export_tool_button("Вернуть на место", "Reload") var restore=restore_geometry

func restore_geometry():
	if not Engine.is_editor_hint(): return
	var destination=home
	var panel=get_parent()
	if panel.get_script()==get_script() and not (panel.get("kind")=="sheet"):
		var ratio=panel.size/panel.home.size
		destination=Rect2(home.position*ratio,home.size*ratio)
	if destination.is_equal_approx(get_rect()): return
	var history=Engine.get_singleton("EditorInterface").get_editor_undo_redo()
	history.create_action("SWME · Вернуть на место")
	history.add_do_property(self,"position",destination.position)
	history.add_do_property(self,"size",destination.size)
	history.add_undo_property(self,"position",position)
	history.add_undo_property(self,"size",size)
	history.commit_action()

func _validate_property(property):
	# Visibility follows the current device, tab and selection, never the last
	# preview saved by the designer. These are geometry handles, not input layers.
	if property.name=="visible":
		property.usage=PROPERTY_USAGE_NONE

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if Engine.is_editor_hint() and owner is Control:
		item_rect_changed.connect(owner.queue_redraw)

func changed() -> bool:
	var r=get_rect()
	return not (r.position.distance_to(home.position)<0.01 and r.size.distance_to(home.size)<0.01)
