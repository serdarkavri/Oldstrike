class_name SettingsPage
extends Control
## The settings screen, built from Settings.OPTIONS. Opened from the main menu
## and from the pause menu.

signal closed

const ICONS: Dictionary[String, String] = {"controls": "walk", "touch": "use", "camera": "aim", "crosshair": "solo",
	"hud": "board", "video": "settings", "audio": "streak", "game": "flag"}
const LABEL_WIDTH := 240.0

var page := "controls"

var _tabs: Dictionary[String, Button] = {}
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _side: VBoxContainer
## 16:9 screens leave less room for the preview than long phones.
var _side_width := 400.0
var _notice: Label
## Waiting for a key for this action.
var _listening: StringName = &""
var _key_buttons: Dictionary[StringName, Button] = {}
var _refreshers: Array[Callable] = []


func _ready() -> void:
	theme = UI.theme()
	if get_viewport_rect().size.x < 1420.0:
		_side_width = 330.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	var back := ColorRect.new()
	back.color = UI.BACK
	UI.fill(self, back)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	UI.fill(self, margin)
	var column := UI.column(14)
	margin.add_child(column)
	var header := UI.row(14)
	column.add_child(header)
	header.add_child(UI.wide(UI.label(tr("SETTINGS"), 42, UI.TEXT, UI.FONT_BOLD)))
	_notice = UI.label("", 22, UI.GOOD)
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_notice)
	header.add_child(UI.button(tr("RESET_PAGE"), _reset, "reset"))
	header.add_child(UI.button(tr("DONE"), close, "check", 24, &"ui_back"))
	var body := UI.row(22)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	var tabs := UI.column(6)
	body.add_child(tabs)
	for id in Settings.PAGES:
		if id == "touch" and not (Settings.uses_touch() or OS.has_feature("editor")):
			continue
		var tab := UI.button(tr("PAGE_" + id.to_upper()), show_page.bind(id), ICONS[id])
		tab.custom_minimum_size = Vector2(_side_width * 0.565, 58)
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.toggle_mode = true
		tabs.add_child(tab)
		_tabs[id] = tab
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_stretch_ratio = 2.0
	body.add_child(_scroll)
	_rows = UI.column(6)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	_side = UI.column(12)
	_side.custom_minimum_size.x = _side_width
	body.add_child(_side)
	if Settings.uses_touch():
		page = "touch"
	show_page(page)


func close() -> void:
	Settings.save_file()
	closed.emit()
	queue_free()


func show_page(id: String) -> void:
	page = id
	_listening = &""
	_key_buttons.clear()
	_refreshers.clear()
	for tab in _tabs:
		_tabs[tab].button_pressed = tab == id
	UI.clear(_rows)
	UI.clear(_side)
	_side.visible = id in ["camera", "crosshair"]
	for option in Settings.OPTIONS:
		if Settings.OPTIONS[option].page == id:
			_add_option(option)
	match id:
		"controls":
			_add_keys()
		"touch":
			var edit := UI.button(tr("EDIT_LAYOUT"), _edit_layout, "edit")
			_rows.add_child(edit)
			_rows.move_child(edit, 0)
		"camera":
			_side.add_child(UI.label(tr("PREVIEW"), 24, UI.DIM))
			var preview := ViewPreview.new()
			preview.custom_minimum_size = Vector2(_side_width, _side_width * 0.5625)
			_side.add_child(preview)
			_add_note("FOV_NOTE")
		"crosshair":
			_add_crosshair_tools()
	_scroll.scroll_vertical = 0


func _reset() -> void:
	Settings.reset_page(page)
	show_page(page)


func _say(text: String, good := true) -> void:
	_notice.text = text
	_notice.add_theme_color_override("font_color", UI.GOOD if good else UI.BAD)
	_notice.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(2.0)
	tween.tween_property(_notice, "modulate:a", 0.0, 0.4)


# --- Rows ---

func _row(text: String) -> HBoxContainer:
	var frame := UI.panel(UI.ROW, 16, 4)
	frame.custom_minimum_size.y = 56
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	_rows.add_child(frame)
	var row := UI.row(14)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.add_child(row)
	var label := UI.label(text, 23)
	label.custom_minimum_size.x = LABEL_WIDTH
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(label)
	return row


func _add_option(id: StringName) -> void:
	var option := Settings.OPTIONS[id]
	var row := _row(tr("OPT_" + String(id).to_upper()))
	match option.kind:
		"toggle":
			_add_choice(row, id, ["OFF", "ON"])
		"choice":
			_add_choice(row, id, option.names)
		"slider":
			_add_slider(row, id, option)


## Arrows on both sides of the value: easier to hit on a phone than a list.
func _add_choice(row: HBoxContainer, id: StringName, names: Array) -> void:
	var value := UI.label("", 23, UI.ACCENT)
	value.custom_minimum_size.x = 170
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var show_value := func() -> void: value.text = tr(names[int(Settings.get(id))])
	var step := func(by: int) -> void:
		Settings.change(id, posmod(int(Settings.get(id)) + by, names.size()))
		if id == &"language":
			_rebuild.call_deferred()
	for part: Control in [_arrow("back", step.bind(-1)), value, _arrow("next", step.bind(1))]:
		row.add_child(part)
	show_value.call()
	_refreshers.append(show_value)
	_connect_refresh()


