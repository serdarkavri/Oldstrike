extends Node
## Headless checks: rules, sprint+slide, blood splatter & bleeding, ragdoll,
## damage, grenades, settings, bomb rounds, navigation, and a 9-bot match in all 5 modes.
## godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn

const LANE := Vector3(-8, 0.05, -24.5)

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	Settings.save_enabled = false
	for page in Settings.PAGES:
		Settings.reset_page(page)
	Game.primary = &"m4a1"
	Game.secondary = &"usp"
	Game.knife = &"knife"
	Game.perk = Game.Perk.NONE
	Game.hardcore = false
	Game.primary_optic = 0
	Game.primary_barrel = 0
	Game.primary_laser = 0
	Game.secondary_optic = 0
	Game.secondary_barrel = 0
	Game.secondary_laser = 0
	Game.difficulty = 1
	seed(12345)
	_test_rust_core()
	await _test_combat()
	await _test_settings()
	await _test_bomb()
	for mode in Game.MODE_KEYS.size():
		await _test_mode(mode as Game.Mode)
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _test_rust_core() -> void:
	print("rust core")
	_check(int(StrikeCore.level(0)) == 1 and int(StrikeCore.level(2000)) == 3
			and int(StrikeCore.xp_for_level(3)) == 2000 and int(StrikeCore.rank_index(28)) == 9,
			"rust progression curve")
	_check(absf(float(StrikeCore.blast_damage(0.0, 19.0, 450.0)) - 450.0) < 0.001
			and int(StrikeCore.streak_threshold(4, true)) == 3
			and int(StrikeCore.loss_comfort(3)) == 2400, "rust combat and economy rules")
	var path := "user://strike_rust_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var profile := {
		"xp": 750, "kills": 12, "deaths": 4, "headshots": 3, "matches": 2, "wins": 1,
		"planted": 1, "defused": 0, "name": "Tester Name Longer Than Sixteen",
		"weapons": {&"m4a1": 7, &"akm": 2},
		"game_mode": 99, "bots": 99, "difficulty": -3, "side": 9, "rounds": 99,
		"hardcore": true, "perk": 42, "primary": &"m4a1", "secondary": &"usp", "knife": &"knife",
		"agent_0": &"ct_swat", "agent_1": &"t_balaclava",
		"primary_optic": 99, "primary_barrel": -2, "primary_laser": 2,
		"secondary_optic": 1, "secondary_barrel": 2, "secondary_laser": 0,
	}
	var saved: Dictionary = StrikeCore.profile_save(path, profile)
	var loaded: Dictionary = StrikeCore.profile_load(path)
	var kills: Dictionary = loaded.get("weapon_kills", {})
	_check(saved.get("ok", false) and int(loaded.get("xp", -1)) == 750
			and int(loaded.get("bots", -1)) == 11 and int(loaded.get("game_mode", -1)) == 4
			and int(loaded.get("difficulty", -1)) == 0 and int(loaded.get("side", -1)) == 2
			and int(loaded.get("rounds", -1)) == 13 and int(loaded.get("perk", -1)) == 9
			and int(loaded.get("primary_optic", -1)) == 3 and int(loaded.get("primary_barrel", -1)) == 0
			and bool(loaded.get("hardcore", false)) and String(loaded.get("name", "")) == "Tester Name Long"
			and int(kills.get(&"m4a1", 0)) == 7,
			"rust profile save, load and clamp")
	_check(StrikeCore.profile_load("user://strike_rust_missing.cfg").is_empty(), "missing profile is empty")
	var schema := {
		&"test_slider": {"kind": "slider", "min": 0.0, "max": 1.0, "step": 0.1},
		&"test_choice": {"kind": "choice", "names": ["A", "B", "C"]},
		&"test_toggle": {"kind": "toggle"},
	}
	var defaults := {&"test_slider": 0.5, &"test_choice": 1, &"test_toggle": false}
	var actions: Array = [&"test_action"]
	var default_keys := {&"test_action": KEY_F}
	var settings_saved: Dictionary = StrikeCore.settings_save(path,
			{&"test_slider": 5.0, &"test_choice": 7, &"test_toggle": true}, {&"test_action": KEY_G},
			{&"stick": Vector3(0.2, 0.8, 1.1)})
	var settings_loaded: Dictionary = StrikeCore.settings_load(path, schema, defaults, actions, default_keys)
	var options: Dictionary = settings_loaded.get("options", {})
	var keys: Dictionary = settings_loaded.get("bindings", {})
	var touch: Dictionary = settings_loaded.get("touch", {})
	var stick: Vector3 = touch.get(&"stick", Vector3.ZERO)
	_check(settings_saved.get("ok", false)
			and absf(float(options.get(&"test_slider", -1.0)) - 1.0) < 0.001
			and int(options.get(&"test_choice", -1)) == 2 and bool(options.get(&"test_toggle", false))
			and int(keys.get(&"test_action", 0)) == KEY_G and stick.is_equal_approx(Vector3(0.2, 0.8, 1.1)),
			"rust settings save, load and clamp")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _start(mode: Game.Mode, bots: int, side := 0) -> MatchController:
	Game.mode = mode
	Game.bot_count = bots
	Game.side = side
	var controller: MatchController = load(Game.MATCH_SCENE).instantiate()
	add_child(controller)
	return controller


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _seconds(count: float) -> void:
	await _frames(ceili(count * Engine.physics_ticks_per_second))


