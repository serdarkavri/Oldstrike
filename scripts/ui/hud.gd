class_name Hud
extends CanvasLayer
## In-match interface. Its _ready runs before the match's, so it waits for the
## controller's "ready" signal before touching the player.

const LOW_HEALTH := 25

var controller: MatchController
var player: Player

# Everything except the overlay sits in a frame that the HUD scale resizes.
var _frame := Control.new()
var _overlay := HudOverlay.new()
var _minimap := Minimap.new()
var _streaks := StreakTray.new()
var _touch := TouchControls.new()
var _feed := KillFeed.new()
var _board := Scoreboard.new()
var _buy := BuyMenu.new()
var _vitals: PanelContainer
var _health: Label
var _armour: Label
var _health_bar: ProgressBar
var _helmet: TextureRect
var _ammo_panel: PanelContainer
var _ammo: Label
var _reserve: Label
var _weapon_name: Label
var _slots: VBoxContainer
var _slot_icons: Array[TextureRect] = []
var _grenades: HBoxContainer
## Money and extras, under the radar whatever its size.
var _below_radar: VBoxContainer
var _money: Label
var _money_seen := -1
var _extras: Label
var _events: VBoxContainer
var _clock: Label
var _round: Label
var _bomb_mark: TextureRect
var _scores: Array[Label] = []
var _strips: Array[TeamStrip] = []
var _points: HBoxContainer
var _rewards: VBoxContainer
var _kill_note: HBoxContainer
var _kill_tween: Tween
var _centre: Label
var _banner: PanelContainer
var _prompt: PanelContainer
var _prompt_label: Label
var _work: ProgressBar
var _death: HBoxContainer
var _watching: PanelContainer
var _watching_label: Label
var _fps: Label
var _menu: Control
var _menu_box: VBoxContainer
var _settings: SettingsPage
var _slow_left := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	controller = get_parent() as MatchController
	controller.ready.connect(_bind, CONNECT_ONE_SHOT)


func _bind() -> void:
	player = controller.player
	_build()
	controller.kill_logged.connect(_on_kill)
	controller.reward.connect(_on_reward)
	controller.event_logged.connect(_on_event)
	controller.nuke_flash.connect(_overlay.show_nuke_flash)
	controller.finished.connect(_on_finished)
	player.landed_hit.connect(_overlay.show_hitmarker)
	player.was_hit.connect(_overlay.show_damage)
	player.shot_fired.connect(_overlay.kick)
	if controller.rounds != null:
		controller.rounds.round_started.connect(_on_round_started)
		controller.rounds.round_ended.connect(_on_round_ended)
		_on_round_started(controller.rounds.number)
	Settings.changed.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_capture_mouse(true)


func _process(delta: float) -> void:
	if player == null:
		return
	var over := controller.phase == MatchController.Phase.OVER
	if Input.is_action_just_pressed("pause") and not over and _settings == null:
		if _buy.visible:
			show_buy(false)
		else:
			set_paused(not get_tree().paused)
	if get_tree().paused:
		return
	if Input.is_action_just_pressed("buy") and not over:
		show_buy(not _buy.visible)
	if _buy.visible and not player.alive and controller.rounds != null:
		show_buy(false)
	var show_board := (Input.is_action_pressed("scoreboard") and not _buy.visible) or over
	if show_board and not _board.visible:
		_board.refresh()
	_board.visible = show_board
	_slow_left -= delta
	if _slow_left <= 0.0:
		_slow_left = 0.25
		_refresh_slowly()
	_refresh()


func _notification(what: int) -> void:
	if player == null or controller.phase == MatchController.Phase.OVER:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED and not get_tree().paused:
		show_buy(false)
		set_paused(true)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and not UI.close_top(self):
		if _buy.visible:
			show_buy(false)
		else:
			set_paused(not get_tree().paused)


func set_paused(value: bool) -> void:
	get_tree().paused = value
	_menu.visible = value
	_frame.visible = not value
	_capture_mouse(not value)


func show_buy(value: bool) -> void:
	if value == _buy.visible or Game.mode == Game.Mode.GUN_GAME:
		return
	if value and controller.rounds != null and not controller.rounds.can_buy(player):
		Sfx.ui(&"ui_deny")
		return
	_buy.visible = value
	if value:
		_buy.open()
	player.busy = value
	_touch.visible = not value and Settings.uses_touch()
	_capture_mouse(not value)


