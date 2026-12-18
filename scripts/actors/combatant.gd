class_name Combatant
extends CharacterBody3D
## Shared by player and bots: health and armour, inventory, hitscan fire, knife,
## grenades, directional hit impulse tracking, and active bleeding on hit.

signal died(victim: Combatant, killer: Combatant, headshot: bool, cause: StringName)
signal was_hit(amount: float, from_position: Vector3)
signal landed_hit(headshot: bool, killed: bool, amount: float)
signal weapon_changed
signal shot_fired(data: WeaponData)
signal reload_started(seconds: float, empty: bool)

enum Slot { PRIMARY, SECONDARY, KNIFE }
enum Zone { NONE, HEAD, CHEST, STOMACH, LEGS, BURN }

const MAX_HEALTH := 100.0
const HARDCORE_HEALTH := 60.0
const REGEN_DELAY := 5.0
const REGEN_RATE := 30.0
const GRAVITY := 20.0
const JUMP_VELOCITY := 7.0
const RUN_SPEED := 6.35
const WALK_FACTOR := 0.52
const CROUCH_FACTOR := 0.42
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.2
const MELEE_RANGE := 2.2
const MELEE_COOLDOWN := 0.8
const MELEE_DAMAGE := 65.0
const SLASH_TIME := 0.5
const STAB_TIME := 1.0
const STAB_DAMAGE := 70.0
const BACKSTAB := 2.8
const GRENADE_COOLDOWN := 0.8
const SPAWN_PROTECTION := 1.5
const WORLD_MASK := 1
const SHOT_MASK := 1 | 2
const ZONE_FACTOR: Dictionary[Zone, float] = {Zone.CHEST: 1.0, Zone.STOMACH: 1.25, Zone.LEGS: 0.75}

var display_name := "Soldier"
var team := -1
var agent: AgentData
var perk: Game.Perk = Game.Perk.NONE
var controller: MatchController

var health := MAX_HEALTH
var armour := 0.0
var helmet := false
var regenerates := true
var alive := false
var crouching := false
var slots: Array[WeaponState] = [null, null, null]
var slot := Slot.KNIFE
var last_slot := Slot.KNIFE
var grenades: Array[int] = [0, 0, 0, 0]
var grenade_kind := 0
var has_kit := false
var money := 0

var kills := 0
var deaths := 0
var assists := 0
var headshots := 0
var score := 0
var streak := 0
var gun_level := 0
var damage_done := 0.0

var clock := 0.0
var last_shot_at := -100.0
var last_hurt_at := -100.0
var protected_until := 0.0
var blind_until := 0.0
var blind_seconds := 0.0
var damage_log: Dictionary[Combatant, float] = {}

## Impact telemetry for dynamic physics ragdoll and bleeding effects.
var last_hit_pos := Vector3.INF
var last_hit_impulse := Vector3.ZERO
var last_hit_zone: Zone = Zone.CHEST
var last_velocity := Vector3.ZERO
## Active killstreak buffs on this combatant (Haste, Super Soldier).
var haste_left := 0.0
var super_soldier_left := 0.0
## Tracks who last killed this combatant, for Payback bonus.
var last_killer: Combatant

var _melee_ready_at := 0.0
var _grenade_ready_at := 0.0
var _slowed := 0.0
var _walked := 0.0
var _bleed_left := 0.0
var _bleed_tick := 0.0
var _bleed_offset := Vector3(0, 1.15, 0)

@onready var collider: CollisionShape3D = $Collider


func _ready() -> void:
	add_to_group("combatants")
	collision_layer = 2
	collision_mask = 1 | 2 | 8
	floor_snap_length = 0.25
	collider.shape = collider.shape.duplicate()
	set_crouching(false)


func max_health() -> float:
	return HARDCORE_HEALTH if Game.hardcore else MAX_HEALTH


func spawn_at(point: Transform3D) -> void:
	global_transform = point
	velocity = Vector3.ZERO
	last_velocity = Vector3.ZERO
	health = max_health()
	alive = true
	streak = 0
	haste_left = 0.0
	super_soldier_left = 0.0
	damage_log.clear()
	last_hurt_at = -100.0
	blind_until = 0.0
	_slowed = 0.0
	_bleed_left = 0.0
	_bleed_tick = 0.0
	last_hit_pos = Vector3.INF
	last_hit_impulse = Vector3.ZERO
	last_hit_zone = Zone.CHEST
	protected_until = clock + (SPAWN_PROTECTION if regenerates else 0.0)
	collider.set_deferred("disabled", false)
	visible = true
	set_crouching(false)


