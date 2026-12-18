class_name BombRounds
extends Node
## Rounds, money, the bomb and the bots' tactics of Bomb Defusal. The side that
## first wins Game.rounds_to_win rounds wins; sides change at half time.

signal round_started(number: int)
signal round_ended(winner: int, reason: String, best: Combatant)
signal bomb_changed

const START_MONEY := 800
const MAX_MONEY := 16000
const FREEZE := 10.0
const ROUND := 105.0
const BUY_SECONDS := 20.0
const BREAK := 6.0
const PLANT_TIME := 3.2
const DEFUSE_TIME := 10.0
const KIT_TIME := 5.0
const DEFUSE_REACH := 1.7
const BUY_RADIUS := 9.0
const BLAST_RADIUS := 19.0
const VEST_PRICE := 650
const HELMET_PRICE := 350
const KIT_PRICE := 400
const WIN_MONEY := 3250
const OBJECTIVE_MONEY := 3500
const LOSS_MONEY := 1400
const LOSS_STEP := 500
const PLANT_MONEY := 800
const HERO_MONEY := 300

var controller: MatchController
var bomb: Bomb
var number := 0
var time_in_round := 0.0
## Site the attackers chose for this round.
var target_site := 0

var _losses: Array[int] = [0, 0]
var _break_left := 0.0
var _planted := false
var _progress: Dictionary[Combatant, float] = {}
var _round_kills: Dictionary[Combatant, int] = {}
var _hero: Combatant
var _posts: Dictionary[Combatant, Vector4] = {}  # xyz = spot, w = leave at
var _contact := Vector3.INF
var _contact_until := 0.0
var _clock := 0.0
var _warned := 11


func _ready() -> void:
	bomb = Bomb.new()
	controller.effects.add_child(bomb)


func half_length() -> int:
	return Game.rounds_to_win - 1


# --- Rounds ---

func start_round() -> void:
	number += 1
	var new_half := number == 1 or number == half_length() + 1
	if number == half_length() + 1:
		_change_sides()
	controller.clear_field()
	_progress.clear()
	_round_kills.clear()
	_posts.clear()
	_hero = null
	_planted = false
	_contact = Vector3.INF
	_warned = 11
	time_in_round = 0.0
	target_site = randi() % Arena.BOMB_SITES.size()
	var seats: Array[int] = [0, 0]
	var order := controller.combatants.duplicate()
	order.shuffle()
	for who: Combatant in order:
		if new_half:
			who.money = START_MONEY
		if new_half or not who.alive:
			who.strip(controller.knife_of(who))
			var pistol := Game.weapon(Game.START_PISTOLS[who.team])
			var att := Game.attachments_for(pistol.slot) if who == controller.player else AttachmentData.new()
			who.give(WeaponState.new(pistol, att))
		else:
			for state in who.slots:
				if state != null:
					var ammo := state.ammo
					state.refill()
					state.ammo = maxi(ammo, 1)
		who.spawn_at(controller.arena.bomb_spawns[who.team][seats[who.team] % controller.arena.bomb_spawns[who.team].size()])
		seats[who.team] += 1
		who.select(who.best_slot(), false)
	for who: Combatant in order:
		if who is Bot:
			(who as Bot).rig.carry_bomb(false)
	var attackers := order.filter(func(who: Combatant) -> bool: return who.team == 1)
	if not attackers.is_empty():
		_hand_bomb(attackers[0])
	# Shops are closed in every other phase, so this has to come first.
	controller.phase = MatchController.Phase.COUNTDOWN
	controller.countdown_left = FREEZE
	controller.time_left = ROUND
	for who: Combatant in order:
		if who is Bot:
			auto_buy(who)
	round_started.emit(number)


func _change_sides() -> void:
	controller.team_scores.reverse()
	_losses = [0, 0]
	for who in controller.combatants:
		who.team = 1 - who.team
	controller.dress_bots()
	controller.player.set_agent(Game.agent(controller.player.team as AgentData.Team))


func tick(delta: float) -> void:
	_clock += delta
	match controller.phase:
		MatchController.Phase.COUNTDOWN:
			controller.countdown_left -= delta
			if controller.countdown_left <= 0.0:
				controller.phase = MatchController.Phase.LIVE
				Sfx.play(&"round_start", 1.0, -6.0, &"UI")
		MatchController.Phase.LIVE:
			time_in_round += delta
			_tick_live(delta)
		MatchController.Phase.BREAK:
			_break_left -= delta
			if _break_left <= 0.0:
				if maxf(controller.team_scores[0], controller.team_scores[1]) >= Game.rounds_to_win:
					controller.finish()
				else:
					start_round()


