extends Node
## Autoload "Settings": every player option. Each one is a property here plus a
## row in OPTIONS, which the settings screen is built from. Saved to settings.cfg.

signal changed

const PATH := "user://settings.cfg"

## property -> page, kind and range. Kinds: toggle, choice (names = translation
## keys), slider (min, max, step and an optional unit).
const OPTIONS: Dictionary[StringName, Dictionary] = {
	# Aim and movement
	&"sensitivity": {"page": "controls", "kind": "slider", "min": 0.1, "max": 8.0, "step": 0.05},
	&"zoom_sensitivity": {"page": "controls", "kind": "slider", "min": 0.1, "max": 3.0, "step": 0.05},
	&"scope_sensitivity": {"page": "controls", "kind": "slider", "min": 0.1, "max": 3.0, "step": 0.05},
	&"vertical_ratio": {"page": "controls", "kind": "slider", "min": 0.3, "max": 2.0, "step": 0.05},
	&"invert_y": {"page": "controls", "kind": "toggle"},
	&"aim_toggle": {"page": "controls", "kind": "toggle"},
	&"crouch_toggle": {"page": "controls", "kind": "toggle"},
	&"walk_toggle": {"page": "controls", "kind": "toggle"},
	&"auto_reload": {"page": "controls", "kind": "toggle"},
	# Touch
	&"touch_sensitivity": {"page": "touch", "kind": "slider", "min": 0.1, "max": 5.0, "step": 0.05},
	&"touch_zoom_sensitivity": {"page": "touch", "kind": "slider", "min": 0.1, "max": 3.0, "step": 0.05},
	&"touch_scope_sensitivity": {"page": "touch", "kind": "slider", "min": 0.1, "max": 3.0, "step": 0.05},
	&"touch_acceleration": {"page": "touch", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05},
	&"aim_assist": {"page": "touch", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05},
	&"auto_fire": {"page": "touch", "kind": "toggle"},
	&"fire_drag": {"page": "touch", "kind": "toggle"},
	&"second_fire": {"page": "touch", "kind": "toggle"},
	&"floating_stick": {"page": "touch", "kind": "toggle"},
	&"button_scale": {"page": "touch", "kind": "slider", "min": 0.7, "max": 1.5, "step": 0.05},
	&"button_opacity": {"page": "touch", "kind": "slider", "min": 0.15, "max": 1.0, "step": 0.05},
	&"gyro": {"page": "touch", "kind": "choice", "names": ["OFF", "GYRO_AIM", "GYRO_ALWAYS"]},
	&"gyro_sensitivity": {"page": "touch", "kind": "slider", "min": 0.1, "max": 4.0, "step": 0.05},
	# Camera and view model
	&"fov": {"page": "camera", "kind": "slider", "min": 80.0, "max": 120.0, "step": 1.0, "unit": "°"},
	&"viewmodel_fov": {"page": "camera", "kind": "slider", "min": 54.0, "max": 74.0, "step": 1.0, "unit": "°"},
	&"viewmodel_x": {"page": "camera", "kind": "slider", "min": -2.5, "max": 2.5, "step": 0.1},
	&"viewmodel_y": {"page": "camera", "kind": "slider", "min": -2.0, "max": 2.0, "step": 0.1},
	&"viewmodel_z": {"page": "camera", "kind": "slider", "min": -2.0, "max": 2.0, "step": 0.1},
	&"left_handed": {"page": "camera", "kind": "choice", "names": ["RIGHT_HAND", "LEFT_HAND"]},
	&"view_bob": {"page": "camera", "kind": "slider", "min": 0.0, "max": 1.5, "step": 0.05},
	&"camera_shake": {"page": "camera", "kind": "slider", "min": 0.0, "max": 1.0, "step": 0.05},
	# Crosshair
	&"crosshair_style": {"page": "crosshair", "kind": "choice", "names": ["CROSS_STATIC", "CROSS_DYNAMIC", "CROSS_OFF"]},
	&"crosshair_color": {"page": "crosshair", "kind": "choice", "names": ["GREEN", "CYAN", "YELLOW", "RED", "WHITE", "PINK", "CUSTOM"]},
	&"crosshair_red": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 255.0, "step": 1.0},
	&"crosshair_green": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 255.0, "step": 1.0},
	&"crosshair_blue": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 255.0, "step": 1.0},
	&"crosshair_alpha": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 255.0, "step": 5.0},
	&"crosshair_size": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 12.0, "step": 0.5},
	&"crosshair_thickness": {"page": "crosshair", "kind": "slider", "min": 0.5, "max": 4.0, "step": 0.5},
	&"crosshair_gap": {"page": "crosshair", "kind": "slider", "min": -5.0, "max": 8.0, "step": 0.5},
	&"crosshair_dot": {"page": "crosshair", "kind": "toggle"},
	&"crosshair_tee": {"page": "crosshair", "kind": "toggle"},
	&"crosshair_outline": {"page": "crosshair", "kind": "slider", "min": 0.0, "max": 3.0, "step": 0.5},
	&"crosshair_recoil": {"page": "crosshair", "kind": "toggle"},
	&"crosshair_enemy_red": {"page": "crosshair", "kind": "toggle"},
	&"scope_line": {"page": "crosshair", "kind": "slider", "min": 1.0, "max": 5.0, "step": 0.5},
	# HUD
	&"hud_scale": {"page": "hud", "kind": "slider", "min": 0.8, "max": 1.25, "step": 0.05},
	&"hud_color": {"page": "hud", "kind": "choice", "names": ["TEAM_COLOR", "WHITE", "GREEN", "CYAN", "YELLOW", "PINK"]},
	&"radar_size": {"page": "hud", "kind": "slider", "min": 0.8, "max": 1.4, "step": 0.05},
	&"radar_zoom": {"page": "hud", "kind": "slider", "min": 0.5, "max": 1.6, "step": 0.05},
	&"radar_rotate": {"page": "hud", "kind": "toggle"},
	&"hit_marker": {"page": "hud", "kind": "toggle"},
	&"damage_numbers": {"page": "hud", "kind": "toggle"},
	&"teammate_names": {"page": "hud", "kind": "toggle"},
	&"show_fps": {"page": "hud", "kind": "toggle"},
	# Video
	&"quality": {"page": "video", "kind": "choice", "names": ["LOW", "MEDIUM", "HIGH", "CUSTOM"]},
	&"render_scale": {"page": "video", "kind": "slider", "min": 50.0, "max": 100.0, "step": 5.0, "unit": "%"},
	&"shadows": {"page": "video", "kind": "choice", "names": ["OFF", "LOW", "HIGH"]},
	&"msaa": {"page": "video", "kind": "choice", "names": ["OFF", "2×", "4×"]},
	&"effects": {"page": "video", "kind": "choice", "names": ["LOW", "HIGH"]},
	&"fps_cap": {"page": "video", "kind": "choice", "names": ["30", "60", "90", "120", "144", "240", "UNLIMITED"]},
	&"brightness": {"page": "video", "kind": "slider", "min": 0.7, "max": 1.5, "step": 0.05},
	&"contrast": {"page": "video", "kind": "slider", "min": 0.8, "max": 1.3, "step": 0.05},
	&"saturation": {"page": "video", "kind": "slider", "min": 0.0, "max": 1.6, "step": 0.05},
	# Audio
	&"volume": {"page": "audio", "kind": "slider", "min": 0.0, "max": 100.0, "step": 1.0, "unit": "%"},
	&"effects_volume": {"page": "audio", "kind": "slider", "min": 0.0, "max": 100.0, "step": 1.0, "unit": "%"},
	&"interface_volume": {"page": "audio", "kind": "slider", "min": 0.0, "max": 100.0, "step": 1.0, "unit": "%"},
	&"ambience_volume": {"page": "audio", "kind": "slider", "min": 0.0, "max": 100.0, "step": 1.0, "unit": "%"},
	&"hit_sound": {"page": "audio", "kind": "toggle"},
	# Game
	&"language": {"page": "game", "kind": "choice", "names": ["LANG_AUTO", "Türkçe", "English"]},
	&"blood": {"page": "game", "kind": "toggle"},
	&"tracers": {"page": "game", "kind": "toggle"},
}
const PAGES: Array[String] = ["controls", "touch", "camera", "crosshair", "hud", "video", "audio", "game"]
const CROSSHAIR_COLORS: Array[Color] = [Color(0.2, 1.0, 0.25), Color(0.2, 0.95, 1.0), Color(1.0, 0.95, 0.2),
	Color(1.0, 0.22, 0.2), Color.WHITE, Color(1.0, 0.35, 0.85)]