func _pose(player: Player, bot: Bot, distance := 4.0) -> void:
	player.velocity = Vector3.ZERO
	player.global_transform = Transform3D(Basis.IDENTITY, LANE)
	bot.global_transform = Transform3D(Basis(Vector3.UP, PI), LANE + Vector3.FORWARD * distance)
	bot._aim_yaw = PI
	bot.protected_until = 0.0
	bot.health = Combatant.MAX_HEALTH
	bot.armour = 0.0
	bot.helmet = false


func _shoot(player: Player, bot: Bot, at: Vector3, id: StringName) -> float:
	var before := bot.health
	player._fire_ray(player.eye_position(), (at - player.eye_position()).normalized(), Game.weapon(id), false)
	return before - maxf(bot.health, 0.0)


func _test_combat() -> void:
	print("combat")
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 1)
	await _frames(5)
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	bot.perk = Game.Perk.NONE
	_check(not controller.is_live(), "countdown blocks play")
	await _seconds(3.2)
	_check(controller.is_live() and player.is_on_floor(), "match goes live")
	_check(player.team == 0 and bot.team == 1 and player.is_enemy(bot), "CT against T")
	await _test_movement(player)

	_pose(player, bot)
	await _frames(3)
	var chest := bot.global_position + Vector3.UP * 1.25
	var dealt := _shoot(player, bot, chest, &"m4a1")
	_check(absf(dealt - 32.7) < 0.6, "chest, no armour: %.1f" % dealt)
	# Verify bleeding + blood splatters triggered on hit.
	var visible_splats := controller.effects._splatters.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
	_check(bot._bleed_left > 1.0 and visible_splats > 0, "hit triggers bleeding (%.1fs) and blood splatter (%d)" % [bot._bleed_left, visible_splats])

	bot.armour = 100.0
	dealt = _shoot(player, bot, chest, &"m4a1")
	_check(absf(dealt - 22.9) < 0.6 and bot.armour < 100.0, "chest, armour: %.1f" % dealt)
	dealt = _shoot(player, bot, bot.global_position + Vector3.UP * 0.4, &"m4a1")
	_check(absf(dealt - 24.5) < 0.6, "leg: %.1f" % dealt)
	bot.health = 100.0
	bot.helmet = true
	dealt = _shoot(player, bot, bot.head_position(), &"g18")
	_check(dealt > 40.0 and bot.alive, "pistol to the helmet: %.1f, survives" % dealt)
	bot.health = 100.0
	var kills := player.kills
	_shoot(player, bot, bot.head_position(), &"akm")
	_check(not bot.alive and player.kills == kills + 1 and player.headshots == 1 and controller.team_scores[0] == 1.0, "AK headshot kills and scores")
	# Verify live ragdoll + corpse blood pool spawned on kill.
	var visible_pools := controller.effects._blood_pools.filter(func(m: MeshInstance3D) -> bool: return m.visible).size()
	_check(bot.rig.is_dead() and is_instance_valid(bot.rig._ragdoll) and visible_pools > 0, "kill spawns physics ragdoll and blood pool")
	_check(get_tree().get_nodes_in_group("dropped").size() == 1, "the dead leave their gun")
	var held := player.weapon().data
	player.global_position = (get_tree().get_first_node_in_group("dropped") as Node3D).global_position + Vector3.UP * 0.1
	await _frames(40)
	var found := DroppedWeapon.near(player)
	_check(found != null and controller.pick_up(player) and player.weapon().data == found.state.data and player.weapon().data != held, "a gun can be picked up")
	player.give(WeaponState.new(Game.weapon(&"m4a1")))
	player.select(Combatant.Slot.PRIMARY)
	await _seconds(3.2)
	_check(bot.alive and bot.health == Combatant.MAX_HEALTH and bot.rig._ragdoll == null, "bot respawns and clears ragdoll")

	_test_spread(player)
	await _test_weapon_handling(player)
	await _test_knife(player, bot)
	await _test_grenades(controller, player, bot)

	if not bot.alive:
		await _seconds(3.2)
	_pose(player, bot)
	controller.pending_streaks.clear()
	player.streak = 3
	bot.health = 1.0
	bot.take_damage(50.0, player, Combatant.Zone.CHEST, &"m4a1", Vector3.ZERO)
	_check(controller.pending_streaks == [&"uav"], "fourth kill in a row grants UAV")
	controller.use_killstreak(player)
	_check(controller.uav_left > 0.0, "UAV starts")

	# Verify Accelerate perk reduces threshold by 1 (3 kills -> UAV) and test all 6 killstreaks.
	player.perk = Game.Perk.ACCELERATE
	controller.pending_streaks.clear()
	await _seconds(3.2)
	_pose(player, bot)
	player.streak = 2
	bot.health = 1.0
	bot.take_damage(50.0, player, Combatant.Zone.CHEST, &"m4a1", Vector3.ZERO)
	_check(controller.pending_streaks == [&"uav"], "Accelerate drops UAV threshold to 3")
	controller.pending_streaks = [&"counter_uav", &"advanced_uav", &"haste", &"super_soldier"]
	var base_speed := player.top_speed()
	for _s in 4:
		controller.use_killstreak(player)
	_check(controller.counter_uav_left > 0.0 and controller.advanced_uav_left > 0.0
			and player.haste_left > 0.0 and player.top_speed() > base_speed * 1.1
			and player.super_soldier_left > 0.0, "all timed killstreaks (CUAV, AUAV, Haste, Super Soldier) activate")
	await _seconds(3.2)
	_pose(player, bot)
	var nuke_flashed := [false]
	controller.nuke_flash.connect(func() -> void: nuke_flashed[0] = true)
	var score_before_nuke := player.score
	controller.pending_streaks = [&"nuke"]
	controller.use_killstreak(player)
	_check(nuke_flashed[0] and not bot.alive and player.score >= score_before_nuke + 4000, "Tactical Nuke flashes, kills enemies, awards +4000 XP")
	player.haste_left = 0.0
	player.super_soldier_left = 0.0
	player.perk = Game.Perk.NONE

	# Verify attachments (Silencer + Green Laser + ACOG) & Extended Mag & Hardcore.
	var att := AttachmentData.new()
	att.optic = AttachmentData.Optic.ACOG
	att.barrel = AttachmentData.Barrel.SILENCER
	att.laser = AttachmentData.Laser.GREEN
	player.perk = Game.Perk.EXTENDED_MAG
	var modded := WeaponState.new(Game.weapon(&"m4a1"), att)
	player.give(modded)
	player.select(Combatant.Slot.PRIMARY, false)
	var shot_stamp := player.last_shot_at
	_check(modded.max_magazine > modded.data.magazine and modded.is_silenced() and player.view_model.gun._laser_beam != null,
		"attachments mount laser+silencer and Extended Mag expands mag (%d > %d)" % [modded.max_magazine, modded.data.magazine])
	player.try_fire(player.eye_position(), Vector3.UP, false)
	_check(player.last_shot_at == shot_stamp, "silenced shot stays off enemy radar")
	player.perk = Game.Perk.NONE
	Game.hardcore = true
	_check(player.max_health() == 60.0, "Hardcore caps max HP at 60")
	Game.hardcore = false

	_test_paths(controller)
	controller.free()
	await _frames(2)


