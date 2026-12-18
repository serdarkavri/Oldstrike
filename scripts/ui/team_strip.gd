class_name TeamStrip
extends HBoxContainer
## Portraits of one side next to the score; the dead are greyed out.

const PORTRAIT := Vector2(38, 38)

var controller: MatchController
var team := 0

var _faces: Dictionary[Combatant, PanelContainer] = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	alignment = BoxContainer.ALIGNMENT_END if team == 0 else BoxContainer.ALIGNMENT_BEGIN


func rebuild() -> void:
	UI.clear(self)
	_faces.clear()
	for who in controller.combatants:
		if who.team != team:
			continue
		var frame := PanelContainer.new()
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := UI.box(Color(MatchController.TEAM_COLORS[team].darkened(0.55), 0.9), 3, 1, 1)
		style.border_color = Color.WHITE if who == controller.player else MatchController.TEAM_COLORS[team]
		style.border_width_bottom = 3
		frame.add_theme_stylebox_override("panel", style)
		frame.add_child(UI.picture(UI.portrait(who.agent.id), PORTRAIT))
		add_child(frame)
		_faces[who] = frame


func refresh() -> void:
	for who in _faces:
		_faces[who].modulate = Color.WHITE if who.alive else Color(0.45, 0.45, 0.45, 0.55)