# --- Inventory ---

func strip(knife: WeaponData) -> void:
	slots = [null, null, WeaponState.new(knife)]
	grenades.fill(0)
	armour = 0.0
	helmet = false
	has_kit = false
	slot = Slot.KNIFE
	last_slot = Slot.KNIFE


func give(state: WeaponState) -> WeaponState:
	var replaced := slots[state.data.slot]
	slots[state.data.slot] = state
	if perk == Game.Perk.EXTENDED_MAG:
		state.apply_extended_mag()
	if perk == Game.Perk.SCAVENGER:
		state.reserve = maxi(state.reserve, state.data.reserve * 2)
	if slot == state.data.slot:
		weapon_changed.emit()
	return replaced


func give_grenade(kind: int) -> bool:
	if grenades[kind] >= Grenade.LIMITS[kind]:
		return false
	grenades[kind] += 1
	if grenades[grenade_kind] == 0:
		grenade_kind = kind
	return true


func weapon() -> WeaponState:
	return slots[slot]


func best_slot() -> Slot:
	for index in Slot.size():
		if slots[index] != null:
			return index as Slot
	return Slot.KNIFE


func select(index: Slot, remember := true) -> void:
	if slots[index] == null:
		return
	if weapon() != null:
		weapon().cancel_reload()
	if remember and index != slot:
		last_slot = slot
	slot = index
	weapon().cooldown = 0.35
	weapon_changed.emit()


func switch_weapon(step := 1) -> void:
	if not alive:
		return
	for offset in range(1, Slot.size()):
		var index := posmod(slot + step * offset, Slot.size())
		if slots[index] != null:
			select(index as Slot)
			return


func next_grenade() -> void:
	for offset in range(1, grenades.size()):
		var kind := (grenade_kind + offset) % grenades.size()
		if grenades[kind] > 0:
			grenade_kind = kind
			return


func reload() -> void:
	if not alive or weapon() == null or weapon().data.is_knife():
		return
	var speed := (1.35 if perk == Game.Perk.QUICK_HANDS else 1.0) * (1.35 if haste_left > 0.0 else 1.0)
	var empty := weapon().ammo == 0
	if weapon().start_reload(speed):
		Sfx.play_at(weapon().data.reload_sound, eye_position(), 1.0, -5.0)
		reload_started.emit(weapon().reload_left, empty)


# --- Body ---

func top_speed() -> float:
	var factor := weapon().data.move_multiplier if weapon() else 1.0
	if perk == Game.Perk.LIGHT_FOOT:
		factor *= 1.1
	if haste_left > 0.0:
		factor *= 1.18
	return RUN_SPEED * factor


func move_factor() -> float:
	var factor := weapon().data.move_multiplier if weapon() else 1.0
	if perk == Game.Perk.LIGHT_FOOT:
		factor *= 1.1
	if haste_left > 0.0:
		factor *= 1.18
	return factor


func is_enemy(other: Combatant) -> bool:
	return other != self and (team == -1 or other.team != team)


func is_blind() -> bool:
	return clock < blind_until


func body_height() -> float:
	return CROUCH_HEIGHT if crouching else STAND_HEIGHT


func eye_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() - 0.15)


func chest_position() -> Vector3:
	return global_position + Vector3.UP * (body_height() * 0.7)


func head_position() -> Vector3:
	return eye_position()


func look_direction() -> Vector3:
	return -global_basis.z


func muzzle_position() -> Vector3:
	return eye_position()


func set_crouching(value: bool) -> void:
	if not value and crouching and not _has_headroom():
		return
	crouching = value
	var capsule := collider.shape as CapsuleShape3D
	capsule.height = body_height()
	collider.position.y = body_height() * 0.5