func _capture_mouse(value: bool) -> void:
	if not Settings.uses_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE


func _tint() -> Color:
	if Settings.hud_color > 0:
		return Settings.HUD_COLORS[Settings.hud_color]
	return MatchController.TEAM_COLORS[player.team].lightened(0.25) if player.team >= 0 else UI.TEXT


func _fit() -> void:
	var factor := Settings.hud_scale
	var view := get_viewport().get_visible_rect().size
	_frame.scale = Vector2.ONE * factor
	_frame.size = view / factor
	_below_radar.position = Vector2(16, 24 + Minimap.BASE * Settings.radar_size)
	for label: Label in [_health, _armour, _ammo, _clock]:
		label.add_theme_color_override("font_color", _tint())
	_fps.visible = Settings.show_fps


# --- Every frame ---

func _refresh() -> void:
	var state := player.weapon()
	var playing := player.alive and controller.phase != MatchController.Phase.OVER
	var hc := Game.hardcore
	_vitals.visible = playing and not hc
	_ammo_panel.visible = playing and not hc
	_minimap.visible = controller.phase != MatchController.Phase.OVER and (not hc or controller.uav_left > 0.0 or controller.advanced_uav_left > 0.0)
	if playing and not hc:
		var max_hp := player.max_health()
		_health.text = str(ceili(player.health))
		_health_bar.max_value = max_hp
		_health_bar.value = player.health
		var hp_ratio := player.health / maxf(max_hp, 1.0)
		if hp_ratio <= 0.30:
			_health.modulate = UI.BAD
		elif hp_ratio <= 0.60:
			_health.modulate = Color(1.0, 0.85, 0.25)
		else:
			_health.modulate = Color.WHITE
		_armour.text = str(ceili(player.armour))
		_helmet.texture = UI.icon("helmet" if player.helmet and player.armour > 0.0 else "armour")
		if state.data.is_knife():
			_ammo.text = "–"
			_reserve.text = ""
		else:
			_ammo.text = str(state.ammo)
			_reserve.text = "/ %d" % state.reserve
		_ammo.modulate = UI.BAD if not state.data.is_knife() and state.ammo <= state.max_magazine * 0.25 else Color.WHITE
		_weapon_name.text = tr("RELOADING") if state.is_reloading() else state.data.display_name
	_refresh_clock()
	_refresh_centre()
	_refresh_prompt()


func _refresh_clock() -> void:
	if Game.is_team_mode():
		for team in 2:
			_scores[team].text = str(int(controller.team_scores[team]))
	var planted := controller.rounds != null and controller.rounds.bomb.state == Bomb.State.PLANTED
	_bomb_mark.visible = planted
	_clock.visible = not planted
	if planted:
		var fuse := controller.rounds.bomb.left
		_bomb_mark.modulate = Color(UI.BAD, 0.55 + 0.45 * sin(Time.get_ticks_msec() * lerpf(0.024, 0.007, fuse / Bomb.FUSE)))
		return
	var freeze := controller.phase == MatchController.Phase.COUNTDOWN
	_clock.text = UI.clock(controller.countdown_left if freeze else controller.time_left)
	_clock.modulate = UI.BAD if not freeze and controller.time_left < 11.0 else Color.WHITE


func _refresh_centre() -> void:
	var text := ""
	if controller.phase == MatchController.Phase.COUNTDOWN and controller.rounds == null:
		text = "%s\n%d" % [tr(Game.MODE_KEYS[Game.mode]), ceili(controller.countdown_left)]
	elif controller.phase == MatchController.Phase.LIVE and controller.rounds == null and not player.alive:
		text = tr("RESPAWN_IN") % ceili(controller.respawn_time(player))
	_centre.text = text
	var watched := player.spectating
	_watching.visible = not player.alive and is_instance_valid(watched) and controller.phase != MatchController.Phase.OVER
	if _watching.visible:
		_watching_label.text = "%s   %d   %s" % [watched.display_name, ceili(watched.health), watched.weapon().data.display_name]


