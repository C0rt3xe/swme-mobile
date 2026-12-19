extends ColorRect

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sw.settings_changed.connect(_apply_dim)
	_apply_dim()


func _apply_dim() -> void:
	var dim: float = clampf(float(_sw.background_dim) / 100.0, 0.0, 1.0)
	color = Color(0.0, 0.0, 0.0, dim)
	visible = dim > 0.0