func hit_zone(from: Vector3, to: Vector3) -> Zone:
	var head := head_position()
	if _line_passes(from, to, head + Vector3.UP * 0.03, head - Vector3.UP * 0.03, 0.14):
		return Zone.HEAD
	var base := global_position
	var hip := base + Vector3.UP * body_height() * 0.52
	var neck := Vector3(lerpf(base.x, head.x, 0.8), head.y - 0.26, lerpf(base.z, head.z, 0.8))
	if _line_passes(from, to, hip.lerp(neck, 0.35), neck, 0.24):
		return Zone.CHEST
	if _line_passes(from, to, hip, hip.lerp(neck, 0.3), 0.21):
		return Zone.STOMACH
	if _line_passes(from, to, base + Vector3.UP * 0.1, hip, 0.22):
		return Zone.LEGS
	return Zone.NONE


func _line_passes(from: Vector3, to: Vector3, low: Vector3, high: Vector3, radius: float) -> bool:
	var points := Geometry3D.get_closest_points_between_segments(from, to, low, high)
	return points[0].distance_to(points[1]) < radius


func tick(delta: float, trigger_held: bool) -> void:
	clock += delta
	_slowed = maxf(_slowed - delta * 2.2, 0.0)
	haste_left = maxf(haste_left - delta, 0.0)
	super_soldier_left = maxf(super_soldier_left - delta, 0.0)
	if not alive:
		return
	last_velocity = velocity
	if weapon() and weapon().tick(delta, trigger_held):
		weapon_changed.emit()
	var regen_delay := 2.5 if perk == Game.Perk.RAPID_HEAL else REGEN_DELAY
	var regen_rate := 50.0 if perk == Game.Perk.RAPID_HEAL else REGEN_RATE
	if regenerates and not Game.hardcore and health < max_health() and clock - last_hurt_at > regen_delay:
		health = minf(health + regen_rate * delta, max_health())
	# Active bleeding droplets and floor blood trail while injured.
	if _bleed_left > 0.0:
		_bleed_left = maxf(_bleed_left - delta, 0.0)
		_bleed_tick -= delta
		if _bleed_tick <= 0.0 and controller != null and controller.effects != null:
			var speed := Vector2(velocity.x, velocity.z).length()
			var urgency := clampf(1.0 - health / MAX_HEALTH, 0.2, 1.0)
			_bleed_tick = float(StrikeCore.bleed_interval(urgency, speed > 2.0))
			var wound := global_position + _bleed_offset * (body_height() / STAND_HEIGHT)
			controller.effects.blood_drip(wound, not (self is Player))
	if global_position.y < -10.0:
		take_damage(1000.0, null, Zone.BURN, &"fall", global_position)


func footsteps(travelled: float, volume_db: float) -> void:
	if not is_on_floor():
		return
	var pace := Vector2(velocity.x, velocity.z).length()
	if crouching or pace < RUN_SPEED * WALK_FACTOR * 1.12:
		_walked = minf(_walked, 1.2)
		return
	_walked += travelled
	if _walked > 2.15:
		_walked = 0.0
		play_step(volume_db)


func play_step(volume_db: float, pitch := 1.0) -> void:
	var ground := _raycast(global_position + Vector3.UP * 0.2, global_position + Vector3.DOWN * 0.4, WORLD_MASK)
	var surface: Effects.Surface = ground.collider.get_meta("surface", Effects.Surface.CONCRETE) if ground else Effects.Surface.CONCRETE
	var sound: StringName = [&"step", &"step_metal", &"step_wood"][surface]
	if self is Player:
		Sfx.play(sound, pitch * randf_range(0.92, 1.08), volume_db)
	else:
		Sfx.play_at(sound, global_position, pitch, volume_db)


# --- Attacks ---

func try_fire(origin: Vector3, direction: Vector3, aiming: bool) -> bool:
	var state := weapon()
	if not alive or state == null or state.data.is_knife():
		return false
	if state.ammo <= 0:
		reload()
		return false
	if not state.can_fire():
		return false
	var spread := current_spread(aiming)
	state.consume_shot()
	protected_until = 0.0
	var quiet := state.is_silenced()
	if not quiet:
		last_shot_at = clock
	var data := state.data
	Sfx.shot(data, origin, self is Player, quiet)
	for i in data.pellets:
		_fire_ray(origin, _scatter(direction, spread), data, i < 3)
	shot_fired.emit(data)
	return true


