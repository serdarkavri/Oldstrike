class_name UI
extends RefCounted
## Colours, fonts and small building blocks shared by every screen.

const BACK := Color(0.052, 0.07, 0.085)
const PANEL := Color(0.075, 0.1, 0.12, 0.93)
const ROW := Color(0.125, 0.16, 0.185, 0.92)
const ROW_LIGHT := Color(0.19, 0.235, 0.265, 0.95)
const LINE := Color(0.27, 0.34, 0.38)
const TEXT := Color(0.92, 0.94, 0.95)
const DIM := Color(0.6, 0.67, 0.71)
const ACCENT := Color(0.95, 0.71, 0.24)
const INK := Color(0.07, 0.085, 0.1)
const GOOD := Color(0.5, 0.8, 0.47)
const BAD := Color(0.9, 0.36, 0.28)

const FONT: Font = preload("res://assets/ui/fonts/BarlowCondensed-SemiBold.ttf")
const FONT_BOLD: Font = preload("res://assets/ui/fonts/BarlowCondensed-Bold.ttf")
const FONT_BODY: Font = preload("res://assets/ui/fonts/BarlowCondensed-Medium.ttf")

static var _theme: Theme
static var _textures: Dictionary[String, Texture2D] = {}


## Pictures stay in memory: one that is only drawn and not kept anywhere would be
## freed before it reaches the screen.
static func _kept(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path)
	return _textures[path]


static func icon(name: String) -> Texture2D:
	return _kept("res://assets/ui/icons/%s.svg" % name)


## Silhouette of a weapon or grenade.
static func weapon_picture(id: StringName) -> Texture2D:
	return _kept("res://assets/ui/weapons/%s.png" % id)


static func portrait(id: StringName) -> Texture2D:
	return _kept("res://assets/ui/agents/%s.png" % id)


static func box(color: Color, radius := 3, margin_x := 14.0, margin_y := 8.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin_x
	style.content_margin_right = margin_x
	style.content_margin_top = margin_y
	style.content_margin_bottom = margin_y
	return style


static func outlined(color: Color, border: Color, width := 2, radius := 3) -> StyleBoxFlat:
	var style := box(color, radius)
	style.border_color = border
	style.set_border_width_all(width)
	return style


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = FONT
	_theme.default_font_size = 24
	_theme.set_color("font_color", "Label", TEXT)
	for state: Array in [["normal", ROW, TEXT], ["hover", ROW_LIGHT, TEXT], ["pressed", ACCENT, INK], ["hover_pressed", ACCENT, INK],
			["disabled", Color(ROW, 0.45), Color(DIM, 0.45)]]:
		_theme.set_stylebox(state[0], "Button", box(state[1]))
		_theme.set_color("font_color" if state[0] == "normal" else "font_%s_color" % state[0], "Button", state[2])
		_theme.set_color("icon_%s_color" % state[0], "Button", state[2])
	_theme.set_stylebox("focus", "Button", outlined(Color.TRANSPARENT, Color(ACCENT, 0.7)))
	_theme.set_constant("h_separation", "Button", 10)
	var track := box(LINE, 4, 0, 5)
	var filled := box(ACCENT, 4, 0, 5)
	_theme.set_stylebox("slider", "HSlider", track)
	_theme.set_stylebox("grabber_area", "HSlider", filled)
	_theme.set_stylebox("grabber_area_highlight", "HSlider", filled)
	for grabber: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		_theme.set_icon(grabber, "HSlider", _disc(34, TEXT))
	for bar: String in ["VScrollBar", "HScrollBar"]:
		_theme.set_stylebox("scroll", bar, box(Color(0, 0, 0, 0.25), 4, 4, 4))
		_theme.set_stylebox("grabber", bar, box(LINE, 4, 4, 4))
		_theme.set_stylebox("grabber_highlight", bar, box(DIM, 4, 4, 4))
		_theme.set_stylebox("grabber_pressed", bar, box(ACCENT, 4, 4, 4))
	_theme.set_stylebox("normal", "LineEdit", outlined(ROW, LINE, 1))
	_theme.set_stylebox("focus", "LineEdit", outlined(Color.TRANSPARENT, ACCENT, 2))
	_theme.set_stylebox("panel", "PanelContainer", box(PANEL, 4, 18, 16))
	_theme.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.45), 2, 0, 0))
	_theme.set_stylebox("fill", "ProgressBar", box(ACCENT, 2, 0, 0))
	return _theme