func _refresh_prompt() -> void:
	var text := ""
	var progress := 0.0
	if player.alive and controller.is_live():
		var key := controller.rounds.prompt_for(player) if controller.rounds != null else ""
		if key != "":
			progress = controller.rounds.progress_of(player)
			text = tr(key)
		else:
			var drop := DroppedWeapon.near(player)
			if drop != null and Game.mode != Game.Mode.GUN_GAME:
				text = tr("PROMPT_PICK_UP") % drop.state.data.display_name
		if text != "" and not Settings.uses_touch():
			text = "[%s]  %s" % [Settings.binding_name(&"use"), text]
	_prompt.visible = text != ""
	_prompt_label.text = text
	_work.visible = progress > 0.0
	_work.value = progress


# --- Four times a second ---

func _refresh_slowly() -> void:
	for strip in _strips:
		strip.refresh()
	if _board.visible:
		_board.refresh()
	_refresh_slots()
	_refresh_extras()
	if Settings.show_fps:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	if _points.visible:
		for i in 3:
			var who := controller.point_owner[i]
			var mark := _points.get_child(i) as Label
			mark.add_theme_color_override("font_color", MatchController.TEAM_COLORS[who] if who >= 0 else UI.TEXT)
			mark.modulate.a = 1.0 if who >= 0 else 0.45 + 0.55 * absf(controller.capture[i])


func _refresh_slots() -> void:
	_slots.visible = player.alive and not Settings.uses_touch() and not Game.hardcore
	if not _slots.visible:
		return
	for index in _slot_icons.size():
		var state := player.slots[index]
		_slots.get_child(index).visible = state != null
		if state != null:
			_slot_icons[index].texture = state.data.icon()
			_slot_icons[index].modulate = Color(_tint() if index == player.slot else Color.WHITE, 1.0 if index == player.slot else 0.5)
	for kind in _grenades.get_child_count():
		var view := _grenades.get_child(kind) as TextureRect
		view.visible = player.grenades[kind] > 0
		view.modulate = Color(_tint(), 1.0) if kind == player.grenade_kind else Color(1, 1, 1, 0.55)
	_grenades.get_parent().visible = player.grenades.max() > 0


func _refresh_extras() -> void:
	var parts: Array[String] = []
	if controller.rounds != null:
		if player.money != _money_seen:
			_money_seen = player.money
			_money.text = "$ %d" % player.money
		if player.has_kit:
			parts.append(tr("HAVE_KIT"))
		if controller.rounds.bomb.carrier == player and controller.rounds.bomb.state == Bomb.State.CARRIED:
			parts.append(tr("HAVE_BOMB"))
		if controller.rounds.can_buy(player) and not _buy.visible and not Settings.uses_touch():
			parts.append(tr("BUY_HINT") % Settings.binding_name(&"buy"))
	else:
		if not controller.pending_streaks.is_empty():
			var top_streak: StringName = controller.pending_streaks.back()
			var ready_key := "UAV_READY"
			for spec in MatchController.KILLSTREAKS:
				if spec[0] == top_streak:
					ready_key = spec[2]
					break
			parts.append(tr(ready_key) if Settings.uses_touch() else "[%s]  %s" % [Settings.binding_name(&"killstreak"), tr(ready_key)])
		if controller.advanced_uav_left > 0.0:
			parts.append("%s %ds" % [tr("AUAV_ONLINE"), ceili(controller.advanced_uav_left)])
		elif controller.uav_left > 0.0:
			parts.append("%s %ds" % [tr("UAV_ONLINE"), ceili(controller.uav_left)])
		if controller.counter_uav_left > 0.0:
			parts.append("%s %ds" % [tr("CUAV_ONLINE"), ceili(controller.counter_uav_left)])
		if player.haste_left > 0.0:
			parts.append("%s %ds" % [tr("HASTE_ONLINE"), ceili(player.haste_left)])
		if player.super_soldier_left > 0.0:
			parts.append("%s %ds" % [tr("SUPER_ONLINE"), ceili(player.super_soldier_left)])
		if Game.mode == Game.Mode.GUN_GAME:
			parts.append(tr("LADDER_STEP") % [mini(player.gun_level + 1, controller.score_limit()), controller.score_limit()])
		elif Game.mode == Game.Mode.FREE_FOR_ALL:
			parts.append(tr("FFA_STATE") % [player.kills, controller.standings()[0].kills, controller.score_limit()])
	_extras.text = "\n".join(parts)


