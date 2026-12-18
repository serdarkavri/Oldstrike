class_name ProfilePage
extends HBoxContainer
## Name, rank and career numbers.


func _ready() -> void:
	add_theme_constant_override("separation", 18)
	var left := UI.panel(UI.PANEL, 22, 18)
	left.custom_minimum_size.x = 360
	add_child(left)
	var box := UI.column(10)
	left.add_child(box)
	box.add_child(UI.label(tr("PLAYER_NAME"), 20, UI.DIM))
	var name_edit := LineEdit.new()
	name_edit.text = Game.player_name
	name_edit.placeholder_text = tr("YOU")
	name_edit.max_length = 16
	name_edit.custom_minimum_size.y = 56
	name_edit.text_changed.connect(func(text: String) -> void: Game.player_name = text.strip_edges())
	name_edit.focus_exited.connect(Game.save_profile)
	box.add_child(name_edit)
	var level := Game.level()
	box.add_child(UI.label(tr(Game.rank_key(level)), 36, UI.ACCENT, UI.FONT_BOLD))
	var base := Game.xp_for_level(level)
	var next := Game.xp_for_level(level + 1)
	box.add_child(UI.label(tr("LEVEL_STATE") % [level, Game.xp - base, next - base], 22, UI.TEXT))
	var bar := ProgressBar.new()
	bar.max_value = next - base
	bar.value = Game.xp - base
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	box.add_child(bar)

	var right := UI.panel(UI.PANEL, 22, 18)
	right.custom_minimum_size.x = 360
	add_child(right)
	var list := UI.column(6)
	right.add_child(list)
	var ratio := Game.total_kills / float(maxi(Game.total_deaths, 1))
	var heads := 100.0 * Game.total_headshots / maxi(Game.total_kills, 1)
	var wins := 100.0 * Game.matches_won / maxi(Game.matches_played, 1)
	for row: Array in [["CAREER_MATCHES", str(Game.matches_played)], ["CAREER_WINS", "%d  (%d%%)" % [Game.matches_won, roundi(wins)]],
			["CAREER_KILLS", str(Game.total_kills)], ["CAREER_DEATHS", str(Game.total_deaths)], ["CAREER_RATIO", "%.2f" % ratio],
			["CAREER_HEADSHOTS", "%d%%" % roundi(heads)], ["CAREER_PLANTED", str(Game.bombs_planted)], ["CAREER_DEFUSED", str(Game.bombs_defused)]]:
		var line := UI.row()
		list.add_child(line)
		line.add_child(UI.wide(UI.label(tr(row[0]), 23, UI.DIM)))
		line.add_child(UI.label(row[1], 25))
	var favourite := Game.favourite_weapon()
	if favourite != &"":
		var line := UI.row()
		list.add_child(line)
		line.add_child(UI.wide(UI.label(tr("CAREER_FAVOURITE"), 23, UI.DIM)))
		line.add_child(UI.picture(Game.weapon(favourite).icon(), Vector2(110, 40)))
		line.add_child(UI.label(str(Game.weapon_kills[favourite]), 25))