func _arrow(icon_name: String, action: Callable) -> Button:
	var button := UI.button("", action, icon_name, 18)
	button.custom_minimum_size = Vector2(54, 46)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return button


func _add_slider(row: HBoxContainer, id: StringName, option: Dictionary) -> void:
	var slider := HSlider.new()
	slider.min_value = option.min
	slider.max_value = option.max
	slider.step = option.step
	slider.custom_minimum_size = Vector2(200 if _side.visible and _side_width < 400.0 else 260, 44)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	var value := UI.label("", 23, UI.ACCENT)
	value.custom_minimum_size.x = 72
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	var digits: int = 0 if option.step >= 1.0 else (1 if is_equal_approx(snappedf(option.step, 0.1), option.step) else 2)
	var show_value := func() -> void:
		slider.set_value_no_signal(Settings.get(id))
		value.text = String.num(Settings.get(id), digits).pad_decimals(digits) + option.get("unit", "")
	slider.value_changed.connect(func(amount: float) -> void: Settings.change(id, amount))
	show_value.call()
	_refreshers.append(show_value)
	_connect_refresh()


## One option can change others (quality presets), so every row listens.
func _connect_refresh() -> void:
	if not Settings.changed.is_connected(_refresh):
		Settings.changed.connect(_refresh)


func _refresh() -> void:
	for refresher in _refreshers:
		refresher.call()


func _rebuild() -> void:
	var fresh := SettingsPage.new()
	for connection in closed.get_connections():
		fresh.closed.connect(connection.callable)
	get_parent().add_child(fresh)
	fresh.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fresh.show_page("game")
	queue_free()


func _add_note(key: String) -> void:
	var note := UI.label(tr(key), 20, UI.DIM, UI.FONT_BODY)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = _side_width - 20.0
	_side.add_child(note)


func _edit_layout() -> void:
	var editor := TouchLayoutEditor.new()
	get_parent().add_child(editor)
	editor.process_mode = Node.PROCESS_MODE_ALWAYS
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# --- Crosshair ---

func _add_crosshair_tools() -> void:
	_side.add_child(UI.label(tr("PREVIEW"), 24, UI.DIM))
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(_side_width, 220)
	frame.clip_contents = true
	_side.add_child(frame)
	# Half dark, half bright, so it can be judged against both.
	var dark := ColorRect.new()
	dark.color = Color(0.2, 0.22, 0.21)
	UI.fill(frame, dark)
	var bright := ColorRect.new()
	bright.color = Color(0.68, 0.72, 0.74)
	frame.add_child(bright)
	bright.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	bright.anchor_left = 0.5
	bright.offset_left = 0
	UI.fill(frame, Crosshair.new())
	var code := LineEdit.new()
	code.text = Settings.crosshair_code()
	code.custom_minimum_size.y = 50
	code.select_all_on_focus = true
	_side.add_child(code)
	_refreshers.append(func() -> void:
		if not code.has_focus():
			code.text = Settings.crosshair_code())
	var row: BoxContainer = UI.column(8) if _side_width < 400.0 else UI.row(8)
	_side.add_child(row)
	row.add_child(UI.wide(UI.button(tr("COPY_CODE"), func() -> void:
		DisplayServer.clipboard_set(Settings.crosshair_code())
		_say(tr("COPIED")), "copy", 22)))
	row.add_child(UI.wide(UI.button(tr("USE_CODE"), func() -> void:
		code.release_focus()
		var text := code.text if code.text != Settings.crosshair_code() else DisplayServer.clipboard_get()
		if Settings.load_crosshair_code(text):
			_say(tr("CODE_OK"))
		else:
			_say(tr("CODE_BAD"), false)
			code.text = Settings.crosshair_code(), "paste", 22)))
	_add_note("CODE_NOTE")


# --- Keys ---

func _add_keys() -> void:
	_rows.add_child(UI.label(tr("KEYS"), 26, UI.DIM))
	for action in Settings.ACTIONS:
		var row := _row(tr("ACT_" + String(action).to_upper()))
		var button := UI.button(Settings.binding_name(action), _listen.bind(action), "", 22)
		button.custom_minimum_size = Vector2(240, 46)
		row.add_child(button)
		_key_buttons[action] = button


func _listen(action: StringName) -> void:
	_listening = action
	_key_buttons[action].text = tr("PRESS_KEY")
	_key_buttons[action].add_theme_color_override("font_color", UI.ACCENT)


func _input(event: InputEvent) -> void:
	if _listening == &"":
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close()
		return
	var code := 0
	if event is InputEventKey and event.pressed and not event.echo:
		code = event.physical_keycode
	elif event is InputEventMouseButton and event.pressed:
		code = -event.button_index
	if code == 0:
		return
	get_viewport().set_input_as_handled()
	if code != KEY_ESCAPE or _listening == &"pause":
		Settings.bind(_listening, code)
	_listening = &""
	for action in _key_buttons:
		_key_buttons[action].text = Settings.binding_name(action)
		_key_buttons[action].remove_theme_color_override("font_color")