# --- Events ---

func _on_kill(killer: Combatant, victim: Combatant, cause: StringName, headshot: bool) -> void:
	_feed.add(killer, victim, cause, headshot)
	if killer == player and victim != player:
		_show_kill(victim, headshot)
	if victim == player and killer != null and killer != player:
		UI.clear(_rewards)
		if _kill_tween != null:
			_kill_tween.kill()
		_kill_note.modulate.a = 0.0
		UI.clear(_death)
		_death.add_child(UI.picture(UI.portrait(killer.agent.id), Vector2(64, 64)))
		var text := UI.column(-2)
		_death.add_child(text)
		text.add_child(UI.outline(UI.label(tr("KILLED_BY") % killer.display_name, 26, _feed.name_color(killer), UI.FONT_BOLD)))
		text.add_child(UI.outline(UI.label(tr("KILLER_LEFT") % ceili(killer.health), 20, UI.TEXT)))
		_death.add_child(UI.picture(KillFeed.cause_icon(cause), Vector2(110, 44)))
		_death.modulate.a = 1.0
		var tween := create_tween()
		tween.tween_interval(3.0)
		tween.tween_property(_death, "modulate:a", 0.0, 0.4)


func _show_kill(victim: Combatant, headshot: bool) -> void:
	UI.clear(_kill_note)
	_kill_note.add_child(UI.picture(UI.icon("headshot" if headshot else "skull"), Vector2(32, 32), UI.ACCENT if headshot else UI.BAD.lightened(0.2)))
	_kill_note.add_child(UI.outline(UI.label(victim.display_name, 28, UI.TEXT, UI.FONT_BOLD)))
	_kill_note.modulate.a = 1.0
	_kill_note.scale = Vector2.ONE * 1.3
	_kill_note.pivot_offset = _kill_note.size * 0.5
	if _kill_tween != null:
		_kill_tween.kill()
	_kill_tween = create_tween()
	_kill_tween.tween_property(_kill_note, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_kill_tween.tween_interval(1.2)
	_kill_tween.tween_property(_kill_note, "modulate:a", 0.0, 0.3)


func _on_reward(key: String, points: int) -> void:
	var line := UI.outline(UI.label("%s  +%d" % [tr(key), points] if points > 0 else tr(key), 21, UI.ACCENT))
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rewards.add_child(line)
	while _rewards.get_child_count() > 4:
		var oldest := _rewards.get_child(0)
		_rewards.remove_child(oldest)
		oldest.queue_free()
	var tween := line.create_tween()
	tween.tween_interval(1.6)
	tween.tween_property(line, "modulate:a", 0.0, 0.3)
	tween.tween_callback(line.queue_free)


func _on_event(text: String) -> void:
	var line := UI.outline(UI.label(text, 17, Color(0.84, 0.94, 1.0)))
	_events.add_child(line)
	while _events.get_child_count() > 4:
		var oldest := _events.get_child(0)
		_events.remove_child(oldest)
		oldest.queue_free()
	var tween := line.create_tween()
	tween.tween_interval(4.5)
	tween.tween_property(line, "modulate:a", 0.0, 0.4)
	tween.tween_callback(line.queue_free)


func _on_round_started(number: int) -> void:
	_round.text = tr("ROUND_NUMBER") % number
	_banner.visible = false
	for strip in _strips:
		strip.rebuild()
	_fit()
	if number > 1 and number == controller.rounds.half_length() + 1:
		_show_banner(player.team, tr("SIDES_CHANGED"), tr("NOW_PLAYING") % tr(MatchController.TEAM_KEYS[player.team]), 4.0)


func _on_round_ended(winner: int, reason: String, best: Combatant) -> void:
	var line := tr(reason)
	if best != null:
		line += "\n" + tr("ROUND_HERO") % best.display_name
	_show_banner(winner, tr("TEAM_WINS") % tr(MatchController.TEAM_KEYS[winner]), line, BombRounds.BREAK)


func _show_banner(team: int, title: String, text: String, seconds: float) -> void:
	UI.clear(_banner)
	var style := UI.box(Color(MatchController.TEAM_COLORS[team].darkened(0.72), 0.9), 3, 44, 12)
	style.border_color = MatchController.TEAM_COLORS[team]
	style.border_width_top = 4
	_banner.add_theme_stylebox_override("panel", style)
	var box := UI.column(0)
	_banner.add_child(box)
	for row: Array in [[title, 38, MatchController.TEAM_COLORS[team].lightened(0.2), UI.FONT_BOLD], [text, 24, UI.TEXT, UI.FONT]]:
		var label := UI.label(row[0], row[1], row[2], row[3])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	_banner.visible = true
	_banner.modulate.a = 0.0
	var tween := _banner.create_tween()
	tween.tween_property(_banner, "modulate:a", 1.0, 0.2)
	tween.tween_interval(seconds - 0.6)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.3)


