extends Control
## Front end: pages on the left, the chosen agent or weapon on the right.

const PAGES: Array[String] = ["play", "loadout", "agents", "profile"]
const ICONS: Array[String] = ["play", "loadout", "agents", "profile"]

## Kept while the program runs, so leaving a match returns to the same page.
static var _page := "play"

var _stage := MenuStage.new()
var _tabs: Dictionary[String, Button] = {}
var _content: MarginContainer
var _screen: Control


func _ready() -> void:
	theme = UI.theme()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_all()
	Sfx.set_ambience(false)
	add_child(_stage)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Darker towards the left so the text stays readable.
	var shade := TextureRect.new()
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = [Color(UI.BACK, 0.94), Color(UI.BACK, 0.0)]
	fade.gradient.offsets = [0.3, 0.75]
	shade.texture = fade
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	UI.fill(self, shade)
	_build()


func _build() -> void:
	if _screen != null:
		_screen.queue_free()
	_tabs.clear()
	_screen = Control.new()
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.fill(self, _screen)
	var header := UI.row(8)
	_screen.add_child(header)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE)
	header.offset_left = 44
	header.offset_right = -44
	header.offset_top = 20
	var title := UI.label("PROJECT STRIKE", 40, UI.ACCENT, UI.FONT_BOLD)
	title.custom_minimum_size.x = 270
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(title)
	for index in PAGES.size():
		var tab := UI.button(tr("NAV_" + PAGES[index].to_upper()), show_page.bind(PAGES[index]), ICONS[index], 25)
		tab.toggle_mode = true
		header.add_child(tab)
		_tabs[PAGES[index]] = tab
	header.add_child(UI.spacer())
	var rank := UI.label("%s  ·  %d" % [tr(Game.rank_key(Game.level())), Game.level()], 24, UI.DIM)
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(rank)
	header.add_child(UI.button("", show_page.bind("credits"), "info", 26))
	header.add_child(UI.button(tr("SETTINGS"), _open_settings, "settings", 25))
	_content = MarginContainer.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("margin_left", 44)
	_content.add_theme_constant_override("margin_right", 44)
	_content.add_theme_constant_override("margin_top", 104)
	_content.add_theme_constant_override("margin_bottom", 26)
	UI.fill(_screen, _content)
	_screen.move_child(_content, 0)
	show_page(_page)


func show_page(id: String) -> void:
	_page = id
	for tab in _tabs:
		_tabs[tab].button_pressed = tab == id
	UI.clear(_content)
	Game.save_profile()
	var page: Control
	match id:
		"loadout":
			var loadout := LoadoutPage.new()
			loadout.weapon_shown.connect(_stage.show_weapon)
			page = loadout
		"agents":
			var agents := AgentsPage.new()
			agents.agent_shown.connect(_show_agent)
			page = agents
		"profile":
			page = ProfilePage.new()
		"credits":
			page = _credits()
		_:
			page = PlayPage.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if id != "loadout" else Control.SIZE_EXPAND_FILL
	_content.add_child(page)
	if id not in ["loadout", "agents"]:
		_show_agent(Game.agent((Game.side if Game.side < 2 else 0) as AgentData.Team))


func _show_agent(agent: AgentData) -> void:
	var weapon := Game.weapon(Game.primary)
	if not weapon.can_buy(agent.team):
		weapon = Game.weapon([&"m4a1", &"akm"][agent.team])
	_stage.show_agent(agent, weapon)


func _credits() -> Control:
	var panel := UI.panel(UI.PANEL, 22, 14)
	panel.custom_minimum_size.x = 760
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var text := UI.label(Credits.text(), 19, UI.TEXT, UI.FONT_BODY)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(text)
	return panel


func _open_settings() -> void:
	var settings := SettingsPage.new()
	settings.closed.connect(_build)
	UI.fill(self, settings)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag:
		_stage.swipe(event.relative.x)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and not Settings.uses_touch():
		_stage.swipe(event.relative.x)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if UI.close_top(self):
			return
		Game.save_profile()
		if _page == "play":
			get_tree().quit()
		else:
			show_page("play")
