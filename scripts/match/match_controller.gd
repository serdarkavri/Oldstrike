class_name MatchController
extends Node3D
## Runs one match: teams, spawning, scoring, objectives, killstreaks and the
## result. Bomb Defusal adds its rounds and money through BombRounds.

signal player_killed(victim: Combatant, headshot: bool)
signal kill_logged(killer: Combatant, victim: Combatant, cause: StringName, headshot: bool)
## `key` is a translation key.
signal reward(key: String, points: int)
signal event_logged(text: String)
signal nuke_flash
signal finished(player_won: bool, headline: String)

enum Phase { COUNTDOWN, LIVE, BREAK, OVER }

const COUNTDOWN := 3.0
const RESPAWN_DELAY := 3.0
const KILL_POINTS := 100
const ASSIST_POINTS := 50
const HEADSHOT_POINTS := 25
const CAPTURE_POINTS := 150
const MULTIKILL_WINDOW := 4.0
const CAPTURE_RADIUS := 4.5
const CAPTURE_SPEED := 0.25
const UAV_SECONDS := 30.0
const CUAV_SECONDS := 30.0
const AUAV_SECONDS := 30.0
const HASTE_SECONDS := 25.0
const SUPER_SECONDS := 30.0
## 6 Killstreaks from gd.html: [id, kills, reward_key, online_key, name_key, xp]
const KILLSTREAKS: Array[Array] = [
	[&"uav", 4, "UAV_READY", "UAV_ONLINE", "STREAK_UAV", 250],
	[&"counter_uav", 5, "CUAV_READY", "CUAV_ONLINE", "STREAK_CUAV", 500],
	[&"advanced_uav", 8, "AUAV_READY", "AUAV_ONLINE", "STREAK_AUAV", 600],
	[&"haste", 9, "HASTE_READY", "HASTE_ONLINE", "STREAK_HASTE", 500],
	[&"super_soldier", 13, "SUPER_READY", "SUPER_ONLINE", "STREAK_SUPER", 650],
	[&"nuke", 25, "NUKE_READY", "NUKE_INBOUND", "STREAK_NUKE", 4000],
]
const MAX_DROPS := 14
const DROP_SECONDS := 20.0
const TEAM_KEYS: Array[String] = ["TEAM_CT", "TEAM_T"]
const TEAM_COLORS: Array[Color] = [Color(0.49, 0.71, 0.9), Color(0.93, 0.72, 0.33)]
const BOT_NAMES: Array[String] = ["Bora", "Tuna", "Deniz", "Rüzgar", "Yaman", "Toprak", "Ege", "Kaan", "Ozan", "Alp", "Mert", "Arda"]
const PLAYER_SCENE := preload("res://scenes/player.tscn")
const BOT_SCENE := preload("res://scenes/bot.tscn")

## Seconds per match and score to win, indexed by Game.Mode. Bomb Defusal has
## its own clock.
@export var time_limits: Array[float] = [0.0, 420.0, 360.0, 600.0, 480.0]
@export var score_limits: Array[int] = [0, 50, 25, 0, 200]

var phase: Phase = Phase.COUNTDOWN
var countdown_left := COUNTDOWN
var time_left := 0.0
var combatants: Array[Combatant] = []
var player: Player
var rounds: BombRounds
var team_scores: Array[float] = [0.0, 0.0]
## Conquest state per point: -1 = T, 0 = neutral, 1 = CT.
var capture: Array[float] = [0.0, 0.0, 0.0]
var point_owner: Array[int] = [-1, -1, -1]
## Active killstreak timers.
var uav_left := 0.0
var advanced_uav_left := 0.0
var counter_uav_left := 0.0
## Enemy Counter-UAV jamming the player's radar (NO SIGNAL).
var enemy_jam_left := 0.0
var pending_streaks: Array[StringName] = []
var _first_blood_done := false

var _respawns: Dictionary[Combatant, float] = {}
var _multikill: Dictionary[Combatant, Vector2] = {}  # x = count, y = last kill time
var _clock := 0.0
var _point_views: Array[StandardMaterial3D] = []
var _recorded := false

