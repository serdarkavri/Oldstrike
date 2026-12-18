class_name TouchControls
extends Control
## Multitouch layer: movement stick on the left, looking on the right, buttons
## anywhere. The layout editor uses the same class without a player.

const DEAD_ZONE := 0.12
const REST := Color(0.04, 0.055, 0.07)
## id -> nearest corner (0..1), offset from it at 720 lines, radius, icon. The
## weapon slots are drawn as wide plates.
const BUTTONS: Dictionary[StringName, Array] = {
	&"stick": [Vector2(0, 1), Vector2(165, -165), 88.0, ""],
	&"fire": [Vector2(1, 1), Vector2(-155, -185), 62.0, "fire"],
	&"fire_left": [Vector2(0, 1), Vector2(84, -352), 44.0, "fire"],
	&"aim": [Vector2(1, 1), Vector2(-60, -292), 45.0, "aim"],
	&"jump": [Vector2(1, 1), Vector2(-54, -100), 43.0, "jump"],
	&"crouch": [Vector2(1, 1), Vector2(-152, -62), 38.0, "crouch"],
	&"reload": [Vector2(1, 1), Vector2(-268, -126), 39.0, "reload"],
	&"grenade": [Vector2(1, 1), Vector2(-262, -226), 41.0, ""],
	&"next_grenade": [Vector2(1, 1), Vector2(-338, -262), 25.0, "swap"],
	&"melee": [Vector2(1, 1), Vector2(-172, -304), 35.0, ""],
	&"use": [Vector2(1, 1), Vector2(-388, -176), 44.0, "use"],
	&"killstreak": [Vector2(1, 1), Vector2(-60, -392), 35.0, "streak"],
	&"weapon_1": [Vector2(0.5, 1), Vector2(118, -38), 34.0, ""],
	&"weapon_2": [Vector2(0.5, 1), Vector2(222, -38), 34.0, ""],
	&"weapon_3": [Vector2(0.5, 1), Vector2(316, -38), 34.0, ""],
	&"buy": [Vector2(0, 0), Vector2(244, 98), 30.0, "buy"],
	&"scoreboard": [Vector2(0, 0), Vector2(238, 36), 25.0, "board"],
	&"pause": [Vector2(1, 0), Vector2(-34, 34), 25.0, "settings"],
}
const PLATES: Dictionary[StringName, Vector2] = {&"weapon_1": Vector2(108, 56), &"weapon_2": Vector2(84, 56), &"weapon_3": Vector2(84, 56)}
const ACTIONS: Dictionary[StringName, StringName] = {&"fire_left": &"fire"}

var player: Player
## Layout editor: buttons are dragged instead of pressed.
var editing := false
var selected: StringName = &""

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _stick_at := Vector2.ZERO
var _look_fingers: Dictionary[int, bool] = {}
var _button_fingers: Dictionary[int, StringName] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS if editing else Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(_release_all)
	Settings.changed.connect(queue_redraw)


func _exit_tree() -> void:
	_release_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_release_all()


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_moved(event)


func _touch_down(finger: int, at: Vector2) -> void:
	var id := _button_at(at)
	if editing:
		if id != &"":
			selected = id
			_button_fingers[finger] = id
		return
	if id != &"" and id != &"stick":
		_button_fingers[finger] = id
		Input.action_press(ACTIONS.get(id, id))
		if id in [&"fire", &"fire_left", &"aim", &"grenade"] and (Settings.fire_drag or id == &"aim"):
			_look_fingers[finger] = true
	elif _stick_finger == -1 and (id == &"stick" or (Settings.floating_stick and at.x < size.x * 0.4)):
		_stick_finger = finger
		_stick_origin = at if Settings.floating_stick else centre_of(&"stick")
		_stick_at = at
		_update_stick()
	else:
		_look_fingers[finger] = true


