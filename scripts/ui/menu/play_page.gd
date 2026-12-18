class_name PlayPage
extends HBoxContainer
## Mode, side, bots and difficulty, and the button that starts the match.

const MODE_ICONS: Array[String] = ["bomb", "team", "solo", "ladder", "flag"]

var _modes: Array[Button] = []
var _options: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	var list := UI.column(8)
	list.custom_minimum_size.x = 400
	add_child(list)
	for index in Game.MODE_KEYS.size():
		var card := UI.button("", _choose.bind(index))
		card.toggle_mode = true
		card.custom_minimum_size = Vector2(400, 86)
		list.add_child(card)
		var row := UI.row(16)
		UI.fill(card, row, 12.0)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(UI.picture(UI.icon(MODE_ICONS[index]), Vector2(46, 46)))
		var text := UI.column(-3)
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UI.wide(text))
		text.add_child(UI.label(tr(Game.MODE_KEYS[index]), 28, UI.TEXT, UI.FONT_BOLD))
		var about := UI.label(tr(Game.MODE_KEYS[index] + "_ABOUT"), 18, UI.DIM)
		about.clip_text = true
		text.add_child(about)
		_modes.append(card)
	_options = UI.column(8)
	_options.custom_minimum_size.x = 340
	add_child(_options)
	_choose(Game.mode)


func _choose(index: int) -> void:
	Game.mode = index as Game.Mode
	for mode in _modes.size():
		var chosen := mode == index
		_modes[mode].button_pressed = chosen
		for label: Label in _modes[mode].find_children("*", "Label", true, false):
			label.add_theme_color_override("font_color", UI.INK if chosen else (UI.TEXT if label.get_index() == 0 else UI.DIM))
		(_modes[mode].find_children("*", "TextureRect", true, false)[0] as TextureRect).modulate = UI.INK if chosen else Color.WHITE
	_fill_options()


func _fill_options() -> void:
	UI.clear(_options)
	if Game.is_team_mode():
		_stepper("SIDE", ["TEAM_CT", "TEAM_T", "RANDOM"], Game.side, func(value: int) -> void: Game.side = value)
	var sizes: Array[String] = []
	for bots in range(1, 12):
		# The larger half plays against the player when the number is odd.
		sizes.append("%d – %d" % [(bots + 1) / 2, bots + 1 - (bots + 1) / 2] if Game.is_team_mode() else str(bots))
	_stepper("PLAYERS" if Game.is_team_mode() else "BOTS", sizes, Game.bot_count - 1, func(value: int) -> void: Game.bot_count = value + 1)
	_stepper("DIFFICULTY", Game.DIFFICULTY_KEYS, Game.difficulty, func(value: int) -> void: Game.difficulty = value)
	_stepper("HARDCORE", ["OFF", "ON"], 1 if Game.hardcore else 0, func(value: int) -> void: Game.hardcore = value == 1)
	if Game.mode == Game.Mode.BOMB:
		var rounds: Array[String] = []
		for count in range(2, 14):
			rounds.append(str(count))
		_stepper("ROUNDS_TO_WIN", rounds, Game.rounds_to_win - 2, func(value: int) -> void: Game.rounds_to_win = value + 2)
	_options.add_child(UI.spacer())
	_options.add_child(UI.primary_button(tr("PLAY"), func() -> void:
		Game.save_profile()
		get_tree().change_scene_to_file(Game.MATCH_SCENE), "play", 38))


func _stepper(key: String, names: Array, start: int, changed: Callable) -> void:
	var frame := UI.panel(UI.PANEL, 12, 6)
	_options.add_child(frame)
	var box := UI.column(0)
	frame.add_child(box)
	box.add_child(UI.label(tr(key), 18, UI.DIM))
	var row := UI.row(6)
	box.add_child(row)
	var value := UI.label(tr(names[start]), 26, UI.ACCENT)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI.wide(value)
	var at: Array[int] = [start]
	var step := func(by: int) -> void:
		at[0] = posmod(at[0] + by, names.size())
		value.text = tr(names[at[0]])
		changed.call(at[0])
	for part: Control in [UI.button("", step.bind(-1), "back", 18), value, UI.button("", step.bind(1), "next", 18)]:
		if part is Button:
			part.custom_minimum_size = Vector2(58, 48)
			(part as Button).icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(part)
