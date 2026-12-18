class_name KillFeed
extends VBoxContainer
## Who killed whom with what, newest line at the bottom.

const LINES := 5
const SECONDS := 6.0

var player: Combatant


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)


func add(killer: Combatant, victim: Combatant, cause: StringName, headshot: bool) -> void:
	var back := Color(0.04, 0.05, 0.06, 0.74)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_SHRINK_END
	var style := UI.outlined(back, UI.BAD, 2) if killer == player and victim != player else UI.box(back)
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	style.content_margin_left = 10
	style.content_margin_right = 10
	if victim == player:
		style.bg_color = Color(0.36, 0.05, 0.04, 0.82)
	frame.add_theme_stylebox_override("panel", style)
	var row := UI.row(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(row)
	if killer != null and killer != victim:
		row.add_child(UI.label(killer.display_name, 21, name_color(killer)))
	row.add_child(UI.picture(cause_icon(cause), Vector2(70 if Game.has_weapon(cause) else 28, 26)))
	if headshot:
		row.add_child(UI.picture(UI.icon("headshot"), Vector2(26, 26)))
	row.add_child(UI.label(victim.display_name, 21, name_color(victim)))
	add_child(frame)
	while get_child_count() > LINES:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var tween := frame.create_tween()
	tween.tween_interval(SECONDS)
	tween.tween_property(frame, "modulate:a", 0.0, 0.4)
	tween.tween_callback(frame.queue_free)


## In a free-for-all only the player has a colour of their own.
func name_color(who: Combatant) -> Color:
	if who.team >= 0:
		return MatchController.TEAM_COLORS[who.team]
	return UI.ACCENT if who == player else UI.TEXT


static func cause_icon(cause: StringName) -> Texture2D:
	if Game.has_weapon(cause):
		return Game.weapon(cause).icon()
	if cause in Grenade.IDS:
		return UI.weapon_picture(cause)
	match cause:
		&"bomb":
			return UI.icon("bomb")
		&"airstrike":
			return UI.icon("streak")
	return UI.icon("skull")