const HUD_COLORS: Array[Color] = [Color.WHITE, Color(0.92, 0.95, 0.96), Color(0.55, 0.95, 0.55), Color(0.5, 0.9, 1.0),
	Color(1.0, 0.88, 0.45), Color(1.0, 0.6, 0.85)]
const FPS_CAPS: Array[int] = [30, 60, 90, 120, 144, 240, 0]
## Render scale, shadows, MSAA, effects per quality level.
const QUALITY: Array[Array] = [[70.0, 0, 0, 0], [85.0, 1, 1, 1], [100.0, 2, 1, 1]]

## Actions that can be rebound, in the order the screen lists them.
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint",
	&"crouch", &"walk", &"fire", &"aim", &"reload", &"use", &"weapon_1", &"weapon_2", &"weapon_3", &"switch_weapon",
	&"last_weapon", &"grenade", &"next_grenade", &"melee", &"inspect", &"buy", &"killstreak", &"scoreboard", &"pause"]
## Positive = physical key, negative = mouse button.
const DEFAULT_KEYS: Dictionary[StringName, int] = {
	&"move_forward": KEY_W, &"move_back": KEY_S, &"move_left": KEY_A, &"move_right": KEY_D, &"jump": KEY_SPACE,
	&"sprint": KEY_SHIFT, &"crouch": KEY_C, &"walk": KEY_ALT, &"fire": -MOUSE_BUTTON_LEFT, &"aim": -MOUSE_BUTTON_RIGHT,
	&"reload": KEY_R, &"use": KEY_E, &"weapon_1": KEY_1, &"weapon_2": KEY_2, &"weapon_3": KEY_3,
	&"switch_weapon": -MOUSE_BUTTON_WHEEL_DOWN, &"last_weapon": KEY_Q, &"grenade": KEY_G, &"next_grenade": KEY_4,
	&"melee": KEY_V, &"inspect": KEY_F, &"buy": KEY_B, &"killstreak": KEY_X, &"scoreboard": KEY_TAB, &"pause": KEY_ESCAPE,
}