func _on_finished(won: bool, headline: String) -> void:
	show_buy(false)
	_touch.visible = false
	_minimap.visible = false
	_banner.visible = false
	_fill_menu(headline, UI.GOOD if won else UI.ACCENT, true)
	_menu.visible = true
	# The table takes the place of everything else, above the two buttons.
	_frame.visible = false
	(_menu.get_child(0) as ColorRect).color.a = 0.35
	_board.offset_top -= 84.0
	_board.offset_bottom -= 84.0
	move_child(_board, -1)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capture_mouse(false)


# --- Pause menu and result ---

func _fill_menu(title: String, color: Color, over := false) -> void:
	UI.clear(_menu_box)
	var heading := UI.label(title, 44, color, UI.FONT_BOLD)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_box.add_child(heading)
	var buttons: BoxContainer = UI.row(12) if over else UI.column(10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu_box.add_child(buttons)
	if over:
		buttons.add_child(UI.primary_button(tr("PLAY_AGAIN"), func() -> void: get_tree().reload_current_scene(), "reload", 28))
	else:
		buttons.add_child(UI.primary_button(tr("RESUME"), func() -> void: set_paused(false), "play", 30))
		buttons.add_child(UI.button(tr("SETTINGS"), _open_settings, "settings", 26))
	buttons.add_child(UI.button(tr("LEAVE_MATCH"), _leave, "back", 26, &"ui_back"))
	for button: Control in buttons.get_children():
		button.custom_minimum_size.x = 330
	var frame := _menu_box.get_parent() as PanelContainer
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM if over else Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE, 18)


func _open_settings() -> void:
	_settings = SettingsPage.new()
	_settings.closed.connect(func() -> void:
		_settings = null
		_fill_menu(tr("PAUSED"), UI.TEXT))
	UI.fill(self, _settings)


func _leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(Game.MENU_SCENE)


# --- Building ---

func _build() -> void:
	_overlay.player = player
	UI.fill(self, _overlay)
	_frame.theme = UI.theme()
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_build_top()
	_build_bottom()
	_build_middle()

	_touch.player = player
	_touch.visible = Settings.uses_touch()
	UI.fill(self, _touch)
	move_child(_touch, _frame.get_index())

	_board.controller = controller
	_board.visible = false
	_board.theme = UI.theme()
	UI.place(self, _board, Control.PRESET_CENTER, Vector2(0, -16))
	_buy.controller = controller
	_buy.player = player
	_buy.visible = false
	_buy.theme = UI.theme()
	_buy.closed.connect(show_buy.bind(false))
	UI.place(self, _buy, Control.PRESET_CENTER)

	_menu = Control.new()
	_menu.theme = UI.theme()
	_menu.visible = false
	UI.fill(self, _menu)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.04, 0.6)
	UI.fill(_menu, shade)
	var panel := UI.panel(UI.PANEL, 28, 18)
	_menu_box = UI.column(14)
	panel.add_child(_menu_box)
	UI.place(_menu, panel, Control.PRESET_CENTER)
	_fill_menu(tr("PAUSED"), UI.TEXT)


