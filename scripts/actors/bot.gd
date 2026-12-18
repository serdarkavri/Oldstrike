class_name Bot
extends Combatant
## Navmesh-driven fighter: follows objectives, fights with cover-aware aim,
## switches to secondary/knife when dry, uses 4 grenade types, plants/defuses,
## and collapses into a live physics Ragdoll on death.

const SKILL: Array[Vector4] = [Vector4(0.95, 1.7, 3.5, 0.0), Vector4(0.6, 1.05, 5.5, 0.1),
	Vector4(0.36, 0.62, 8.5, 0.25), Vector4(0.2, 0.34, 12.0, 0.45)]
const SIGHT_RANGE := 65.0
const FOV_DOT := 0.25

var target: Combatant

var _think_left := 0.0
var _reaction_left := 0.0
var _burst_left := 0.0
var _pause_left := 0.0
var _on_target := 0.0
var _aims_high := false
var _ducks := false
var _aim_yaw := 0.0
var _aim_pitch := 0.0
var _aim_error := Vector3.ZERO
var _strafe := 1.0
var _last_seen := Vector3.INF
var _calm := 10.0
var _stuck_time := 0.0
var _hurt_from := Vector3.ZERO
var _goal := Vector3.INF
var _watch := Vector3.INF
var _watch_left := 0.0
var _using := false
var _start_delay := 0.0

@onready var navigator: NavigationAgent3D = $Agent
@onready var rig: SoldierRig = $Rig


func _ready() -> void:
	super()
	weapon_changed.connect(_on_weapon_changed)
	reload_started.connect(rig.start_reload)
	was_hit.connect(_on_hurt)
	shot_fired.connect(func(_data: WeaponData) -> void: rig.fire())


func set_agent(data: AgentData) -> void:
	agent = data
	rig.set_agent(data)


func spawn_at(point: Transform3D) -> void:
	super(point)
	rig.reset()
	target = null
	_last_seen = Vector3.INF
	_goal = Vector3.INF
	_watch = Vector3.INF
	_calm = 10.0
	_using = false
	_aim_yaw = global_rotation.y
	_aim_pitch = 0.0
	_think_left = randf() * 0.3
	_start_delay = randf() * 1.5
	navigator.target_position = global_position


func muzzle_position() -> Vector3:
	return rig.gun.to_global(rig.gun.muzzle_point) if is_instance_valid(rig.gun) else eye_position()


func head_position() -> Vector3:
	return rig.head_position()


func look_direction() -> Vector3:
	return Basis.from_euler(Vector3(_aim_pitch, _aim_yaw, 0)) * Vector3.FORWARD


func _physics_process(delta: float) -> void:
	var engaged := alive and _has_valid_target() and _burst_left > 0.0
	tick(delta, engaged)
	if not alive:
		rig.update_motion(Vector3.ZERO, 0.0, false, true, delta)
		return
	_calm += delta
	if controller.is_live():
		_think_left -= delta
		if _think_left <= 0.0:
			_think_left = randf_range(0.15, 0.3)
			_think()
		_using = controller.use(self, _using) != ViewModel.Task.NONE
		_aim(delta)
		_shoot(delta)
	_move(delta)
	rig.working = _using
	rig.relaxed = _calm > 3.0
	rig.update_motion(global_basis.inverse() * velocity, _aim_pitch, crouching, is_on_floor(), delta)


# --- Decisions ---

func _think() -> void:
	var previous := target
	target = _find_target()
	if target != null:
		_notice(previous)
	else:
		_on_target = 0.0
		if weapon().ammo == 0 or weapon().ammo < weapon().data.magazine * 0.55:
			reload()
		elif slot != best_slot() and slots[best_slot()].ammo > 0 and not weapon().is_reloading() and _calm > 1.0:
			select(best_slot())
	_using = controller.rounds != null and controller.rounds.should_use(self) \
			and (target == null or controller.rounds.progress_of(self) > 0.7)
	_pick_destination()


func _notice(previous: Combatant) -> void:
	_last_seen = target.global_position
	_calm = 0.0
	var skill := SKILL[Game.difficulty]
	if target != previous:
		_reaction_left = skill.x * randf_range(0.8, 1.3)
		_on_target = 0.0
		_aims_high = randf() < skill.w
		_ducks = randf() < 0.3
		if controller.rounds != null:
			controller.rounds.report_contact(self, target.global_position)
	var distance := global_position.distance_to(target.global_position)
	var error := skill.y * clampf(distance / 20.0, 0.3, 2.2) * lerpf(1.0, 0.45, clampf(_on_target / 1.6, 0.0, 1.0))
	_aim_error = Vector3(randf_range(-error, error), randf_range(-error, error) * 0.6, randf_range(-error, error))
	if randf() < 0.15:
		_strafe = -_strafe
	if previous == null and distance > 8.0 and distance < 24.0 and randf() < 0.16:
		_throw_at(target.global_position, [Grenade.Kind.FRAG, Grenade.Kind.FIRE, Grenade.Kind.FLASH])