## Preserves 0.1.0 arcade spread mechanics with modular attachment multipliers.
func current_spread(aiming: bool) -> float:
	var state := weapon()
	var data := state.data
	var speed := Vector2(velocity.x, velocity.z).length()
	return float(StrikeCore.compute_spread(data.hip_spread, data.aim_spread, aiming,
			state.attachments.spread_factor(aiming), speed, is_on_floor(), crouching))


func try_swing(origin: Vector3, direction: Vector3, heavy: bool) -> bool:
	var state := weapon()
	if not alive or state == null or not state.data.is_knife() or state.cooldown > 0.0:
		return false
	state.cooldown = STAB_TIME if heavy else SLASH_TIME
	_strike(origin, direction, STAB_DAMAGE if heavy else state.data.damage, heavy)
	return true


func try_melee(origin: Vector3, direction: Vector3) -> bool:
	if not alive or clock < _melee_ready_at:
		return false
	_melee_ready_at = clock + MELEE_COOLDOWN
	_strike(origin, direction, MELEE_DAMAGE, true)
	return true


func _strike(origin: Vector3, direction: Vector3, amount: float, heavy: bool) -> void:
	protected_until = 0.0
	last_shot_at = clock
	Sfx.play_at(&"knife_swing", origin, 0.9 if heavy else 1.0, -6.0)
	var hit := _raycast(origin, origin + direction * MELEE_RANGE)
	if hit and hit.collider is Combatant:
		var target := hit.collider as Combatant
		if target.look_direction().dot((target.global_position - global_position).normalized()) > 0.45:
			amount *= BACKSTAB
		Sfx.play_at(&"knife_stab" if heavy else &"knife_hit", hit.position, 1.0, -2.0)
		controller.effects.blood(hit.position, -direction, 1.45 if heavy else 1.15, heavy)
		target.take_damage(amount, self, Zone.CHEST, slots[Slot.KNIFE].data.id, global_position, 0.85,
				hit.position, direction * (48.0 if heavy else 26.0))
	elif hit:
		Sfx.play_at(&"knife_wall", hit.position, 1.0, -6.0)
		controller.effects.impact(hit.position, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE), false)


func can_throw() -> bool:
	return alive and grenades[grenade_kind] > 0 and clock >= _grenade_ready_at


func try_grenade(origin: Vector3, direction: Vector3, lob := false) -> bool:
	if not can_throw():
		return false
	_grenade_ready_at = clock + GRENADE_COOLDOWN
	protected_until = 0.0
	Sfx.play_at(&"throw", origin, 1.0, -8.0)
	var grenade := Grenade.new()
	grenade.kind = grenade_kind as Grenade.Kind
	grenade.thrower = self
	var start := origin + direction * 0.6
	var blocked := _raycast(origin, start, WORLD_MASK)
	grenade.position = origin if blocked else start
	grenade.linear_velocity = Grenade.launch(direction, velocity, lob)
	controller.effects.add_child(grenade)
	grenades[grenade_kind] -= 1
	if grenades[grenade_kind] == 0:
		next_grenade()
	return true


# --- Damage ---

func take_damage(amount: float, attacker: Combatant, zone: Zone, cause: StringName, from: Vector3,
		armour_ratio := 0.6, hit_pos := Vector3.INF, impulse := Vector3.ZERO) -> void:
	if not alive or clock < protected_until or not controller.can_hurt():
		return
	if attacker != null and attacker != self and not attacker.is_enemy(self):
		return
	var resolved: Dictionary = StrikeCore.resolve_damage(
			amount, armour, helmet, zone, armour_ratio, health, perk == Game.Perk.KEVLAR)
	amount = float(resolved.amount)
	armour = float(resolved.armour)
	var covered := bool(resolved.covered)
	var dealt := float(resolved.dealt)
	health -= dealt
	last_hurt_at = clock
	last_hit_zone = zone
	last_hit_pos = hit_pos if hit_pos != Vector3.INF else chest_position()
	if impulse.length_squared() > 0.01:
		last_hit_impulse = impulse
	else:
		var push_dir := (last_hit_pos - from).normalized() if last_hit_pos.distance_to(from) > 0.05 else -global_basis.z
		last_hit_impulse = push_dir * clampf(amount * 0.7, 16.0, 85.0)
	if zone != Zone.BURN:
		_slowed = 1.0
		# Start / extend bleeding on bullet or knife wounds.
		var bleed_add := float(StrikeCore.bleed_amount(dealt, zone == Zone.HEAD))
		_bleed_left = maxf(_bleed_left, bleed_add)
		_bleed_tick = minf(_bleed_tick, 0.15)
		_bleed_offset = (last_hit_pos - global_position).clamp(Vector3(-0.25, 0.25, -0.25), Vector3(0.25, 1.65, 0.25))
	if attacker != null and attacker != self:
		damage_log[attacker] = damage_log.get(attacker, 0.0) + dealt
		attacker.damage_done += dealt
	if zone == Zone.HEAD and helmet:
		Sfx.play_at(&"hit_helmet", from.lerp(global_position, 0.8), 1.0, -3.5)
	elif covered:
		Sfx.play_at(&"hit_armour", global_position + Vector3.UP, 1.0, -4.5)
	was_hit.emit(amount, from)
	var killed := health <= 0.0
	if attacker != null and attacker != self:
		attacker.landed_hit.emit(zone == Zone.HEAD, killed, dealt)
	if killed:
		_die(attacker, zone == Zone.HEAD, cause)