func _build_top() -> void:
	_minimap.controller = controller
	_frame.add_child(_minimap)
	_minimap.position = Vector2(16, 16)
	_below_radar = UI.column(2)
	_frame.add_child(_below_radar)
	var purse := UI.panel(Color(0.04, 0.055, 0.065, 0.6), 10, 0)
	purse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	purse.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	purse.visible = controller.rounds != null
	_money = UI.label("", 30, UI.GOOD, UI.FONT_BOLD)
	purse.add_child(_money)
	_below_radar.add_child(purse)
	_extras = UI.outline(UI.label("", 20, UI.TEXT))
	_below_radar.add_child(_extras)
	_events = UI.column(2)
	_events.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_below_radar.add_child(_events)

	var top := UI.column(2)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(_frame, top, Control.PRESET_CENTER_TOP, Vector2(0, 8))
	var bar := UI.row(6)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(bar)
	var clock_panel := UI.panel(Color(0.04, 0.055, 0.065, 0.72), 12, 0)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_panel.custom_minimum_size = Vector2(108, 44)
	_clock = UI.label("", 32, UI.TEXT, UI.FONT_BOLD)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_panel.add_child(_clock)
	_bomb_mark = UI.picture(UI.icon("bomb"), Vector2(40, 40))
	_bomb_mark.visible = false
	clock_panel.add_child(_bomb_mark)
	if Game.is_team_mode():
		for team in 2:
			var strip := TeamStrip.new()
			strip.controller = controller
			strip.team = team
			# The same width on both sides keeps the clock in the middle.
			strip.custom_minimum_size.x = 6 * 44
			_strips.append(strip)
			var score_panel := UI.panel(Color(MatchController.TEAM_COLORS[team].darkened(0.62), 0.85), 10, 0)
			score_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			score_panel.custom_minimum_size = Vector2(62, 44)
			var score := UI.label("0", 32, MatchController.TEAM_COLORS[team].lightened(0.25), UI.FONT_BOLD)
			score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			score_panel.add_child(score)
			_scores.append(score)
		for part: Control in [_strips[0], _scores[0].get_parent(), clock_panel, _scores[1].get_parent(), _strips[1]]:
			bar.add_child(part)
		for strip in _strips:
			strip.rebuild()
	else:
		bar.add_child(clock_panel)
	_round = UI.outline(UI.label("", 19, UI.TEXT))
	_round.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if controller.rounds == null and Game.mode != Game.Mode.GUN_GAME:
		_round.text = tr("FIRST_TO") % controller.score_limit()
	top.add_child(_round)
	_points = UI.row(22)
	_points.alignment = BoxContainer.ALIGNMENT_CENTER
	_points.visible = Game.mode == Game.Mode.CONQUEST
	for i in 3:
		_points.add_child(UI.outline(UI.label("ABC"[i], 34, UI.TEXT, UI.FONT_BOLD)))
	top.add_child(_points)

	_feed.player = player
	UI.place(_frame, _feed, Control.PRESET_TOP_RIGHT, Vector2(-16, 66))
	_fps = UI.outline(UI.label("", 18, UI.GOOD))
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps.custom_minimum_size.x = 80
	UI.place(_frame, _fps, Control.PRESET_TOP_RIGHT, Vector2(-76, 18))
	_streaks.controller = controller
	_streaks.player = player
	UI.place(_frame, _streaks, Control.PRESET_CENTER_RIGHT, Vector2(-14, 0))