# Controls. Mouse sensitivity uses the familiar 0.022 degrees per count scale.
var sensitivity := 2.5
var zoom_sensitivity := 1.0
var scope_sensitivity := 1.0
var vertical_ratio := 1.0
var invert_y := false
var aim_toggle := false
var crouch_toggle := false
var walk_toggle := false
var auto_reload := true
# Touch
var touch_sensitivity := 1.0
var touch_zoom_sensitivity := 0.85
var touch_scope_sensitivity := 0.7
var touch_acceleration := 0.25
var aim_assist := 0.4
var auto_fire := false
var fire_drag := true
var second_fire := true
var floating_stick := true
var button_scale := 1.0
var button_opacity := 0.6
var gyro := 0
var gyro_sensitivity := 1.0
# Camera
var fov := 106.0
var viewmodel_fov := 68.0
var viewmodel_x := 0.0
var viewmodel_y := 0.0
var viewmodel_z := 0.0
var left_handed := false
var view_bob := 0.8
var camera_shake := 0.8
# Crosshair
var crosshair_style := 0
var crosshair_color := 0
var crosshair_red := 50.0
var crosshair_green := 250.0
var crosshair_blue := 50.0
var crosshair_alpha := 255.0
var crosshair_size := 5.0
var crosshair_thickness := 1.5
var crosshair_gap := 1.0
var crosshair_dot := false
var crosshair_tee := false
var crosshair_outline := 1.0
var crosshair_recoil := false
var crosshair_enemy_red := true
var scope_line := 1.5
# HUD
var hud_scale := 1.0
var hud_color := 0
var radar_size := 1.0
var radar_zoom := 1.0
var radar_rotate := true
var hit_marker := true
var damage_numbers := false
var teammate_names := true
var show_fps := false
# Video
var quality := 1
var render_scale := 85.0
var shadows := 1
var msaa := 1
var effects := 1
var fps_cap := 1
var brightness := 1.0
var contrast := 1.0
var saturation := 1.0
# Audio
var volume := 80.0
var effects_volume := 100.0
var interface_volume := 80.0
var ambience_volume := 60.0
var hit_sound := true
# Game
var language := 0
var blood := true
var tracers := true