func _test_movement(player: Player) -> void:
	player.global_transform = Transform3D(Basis.IDENTITY, Vector3(-22, 0.05, -24))
	# Verify 0.1.0 sprint + slide feel!
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(30)
	var sprint_speed := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_press("crouch")
	await _frames(6)
	Input.action_release("crouch")
	var slide_speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(player.crouching and slide_speed > sprint_speed, "sprint (%.1f) + crouch slides (%.1f m/s)" % [sprint_speed, slide_speed])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _frames(50)
	player.set_crouching(false)
	player._crouch_latched = false

	# Verify normal walk, silent walk, and crouch speeds.
	player.global_transform = Transform3D(Basis.IDENTITY, Vector3(-22, 0.05, -27))
	var speeds: Array[float] = []
	Input.action_press("move_right")
	for action in ["", "walk", "crouch"]:
		if action != "":
			Input.action_press(action)
		await _frames(40)
		speeds.append(Vector2(player.velocity.x, player.velocity.z).length())
		if action != "":
			Input.action_release(action)
	Input.action_release("move_right")
	_check(speeds[0] > speeds[1] and speeds[1] > 1.5 and speeds[2] < speeds[0],
		"run %.1f, walk %.1f, crouch %.1f m/s" % speeds)
	await _frames(25)
	_check(player.velocity.length() < 0.1 and not player.crouching, "stops and stands up")
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	var highest := 0.0
	for i in 60:
		await get_tree().physics_frame
		highest = maxf(highest, player.global_position.y)
	_check(highest > 1.1 and highest < 1.6 and player.is_on_floor(), "jumps %.2f m" % highest)