func _build_bottom() -> void:
	var touch := Settings.uses_touch()
	var back := Color(0.04, 0.055, 0.065, 0.6)
	_vitals = UI.panel(back, 14, 2)
	_vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := UI.row(8)
	_vitals.add_child(row)
	row.add_child(UI.picture(UI.icon("health"), Vector2(24, 24)))
	_health = UI.label("100", 38, UI.TEXT, UI.FONT_BOLD)
	_health.custom_minimum_size.x = 56
	row.add_child(_health)
	_health_bar = ProgressBar.new()
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(60 if touch else 110, 8)
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_health_bar.add_theme_stylebox_override("fill", UI.box(UI.TEXT, 2, 0, 0))
	row.add_child(_health_bar)
	_helmet = UI.picture(UI.icon("armour"), Vector2(26, 26))
	row.add_child(_helmet)
	_armour = UI.label("0", 38, UI.TEXT, UI.FONT_BOLD)
	_armour.custom_minimum_size.x = 52
	row.add_child(_armour)

	_ammo_panel = UI.panel(back, 14, 2)
	_ammo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ammo_row := UI.row(8)
	_ammo_panel.add_child(ammo_row)
	_weapon_name = UI.label("", 20, UI.DIM)
	_weapon_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_name.visible = not touch
	_weapon_name.custom_minimum_size.x = 112
	ammo_row.add_child(_weapon_name)
	_ammo = UI.label("", 40, UI.TEXT, UI.FONT_BOLD)
	_ammo.custom_minimum_size.x = 56
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_row.add_child(_ammo)
	_reserve = UI.label("", 26, UI.DIM)
	_reserve.custom_minimum_size.x = 58
	_reserve.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ammo_row.add_child(_reserve)

	# On a phone the corners belong to the thumbs.
	if touch:
		UI.place(_frame, _vitals, Control.PRESET_CENTER_BOTTOM, Vector2(-226, -12))
		UI.place(_frame, _ammo_panel, Control.PRESET_CENTER_BOTTOM, Vector2(-18, -12))
	else:
		UI.place(_frame, _vitals, Control.PRESET_BOTTOM_LEFT, Vector2(16, -14))
		UI.place(_frame, _ammo_panel, Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -14))

	_slots = UI.column(6)
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in 3:
		var plate := UI.panel(back, 10, 2)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slots.add_child(plate)
		var line := UI.row(8)
		line.alignment = BoxContainer.ALIGNMENT_END
		plate.add_child(line)
		var icon := UI.picture(null, Vector2(118, 38))
		line.add_child(icon)
		var key := UI.outline(UI.label(str(index + 1), 18, UI.DIM))
		key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(key)
		_slot_icons.append(icon)
	var pouch := UI.panel(back, 10, 2)
	pouch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots.add_child(pouch)
	_grenades = UI.row(6)
	_grenades.alignment = BoxContainer.ALIGNMENT_END
	pouch.add_child(_grenades)
	for id in Grenade.IDS:
		_grenades.add_child(UI.picture(UI.weapon_picture(id), Vector2(34, 38)))
	UI.place(_frame, _slots, Control.PRESET_BOTTOM_RIGHT, Vector2(-16, -86))


func _build_middle() -> void:
	_centre = UI.outline(UI.label("", 44, UI.TEXT, UI.FONT_BOLD), 7)
	_centre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(_frame, _centre, Control.PRESET_CENTER, Vector2(0, -150))
	_banner = UI.panel()
	_banner.visible = false
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(_frame, _banner, Control.PRESET_CENTER_TOP, Vector2(0, 112))
	_kill_note = UI.row(8)
	_kill_note.modulate.a = 0.0
	_kill_note.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.place(_frame, _kill_note, Control.PRESET_CENTER, Vector2(0, 112))
	_rewards = UI.column(0)
	UI.place(_frame, _rewards, Control.PRESET_CENTER, Vector2(0, 178))
	_prompt = UI.panel(Color(0.04, 0.055, 0.065, 0.7), 16, 6)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	var box := UI.column(6)
	_prompt.add_child(box)
	_prompt_label = UI.label("", 24)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_prompt_label)
	_work = ProgressBar.new()
	_work.max_value = 1.0
	_work.show_percentage = false
	_work.custom_minimum_size = Vector2(300, 12)
	box.add_child(_work)
	UI.place(_frame, _prompt, Control.PRESET_CENTER, Vector2(0, 62))
	_death = UI.row(14)
	_death.modulate.a = 0.0
	UI.place(_frame, _death, Control.PRESET_CENTER, Vector2(0, 150))
	_watching = UI.panel(Color(0.04, 0.055, 0.065, 0.7), 22, 4)
	_watching.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_watching.visible = false
	var info := UI.column(-2)
	_watching.add_child(info)
	var hint := UI.label(tr("SPECTATING"), 18, UI.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(hint)
	_watching_label = UI.label("", 28, UI.TEXT, UI.FONT_BOLD)
	_watching_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(_watching_label)
	UI.place(_frame, _watching, Control.PRESET_CENTER_BOTTOM, Vector2(0, -80))
	for part: Control in [_kill_note, _rewards, _death]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