@onready var arena: Arena = $Arena
@onready var actors: Node3D = $Actors
@onready var effects: Effects = $Effects


func _ready() -> void:
	time_left = time_limits[Game.mode]
	_create_combatants()
	Sfx.set_ambience(true)
	if Game.mode == Game.Mode.BOMB:
		rounds = BombRounds.new()
		rounds.controller = self
		add_child(rounds)
		rounds.start_round()
		return
	if Game.mode == Game.Mode.CONQUEST:
		_create_point_markers()
	for combatant in combatants:
		_spawn(combatant)


func _exit_tree() -> void:
	_record_career(false)


func is_live() -> bool:
	return phase == Phase.LIVE or phase == Phase.BREAK


func can_hurt() -> bool:
	return is_live()


func score_limit() -> int:
	return int(StrikeCore.score_limit(
			int(Game.mode), score_limits[1], score_limits[2], score_limits[4],
			Game.rounds_to_win, Game.GUN_GAME_LADDER.size()))


func standings() -> Array[Combatant]:
	var order := combatants.duplicate()
	order.sort_custom(func(a: Combatant, b: Combatant) -> bool:
		if Game.mode == Game.Mode.GUN_GAME and a.gun_level != b.gun_level:
			return a.gun_level > b.gun_level
		if Game.mode == Game.Mode.FREE_FOR_ALL and a.kills != b.kills:
			return a.kills > b.kills
		return a.score > b.score)
	return order


func living(team: int) -> int:
	var count := 0
	for combatant in combatants:
		if combatant.alive and combatant.team == team:
			count += 1
	return count


func respawn_time(combatant: Combatant) -> float:
	return _respawns.get(combatant, 0.0)


## Where a bot should go, or Vector3.INF when the mode has no objective for it.
func objective_for(bot: Combatant) -> Vector3:
	if rounds != null:
		return rounds.objective_for(bot)
	if Game.mode != Game.Mode.CONQUEST:
		return Vector3.INF
	var best := Vector3.INF
	var best_cost := INF
	for i in Arena.CONQUEST_POINTS.size():
		if point_owner[i] == bot.team:
			continue
		# Stable per-bot bias spreads the team over several points.
		var bias := float((bot.get_index() * 7 + i * 13) % 5) * 7.0
		var cost := bot.global_position.distance_to(Arena.CONQUEST_POINTS[i]) + bias
		if cost < best_cost:
			best_cost = cost
			best = Arena.CONQUEST_POINTS[i]
	return best


## Where a bot on guard should expect the enemy.
func threat_to(bot: Combatant) -> Vector3:
	return Vector3(0, 0, 24.0 if bot.team == 0 else -24.0)


## Works on the bomb while `held`; returns what the hands are doing.
func use(who: Combatant, held: bool) -> ViewModel.Task:
	return rounds.use(who, held) if rounds != null else ViewModel.Task.NONE


func use_killstreak(user: Combatant) -> void:
	if user != player or pending_streaks.is_empty() or phase != Phase.LIVE:
		return
	var id: StringName = pending_streaks.pop_back()
	var spec := _streak_spec(id)
	if spec.is_empty():
		return
	match id:
		&"uav":
			uav_left = UAV_SECONDS
		&"counter_uav":
			counter_uav_left = CUAV_SECONDS
		&"advanced_uav":
			advanced_uav_left = AUAV_SECONDS
			uav_left = maxf(uav_left, AUAV_SECONDS)
		&"haste":
			user.haste_left = HASTE_SECONDS
		&"super_soldier":
			user.super_soldier_left = SUPER_SECONDS
		&"nuke":
			_tactical_nuke(user)
	award(user, spec[3], spec[5])
	event_logged.emit(tr("EVENT_USED_STREAK") % [user.display_name, tr(spec[4])])


func _streak_spec(id: StringName) -> Array:
	for row in KILLSTREAKS:
		if row[0] == id:
			return row
	return []


func streak_threshold(base_kills: int, who: Combatant) -> int:
	return int(StrikeCore.streak_threshold(base_kills, who.perk == Game.Perk.ACCELERATE))