func _test_spread(player: Player) -> void:
	player.velocity = Vector3.ZERO
	var still := player.current_spread(false)
	player.velocity = Vector3.RIGHT * player.top_speed()
	var running := player.current_spread(false)
	player.velocity = Vector3.ZERO
	player.crouching = true
	var crouched := player.current_spread(false)
	player.crouching = false
	_check(running > still * 1.5 and crouched < still and player.current_spread(true) < still,
		"spread: still %.2f, crouched %.2f, running %.2f degrees" % [still, crouched, running])


func _test_weapon_handling(player: Player) -> void:
	var state := player.weapon()
	state.refill()
	_check(player.try_fire(player.eye_position(), Vector3.UP, false) and state.ammo == 29, "firing uses ammo")
	_check(not player.try_fire(player.eye_position(), Vector3.UP, false), "fire rate is limited")
	player.reload()
	await _seconds(state.data.reload_time + 0.1)
	_check(state.ammo == 30 and state.reserve == 89, "reload moves one round")
	Input.action_press("weapon_2")
	await _frames(3)
	Input.action_release("weapon_2")
	_check(player.weapon().data.id == &"usp", "key 2 draws the pistol")
	Input.action_press("last_weapon")
	await _frames(3)
	Input.action_release("last_weapon")
	_check(player.weapon().data.id == &"m4a1", "Q goes back")
	await _seconds(1.1)
	state.refill()
	Input.action_press("fire")
	await _seconds(1.0)
	Input.action_release("fire")
	var fired := 30 - state.ammo
	_check(absi(fired - 11) <= 1, "holding fire for a second: %d shots" % fired)
	await _frames(30)