func _touch_moved(event: InputEventScreenDrag) -> void:
	if editing:
		if _button_fingers.has(event.index):
			_move_button(_button_fingers[event.index], event.position)
	elif event.index == _stick_finger:
		_stick_at = event.position
		_update_stick()
	elif _look_fingers.has(event.index):
		# Quick swipes turn a little further than slow ones.
		var boost := 1.0 + Settings.touch_acceleration * clampf(event.velocity.length() / 1800.0, 0.0, 1.5)
		player.look(event.relative * Player.TOUCH_STEP * Settings.touch_sensitivity * boost
				* player.zoom_factor(Settings.touch_zoom_sensitivity, Settings.touch_scope_sensitivity))


func _touch_up(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		player.touch_move = Vector2.ZERO
	_look_fingers.erase(finger)
	if _button_fingers.has(finger):
		var id := _button_fingers[finger]
		_button_fingers.erase(finger)
		if not editing and not _is_held(id):
			Input.action_release(ACTIONS.get(id, id))


func _is_held(id: StringName) -> bool:
	var action: StringName = ACTIONS.get(id, id)
	for other: StringName in _button_fingers.values():
		if ACTIONS.get(other, other) == action:
			return true
	return false


## A small push walks quietly, a full push runs.
func _update_stick() -> void:
	var offset := (_stick_at - _stick_origin) / radius_of(&"stick")
	player.touch_move = offset.limit_length(1.0) if offset.length() > DEAD_ZONE else Vector2.ZERO


func _release_all() -> void:
	if not editing:
		for id: StringName in _button_fingers.values():
			Input.action_release(ACTIONS.get(id, id))
	_button_fingers.clear()
	_look_fingers.clear()
	_stick_finger = -1
	if is_instance_valid(player):
		player.touch_move = Vector2.ZERO


# --- Layout ---

func centre_of(id: StringName) -> Vector2:
	if Settings.touch_layout.has(id):
		var spot := Settings.touch_layout[id]
		return Vector2(spot.x, spot.y) * size
	return size * BUTTONS[id][0] + BUTTONS[id][1]


func size_of(id: StringName) -> float:
	return Settings.touch_layout[id].z if Settings.touch_layout.has(id) else 1.0


func radius_of(id: StringName) -> float:
	return BUTTONS[id][2] * Settings.button_scale * size_of(id)


func _plate_of(id: StringName) -> Rect2:
	var extent := PLATES[id] * Settings.button_scale * size_of(id)
	return Rect2(centre_of(id) - extent * 0.5, extent)


func _move_button(id: StringName, at: Vector2) -> void:
	var margin := radius_of(id) * 0.6
	at = at.clamp(Vector2.ONE * margin, size - Vector2.ONE * margin)
	Settings.touch_layout[id] = Vector3(at.x / size.x, at.y / size.y, size_of(id))


func resize_button(id: StringName, factor: float) -> void:
	var at := centre_of(id)
	Settings.touch_layout[id] = Vector3(at.x / size.x, at.y / size.y, factor)


## Buttons that would do nothing right now are hidden.
func _is_shown(id: StringName) -> bool:
	if id == &"fire_left":
		return Settings.second_fire and (editing or player.alive)
	if editing:
		return true
	if id in [&"pause", &"scoreboard", &"fire"]:
		return true
	if not player.alive:
		return false
	var controller := player.controller
	match id:
		&"use":
			return player.view_model.task != ViewModel.Task.NONE or DroppedWeapon.near(player) != null \
					or (controller.rounds != null and controller.rounds.prompt_for(player) != "")
		&"buy":
			return controller.rounds.can_buy(player) if controller.rounds != null else Game.mode != Game.Mode.GUN_GAME
		&"killstreak":
			return not controller.pending_streaks.is_empty()
		&"grenade":
			return player.grenades[player.grenade_kind] > 0
		&"next_grenade":
			return player.grenades.count(0) < player.grenades.size() - 1
		&"aim", &"melee", &"reload":
			return not player.weapon().data.is_knife()
		&"weapon_1", &"weapon_2", &"weapon_3":
			return player.slots[int(String(id).right(1)) - 1] != null
	return true


func _button_at(at: Vector2) -> StringName:
	var best: StringName = &""
	var best_distance := INF
	for id in BUTTONS:
		if not _is_shown(id):
			continue
		var distance := at.distance_to(centre_of(id))
		var inside := _plate_of(id).grow(5.0).has_point(at) if PLATES.has(id) else distance <= radius_of(id) * 1.14
		if inside and distance < best_distance:
			best = id
			best_distance = distance
	return best


# --- Drawing ---

func _draw() -> void:
	for id in BUTTONS:
		if _is_shown(id):
			if id == &"stick":
				_draw_stick()
			elif PLATES.has(id):
				_draw_plate(id)
			else:
				_draw_button(id)
	if editing and selected != &"":
		var ring := centre_of(selected)
		draw_arc(ring, (_plate_of(selected).size.x * 0.6 if PLATES.has(selected) else radius_of(selected) + 8.0), 0, TAU, 48, UI.ACCENT, 3.0, true)


func _draw_button(id: StringName) -> void:
	var centre := centre_of(id)
	var radius := radius_of(id)
	var opacity := 1.0 if editing else Settings.button_opacity
	var held := _is_held(id) or (id == &"aim" and not editing and player.aiming) or (id == &"crouch" and not editing and player.crouching)
	var light := UI.ACCENT if held else Color.WHITE
	draw_circle(centre, radius, Color(REST, opacity * 0.62))
	draw_arc(centre, radius, 0, TAU, 44, Color(light, opacity * 0.75), 2.0, true)
	var texture: Texture2D = null
	if id == &"grenade":
		texture = UI.weapon_picture(Grenade.IDS[0 if editing else player.grenade_kind])
	elif id == &"melee":
		texture = Game.weapon(Game.knife).icon()
	else:
		texture = UI.icon("next" if id == &"fire" and not editing and not player.alive else BUTTONS[id][3])
	_draw_icon(texture, centre, radius * (1.5 if id == &"melee" else 1.12), Color(light, minf(opacity * 1.5, 1.0)))
	if id == &"grenade" and not editing and player.grenades[player.grenade_kind] > 1:
		draw_string(UI.FONT_BOLD, centre + Vector2(radius * 0.45, radius * 0.8), str(player.grenades[player.grenade_kind]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, light)


func _draw_icon(texture: Texture2D, centre: Vector2, width: float, color: Color) -> void:
	if texture == null:
		return
	var extent := texture.get_size()
	extent *= width / maxf(extent.x, extent.y)
	draw_texture_rect(texture, Rect2(centre - extent * 0.5, extent), false, color)


func _draw_plate(id: StringName) -> void:
	var rect := _plate_of(id)
	var index := int(String(id).right(1)) - 1
	var opacity := 1.0 if editing else Settings.button_opacity
	var chosen := not editing and player.slot == index
	draw_rect(rect, Color(UI.ACCENT if chosen else REST, opacity * (0.85 if chosen else 0.62)))
	draw_rect(rect, Color(1, 1, 1, opacity * 0.5), false, 2.0)
	var data: WeaponData
	if editing:
		data = Game.weapon([Game.primary, Game.secondary, Game.knife][index])
	else:
		data = player.slots[index].data
	_draw_icon(data.icon(), rect.get_center(), rect.size.x * 0.88, Color(UI.INK if chosen else Color.WHITE, minf(opacity * 1.5, 1.0)))


func _draw_stick() -> void:
	var active := _stick_finger != -1
	var origin := _stick_origin if active else centre_of(&"stick")
	var radius := radius_of(&"stick")
	var opacity := 1.0 if editing else Settings.button_opacity
	draw_circle(origin, radius, Color(REST, opacity * 0.42))
	draw_arc(origin, radius, 0, TAU, 52, Color(1, 1, 1, opacity * 0.55), 2.0, true)
	var knob := (_stick_at - _stick_origin).limit_length(radius) if active else Vector2.ZERO
	draw_circle(origin + knob, radius * 0.4, Color(1, 1, 1, opacity * 0.6))
