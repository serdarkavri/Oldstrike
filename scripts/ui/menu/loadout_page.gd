class_name LoadoutPage
extends HBoxContainer
## Weapons with their numbers, the knife and the perk.

## The weapon under the finger, for the stage.
signal weapon_shown(data: WeaponData)

const TABS: Array[String] = ["PRIMARY", "SECONDARY", "KNIFE", "PERK"]

var _tab := 0
var _tabs: Array[Button] = []
var _grid: GridContainer
var _side: VBoxContainer
var _cards: Dictionary[StringName, Button] = {}


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	var left := UI.column(10)
	left.custom_minimum_size.x = 560
	add_child(left)
	var tabs := UI.row(6)
	left.add_child(tabs)
	for index in TABS.size():
		var tab := UI.button(tr(TABS[index]), show_tab.bind(index))
		tab.toggle_mode = true
		tabs.add_child(UI.wide(tab))
		_tabs.append(tab)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)
	_side = UI.column(6)
	_side.alignment = BoxContainer.ALIGNMENT_END
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.wide(_side))
	show_tab.call_deferred(0)


func show_tab(index: int) -> void:
	_tab = index
	for tab in _tabs.size():
		_tabs[tab].button_pressed = tab == index
	UI.clear(_grid)
	_cards.clear()
	_grid.columns = 3 if index < 3 else 1
	if index == 3:
		_fill_perks()
		return
	for data in Game.weapons_in_slot(index as WeaponData.Slot):
		var card := UI.button("", _choose.bind(data))
		card.toggle_mode = true
		card.custom_minimum_size = Vector2(178, 104)
		_grid.add_child(card)
		var box := UI.column(0)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.fill(card, box, 8.0)
		box.add_child(UI.picture(data.icon(), Vector2(150, 56)))
		var caption := UI.label(data.display_name, 21)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(caption)
		_cards[data.id] = card
	_choose(Game.weapon([Game.primary, Game.secondary, Game.knife][index]))


func _choose(data: WeaponData) -> void:
	match data.slot:
		WeaponData.Slot.PRIMARY:
			Game.primary = data.id
		WeaponData.Slot.SECONDARY:
			Game.secondary = data.id
		WeaponData.Slot.MELEE:
			Game.knife = data.id
	for id in _cards:
		var chosen := id == data.id
		_cards[id].button_pressed = chosen
		(_cards[id].find_children("*", "TextureRect", true, false)[0] as TextureRect).modulate = UI.INK if chosen else Color.WHITE
		(_cards[id].find_children("*", "Label", true, false)[0] as Label).add_theme_color_override("font_color", UI.INK if chosen else UI.TEXT)
	weapon_shown.emit(data)
	_show_numbers(data)


func _show_numbers(data: WeaponData) -> void:
	UI.clear(_side)
	var panel := UI.panel(UI.PANEL, 18, 12)
	_side.add_child(panel)
	var box := UI.column(5)
	panel.add_child(box)
	var head := UI.row()
	box.add_child(head)
	head.add_child(UI.wide(UI.label(data.display_name, 34, UI.TEXT, UI.FONT_BOLD)))
	head.add_child(UI.label(tr(Game.KIND_KEYS[data.kind]), 20, UI.DIM))
	if data.is_knife():
		box.add_child(UI.label(tr("KNIFE_ABOUT"), 20, UI.DIM))
		return
	var bars := GridContainer.new()
	bars.columns = 2
	bars.add_theme_constant_override("h_separation", 26)
	bars.add_theme_constant_override("v_separation", 2)
	box.add_child(bars)
	_bar(bars, "STAT_DAMAGE", data.damage * data.pellets, 130.0, "%d × %d" % [data.pellets, int(data.damage)] if data.pellets > 1 else str(int(data.damage)))
	_bar(bars, "STAT_ACCURACY", 1.0 - minf(data.aim_spread / 0.8, 0.95), 1.0)
	_bar(bars, "STAT_ARMOUR", data.armour_ratio, 1.0, "%d%%" % roundi(data.armour_ratio * 100))
	_bar(bars, "STAT_CONTROL", 1.0 - minf(data.recoil / 2.6, 0.92), 1.0)
	_bar(bars, "STAT_RATE", data.rounds_per_minute, 1100.0, str(int(data.rounds_per_minute)))
	_bar(bars, "STAT_MOBILITY", data.move_multiplier - 0.7, 0.3, str(roundi(data.move_multiplier * 250)))
	var facts := UI.row(26)
	box.add_child(facts)
	facts.add_child(UI.label("%s %d / %d" % [tr("STAT_MAGAZINE"), data.magazine, data.reserve], 20, UI.DIM))
	facts.add_child(UI.label("%s %.1f s" % [tr("STAT_RELOAD"), data.reload_time], 20, UI.DIM))
	facts.add_child(UI.label("$ %d" % data.price, 20, UI.GOOD))
	if data.buyer != WeaponData.Buyer.BOTH:
		facts.add_child(UI.label(tr("ONLY_FOR") % tr(MatchController.TEAM_KEYS[0 if data.buyer == WeaponData.Buyer.CT else 1]), 20, UI.ACCENT))
	var note := UI.label(tr("LOADOUT_NOTE"), 17, UI.DIM, UI.FONT_BODY)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	if data.slot in [WeaponData.Slot.PRIMARY, WeaponData.Slot.SECONDARY]:
		_add_attachments(box, data)