func _test_knife(player: Player, bot: Bot) -> void:
	player.select(Combatant.Slot.KNIFE)
	await _seconds(1.0)
	_pose(player, bot, 1.4)
	await _frames(2)
	_check(player.try_swing(player.eye_position(), Vector3.FORWARD, false) and bot.health < 100.0 and bot.alive,
		"slash from the front (health %.0f)" % bot.health)
	bot.global_basis = Basis.IDENTITY
	bot._aim_yaw = 0.0
	bot.health = 100.0
	await _seconds(0.6)
	player.try_swing(player.eye_position(), Vector3.FORWARD, true)
	_check(not bot.alive, "a stab in the back kills")
	player.select(Combatant.Slot.PRIMARY)
	await _seconds(3.2)


func _test_grenades(controller: MatchController, player: Player, bot: Bot) -> void:
	_pose(player, bot, 3.0)
	await _frames(2)
	Grenade.explode(controller.effects, bot.global_position + Vector3(3.5, 0.3, 0), Grenade.RADIUS, Grenade.DAMAGE, player, &"frag")
	_check(bot.alive and bot.health < 75.0, "frag at 3.5 m (health %.0f)" % bot.health)
	var flash := Grenade.new()
	flash.kind = Grenade.Kind.FLASH
	flash.position = player.eye_position() + Vector3.FORWARD * 6.0
	controller.effects.add_child(flash)
	flash._go_off()
	var facing := player.blind_until - player.clock
	player.blind_until = 0.0
	flash = Grenade.new()
	flash.kind = Grenade.Kind.FLASH
	flash.position = player.eye_position() + Vector3.BACK * 2.0
	controller.effects.add_child(flash)
	flash._go_off()
	var away := player.blind_until - player.clock
	_check(facing > 2.0 and away < facing * 0.4, "flash: %.1f s looking at it, %.1f s looking away" % [facing, away])
	player.blind_until = 0.0

	_pose(player, bot, 4.0)
	bot.blind_until = 0.0
	_check(bot._can_see(player), "bot sees the player")
	controller.effects.add_child(SmokeCloud.create(LANE + Vector3.FORWARD * 2.0))
	await _seconds(1.5)
	_check(not bot._can_see(player) and controller.effects.in_smoke(player.eye_position(), bot.eye_position()), "smoke blocks the view")
	var fire := FireArea.create(LANE + Vector3.FORWARD * 4.0, player)
	controller.effects.add_child(fire)
	await _seconds(1.0)
	_check(fire._left <= 0.0 and bot.health == 100.0, "smoke puts fire out")
	controller.clear_field()
	await _frames(3)
	controller.effects.add_child(FireArea.create(bot.global_position, player))
	await _seconds(1.0)
	_check(bot.health < 75.0 and bot.health > 45.0, "a second in the fire (health %.0f)" % bot.health)
	controller.clear_field()
	await _frames(3)
	player.grenades = [1, 0, 0, 0]
	player.grenade_kind = Grenade.Kind.FRAG
	Input.action_press("grenade")
	await _frames(20)
	_check(player.holding_grenade and player.grenades[0] == 1, "holding G keeps the grenade in the hand")
	Input.action_release("grenade")
	await _frames(3)
	_check(not player.holding_grenade and player.grenades[0] == 0, "releasing throws it")
	await _seconds(2.0)
	player.health = 100.0


func _test_paths(controller: MatchController) -> void:
	var map := controller.get_world_3d().navigation_map
	var starts: Array[Vector3] = []
	for side in 2:
		for spawn: Transform3D in controller.arena.spawns[side] + controller.arena.bomb_spawns[side]:
			starts.append(spawn.origin)
	var missing := 0
	for start in starts:
		for point: Vector3 in Arena.CONQUEST_POINTS + Arena.BOMB_SITES:
			var path := NavigationServer3D.map_get_path(map, start, point, true)
			if path.is_empty() or path[-1].distance_to(point) > 1.2:
				missing += 1
				print("    no path %s -> %s" % [start, point])
	_check(missing == 0, "every spawn reaches every point and bomb site")
	var top := NavigationServer3D.map_get_path(map, Vector3(0, 0, -26), Vector3(20, 2, -18), true)
	_check(not top.is_empty() and top[-1].distance_to(Vector3(20, 2, -18)) < 1.2, "ramp leads onto the platform")
	var space := controller.get_world_3d().direct_space_state
	var seen := 0
	for one: Transform3D in controller.arena.bomb_spawns[0]:
		for other: Transform3D in controller.arena.bomb_spawns[1]:
			var query := PhysicsRayQueryParameters3D.create(one.origin + Vector3.UP * 1.6, other.origin + Vector3.UP * 1.6, 1)
			if space.intersect_ray(query).is_empty():
				seen += 1
	_check(seen == 0, "the two starting areas do not see each other")


