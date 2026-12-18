class_name Scoreboard
extends VBoxContainer
## Everybody's kills, deaths and score, one table per side.

const COLUMNS: Array[String] = ["BOARD_KILLS", "BOARD_DEATHS", "BOARD_ASSISTS", "BOARD_HEADSHOTS", "BOARD_SCORE"]

var controller: MatchController


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	alignment = BoxContainer.ALIGNMENT_CENTER


func refresh() -> void:
	UI.clear(self)
	var title := UI.outline(UI.label(tr(Game.MODE_KEYS[Game.mode]), 26, UI.TEXT, UI.FONT_BOLD))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(title)
	var order := controller.standings()
	if not Game.is_team_mode():
		add_child(_table(order, -1))
		return
	var sides := UI.row(16)
	sides.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(sides)
	for team in 2:
		sides.add_child(_table(order.filter(func(who: Combatant) -> bool: return who.team == team), team))


func _table(people: Array, team: int) -> Control:
	var panel := UI.panel(UI.PANEL, 14, 12)
	var box := UI.column(5)
	panel.add_child(box)
	var tint := MatchController.TEAM_COLORS[team] if team >= 0 else UI.ACCENT
	if team >= 0:
		var head := UI.row()
		box.add_child(head)
		head.add_child(UI.wide(UI.label(tr(MatchController.TEAM_KEYS[team]), 30, tint, UI.FONT_BOLD)))
		head.add_child(UI.label(str(int(controller.team_scores[team])), 34, tint, UI.FONT_BOLD))
	var show_money := controller.rounds != null and team == controller.player.team
	box.add_child(_line(null, show_money))
	for who: Combatant in people:
		box.add_child(_line(who, show_money))
	return panel


func _line(who: Combatant, show_money: bool) -> Control:
	var own := who == controller.player
	var frame := UI.panel(Color(UI.ACCENT, 0.16) if own else (Color(UI.ROW, 0.6) if who != null else Color.TRANSPARENT), 8, 3)
	var row := UI.row(8)
	frame.add_child(row)
	if who == null:
		row.add_child(UI.picture(null, Vector2(36, 10)))
		row.add_child(UI.wide(UI.label(tr("BOARD_NAME"), 18, UI.DIM)))
		row.add_child(_cell("$" if show_money else "", 62, 18, UI.DIM))
		for key in COLUMNS:
			row.add_child(_cell(tr(key), 52, 18, UI.DIM))
		return frame
	frame.modulate.a = 1.0 if who.alive else 0.55
	row.add_child(UI.picture(UI.icon("skull") if not who.alive else UI.portrait(who.agent.id), Vector2(36, 36)))
	var name_label := UI.label(who.display_name, 23, UI.ACCENT if own else UI.TEXT)
	name_label.custom_minimum_size.x = 120
	name_label.clip_text = true
	row.add_child(UI.wide(name_label))
	row.add_child(_cell("$%d" % who.money if show_money else "", 62, 20, UI.GOOD))
	var share := "%d%%" % roundi(100.0 * who.headshots / who.kills) if who.kills > 0 else "–"
	for value: String in [str(who.kills), str(who.deaths), str(who.assists), share, str(who.score)]:
		row.add_child(_cell(value, 52, 22, UI.TEXT))
	return frame


func _cell(text: String, width: float, size_: int, color: Color) -> Label:
	var label := UI.label(text, size_, color)
	label.custom_minimum_size.x = width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