func _find_target() -> Combatant:
	if is_blind():
		return null
	var best: Combatant = null
	var best_distance := SIGHT_RANGE
	var forward := look_direction()
	for other in controller.combatants:
		if not other.alive or not is_enemy(other):
			continue
		var offset := other.global_position - global_position
		var distance := offset.length()
		if distance >= best_distance:
			continue
		var noticed := distance < 4.0 or other == target or clock - last_hurt_at < 1.0 \
				or forward.dot(offset / maxf(distance, 0.01)) > FOV_DOT
		if noticed and _can_see(other):
			best = other
			best_distance = distance
	return best


func _can_see(other: Combatant) -> bool:
	if _raycast(eye_position(), other.head_position(), WORLD_MASK).is_empty() \
			or _raycast(eye_position(), other.chest_position(), WORLD_MASK).is_empty():
		return not controller.effects.in_smoke(eye_position(), other.chest_position())
	return false


func _has_valid_target() -> bool:
	return is_instance_valid(target) and target.alive


## Picks chest or head depending on which is actually clear of low cover.
func _target_aim_point() -> Vector3:
	if _aims_high:
		return target.head_position()
	if not _raycast(eye_position(), target.chest_position(), WORLD_MASK).is_empty() \
			and _raycast(eye_position(), target.head_position(), WORLD_MASK).is_empty():
		return target.head_position()
	return target.chest_position()


func _throw_at(spot: Vector3, kinds: Array) -> void:
	for kind: int in kinds:
		if grenades[kind] <= 0:
			continue
		grenade_kind = kind
		if not can_throw():
			return
		var offset := spot - eye_position()
		var time := Vector2(offset.x, offset.z).length() / Grenade.THROW_SPEED
		offset.y += 4.9 * time * time - 3.0 * time
		if try_grenade(eye_position(), offset.normalized()):
			rig.throw_grenade()
		return


func _pick_destination() -> void:
	for area: FireArea in get_tree().get_nodes_in_group("fire"):
		if area.burns(global_position):
			var away := (global_position - area.global_position) * Vector3(1, 0, 1)
			navigator.target_position = area.global_position + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * (FireArea.RADIUS + 2.0)
			return
	var objective := controller.objective_for(self)
	if _has_valid_target() and (objective == Vector3.INF or controller.rounds != null):
		var distance := global_position.distance_to(target.global_position)
		var ideal := 9.0 if weapon().data.kind in [WeaponData.Kind.SHOTGUN, WeaponData.Kind.SMG] else 22.0
		navigator.target_position = target.global_position if distance > ideal or weapon().data.is_knife() else global_position
		_goal = Vector3.INF
		return
	if objective != Vector3.INF:
		if _goal == Vector3.INF or _goal.distance_to(objective) > 0.5:
			_goal = objective
			_watch = Vector3.INF
			navigator.target_position = objective
		return
	if _last_seen != Vector3.INF:
		navigator.target_position = _last_seen
		if global_position.distance_to(_last_seen) < 2.5:
			_last_seen = Vector3.INF
		return
	if navigator.is_navigation_finished() or _stuck_time > 1.0:
		_stuck_time = 0.0
		navigator.target_position = controller.arena.random_point()


# --- Aim and fire ---

func _aim(delta: float) -> void:
	var yaw := _aim_yaw
	var pitch := 0.0
	if _has_valid_target():
		_on_target += delta
		var spot := _target_aim_point()
		var offset := spot + _aim_error - eye_position()
		yaw = atan2(-offset.x, -offset.z)
		pitch = atan2(offset.y, Vector2(offset.x, offset.z).length())
	elif _using:
		pitch = -0.5
	elif Vector2(velocity.x, velocity.z).length() > 0.7:
		yaw = atan2(-velocity.x, -velocity.z)
		_watch = Vector3.INF
	else:
		_look_out(delta)
		var offset := _watch - global_position
		if _watch != Vector3.INF and Vector2(offset.x, offset.z).length() > 0.5:
			yaw = atan2(-offset.x, -offset.z)
	var weight := 1.0 - exp(-SKILL[Game.difficulty].z * delta)
	_aim_yaw = lerp_angle(_aim_yaw, yaw, weight)
	_aim_pitch = lerpf(_aim_pitch, pitch, weight)
	global_rotation = Vector3(0, _aim_yaw, 0)


func _look_out(delta: float) -> void:
	_watch_left -= delta
	if _watch != Vector3.INF and _watch_left > 0.0:
		return
	_watch_left = randf_range(2.0, 5.0)
	var threat := _last_seen if _last_seen != Vector3.INF else controller.threat_to(self)
	if randf() < 0.3:
		threat = controller.arena.random_point()
	var path := NavigationServer3D.map_get_path(navigator.get_navigation_map(), global_position, threat, true)
	_watch = threat
	for point in path:
		if point.distance_to(global_position) > 7.0:
			_watch = point
			break