func _test_settings() -> void:
	print("settings")
	var controller := _start(Game.Mode.TEAM_DEATHMATCH, 3)
	await _seconds(3.3)
	var player := controller.player
	for bot: Combatant in controller.combatants.slice(1):
		bot.set_physics_process(false)
	Settings.change(&"fov", 90.0)
	await _seconds(0.5)
	var narrow := player.camera.fov
	Settings.change(&"fov", 120.0)
	await _seconds(0.5)
	_check(absf(narrow - 58.7) < 1.0 and player.camera.fov > 80.0, "field of view 90 -> %.1f, 120 -> %.1f (vertical)" % [narrow, player.camera.fov])
	Settings.change(&"left_handed", true)
	await _frames(3)
	_check(player.view_model.scale.x < 0.0, "left hand")
	Settings.change(&"left_handed", false)
	var turns: Array[float] = []
	for value: float in [1.0, 3.0]:
		Settings.change(&"sensitivity", value)
		var before := player.rotation.y
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var motion := InputEventMouseMotion.new()
		motion.screen_relative = Vector2(100, 0)
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			player._unhandled_input(motion)
		else:
			player.look(motion.screen_relative * Player.MOUSE_STEP * Settings.sensitivity)
		turns.append(rad_to_deg(before - player.rotation.y))
	_check(absf(turns[0] - 2.2) < 0.01 and absf(turns[1] - 6.6) < 0.01, "100 counts turn %.1f and %.1f degrees" % turns)
	Settings.change(&"invert_y", true)
	player._pitch = 0.0
	player.look(Vector2(0, 0.1))
	_check(player._pitch > 0.0, "inverted vertical look")
	Settings.bind(&"reload", KEY_G)
	_check(Settings.bindings[&"reload"] == KEY_G and Settings.bindings[&"grenade"] == KEY_R, "rebinding swaps the two keys")

	Settings.change(&"crosshair_color", 6)
	Settings.change(&"crosshair_gap", -3.5)
	Settings.change(&"crosshair_size", 7.5)
	Settings.change(&"crosshair_tee", true)
	var code := Settings.crosshair_code()
	Settings.reset_page("crosshair")
	_check(Settings.crosshair_gap == 1.0 and Settings.load_crosshair_code(code) and Settings.crosshair_gap == -3.5
			and Settings.crosshair_size == 7.5 and Settings.crosshair_tee and Settings.crosshair_code() == code, "crosshair code %s" % code)
	var bad := [code.left(-1) + ("A" if code.right(1) != "A" else "B"), "STRK-", "", "CSGO-AAAAA-BBBBB", code + "AAAA", "STRK-!!!!!!!!!!"]
	_check(not bad.any(func(text: String) -> bool: return Settings.load_crosshair_code(text)), "broken codes are refused")

	for id in Settings.OPTIONS:
		var option := Settings.OPTIONS[id]
		var values: Array = [false, true] if option.kind == "toggle" else (
				range(option.names.size()) if option.kind == "choice" else [option.min, option.max])
		for value: Variant in values:
			Settings.change(id, value)
			await get_tree().physics_frame
			if not is_equal_approx(float(Settings.get(id)), float(value)):
				_check(false, "%s did not take %s" % [id, value])
	for page in Settings.PAGES:
		Settings.reset_page(page)
	_check(Settings.OPTIONS.keys().all(func(id: StringName) -> bool: return Settings.get(id) == Settings._defaults[id])
			and Settings.bindings == Settings.DEFAULT_KEYS, "all %d options change and reset" % Settings.OPTIONS.size())
	var missing: Array[String] = []
	for language in ["tr", "en"]:
		TranslationServer.set_locale(language)
		for key: String in Game.MODE_KEYS + Game.PERK_KEYS + Game.DIFFICULTY_KEYS + Game.KIND_KEYS + Grenade.NAME_KEYS + MatchController.TEAM_KEYS + AttachmentData.OPTIC_KEYS + AttachmentData.BARREL_KEYS + AttachmentData.LASER_KEYS + ["ACT_SPRINT", "HARDCORE", "NO_SIGNAL", "REWARD_FIRST_BLOOD", "REWARD_PAYBACK", "REWARD_SAVIOR", "REWARD_LONGSHOT", "STREAK_NUKE", "EVENT_USED_STREAK"]:
			if tr(key) == key:
				missing.append(language + ":" + key)
	_check(missing.is_empty(), "translations %s" % [missing])
	Settings.apply()
	controller.free()
	await _frames(2)