func _tactical_nuke(user: Combatant) -> void:
	nuke_flash.emit()
	Sfx.play(&"bomb_explode", 0.72, 4.0)
	if player != null:
		player.shake(1.0)
	for other in combatants:
		if other.alive and user.is_enemy(other):
			var away := (other.global_position - user.global_position).normalized()
			effects.explosion(other.global_position, 7.0)
			other.take_damage(9999.0, user, Combatant.Zone.CHEST, &"nuke", user.global_position, 1.0,
					other.chest_position(), (away + Vector3.UP * 0.6).normalized() * 180.0)


# --- Weapons on the floor ---

## Leaves the best gun of somebody who died, or the one just replaced.
func drop_weapon(who: Combatant, from: Transform3D, state: WeaponState = null) -> void:
	if Game.mode == Game.Mode.GUN_GAME or not is_inside_tree():
		return
	if state == null:
		state = who.slots[Combatant.Slot.PRIMARY] if who.slots[Combatant.Slot.PRIMARY] != null else who.slots[Combatant.Slot.SECONDARY]
	if state == null or state.ammo + state.reserve == 0:
		return
	state.cancel_reload()
	state.cooldown = 0.0
	var query := PhysicsRayQueryParameters3D.create(from.origin, from.origin + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var drop := DroppedWeapon.create(state, from, hit.position.y if hit else from.origin.y - 1.0, -from.basis.z.normalized() * 0.5)
	effects.add_child(drop)
	if rounds == null:
		var tween := drop.create_tween()
		tween.tween_interval(DROP_SECONDS)
		tween.tween_callback(drop.queue_free)
	var all := get_tree().get_nodes_in_group("dropped")
	if all.size() > MAX_DROPS:
		all[0].queue_free()


func pick_up(who: Combatant) -> bool:
	if rounds != null and rounds.prompt_for(who) != "":
		return false
	var drop := DroppedWeapon.near(who)
	if drop == null or Game.mode == Game.Mode.GUN_GAME:
		return false
	var replaced := who.give(drop.state)
	drop.remove_from_group("dropped")
	drop.queue_free()
	if replaced != null:
		drop_weapon(who, Transform3D(who.global_basis, who.global_position + Vector3.UP * 0.9), replaced)
	who.select(drop.state.data.slot as Combatant.Slot)
	return true


## Removes everything lying or burning around between two rounds.
func clear_field() -> void:
	effects.clear_decals()
	for node in effects.get_children():
		if node is Grenade or node is SmokeCloud or node is FireArea or node is DroppedWeapon:
			node.remove_from_group("dropped")
			node.queue_free()


# --- Match flow ---

func _physics_process(delta: float) -> void:
	_clock += delta
	if rounds != null:
		rounds.tick(delta)
		return
	match phase:
		Phase.COUNTDOWN:
			countdown_left -= delta
			if countdown_left <= 0.0:
				phase = Phase.LIVE
				Sfx.play(&"round_start", 1.0, -6.0, &"UI")
		Phase.LIVE:
			time_left = maxf(time_left - delta, 0.0)
			uav_left = maxf(uav_left - delta, 0.0)
			advanced_uav_left = maxf(advanced_uav_left - delta, 0.0)
			counter_uav_left = maxf(counter_uav_left - delta, 0.0)
			enemy_jam_left = maxf(enemy_jam_left - delta, 0.0)
			_tick_respawns(delta)
			if Game.mode == Game.Mode.CONQUEST:
				_tick_conquest(delta)
			_check_end()


func _create_combatants() -> void:
	var side := Game.side if Game.side < 2 else randi() % 2
	player = PLAYER_SCENE.instantiate()
	player.display_name = Game.player_name if Game.player_name != "" else tr("YOU")
	player.perk = Game.perk if Game.mode != Game.Mode.BOMB else Game.Perk.NONE
	_register(player, side if Game.is_team_mode() else -1)
	player.set_agent(Game.agent(side as AgentData.Team))
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	for i in Game.bot_count:
		var bot: Bot = BOT_SCENE.instantiate()
		bot.display_name = names[i % names.size()]
		if Game.mode != Game.Mode.BOMB:
			bot.perk = (randi() % Game.PERK_KEYS.size()) as Game.Perk
		_register(bot, (side + i + 1) % 2 if Game.is_team_mode() else -1)
	dress_bots()
	if Game.is_team_mode():
		# Teammates walk through each other instead of blocking doorways.
		for one in combatants:
			for other in combatants:
				if one != other and one.team == other.team:
					one.add_collision_exception_with(other)


## Gives every bot a character of its side, as varied as possible.
func dress_bots() -> void:
	var next: Array[int] = [randi() % 4, randi() % 4]
	for combatant in combatants:
		if combatant is Bot:
			var team := combatant.team if combatant.team >= 0 else randi() % 2
			var choices := Game.agents_of(team as AgentData.Team)
			(combatant as Bot).set_agent(choices[next[team] % choices.size()])
			next[team] += 1


func _register(combatant: Combatant, team: int) -> void:
	combatant.team = team
	combatant.controller = self
	combatant.regenerates = Game.mode != Game.Mode.BOMB
	actors.add_child(combatant)
	combatant.died.connect(_on_died)
	combatants.append(combatant)


func knife_of(combatant: Combatant) -> WeaponData:
	if combatant == player:
		return Game.weapon(Game.knife)
	var knives := Game.weapons_in_slot(WeaponData.Slot.MELEE)
	return knives[combatant.get_index() % knives.size()]


func _spawn(combatant: Combatant) -> void:
	_equip(combatant)
	combatant.spawn_at(_pick_spawn(combatant))


func _equip(combatant: Combatant) -> void:
	combatant.strip(knife_of(combatant))
	if Game.mode == Game.Mode.GUN_GAME:
		var data := Game.weapon(Game.GUN_GAME_LADDER[mini(combatant.gun_level, Game.GUN_GAME_LADDER.size() - 1)])
		if not data.is_knife():
			combatant.give(WeaponState.new(data))
	else:
		var chosen := [Game.weapon(Game.primary), Game.weapon(Game.secondary)]
		if combatant != player:
			chosen = [_bot_weapon(combatant, WeaponData.Slot.PRIMARY), _bot_weapon(combatant, WeaponData.Slot.SECONDARY)]
		for data: WeaponData in chosen:
			var att := Game.attachments_for(data.slot) if combatant == player else AttachmentData.new()
			combatant.give(WeaponState.new(data, att))
		combatant.armour = 0.0 if Game.hardcore else 100.0
		combatant.helmet = not Game.hardcore
		for kind in Grenade.Kind.size():
			if combatant == player or randf() < 0.35:
				combatant.give_grenade(kind)
	combatant.select(combatant.best_slot(), false)


func _bot_weapon(bot: Combatant, slot: WeaponData.Slot) -> WeaponData:
	var choices := Game.weapons_in_slot(slot)
	if bot.team >= 0:
		choices = choices.filter(func(data: WeaponData) -> bool: return data.can_buy(bot.team))
	return choices.pick_random()


## Picks the spawn furthest from living enemies, and not on top of anyone.
func _pick_spawn(combatant: Combatant) -> Transform3D:
	var options: Array = []
	if combatant.team >= 0:
		options = arena.spawns[combatant.team]
	else:
		options = arena.spawns[0] + arena.spawns[1]
	var best: Transform3D = options[0]
	var best_score := -INF
	for option: Transform3D in options:
		var nearest := 40.0
		var penalty := randf() * 4.0
		for other in combatants:
			if not other.alive or other == combatant:
				continue
			var distance := other.global_position.distance_to(option.origin)
			if distance < 1.5:
				penalty += 100.0
			if combatant.is_enemy(other):
				nearest = minf(nearest, distance)
		if nearest - penalty > best_score:
			best_score = nearest - penalty
			best = option
	return best


func _tick_respawns(delta: float) -> void:
	for combatant: Combatant in _respawns.keys():
		_respawns[combatant] -= delta
		if _respawns[combatant] <= 0.0:
			_respawns.erase(combatant)
			_spawn(combatant)


func _on_died(victim: Combatant, killer: Combatant, headshot: bool, cause: StringName) -> void:
	victim.deaths += 1
	if rounds == null:
		_respawns[victim] = RESPAWN_DELAY
	if victim == player:
		pending_streaks.clear()
	for helper in victim.damage_log:
		if helper != killer and is_instance_valid(helper) and victim.damage_log[helper] >= 30.0:
			helper.assists += 1
			award(helper, "REWARD_ASSIST", ASSIST_POINTS)
	if killer != null and killer != victim:
		_credit_kill(killer, victim, headshot, cause)
	elif Game.mode == Game.Mode.GUN_GAME:
		victim.gun_level = maxi(victim.gun_level - 1, 0)
	kill_logged.emit(killer, victim, cause, headshot)
	if rounds != null:
		rounds.on_died(victim, killer, cause)
	elif is_live():
		_check_end()


func _credit_kill(killer: Combatant, victim: Combatant, headshot: bool, cause: StringName) -> void:
	killer.kills += 1
	killer.streak += 1
	victim.last_killer = killer
	award(killer, "REWARD_KILL", KILL_POINTS)
	if not _first_blood_done:
		_first_blood_done = true
		award(killer, "REWARD_FIRST_BLOOD", 50)
	if headshot:
		killer.headshots += 1
		award(killer, "REWARD_HEADSHOT", HEADSHOT_POINTS)
	if killer.last_killer == victim:
		killer.last_killer = null
		award(killer, "REWARD_PAYBACK", 50)
	if killer.global_position.distance_to(victim.global_position) >= 32.0:
		award(killer, "REWARD_LONGSHOT", 30)
	if Game.is_team_mode():
		for ally in combatants:
			if ally != killer and ally.alive and ally.team == killer.team \
					and ally.damage_log.has(victim) and ally.clock - ally.last_hurt_at < 3.0:
				award(killer, "REWARD_SAVIOR", 25)
				break
	var chain: Vector2 = _multikill.get(killer, Vector2(0, -100))
	chain = StrikeCore.multikill_chain(chain.x, chain.y, _clock, MULTIKILL_WINDOW) as Vector2
	_multikill[killer] = chain
	if chain.x >= 2:
		var tier := int(StrikeCore.multikill_tier(int(chain.x)))
		award(killer, ["REWARD_DOUBLE", "REWARD_TRIPLE", "REWARD_MULTI"][tier],
				int(StrikeCore.multikill_bonus(int(chain.x))))
	if Game.mode == Game.Mode.TEAM_DEATHMATCH:
		team_scores[killer.team] += 1
	if Game.mode == Game.Mode.GUN_GAME:
		_climb_ladder(killer, cause)
	if killer != player:
		# Enemy bots on a 5-kill streak can trigger Counter-UAV (NO SIGNAL radar jam!).
		if rounds == null and killer.streak == streak_threshold(5, killer) and player != null and player.is_enemy(killer):
			enemy_jam_left = 15.0
			event_logged.emit(tr("EVENT_USED_STREAK") % [killer.display_name, tr("STREAK_CUAV")])
		return
	player_killed.emit(victim, headshot)
	if Game.has_weapon(cause):
		Game.weapon_kills[cause] = Game.weapon_kills.get(cause, 0) + 1
	if rounds != null:
		return
	for spec in KILLSTREAKS:
		if killer.streak == streak_threshold(spec[1], killer):
			pending_streaks.append(spec[0])
			reward.emit(spec[2], 0)


func _climb_ladder(killer: Combatant, cause: StringName) -> void:
	# The last step needs the knife itself, not a lucky grenade.
	if killer.gun_level == Game.GUN_GAME_LADDER.size() - 1 and not (Game.has_weapon(cause) and Game.weapon(cause).is_knife()):
		return
	killer.gun_level += 1
	if killer.gun_level < Game.GUN_GAME_LADDER.size() and killer.alive:
		_equip(killer)


func award(combatant: Combatant, key: String, points: int) -> void:
	combatant.score += points
	if combatant == player:
		reward.emit(key, points)


func _airstrike(user: Combatant) -> void:
	var targets: Array[Vector3] = []
	for other in combatants:
		if other.alive and user.is_enemy(other):
			targets.append(other.global_position)
	targets.shuffle()
	for i in mini(targets.size(), 4):
		await get_tree().create_timer(0.8, false, true).timeout
		if not is_inside_tree() or phase != Phase.LIVE:
			return
		Grenade.explode(effects, targets[i] + Vector3.UP * 0.4, 9.0, 320.0, user, &"airstrike")


# --- Conquest ---

func _tick_conquest(delta: float) -> void:
	for i in capture.size():
		var presence := [0, 0]
		var occupants: Array[Combatant] = []
		for combatant in combatants:
			var offset := combatant.global_position - Arena.CONQUEST_POINTS[i]
			if combatant.alive and absf(offset.y) < 2.5 and Vector2(offset.x, offset.z).length() < CAPTURE_RADIUS:
				presence[combatant.team] += 1
				occupants.append(combatant)
		var push := signi(presence[0] - presence[1])
		capture[i] = clampf(capture[i] + push * CAPTURE_SPEED * delta, -1.0, 1.0)
		var owner_before := point_owner[i]
		if capture[i] >= 1.0:
			point_owner[i] = 0
		elif capture[i] <= -1.0:
			point_owner[i] = 1
		elif (point_owner[i] == 0 and capture[i] <= 0.0) or (point_owner[i] == 1 and capture[i] >= 0.0):
			point_owner[i] = -1
		if point_owner[i] != owner_before and point_owner[i] >= 0:
			for combatant in occupants:
				if combatant.team == point_owner[i]:
					award(combatant, "REWARD_CAPTURE", CAPTURE_POINTS)
		if point_owner[i] >= 0:
			team_scores[point_owner[i]] += delta
		var color := TEAM_COLORS[point_owner[i]] if point_owner[i] >= 0 else Color(0.8, 0.8, 0.8)
		_point_views[i].albedo_color = Color(color, 0.35)


func _create_point_markers() -> void:
	for point in Arena.CONQUEST_POINTS:
		var mesh := CylinderMesh.new()
		mesh.top_radius = CAPTURE_RADIUS
		mesh.bottom_radius = CAPTURE_RADIUS
		mesh.height = 0.04
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material = material
		_point_views.append(material)
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.position = point + Vector3.UP * 0.03
		add_child(view)


# --- Result ---

func _check_end() -> void:
	var limit := float(score_limit())
	var reached := false
	match Game.mode:
		Game.Mode.FREE_FOR_ALL:
			reached = standings()[0].kills >= limit
		Game.Mode.GUN_GAME:
			reached = standings()[0].gun_level >= limit
		_:
			reached = maxf(team_scores[0], team_scores[1]) >= limit
	if reached or time_left <= 0.0:
		finish()


func finish() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	var won := false
	var headline := ""
	if Game.is_team_mode():
		if int(team_scores[0]) == int(team_scores[1]):
			headline = tr("DRAW")
		else:
			var winner := 0 if team_scores[0] > team_scores[1] else 1
			won = winner == player.team
			headline = tr("TEAM_WINS") % tr(TEAM_KEYS[winner])
	else:
		var winner := standings()[0]
		won = winner == player
		headline = tr("YOU_WIN") if won else tr("PLAYER_WINS") % winner.display_name
	_record_career(won)
	Sfx.play(&"round_win" if won else &"round_lose", 1.0, -2.0, &"UI")
	finished.emit(won, headline)


## Adds this match to the career once, also when leaving early.
func _record_career(won: bool) -> void:
	if _recorded or player == null:
		return
	_recorded = true
	var complete := phase == Phase.OVER
	Game.xp += int(StrikeCore.career_xp_gain(player.score, won, complete))
	Game.total_kills += player.kills
	Game.total_deaths += player.deaths
	Game.total_headshots += player.headshots
	Game.matches_played += 1 if complete else 0
	Game.matches_won += 1 if won else 0
	Game.save_profile()