var bindings: Dictionary[StringName, int] = DEFAULT_KEYS.duplicate()
## Touch button id -> centre (0..1 of the screen) and size factor, as Vector3.
var touch_layout: Dictionary[StringName, Vector3] = {}
## Off in tests, so they never touch the player's own files.
var save_enabled := true

var viewmodel_offset: Vector3:
	get:
		return Vector3(viewmodel_x, viewmodel_y, viewmodel_z)

var _defaults: Dictionary[StringName, Variant] = {}


func _ready() -> void:
	for id in OPTIONS:
		_defaults[id] = get(id)
	load_file()
	apply()


## Sets one option from the settings screen, applies it and tells listeners.
func change(id: StringName, value: Variant) -> void:
	set(id, type_convert(value, typeof(_defaults[id])))
	if id == &"quality" and quality < QUALITY.size():
		render_scale = QUALITY[quality][0]
		shadows = QUALITY[quality][1]
		msaa = QUALITY[quality][2]
		effects = QUALITY[quality][3]
	elif id in [&"render_scale", &"shadows", &"msaa", &"effects"]:
		quality = QUALITY.size()
	apply()


func reset_page(page: String) -> void:
	for id in OPTIONS:
		if OPTIONS[id].page == page:
			set(id, _defaults[id])
	if page == "controls":
		bindings = DEFAULT_KEYS.duplicate()
	elif page == "touch":
		touch_layout.clear()
	apply()


func apply() -> void:
	_apply_bindings()
	_apply_audio()
	_apply_video()
	var locale: String = [OS.get_locale_language(), "tr", "en"][language]
	TranslationServer.set_locale("tr" if locale == "tr" else "en")
	changed.emit()


func uses_touch() -> bool:
	return DisplayServer.is_touchscreen_available()


## The slider is the horizontal angle on a 16:9 screen; cameras use the vertical.
func vertical_fov() -> float:
	return float(StrikeCore.vertical_fov(fov))


## Measured on a 4:3 screen, the scale shooters usually quote.
func viewmodel_vertical_fov() -> float:
	return float(StrikeCore.viewmodel_vertical_fov(viewmodel_fov))


func crosshair_tint() -> Color:
	var tint := Color8(int(crosshair_red), int(crosshair_green), int(crosshair_blue)) \
			if crosshair_color >= CROSSHAIR_COLORS.size() else CROSSHAIR_COLORS[crosshair_color]
	return Color(tint, crosshair_alpha / 255.0)


func _crosshair_options() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in OPTIONS:
		if String(id).begins_with("crosshair_"):
			ids.append(id)
	return ids


## A short text that carries the whole crosshair, to share with friends.
func crosshair_code() -> String:
	var data := PackedByteArray()
	for id in _crosshair_options():
		var option := OPTIONS[id]
		if option.kind == "slider":
			data.append(roundi((get(id) - option.min) / option.step))
		else:
			data.append(int(get(id)))
	return String(StrikeCore.crosshair_encode(data))