func _test_bomb() -> void:
	print("bomb rounds")
	Game.rounds_to_win = 2
	var controller := _start(Game.Mode.BOMB, 1, 1)
	await _frames(3)
	var rounds := controller.rounds
	var player := controller.player
	var bot := controller.combatants[1] as Bot
	bot.set_physics_process(false)
	var reasons: Array[String] = []
	rounds.round_ended.connect(func(winner: int, reason: String, _best: Combatant) -> void: reasons.append("%s %s" % [["CT", "T"][winner], reason]))
	_check(player.team == 1 and player.money == BombRounds.START_MONEY and player.weapon().data.id == &"g18", "T starts with $800 and a pistol")
	_check(rounds.bomb.carrier == player, "a Terrorist carries the bomb")
	_check(rounds.can_buy(player) and not rounds.buy(player, &"akm") and rounds.price_for(player, &"m4a1") == -1, "no money for an AK, no M4 for T")
	_check(rounds.buy(player, &"vest") and player.money == 150 and player.armour == 100.0, "buys a vest")
	player.money = 5000
	_check(rounds.buy(player, &"akm") and player.weapon().data.id == &"akm" and player.money == 5000 - Game.weapon(&"akm").price, "buys an AK")
	_check(rounds.buy(player, &"flash") and rounds.buy(player, &"flash") and not rounds.buy(player, &"flash"), "carries two flashes at most")
	_check(bot.money < BombRounds.START_MONEY, "bots shop too ($%d left)" % bot.money)
	await _seconds(BombRounds.FREEZE + 0.2)
	_check(controller.phase == MatchController.Phase.LIVE, "freeze time ends")
	player.global_position = Arena.BOMB_SITES[1] + Vector3.UP * 0.05
	await _frames(10)
	_check(not rounds.can_buy(player) and rounds.prompt_for(player) == "PROMPT_PLANT", "no shop on the bomb site, but planting")
	Input.action_press("use")
	await _seconds(1.5)
	_check(player.view_model.task == ViewModel.Task.PLANT and player.crouching and absf(rounds.progress_of(player) - 0.47) < 0.05, "planting takes %.1f s" % BombRounds.PLANT_TIME)
	await _seconds(BombRounds.PLANT_TIME - 1.4)
	Input.action_release("use")
	_check(rounds.bomb.state == Bomb.State.PLANTED and absf(controller.time_left - Bomb.FUSE) < 1.0, "bomb planted, %.0f s" % controller.time_left)
	bot.global_position = rounds.bomb.global_position + Vector3.RIGHT
	bot.has_kit = true
	for i in ceili((BombRounds.KIT_TIME + 0.2) * 60.0):
		await get_tree().physics_frame
		rounds.use(bot, true)
	_check(reasons == ["CT ROUND_DEFUSED"] and controller.team_scores == [1.0, 0.0], "bot defuses with a kit: %s" % [reasons])
	var money := player.money
	_check(money > 5000 - Game.weapon(&"akm").price, "the losers are paid too")
	await _seconds(BombRounds.BREAK + 0.2)
	_check(rounds.number == 2 and player.team == 0 and bot.team == 1 and controller.team_scores == [0.0, 1.0]
			and player.money == BombRounds.START_MONEY and player.weapon().data.id == &"usp", "sides change at half time")
	await _seconds(BombRounds.FREEZE + 0.2)
	bot.global_position = Arena.BOMB_SITES[0] + Vector3.UP * 0.05
	bot.velocity = Vector3.DOWN * 10.0
	bot.move_and_slide()
	for i in ceili((BombRounds.PLANT_TIME + 0.2) * 60.0):
		await get_tree().physics_frame
		rounds.use(bot, true)
	_check(rounds.bomb.state == Bomb.State.PLANTED, "bot plants at A")
	controller.time_left = 1.0
	rounds.bomb.left = 1.0
	var over := []
	controller.finished.connect(func(won: bool, headline: String) -> void: over.append_array([won, headline]))
	await _seconds(1.2)
	_check(reasons.back() == "T ROUND_EXPLODED" and not bot.alive, "it blows up, and whoever stands there dies")
	await _seconds(BombRounds.BREAK + 0.2)
	_check(controller.phase == MatchController.Phase.OVER and over.size() == 2 and not over[0], "two rounds win the match: %s" % [over])
	controller.free()
	await _frames(2)


