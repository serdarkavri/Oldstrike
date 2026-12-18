class_name BuyMenu
extends PanelContainer
## Shop of Bomb Defusal. In the other modes everything is free and changes the
## loadout from the next spawn on.

signal closed

const COLUMNS: Array[Array] = [["KIND_PISTOL", [WeaponData.Kind.PISTOL]], ["KIND_SMG", [WeaponData.Kind.SMG]],
	["KIND_HEAVY", [WeaponData.Kind.SHOTGUN, WeaponData.Kind.MACHINE_GUN]],
	["KIND_RIFLE", [WeaponData.Kind.RIFLE, WeaponData.Kind.SNIPER]]]
const CARD := Vector2(208, 64)

var controller: MatchController
var player: Player

var _money: Label
var _clock: Label
var _grid: HBoxContainer
## item id -> its card
var _cards: Dictionary[StringName, Button] = {}
var _prices: Dictionary[StringName, Label] = {}
var _refresh_left := 0.0
var _team := -2


func _ready() -> void:
	var page := UI.column(12)
	add_child(page)
	var header := UI.row(26)
	page.add_child(header)
	header.add_child(UI.label(tr("BUY_TITLE" if controller.rounds != null else "CHOOSE_WEAPONS"), 32, UI.TEXT, UI.FONT_BOLD))
	_money = UI.label("", 32, UI.GOOD, UI.FONT_BOLD)
	header.add_child(_money)
	header.add_child(UI.spacer())
	_clock = UI.label("", 26, UI.DIM)
	header.add_child(_clock)
	if controller.rounds != null:
		header.add_child(UI.button(tr("AUTO_BUY"), _auto, "reload", 24, &"ui_buy"))
	header.add_child(UI.button(tr("CLOSE"), func() -> void: closed.emit(), "close"))
	_grid = UI.row(10)
	page.add_child(_grid)


func open() -> void:
	if _team != player.team:
		_team = player.team
		_build()
	visible = true
	refresh()


func _build() -> void:
	UI.clear(_grid)
	_cards.clear()
	_prices.clear()
	for entry in COLUMNS:
		var items: Array[StringName] = []
		for data in Game.WEAPONS:
			if data.kind in entry[1] and (controller.rounds == null or data.can_buy(player.team)):
				items.append(data.id)
		items.sort_custom(func(a: StringName, b: StringName) -> bool: return Game.weapon(a).price < Game.weapon(b).price)
		_add_column(entry[0], items)
	if controller.rounds != null:
		var gear: Array[StringName] = [&"vest", &"helmet"]
		if player.team == 0:
			gear.append(&"kit")
		gear.append_array(Grenade.IDS)
		_add_column("KIND_GEAR", gear)


func _add_column(title: String, items: Array[StringName]) -> void:
	var box := UI.column(6)
	_grid.add_child(box)
	box.add_child(UI.label(tr(title), 22, UI.DIM))
	for item in items:
		var card := UI.button("", _pick.bind(item), "", 22, &"ui_click")
		card.custom_minimum_size = CARD
		box.add_child(card)
		var row := UI.row(6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.fill(card, row, 8.0)
		var text := UI.column(-4)
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UI.wide(text))
		var name_label := UI.label(item_name(item), 21)
		name_label.clip_text = true
		text.add_child(name_label)
		var price := UI.label("", 20, UI.DIM)
		text.add_child(price)
		row.add_child(UI.picture(item_icon(item), Vector2(88 if Game.has_weapon(item) else 40, 34)))
		_cards[item] = card
		_prices[item] = price


static func item_name(item: StringName) -> String:
	var kind := Grenade.IDS.find(item)
	if kind >= 0:
		return TranslationServer.translate(Grenade.NAME_KEYS[kind])
	if item in [&"vest", &"helmet", &"kit"]:
		return TranslationServer.translate("GEAR_" + String(item).to_upper())
	return Game.weapon(item).display_name


static func item_icon(item: StringName) -> Texture2D:
	match item:
		&"vest":
			return UI.icon("armour")
		&"helmet", &"kit":
			return UI.icon(item)
	return UI.weapon_picture(item)


func _process(delta: float) -> void:
	_refresh_left -= delta
	if visible and _refresh_left <= 0.0:
		refresh()


func refresh() -> void:
	_refresh_left = 0.25
	var rounds := controller.rounds
	if rounds == null:
		_money.text = ""
		_clock.text = tr("NEXT_SPAWN")
		for item in _cards:
			var chosen := item == Game.primary or item == Game.secondary
			_prices[item].text = tr("CHOSEN") if chosen else ""
			_prices[item].modulate = UI.ACCENT
		return
	if not rounds.can_buy(player):
		closed.emit()
		return
	_money.text = "$ %d" % player.money
	var left := rounds.buy_time_left() + (controller.countdown_left if controller.phase == MatchController.Phase.COUNTDOWN else 0.0)
	_clock.text = UI.clock(left)
	for item in _cards:
		var price := rounds.price_for(player, item)
		_cards[item].disabled = price < 0 or price > player.money
		_cards[item].modulate.a = 0.5 if _cards[item].disabled else 1.0
		_prices[item].text = tr("OWNED") if price < 0 else "$ %d" % price
		_prices[item].modulate = UI.ACCENT if price < 0 else (Color.WHITE if price <= player.money else UI.BAD)


func _pick(item: StringName) -> void:
	if controller.rounds != null:
		Sfx.ui(&"ui_buy" if controller.rounds.buy(player, item) else &"ui_deny")
	elif Game.weapon(item).slot == WeaponData.Slot.PRIMARY:
		Game.primary = item
	else:
		Game.secondary = item
	refresh()


func _auto() -> void:
	controller.rounds.auto_buy(player)
	refresh()