func _tick_live(delta: float) -> void:
	if bomb.state == Bomb.State.DROPPED:
		for who in controller.combatants:
			if who.alive and who.team == 1 and who.global_position.distance_to(bomb.global_position) < Bomb.PICKUP_RADIUS:
				_hand_bomb(who)
				break
	if _planted:
		bomb.left -= delta
		controller.time_left = maxf(bomb.left, 0.0)
		if bomb.left <= 0.0:
			_blow_up()
		return
	controller.time_left = maxf(controller.time_left - delta, 0.0)
	if ceili(controller.time_left) < _warned and controller.time_left > 0.0:
		_warned = ceili(controller.time_left)
		Sfx.ui(&"tick", -6.0)
	if controller.time_left <= 0.0:
		_end_round(0, "ROUND_TIME")


func on_died(victim: Combatant, killer: Combatant, cause: StringName) -> void:
	if killer != null and killer != victim:
		_round_kills[killer] = _round_kills.get(killer, 0) + 1
		pay(killer, Game.weapon(cause).kill_reward if Game.has_weapon(cause) else HERO_MONEY)
	if bomb.carrier == victim:
		_drop_bomb(victim)
	if controller.phase != MatchController.Phase.LIVE:
		return
	if controller.living(0) == 0:
		_end_round(1, "ROUND_KILLS")
	elif controller.living(1) == 0 and not _planted:
		_end_round(0, "ROUND_KILLS")


func _end_round(winner: int, reason: String) -> void:
	if controller.phase != MatchController.Phase.LIVE:
		return
	controller.phase = MatchController.Phase.BREAK
	_break_left = BREAK
	_progress.clear()
	controller.team_scores[winner] += 1
	_losses[winner] = 0
	_losses[1 - winner] += 1
	var prize := int(StrikeCore.round_prize(reason))
	var comfort := int(StrikeCore.loss_comfort(_losses[1 - winner]))
	for who in controller.combatants:
		pay(who, prize if who.team == winner else comfort)
		if who.team == 1 and winner == 0 and _planted:
			pay(who, PLANT_MONEY)
	var best := _hero
	if best == null or best.team != winner:
		best = null
		for who in _round_kills:
			if who.team == winner and (best == null or _round_kills[who] > _round_kills[best]):
				best = who
	var won := winner == controller.player.team
	Sfx.play(&"round_win" if won else &"round_lose", 1.0, -4.0, &"UI")
	round_ended.emit(winner, reason, best)


# --- The bomb ---

func _hand_bomb(who: Combatant) -> void:
	bomb.carry(who)
	if who is Bot:
		(who as Bot).rig.carry_bomb(true)
	else:
		Sfx.play(&"pin", 0.8, -8.0)
	bomb_changed.emit()


func _drop_bomb(who: Combatant) -> void:
	var from := who.global_position + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1)
	var hit := controller.get_world_3d().direct_space_state.intersect_ray(query)
	bomb.drop(hit.position if hit else who.global_position)
	bomb_changed.emit()


## Index of the bomb site somebody stands on, or -1.
func site_at(at: Vector3) -> int:
	for index in Arena.BOMB_SITES.size():
		var offset := at - Arena.BOMB_SITES[index]
		if absf(offset.y) < 1.5 and Vector2(offset.x, offset.z).length() < Arena.SITE_RADIUS:
			return index
	return -1


func can_plant(who: Combatant) -> bool:
	return who.alive and bomb.state == Bomb.State.CARRIED and bomb.carrier == who \
			and controller.phase == MatchController.Phase.LIVE and who.is_on_floor() and site_at(who.global_position) >= 0


func can_defuse(who: Combatant) -> bool:
	return who.alive and who.team == 0 and bomb.state == Bomb.State.PLANTED and controller.phase == MatchController.Phase.LIVE \
			and who.global_position.distance_to(bomb.global_position) < DEFUSE_REACH


func use(who: Combatant, held: bool) -> ViewModel.Task:
	var planting := held and can_plant(who)
	var defusing := held and not planting and can_defuse(who)
	if not planting and not defusing:
		_progress.erase(who)
		return ViewModel.Task.NONE
	if not _progress.has(who):
		Sfx.play_at(&"bomb_keys" if planting else &"defuse", who.global_position, 1.0, -4.0)
	_progress[who] = _progress.get(who, 0.0) + get_physics_process_delta_time()
	if _progress[who] >= use_time(who):
		_progress.erase(who)
		if planting:
			_plant(who)
		else:
			_defuse(who)
		return ViewModel.Task.NONE
	return ViewModel.Task.PLANT if planting else ViewModel.Task.DEFUSE