func load_crosshair_code(code: String) -> bool:
	var data: PackedByteArray = StrikeCore.crosshair_decode(code)
	var ids := _crosshair_options()
	if data.size() != ids.size():
		return false
	for index in ids.size():
		var option := OPTIONS[ids[index]]
		var value := float(data[index])
		if option.kind == "slider":
			value = clampf(option.min + value * option.step, option.min, option.max)
		elif option.kind == "choice":
			value = clampf(value, 0, option.names.size() - 1)
		set(ids[index], type_convert(value, typeof(_defaults[ids[index]])))
	apply()
	return true


# --- Key bindings ---

func bind(action: StringName, code: int) -> void:
	for other in bindings:
		if bindings[other] == code and other != action:
			bindings[other] = bindings[action]
	bindings[action] = code
	apply()


func binding_name(action: StringName) -> String:
	var code := bindings[action]
	if code > 0:
		return OS.get_keycode_string(code)
	match -code:
		MOUSE_BUTTON_LEFT: return tr("MOUSE_LEFT")
		MOUSE_BUTTON_RIGHT: return tr("MOUSE_RIGHT")
		MOUSE_BUTTON_MIDDLE: return tr("MOUSE_MIDDLE")
		MOUSE_BUTTON_WHEEL_UP: return tr("WHEEL_UP")
		MOUSE_BUTTON_WHEEL_DOWN: return tr("WHEEL_DOWN")
	return tr("MOUSE_BUTTON") + " %d" % -code


func _apply_bindings() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var code := bindings[action]
		if code > 0:
			var key := InputEventKey.new()
			key.physical_keycode = code as Key
			InputMap.action_add_event(action, key)
		# Touches are also emulated as left clicks, which would fire on every tap.
		elif not (uses_touch() and code == -MOUSE_BUTTON_LEFT):
			var button := InputEventMouseButton.new()
			button.button_index = -code as MouseButton
			InputMap.action_add_event(action, button)


func _apply_audio() -> void:
	for row: Array in [["Master", volume], ["World", effects_volume], ["UI", interface_volume], ["Ambience", ambience_volume]]:
		var bus := AudioServer.get_bus_index(row[0])
		if bus >= 0:
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(row[1] / 100.0, 0.0001)))


func _apply_video() -> void:
	var window := get_window()
	window.scaling_3d_scale = render_scale / 100.0
	window.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][msaa]
	var cap := FPS_CAPS[fps_cap]
	Engine.max_fps = cap
	# Fixed 60 Hz simulation + 3D Physics Interpolation gives jitter-free 144/240 FPS.
	Engine.physics_ticks_per_second = 60
	RenderingServer.directional_shadow_atlas_set_size([1024, 1024, 2048][shadows], true)


func _plain_dict(source: Dictionary) -> Dictionary:
	var out := {}
	for key in source:
		out[key] = source[key]
	return out


func load_file() -> void:
	var actions: Array = []
	actions.assign(ACTIONS)
	var loaded: Dictionary = StrikeCore.settings_load(
			PATH, _plain_dict(OPTIONS), _plain_dict(_defaults), actions, _plain_dict(DEFAULT_KEYS))
	var saved_options: Dictionary = loaded.get("options", {})
	for id in saved_options:
		set(id, saved_options[id])
	bindings.clear()
	var saved_bindings: Dictionary = loaded.get("bindings", {})
	for action in saved_bindings:
		bindings[action] = int(saved_bindings[action])
	touch_layout.clear()
	var saved_touch: Dictionary = loaded.get("touch", {})
	for id in saved_touch:
		touch_layout[id] = saved_touch[id]


func save_file() -> void:
	if not save_enabled:
		return
	var options := {}
	for id in OPTIONS:
		options[id] = get(id)
	var result: Dictionary = StrikeCore.settings_save(
			PATH, options, _plain_dict(bindings), _plain_dict(touch_layout))
	if not result.get("ok", false):
		push_warning("Settings not saved: error %d" % int(result.get("code", -1)))