func _test_mode(mode: Game.Mode) -> void:
	print(Game.MODE_KEYS[mode])
	# Fixed per-mode seed keeps this chaotic 9-bot match independent of earlier tests.
	seed(12345 + int(mode))
	Game.rounds_to_win = 3
	var controller := _start(mode, 9, 0)
	if mode != Game.Mode.BOMB:
		controller.time_limits[mode] = 90.0
		controller.time_left = 90.0
	var result := []
	controller.finished.connect(func(won: bool, headline: String) -> void: result.append_array([won, headline]))
	var events := {"plants": 0, "ends": {}}
	if controller.rounds != null:
		controller.rounds.bomb_changed.connect(func() -> void:
			if controller.rounds.bomb.state == Bomb.State.PLANTED: events.plants += 1)
		controller.rounds.round_ended.connect(func(_winner: int, reason: String, _best: Combatant) -> void:
			events.ends[reason] = events.ends.get(reason, 0) + 1)
	var travelled := 0.0
	var last := controller.combatants[1].global_position
	var outside := 0
	var limit := 60 * (95 if mode != Game.Mode.BOMB else 660)
	for i in limit:
		await get_tree().physics_frame
		travelled += minf(controller.combatants[1].global_position.distance_to(last), 1.0)
		last = controller.combatants[1].global_position
		if i % 60 == 0:
			for combatant in controller.combatants:
				var at := combatant.global_position
				if at.y < -1.0 or absf(at.x) > 30.0 or absf(at.z) > 30.0:
					outside += 1
		if not result.is_empty():
			break
	var kills := 0
	var deaths := 0
	for combatant in controller.combatants:
		kills += combatant.kills
		deaths += combatant.deaths
	_check(not result.is_empty(), "match ends: %s" % str(result))
	_check(travelled > 40.0, "bots move (%.0f m)" % travelled)
	_check(kills >= 5 and deaths >= kills, "bots fight (%d kills, %d deaths)" % [kills, deaths])
	_check(outside == 0, "nobody leaves the map")
	match mode:
		Game.Mode.BOMB:
			_check(maxf(controller.team_scores[0], controller.team_scores[1]) == 3.0, "score %s, %d plants, %s" % [controller.team_scores, events.plants, events.ends])
			_check(events.plants > 0, "bots plant the bomb")
		Game.Mode.CONQUEST:
			_check(controller.team_scores[0] + controller.team_scores[1] > 20.0, "points score %s" % str(controller.team_scores))
		Game.Mode.GUN_GAME:
			_check(controller.standings()[0].gun_level >= 2, "gun ladder advances (%d)" % controller.standings()[0].gun_level)
	controller.free()
	Sfx.stop_all()
	await _frames(2)