func use_time(who: Combatant) -> float:
	if who.team == 1:
		return PLANT_TIME
	return KIT_TIME if who.has_kit else DEFUSE_TIME


## 0 to 1 while planting or defusing.
func progress_of(who: Combatant) -> float:
	return _progress.get(who, 0.0) / use_time(who)


func _plant(who: Combatant) -> void:
	_planted = true
	_hero = who
	bomb.plant(who.global_position - who.global_basis.z * 0.45, site_at(who.global_position), who.global_rotation.y)
	if who is Bot:
		(who as Bot).rig.carry_bomb(false)
	else:
		Game.bombs_planted += 1
	_posts.clear()
	pay(who, HERO_MONEY)
	controller.award(who, "REWARD_PLANT", MatchController.CAPTURE_POINTS)
	Sfx.play_at(&"bomb_planted", bomb.global_position, 1.0, 2.0)
	bomb_changed.emit()


func _defuse(who: Combatant) -> void:
	_hero = who
	bomb.defuse()
	if who == controller.player:
		Game.bombs_defused += 1
	pay(who, HERO_MONEY)
	controller.award(who, "REWARD_DEFUSE", MatchController.CAPTURE_POINTS)
	Sfx.play_at(&"bomb_defused", bomb.global_position, 1.0, 2.0)
	bomb_changed.emit()
	_end_round(0, "ROUND_DEFUSED")


func _blow_up() -> void:
	var at := bomb.global_position + Vector3.UP * 0.3
	bomb.explode()
	_end_round(1, "ROUND_EXPLODED")
	Sfx.play(&"bomb_explode", 1.0, 0.0)
	controller.effects.explosion(at, 14.0)
	controller.player.shake(1.0)
	for who in controller.combatants:
		var distance := who.global_position.distance_to(at)
		if who.alive and distance < BLAST_RADIUS:
			who.take_damage(float(StrikeCore.blast_damage(distance, BLAST_RADIUS, 450.0)), null, Combatant.Zone.CHEST, &"bomb", at)
	bomb_changed.emit()


## Translation key of what the use key would do here, or "".
func prompt_for(who: Combatant) -> String:
	if can_plant(who):
		return "PROMPT_PLANT"
	return "PROMPT_DEFUSE" if can_defuse(who) else ""


# --- Money and shopping ---

func pay(who: Combatant, amount: int) -> void:
	who.money = int(StrikeCore.clamp_money(who.money + amount))


func buy_time_left() -> float:
	return BUY_SECONDS - time_in_round


func can_buy(who: Combatant) -> bool:
	var home: Transform3D = controller.arena.bomb_spawns[who.team][0]
	return who.alive and (controller.phase == MatchController.Phase.COUNTDOWN
			or (controller.phase == MatchController.Phase.LIVE and buy_time_left() > 0.0)) \
			and who.global_position.distance_to(home.origin) < BUY_RADIUS


## What an item costs this person now; -1 when they have it or may not buy it.
func price_for(who: Combatant, item: StringName) -> int:
	match item:
		&"vest":
			return VEST_PRICE if who.armour < 100.0 else -1
		&"helmet":
			return int(StrikeCore.helmet_price(who.helmet, who.armour, VEST_PRICE, HELMET_PRICE))
		&"kit":
			return KIT_PRICE if who.team == 0 and not who.has_kit else -1
	var kind := Grenade.IDS.find(item)
	if kind >= 0:
		return Grenade.PRICES[kind] if who.grenades[kind] < Grenade.LIMITS[kind] else -1
	var data := Game.weapon(item)
	var owned := who.slots[data.slot]
	return data.price if data.can_buy(who.team) and (owned == null or owned.data != data) else -1


func buy(who: Combatant, item: StringName) -> bool:
	var price := price_for(who, item)
	if price < 0 or price > who.money or not can_buy(who):
		return false
	who.money -= price
	match item:
		&"vest":
			who.armour = 100.0
		&"helmet":
			who.armour = 100.0
			who.helmet = true
		&"kit":
			who.has_kit = true
		_:
			var kind := Grenade.IDS.find(item)
			if kind >= 0:
				who.give_grenade(kind)
			else:
				var data := Game.weapon(item)
				var att := Game.attachments_for(data.slot) if who == controller.player else AttachmentData.new()
				var replaced := who.give(WeaponState.new(data, att))
				if replaced != null and replaced.data.price > 200:
					controller.drop_weapon(who, Transform3D(who.global_basis, who.global_position + Vector3.UP), replaced)
				who.select(data.slot as Combatant.Slot)
	return true