func _add_attachments(box: Control, data: WeaponData) -> void:
	var row := UI.row(8)
	box.add_child(row)
	var is_primary := data.slot == WeaponData.Slot.PRIMARY
	if data.scope != WeaponData.Scope.SNIPER:
		var o := Game.primary_optic if is_primary else Game.secondary_optic
		row.add_child(UI.wide(_att_button("ATT_OPTIC", AttachmentData.OPTIC_KEYS, o, func(v: int) -> void:
			if is_primary: Game.primary_optic = v else: Game.secondary_optic = v
			weapon_shown.emit(data)
			_show_numbers(data))))
	var b := Game.primary_barrel if is_primary else Game.secondary_barrel
	row.add_child(UI.wide(_att_button("ATT_BARREL", AttachmentData.BARREL_KEYS, b, func(v: int) -> void:
		if is_primary: Game.primary_barrel = v else: Game.secondary_barrel = v
		weapon_shown.emit(data)
		_show_numbers(data))))
	var l := Game.primary_laser if is_primary else Game.secondary_laser
	row.add_child(UI.wide(_att_button("ATT_LASER", AttachmentData.LASER_KEYS, l, func(v: int) -> void:
		if is_primary: Game.primary_laser = v else: Game.secondary_laser = v
		weapon_shown.emit(data)
		_show_numbers(data))))


func _att_button(title_key: String, keys: Array[String], current: int, on_change: Callable) -> Button:
	var btn := UI.button("%s: %s" % [tr(title_key), tr(keys[current])], func() -> void:
		on_change.call((current + 1) % keys.size()), "", 18)
	btn.custom_minimum_size.y = 42
	return btn


func _bar(box: Control, key: String, value: float, top: float, text := "") -> void:
	var row := UI.row(8)
	box.add_child(UI.wide(row))
	var caption := UI.label(tr(key), 20, UI.DIM)
	caption.custom_minimum_size.x = 122
	row.add_child(caption)
	var bar := ProgressBar.new()
	bar.max_value = top
	bar.step = 0.0
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(50, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var number := UI.label(text, 21)
	number.custom_minimum_size.x = 52
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)


func _fill_perks() -> void:
	UI.clear(_side)
	for index in Game.PERK_KEYS.size():
		var card := UI.button("", func() -> void:
			Game.perk = index as Game.Perk
			show_tab(3))
		card.toggle_mode = true
		card.button_pressed = Game.perk == index
		card.custom_minimum_size = Vector2(546, 76)
		_grid.add_child(card)
		var box := UI.column(-2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		UI.fill(card, box, 12.0)
		var chosen := Game.perk == index
		box.add_child(UI.label(tr(Game.PERK_KEYS[index]), 26, UI.INK if chosen else UI.TEXT))
		box.add_child(UI.label(tr(Game.PERK_KEYS[index] + "_ABOUT"), 19, UI.INK if chosen else UI.DIM))
