class_name TouchLayoutEditor
extends Control
## Full-screen editor: drag a button to move it, the slider changes its size.

signal closed

var _controls := TouchControls.new()
var _slider := HSlider.new()
var _hint: Label


func _ready() -> void:
	theme = UI.theme()
	var back := ColorRect.new()
	back.color = Color(0.16, 0.2, 0.22)
	UI.fill(self, back)
	_controls.editing = true
	UI.fill(self, _controls)
	var panel := UI.panel()
	var box := UI.column(10)
	panel.add_child(box)
	_hint = UI.label(tr("LAYOUT_HINT"), 24)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)
	_slider.min_value = 0.6
	_slider.max_value = 1.8
	_slider.step = 0.05
	_slider.value = 1.0
	_slider.custom_minimum_size = Vector2(420, 40)
	_slider.value_changed.connect(func(value: float) -> void:
		if _controls.selected != &"":
			_controls.resize_button(_controls.selected, value))
	box.add_child(_slider)
	var row := UI.row()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	row.add_child(UI.button(tr("RESET"), func() -> void: Settings.touch_layout.clear(), "reset"))
	row.add_child(UI.button(tr("SAVE"), close, "check", 24, &"ui_confirm"))
	UI.place(self, panel, Control.PRESET_CENTER_TOP, Vector2(0, 90))


func _process(_delta: float) -> void:
	if _controls.selected != &"" and not is_equal_approx(_slider.value, _controls.size_of(_controls.selected)):
		_slider.set_value_no_signal(_controls.size_of(_controls.selected))


func close() -> void:
	Settings.save_file()
	closed.emit()
	queue_free()