## A sensible purchase for the money at hand; used by bots and one button.
func auto_buy(who: Combatant) -> void:
	var rich := who.money >= 3900
	var first := number == 1 or number == half_length() + 1
	var primary: WeaponData = who.slots[Combatant.Slot.PRIMARY].data if who.slots[Combatant.Slot.PRIMARY] != null else null
	if primary == null and not first:
		var kinds := [WeaponData.Kind.RIFLE, WeaponData.Kind.SNIPER] if rich else [WeaponData.Kind.SMG, WeaponData.Kind.SHOTGUN, WeaponData.Kind.RIFLE]
		var spend := who.money - (1000 if rich else 650)
		var choices := Game.weapons_in_slot(WeaponData.Slot.PRIMARY).filter(func(data: WeaponData) -> bool:
			return data.kind in kinds and data.can_buy(who.team) and data.price <= spend)
		# Snipers are for a few; otherwise the better of two random picks.
		choices = choices.filter(func(data: WeaponData) -> bool: return data.kind != WeaponData.Kind.SNIPER or randf() < 0.3)
		if not choices.is_empty() and (rich or who.money >= 2000):
			var one: WeaponData = choices.pick_random()
			var two: WeaponData = choices.pick_random()
			buy(who, one.id if one.price > two.price else two.id)
		elif who.money >= 700 and who.money < 2000 and randf() < 0.4:
			buy(who, [&"deagle", &"tec9" if who.team == 1 else &"fn57"].pick_random())
	if who.money >= VEST_PRICE and (first or who.money > 1000 or primary != null):
		if not buy(who, &"helmet"):
			buy(who, &"vest")
	if who.team == 0 and who.money >= KIT_PRICE + 200:
		buy(who, &"kit")
	for kind: int in [Grenade.Kind.FLASH, Grenade.Kind.FRAG, Grenade.Kind.SMOKE, Grenade.Kind.FIRE]:
		if who.money > 900 and randf() < 0.6:
			buy(who, Grenade.IDS[kind])


# --- Bot tactics ---

func report_contact(_who: Combatant, at: Vector3) -> void:
	_contact = at
	_contact_until = _clock + 12.0


func should_use(bot: Combatant) -> bool:
	if can_plant(bot):
		return true
	if not can_defuse(bot):
		return false
	for other in _progress:
		if other != bot and other.team == 0:
			return false
	return true


func objective_for(bot: Combatant) -> Vector3:
	var sites := Arena.BOMB_SITES
	if controller.phase == MatchController.Phase.BREAK:
		return Vector3.INF
	if bomb.state == Bomb.State.PLANTED:
		return bomb.global_position if bot.team == 0 else _post(bot, bomb.global_position, 2.5, 6.5)
	if bot.team == 1:
		if bomb.carrier == bot:
			return sites[target_site]
		if bomb.state == Bomb.State.DROPPED and _closest_to_bomb() == bot:
			return bomb.global_position
		return _post(bot, sites[target_site], 1.5, 6.0)
	var site: int = bot.get_index() % sites.size()
	if _clock < _contact_until and _contact != Vector3.INF:
		# Help where the shooting is, but do not leave the other site empty.
		var hot := 0 if _contact.distance_to(sites[0]) < _contact.distance_to(sites[1]) else 1
		if (bot.get_index() / 2) % 3 != 0:
			site = hot
	return _post(bot, sites[site], 1.5, 7.0)


func _closest_to_bomb() -> Combatant:
	var best: Combatant = null
	for who in controller.combatants:
		if who is Bot and who.alive and who.team == 1 and (best == null
				or who.global_position.distance_to(bomb.global_position) < best.global_position.distance_to(bomb.global_position)):
			best = who
	return best


## A spot near `centre` that the bot keeps for a while.
func _post(bot: Combatant, centre: Vector3, low: float, high: float) -> Vector3:
	var post: Vector4 = _posts.get(bot, Vector4(INF, 0, 0, 0))
	var spot := Vector3(post.x, post.y, post.z)
	if _clock < post.w and spot.distance_to(centre) <= high + 2.0:
		return spot
	var angle := randf() * TAU
	var wish := centre + Vector3(cos(angle), 0, sin(angle)) * randf_range(low, high)
	var map := (bot as Bot).navigator.get_navigation_map()
	spot = NavigationServer3D.map_get_closest_point(map, wish)
	if absf(spot.y - centre.y) > 1.0:
		spot = centre
	_posts[bot] = Vector4(spot.x, spot.y, spot.z, _clock + randf_range(9.0, 20.0))
	return spot
