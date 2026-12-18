class_name AgentsPage
extends HBoxContainer
## One character per side.

signal agent_shown(agent: AgentData)

var _cards: Dictionary[StringName, Button] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	for team in 2:
		var tint := MatchController.TEAM_COLORS[team]
		var column := UI.column(8)
		column.custom_minimum_size.x = 330
		add_child(column)
		column.add_child(UI.label(tr(MatchController.TEAM_KEYS[team]), 30, tint, UI.FONT_BOLD))
		for agent in Game.agents_of(team as AgentData.Team):
			var card := UI.button("", _choose.bind(agent))
			card.toggle_mode = true
			card.custom_minimum_size = Vector2(330, 100)
			column.add_child(card)
			for state: String in ["pressed", "hover_pressed"]:
				card.add_theme_stylebox_override(state, UI.outlined(Color(tint.darkened(0.6), 0.95), tint, 3))
			var row := UI.row(14)
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			UI.fill(card, row, 8.0)
			row.add_child(UI.picture(UI.portrait(agent.id), Vector2(84, 84)))
			var text := UI.column(-2)
			text.mouse_filter = Control.MOUSE_FILTER_IGNORE
			text.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_child(text)
			text.add_child(UI.label(agent.display_name, 29, UI.TEXT, UI.FONT_BOLD))
			text.add_child(UI.label(tr(agent.role), 20, UI.DIM))
			_cards[agent.id] = card
	_mark()
	_show_first.call_deferred()


func _show_first() -> void:
	agent_shown.emit(Game.agent((Game.side if Game.side < 2 else 0) as AgentData.Team))


func _choose(agent: AgentData) -> void:
	Game.agent_ids[agent.team] = agent.id
	_mark()
	agent_shown.emit(agent)


func _mark() -> void:
	for id in _cards:
		_cards[id].button_pressed = id in Game.agent_ids