func _shoot(delta: float) -> void:
	if not _has_valid_target() or _using:
		_burst_left = 0.0
		return
	_calm = 0.0
	if _reaction_left > 0.0:
		_reaction_left -= delta
		return
	var distance := global_position.distance_to(target.global_position)
	var aim_point := _target_aim_point()
	var to_target := (aim_point - eye_position()).normalized()
	if weapon().data.is_knife() or (distance < 1.7 and weapon().ammo == 0):
		if distance < MELEE_RANGE and weapon().data.is_knife():
			if try_swing(eye_position(), to_target, randf() < 0.3):
				rig.swing(SLASH_TIME)
		elif distance < MELEE_RANGE and try_melee(eye_position(), to_target):
			rig.melee()
		if not weapon().data.is_knife() or best_slot() == Slot.KNIFE or slots[best_slot()].ammo == 0:
			return
		select(best_slot())
	if weapon().ammo == 0 and not weapon().is_reloading():
		_run_dry(distance)
		return
	if _pause_left > 0.0:
		_pause_left -= delta
		if _pause_left <= 0.0:
			_burst_left = randf_range(0.2, 0.7) if distance > 12.0 else randf_range(0.5, 1.2)
		return
	if _burst_left <= 0.0:
		_pause_left = randf_range(0.2, 0.5) if distance > 12.0 else randf_range(0.05, 0.2)
		return
	_burst_left -= delta
	var direction := look_direction()
	if direction.dot(to_target) > 0.96 and _has_line_of_fire(aim_point):
		try_fire(eye_position(), direction, distance > 10.0)


func _run_dry(distance: float) -> void:
	if slot == Slot.PRIMARY and distance < 18.0 and slots[Slot.SECONDARY] != null and slots[Slot.SECONDARY].ammo > 0:
		select(Slot.SECONDARY)
	elif weapon().reserve > 0:
		reload()
	else:
		select(Slot.SECONDARY if slot == Slot.PRIMARY and slots[Slot.SECONDARY] != null else Slot.KNIFE)


## Fixes cover-shooting bug: returns false when a wall OR teammate blocks the shot.
func _has_line_of_fire(aim_point: Vector3) -> bool:
	var hit := _raycast(eye_position(), aim_point)
	if hit.is_empty():
		return true
	return hit.collider is Combatant and is_enemy(hit.collider)


# --- Movement ---

func _move(delta: float) -> void:
	var wish := Vector3.ZERO
	_start_delay -= delta
	var fighting := _has_valid_target() and _reaction_left <= 0.0
	if controller.is_live() and not _using and (_start_delay <= 0.0 or controller.rounds == null or _calm < 1.0):
		if not navigator.is_navigation_finished():
			wish = navigator.get_next_path_position() - global_position
			wish.y = 0.0
			wish = wish.normalized()
		if fighting and not weapon().data.is_knife():
			var steady := weapon().data.move_spread > 2.5 and global_position.distance_to(target.global_position) > 9.0
			wish = Vector3.ZERO if steady and _burst_left > 0.0 else (wish * 0.45 + global_basis.x * _strafe * 0.8).limit_length(1.0)
	var should_crouch := _using or (fighting and _ducks and global_position.distance_to(target.global_position) > 14.0)
	if crouching != should_crouch:
		set_crouching(should_crouch)
	var speed := top_speed() * (CROUCH_FACTOR if crouching else (0.75 if fighting else 0.95))
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(wish * speed, 34.0 * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	var before := global_position
	move_and_slide()
	var moved := before.distance_to(global_position)
	footsteps(moved, -4.0)
	if wish.length() > 0.2 and moved < speed * delta * 0.2:
		_stuck_time += delta
		if _stuck_time > 0.4 and is_on_floor():
			velocity.y = JUMP_VELOCITY * 0.85
			_strafe = -_strafe
	else:
		_stuck_time = maxf(_stuck_time - delta, 0.0)


# --- Reactions ---

func _on_weapon_changed() -> void:
	if weapon() != null:
		rig.set_weapon(weapon().data)


func _die(killer: Combatant, headshot: bool, cause: StringName) -> void:
	var held := rig.gun.global_transform if is_instance_valid(rig.gun) else global_transform.translated(Vector3.UP)
	controller.drop_weapon(self, held)
	rig.carry_bomb(false)
	var vel := last_velocity
	super(killer, headshot, cause)
	rig.die(_hurt_from, last_hit_pos, last_hit_impulse, last_hit_zone as int, vel)


func _on_hurt(amount: float, from: Vector3) -> void:
	_hurt_from = from
	_calm = 0.0
	rig.flinch(from, amount)
	if not _has_valid_target():
		_last_seen = from
		_watch = from
		_watch_left = 1.5
		_think_left = minf(_think_left, 0.1)