func blind(seconds: float, _by: Combatant) -> void:
	if seconds < 0.25 or not controller.is_live():
		return
	blind_until = maxf(blind_until, clock + seconds)
	blind_seconds = blind_until - clock


func _die(killer: Combatant, headshot: bool, cause: StringName) -> void:
	alive = false
	_bleed_left = 0.0
	velocity = Vector3.ZERO
	collider.set_deferred("disabled", true)
	if controller != null and controller.effects != null:
		controller.effects.blood_pool(global_position)
	died.emit(self, killer, headshot, cause)


func _fire_ray(origin: Vector3, direction: Vector3, data: WeaponData, show_tracer: bool) -> void:
	var end := origin + direction * data.max_range
	var skip: Array[RID] = [get_rid()]
	var dmg_mult := 1.45 if super_soldier_left > 0.0 else 1.0
	var penetrated := false
	for attempt in 5:
		var hit := _raycast(origin, end, SHOT_MASK, skip)
		if hit.is_empty():
			break
		var target := hit.collider as Combatant
		if target == null:
			end = hit.position
			controller.effects.impact(end, hit.normal, hit.collider.get_meta("surface", Effects.Surface.CONCRETE))
			# FMJ perk: bullets penetrate thin cover/walls up to 0.75 m at 55% damage.
			if perk == Game.Perk.FMJ and not penetrated:
				var probe: Vector3 = end + direction * 0.75
				if _raycast(probe, end + direction * 0.05, WORLD_MASK).size() > 0:
					penetrated = true
					dmg_mult *= 0.55
					origin = probe
					end = origin + direction * (data.max_range * 0.65)
					continue
			break
		var zone := target.hit_zone(origin, end)
		if zone == Zone.NONE:
			skip.append(target.get_rid())
			continue
		end = hit.position
		var factor: float = data.headshot_multiplier if zone == Zone.HEAD else float(StrikeCore.zone_factor(zone))
		var dmg := data.damage_at(origin.distance_to(end)) * factor * dmg_mult
		var intensity := clampf(dmg / 32.0, 0.65, 1.9)
		var push_strength := clampf(dmg * (0.95 if data.pellets > 1 else 0.72), 18.0, 92.0)
		controller.effects.blood(end, -direction, intensity, zone == Zone.HEAD)
		target.take_damage(dmg, self, zone, data.id, global_position, data.armour_ratio, end, direction * push_strength)
		break
	if show_tracer:
		controller.effects.tracer(muzzle_position(), end, super_soldier_left > 0.0)


func _raycast(from: Vector3, to: Vector3, mask := SHOT_MASK, skip: Array[RID] = [get_rid()]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, skip)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _scatter(direction: Vector3, degrees: float) -> Vector3:
	var side := direction.cross(Vector3.UP)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var radius := tan(deg_to_rad(degrees)) * sqrt(randf())
	var angle := randf() * TAU
	var up := side.cross(direction)
	return (direction + side * cos(angle) * radius + up * sin(angle) * radius).normalized()


func _has_headroom() -> bool:
	var base := global_position + Vector3.UP * (CROUCH_HEIGHT - 0.1)
	return _raycast(base, global_position + Vector3.UP * (STAND_HEIGHT + 0.05), WORLD_MASK).is_empty()