static func _disc(size: int, color: Color) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := (size - 1) * 0.5
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(color, clampf(half - Vector2(x - half, y - half).length(), 0.0, 1.0)))
	return ImageTexture.create_from_image(image)


static func label(text: String, size := 24, color := TEXT, font: Font = FONT) -> Label:
	var view := Label.new()
	view.text = text
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.add_theme_font_size_override("font_size", size)
	view.add_theme_color_override("font_color", color)
	view.add_theme_font_override("font", font)
	return view


## Text drawn over the game.
static func outline(view: Label, width := 5) -> Label:
	view.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	view.add_theme_constant_override("outline_size", width)
	return view


static func picture(texture: Texture2D, size: Vector2, color := Color.WHITE) -> TextureRect:
	var view := TextureRect.new()
	view.texture = texture
	view.custom_minimum_size = size
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.modulate = color
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


static func button(text: String, action: Callable, icon_name := "", size := 24, sound: StringName = &"ui_click") -> Button:
	var view := Button.new()
	view.text = text
	view.custom_minimum_size = Vector2(0, 60)
	view.add_theme_font_size_override("font_size", size)
	if icon_name != "":
		view.icon = icon(icon_name)
		view.expand_icon = false
		view.add_theme_constant_override("icon_max_width", size + 4)
	view.focus_mode = Control.FOCUS_NONE
	view.mouse_entered.connect(func() -> void:
		if not Settings.uses_touch() and not view.disabled:
			Sfx.ui(&"ui_hover"))
	view.pressed.connect(func() -> void:
		Sfx.ui(sound)
		if action.is_valid():
			action.call())
	return view


## The one thing to press on a page.
static func primary_button(text: String, action: Callable, icon_name := "", size := 34) -> Button:
	var view := button(text, action, icon_name, size, &"ui_confirm")
	view.custom_minimum_size.y = 84
	for state: Array in [["normal", ACCENT], ["hover", ACCENT.lightened(0.15)], ["pressed", ACCENT.darkened(0.15)]]:
		view.add_theme_stylebox_override(state[0], box(state[1], 4, 28, 10))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		view.add_theme_color_override(state, INK)
	view.add_theme_font_override("font", FONT_BOLD)
	return view


static func panel(color := PANEL, margin_x := 18.0, margin_y := 16.0) -> PanelContainer:
	var view := PanelContainer.new()
	view.add_theme_stylebox_override("panel", box(color, 4, margin_x, margin_y))
	return view


static func row(separation := 12) -> HBoxContainer:
	var view := HBoxContainer.new()
	view.add_theme_constant_override("separation", separation)
	return view


static func column(separation := 10) -> VBoxContainer:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", separation)
	return view


static func spacer() -> Control:
	var view := Control.new()
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


static func wide(view: Control) -> Control:
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return view


static func clear(box_: Node) -> void:
	for child in box_.get_children():
		box_.remove_child(child)
		child.queue_free()


## Places a control at an anchor preset, moved by `offset`.
static func place(parent: Node, view: Control, preset: Control.LayoutPreset, offset := Vector2.ZERO) -> Control:
	if preset in [Control.PRESET_CENTER, Control.PRESET_CENTER_TOP, Control.PRESET_CENTER_BOTTOM]:
		view.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_RIGHT]:
		view.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_CENTER, Control.PRESET_CENTER_LEFT, Control.PRESET_CENTER_RIGHT]:
		view.grow_vertical = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM, Control.PRESET_BOTTOM_WIDE]:
		view.grow_vertical = Control.GROW_DIRECTION_BEGIN
	parent.add_child(view)
	view.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE)
	view.offset_left += offset.x
	view.offset_right += offset.x
	view.offset_top += offset.y
	view.offset_bottom += offset.y
	return view


static func fill(parent: Node, view: Control, margin := 0.0) -> Control:
	parent.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.offset_left = margin
	view.offset_top = margin
	view.offset_right = -margin
	view.offset_bottom = -margin
	return view


## The phone's back button closes whatever page lies on top of `screen`.
static func close_top(screen: Node) -> bool:
	for index in range(screen.get_child_count() - 1, -1, -1):
		var page := screen.get_child(index)
		if (page is SettingsPage or page is TouchLayoutEditor) and not page.is_queued_for_deletion():
			page.call("close")
			return true
	return false


static func clock(seconds: float) -> String:
	var whole := maxi(ceili(seconds), 0)
	return "%d:%02d" % [whole / 60, whole % 60]
