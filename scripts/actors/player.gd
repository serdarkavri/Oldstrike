class_name Player
extends Combatant
## First-person controller: preserves 0.1.0 snappy movement (sprint + slide +
## jump-out-of-slide + slide roll/FOV), merged with all 0.2.0 features (Bomb
## Defusal plant/defuse, 3 slots + knife, 4 grenades, buy menu, gyro, aim assist,
## auto-fire, spectate, Settings) and upgraded hit feel.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 2.6
const SLIDE_SPEED := 10.5
const SLIDE_TIME := 0.7
const GROUND_ACCEL := 55.0
const STOP_ACCEL := 46.0
const AIR_ACCEL := 14.0
const MAX_PITCH := 1.5
const MOUSE_STEP := 0.022 * PI / 180.0
const TOUCH_STEP := 0.0036
const ASSIST_RANGE := 45.0
const SPECTATE_DELAY := 2.2

var touch_move := Vector2.ZERO
var aiming := false
var sprinting := false
var busy := false
var aimed_at: Combatant
var spectating: Combatant
var holding_grenade := false

var _pitch := 0.0
var _recoil := 0.0
var _recoil_pending := Vector2.ZERO
var _hurt_punch := Vector2.ZERO
var _hit_fov_punch := 0.0
var _semi_auto_ready := true
var _look_input := Vector2.ZERO
var _trauma := 0.0
var _roll := 0.0
var _fall_speed := 0.0
var _was_on_floor := true
var _shake_time := 0.0
var _death_time := 0.0
var _slide_left := 0.0
var _slide_direction := Vector3.ZERO
var _hurt_from := Vector3.ZERO
var _aim_latched := false
var _crouch_latched := false
var _walk_latched := false
var _reload_delay := 0.0
var _orbit := Vector2.ZERO

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera
@onready var view_model: ViewModel = $Head/Camera/ViewModel


func _ready() -> void:
	super()
	weapon_changed.connect(_on_weapon_changed)
	reload_started.connect(_on_reload_started)
	shot_fired.connect(_on_shot_fired)
	was_hit.connect(_on_hurt)
	landed_hit.connect(_on_landed_hit)


func set_agent(data: AgentData) -> void:
	agent = data
	view_model.set_agent(data)
	view_model.set_knife(Game.weapon(Game.knife))


func spawn_at(point: Transform3D) -> void:
	super(point)
	spectating = null
	camera.top_level = false
	camera.transform = Transform3D.IDENTITY
	_pitch = 0.0
	_recoil = 0.0
	_recoil_pending = Vector2.ZERO
	_hurt_punch = Vector2.ZERO
	_hit_fov_punch = 0.0
	_trauma = 0.0
	_death_time = 0.0
	_slide_left = 0.0
	aiming = false
	sprinting = false
	holding_grenade = false
	_aim_latched = false
	_crouch_latched = false
	_walk_latched = false
	view_model.cancel_grenade()
	view_model.task = ViewModel.Task.NONE
	view_model.aim_blend = 0.0
	head.position.y = STAND_HEIGHT - 0.15
	head.rotation = Vector3.ZERO
	view_model.visible = true
	if weapon() != null:
		view_model.set_weapon(weapon().data, true, weapon().attachments)
	camera.make_current()


# --- Looking ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.screen_relative * MOUSE_STEP * Settings.sensitivity
				* zoom_factor(Settings.zoom_sensitivity, Settings.scope_sensitivity))


func zoom_factor(aim_factor: float, scope_factor: float) -> float:
	if view_model.aim_blend <= 0.0 or weapon() == null:
		return 1.0
	var zoom := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(Settings.vertical_fov()) * 0.5)
	return zoom * lerpf(1.0, scope_factor if weapon().data.has_scope() else aim_factor, view_model.aim_blend)


func look(amount: Vector2) -> void:
	amount.y *= Settings.vertical_ratio * (-1.0 if Settings.invert_y else 1.0)
	if not alive:
		_orbit = Vector2(_orbit.x - amount.x, clampf(_orbit.y - amount.y, -1.2, 0.9))
		return
	if busy:
		return
	rotation.y -= amount.x
	_pitch = clampf(_pitch - amount.y, -MAX_PITCH, MAX_PITCH)
	_look_input += amount


func look_direction() -> Vector3:
	return -camera.global_basis.z


func muzzle_position() -> Vector3:
	return view_model.muzzle_position() if not is_scoped() else camera.global_position + look_direction() * 1.2


func is_scoped() -> bool:
	if not alive or weapon() == null or view_model.aim_blend <= 0.9:
		return false
	return weapon().attachments.effective_scope(weapon().data) != WeaponData.Scope.NONE


func shake(amount: float) -> void:
	_trauma = minf(_trauma + amount * Settings.camera_shake, 1.0)


func _gyro(delta: float) -> void:
	if Settings.gyro == 0 or (Settings.gyro == 1 and not aiming):
		return
	var turn := Input.get_gyroscope()
	if turn.length() > 0.015:
		look(Vector2(-turn.y, -turn.x) * delta * Settings.gyro_sensitivity
				* zoom_factor(Settings.touch_zoom_sensitivity, Settings.touch_scope_sensitivity))


# --- Every tick ---

func _physics_process(delta: float) -> void:
	_gyro(delta)
	_update_target()
	var can_act := alive and controller != null and controller.is_live() and not busy
	var trigger := can_act and not holding_grenade and view_model.task == ViewModel.Task.NONE \
			and (Input.is_action_pressed("fire") or _auto_fire())
	tick(delta, trigger)
	if not alive:
		_update_death_view(delta)
		return
	_handle_task(can_act)
	if controller.phase != MatchController.Phase.OVER and not busy:
		_handle_items(can_act)
	_move(delta, can_act)
	_assist(delta)
	_update_view(delta)
	if can_act:
		_handle_fire(trigger, delta)


func _handle_task(can_act: bool) -> void:
	var task := controller.use(self, can_act and Input.is_action_pressed("use"))
	if view_model.task != task and task != ViewModel.Task.NONE:
		_aim_latched = false
		_slide_left = 0.0
	view_model.task = task


func _handle_items(can_act: bool) -> void:
	if view_model.task != ViewModel.Task.NONE:
		return
	if Settings.aim_toggle or Settings.uses_touch():
		if Input.is_action_just_pressed("aim"):
			_aim_latched = not _aim_latched
	else:
		_aim_latched = Input.is_action_pressed("aim")
	if weapon().is_reloading():
		_aim_latched = false
	aiming = _aim_latched and not weapon().is_reloading() and not weapon().data.is_knife() and not view_model.is_cycling()
	if Input.is_action_just_pressed("reload"):
		reload()
	for index in Slot.size():
		if Input.is_action_just_pressed("weapon_%d" % (index + 1)) and index != slot:
			select(index as Slot)
	if Input.is_action_just_pressed("switch_weapon"):
		switch_weapon()
	if Input.is_action_just_pressed("last_weapon"):
		select(last_slot if slots[last_slot] != null and last_slot != slot else best_slot())
	if Input.is_action_just_pressed("next_grenade"):
		next_grenade()
		Sfx.play(&"pin", 1.2, -14.0)
	if Input.is_action_just_pressed("inspect"):
		view_model.inspect()
	if Input.is_action_just_pressed("use"):
		controller.pick_up(self)
	if not can_act:
		return
	if Input.is_action_just_pressed("melee") and not weapon().data.is_knife() and try_melee(camera.global_position, look_direction()):
		view_model.melee()
		shake(0.14)
	if Input.is_action_just_pressed("killstreak"):
		controller.use_killstreak(self)
	_handle_grenade()


func _handle_grenade() -> void:
	if Input.is_action_just_pressed("grenade") and can_throw():
		holding_grenade = true
		weapon().cancel_reload()
		view_model.cancel_reload()
		view_model.hold_grenade(grenade_kind)
		Sfx.play(&"pin", 1.0, -8.0)
	elif holding_grenade and not Input.is_action_pressed("grenade"):
		holding_grenade = false
		if try_grenade(camera.global_position, look_direction(), Input.is_action_pressed("aim")):
			view_model.throw_grenade()
		else:
			view_model.cancel_grenade()


func _handle_fire(trigger: bool, delta: float) -> void:
	var state := weapon()
	if state.data.is_knife():
		if trigger and try_swing(camera.global_position, look_direction(), false):
			view_model.swing(SLASH_TIME, false)
		elif Input.is_action_pressed("aim") and try_swing(camera.global_position, look_direction(), true):
			view_model.swing(STAB_TIME, true)
		return
	_reload_delay -= delta
	if state.ammo == 0 and not state.is_reloading() and state.cooldown <= 0.0:
		if state.reserve == 0:
			if trigger and _semi_auto_ready:
				_semi_auto_ready = false
				Sfx.play(&"dry", 1.0, -6.0)
				select(Slot.SECONDARY if slot == Slot.PRIMARY and slots[Slot.SECONDARY] != null else Slot.KNIFE)
		elif trigger and _semi_auto_ready:
			_semi_auto_ready = false
			Sfx.play(&"dry", 1.0, -6.0)
			reload()
		elif Settings.auto_reload and _reload_delay <= 0.0:
			reload()
	if not trigger:
		_semi_auto_ready = true
		return
	if not state.data.automatic and not _semi_auto_ready:
		return
	if try_fire(camera.global_position, look_direction(), aiming):
		_semi_auto_ready = false
		_reload_delay = 0.35


## Preserves 0.1.0 sprint + slide + jump-out-of-slide feel alongside CS walk.
func _move(delta: float, can_act: bool) -> void:
	var can_move := can_act and view_model.task == ViewModel.Task.NONE
	var input := Vector2.ZERO
	if can_move:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if touch_move != Vector2.ZERO:
			input = touch_move
	if Settings.walk_toggle:
		if Input.is_action_just_pressed("walk"):
			_walk_latched = not _walk_latched
	else:
		_walk_latched = Input.is_action_pressed("walk")

	var wants_sprint := can_move and (Input.is_action_pressed("sprint") or touch_move.y < -0.92) and not _walk_latched
	sprinting = wants_sprint and input.y < -0.5 and not aiming and not Input.is_action_pressed("fire")

	# Sprint + crouch starts a 0.1.0 slide; otherwise toggle/hold crouch.
	if can_move and Input.is_action_just_pressed("crouch"):
		if sprinting and is_on_floor() and _slide_left <= 0.0:
			_start_slide()
			_crouch_latched = true
		elif Settings.crouch_toggle or Settings.uses_touch():
			_crouch_latched = not _crouch_latched
		else:
			_crouch_latched = true
	elif not (Settings.crouch_toggle or Settings.uses_touch()) and _slide_left <= 0.0:
		_crouch_latched = Input.is_action_pressed("crouch")

	_slide_left = maxf(_slide_left - delta, 0.0)
	if sprinting and crouching and _slide_left <= 0.0:
		_crouch_latched = false
		set_crouching(false)
	elif _slide_left <= 0.0:
		var want_crouch := _crouch_latched or view_model.task != ViewModel.Task.NONE
		if crouching != want_crouch:
			set_crouching(want_crouch)
	# Fix low-ceiling bug: never play sprint pose/FOV if unable to stand up.
	if crouching and _slide_left <= 0.0:
		sprinting = false

	var speed := WALK_SPEED
	if crouching:
		speed = CROUCH_SPEED
	elif _walk_latched:
		speed = WALK_SPEED * WALK_FACTOR
	elif sprinting:
		speed = SPRINT_SPEED
	if aiming:
		speed *= 0.55 if weapon().data.scope == WeaponData.Scope.SNIPER else 0.62

	var target := (basis * Vector3(input.x, 0, input.y)) * speed * move_factor()
	var accel := AIR_ACCEL
	if is_on_floor():
		accel = GROUND_ACCEL if target.length_squared() > 0.1 else STOP_ACCEL
	if _slide_left > 0.0:
		target = _slide_direction * lerpf(CROUCH_SPEED, SLIDE_SPEED, sqrt(_slide_left / SLIDE_TIME)) * move_factor()
		accel = 90.0
	var flat := Vector3(velocity.x, 0, velocity.z)
	if is_on_floor() or target != Vector3.ZERO or _slide_left > 0.0:
		flat = flat.move_toward(target, accel * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif can_move and Input.is_action_just_pressed("jump"):
		if crouching and _slide_left <= 0.0:
			_crouch_latched = false
			set_crouching(false)
		else:
			# Jumping out of a slide keeps its momentum.
			_slide_left = 0.0
			_crouch_latched = false
			set_crouching(false)
			velocity.y = JUMP_VELOCITY * (1.1 if haste_left > 0.0 else 1.0)
			play_step(-9.0, 1.15)
	_fall_speed = maxf(-velocity.y, 0.0)
	var before := global_position
	move_and_slide()
	if is_on_floor() and not _was_on_floor and _fall_speed > 3.0:
		view_model.land(_fall_speed)
		Sfx.play(&"land", 1.0, -7.0)
	_was_on_floor = is_on_floor()
	if _slide_left <= 0.0:
		footsteps(before.distance_to(global_position), -11.0)


func _start_slide() -> void:
	_slide_left = SLIDE_TIME
	var flat_vel := Vector3(velocity.x, 0, velocity.z)
	_slide_direction = flat_vel.normalized() if flat_vel.length() > 0.25 else -basis.z
	set_crouching(true)
	view_model.land(5.0)
	Sfx.play(&"step", 0.65, -3.0)


# --- Touch helpers ---

func _update_target() -> void:
	aimed_at = null
	if not alive or weapon() == null:
		return
	var from := camera.global_position
	var to := from + look_direction() * 70.0
	var skip: Array[RID] = [get_rid()]
	for attempt in 3:
		var hit := _raycast(from, to, SHOT_MASK, skip)
		var other := hit.collider as Combatant if hit else null
		if other == null:
			return
		if other.hit_zone(from, to) != Zone.NONE:
			if not controller.effects.in_smoke(from, hit.position):
				aimed_at = other
			return
		skip.append(other.get_rid())


func _auto_fire() -> bool:
	return Settings.auto_fire and Settings.uses_touch() and aimed_at != null and is_enemy(aimed_at) \
			and not weapon().data.is_knife() and aimed_at.clock >= aimed_at.protected_until


func _assist(delta: float) -> void:
	if Settings.aim_assist <= 0.0 or not Settings.uses_touch() or is_blind() or weapon().data.is_knife():
		return
	var forward := look_direction()
	var best: Combatant = null
	var best_angle := deg_to_rad(7.0)
	for other in controller.combatants:
		if not other.alive or not is_enemy(other):
			continue
		var offset := other.chest_position() - camera.global_position
		if offset.length() > ASSIST_RANGE:
			continue
		var angle := forward.angle_to(offset)
		if angle < best_angle and not controller.effects.blocked(camera.global_position, other.chest_position()) \
				and not controller.effects.in_smoke(camera.global_position, other.chest_position()):
			best = other
			best_angle = angle
	if best == null:
		return
	var offset := best.chest_position() - camera.global_position
	var yaw := angle_difference(rotation.y, atan2(-offset.x, -offset.z))
	var pitch := atan2(offset.y, Vector2(offset.x, offset.z).length()) - _pitch - _recoil
	var moving := clampf(_look_input.length() / maxf(delta, 0.001) * 1.5 + (0.5 if Input.is_action_pressed("fire") else 0.0), 0.0, 1.0)
	var pull := Settings.aim_assist * moving * (1.0 - exp(-5.0 * delta))
	rotation.y += yaw * pull
	_pitch = clampf(_pitch + pitch * pull * 0.6, -MAX_PITCH, MAX_PITCH)


# --- View ---

func _update_view(delta: float) -> void:
	head.position.y = lerpf(head.position.y, body_height() - 0.15, 1.0 - exp(-14.0 * delta))
	var step := _recoil_pending * (1.0 - exp(-32.0 * delta))
	_recoil_pending -= step
	_pitch = clampf(_pitch + step.y * 0.42, -MAX_PITCH, MAX_PITCH)
	_recoil += step.y * 0.58
	rotation.y += step.x
	_recoil = lerpf(_recoil, 0.0, 1.0 - exp(-8.0 * delta))
	_hurt_punch = _hurt_punch.lerp(Vector2.ZERO, 1.0 - exp(-11.0 * delta))
	_hit_fov_punch = lerpf(_hit_fov_punch, 0.0, 1.0 - exp(-14.0 * delta))

	var flat := basis.inverse() * velocity
	var target_roll := 0.055 if _slide_left > 0.0 else -flat.x * 0.003 * (0.3 if aiming else 1.0) * Settings.view_bob
	_roll = lerpf(_roll, target_roll + _hurt_punch.x, 1.0 - exp(-9.0 * delta))
	head.rotation = Vector3(clampf(_pitch + _recoil + _hurt_punch.y, -1.55, 1.55), 0, _roll)
	_apply_shake(delta)

	var speed := Vector2(velocity.x, velocity.z).length()
	view_model.slide_open = weapon().ammo == 0
	view_model.update(delta, _look_input, 0.0 if _slide_left > 0.0 else speed, aiming,
			sprinting and _slide_left <= 0.0, is_on_floor(), crouching)
	_look_input = Vector2.ZERO

	var hip_fov := Settings.vertical_fov() + (7.5 if _slide_left > 0.0 else (3.5 if sprinting else 0.0)) + _hit_fov_punch
	var blend := smoothstep(0.0, 1.0, view_model.aim_blend)
	var target_aim_fov := weapon().attachments.aim_fov_for(weapon().data)
	camera.fov = lerpf(camera.fov, lerpf(hip_fov, target_aim_fov, blend), 1.0 - exp(-26.0 * delta))
	view_model.world_fov = camera.fov
	view_model.visible = not is_scoped()
	view_model.update_laser(alive and not is_scoped(), camera.global_position, look_direction(), [get_rid()])


func _apply_shake(delta: float) -> void:
	_trauma = maxf(_trauma - delta * 1.7, 0.0)
	_shake_time += delta
	var power := _trauma * _trauma
	camera.rotation = Vector3(sin(_shake_time * 47.0) * 0.035, sin(_shake_time * 39.0 + 1.3) * 0.03,
		sin(_shake_time * 53.0 + 2.1) * 0.05) * power


func _update_death_view(delta: float) -> void:
	view_model.visible = false
	_death_time += delta
	camera.fov = lerpf(camera.fov, Settings.vertical_fov(), 1.0 - exp(-8.0 * delta))
	if controller.rounds != null and _death_time > SPECTATE_DELAY:
		_spectate(delta)
		return
	var fall := smoothstep(0.0, 0.55, _death_time)
	head.position.y = lerpf(head.position.y, 0.35, 1.0 - exp(-7.0 * delta))
	head.rotation.x = lerp_angle(head.rotation.x, 0.15, 1.0 - exp(-5.0 * delta))
	head.rotation.z = fall * 0.6
	var away := _hurt_from - global_position
	if Vector2(away.x, away.z).length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-away.x, -away.z), 1.0 - exp(-3.0 * delta))
	_apply_shake(delta)


func _spectate(delta: float) -> void:
	var choices := controller.combatants.filter(func(other: Combatant) -> bool:
		return other != self and other.alive and not is_enemy(other))
	if choices.is_empty():
		choices = controller.combatants.filter(func(other: Combatant) -> bool: return other != self and other.alive)
	if choices.is_empty():
		spectating = null
		return
	var next := Input.is_action_just_pressed("fire") or Input.is_action_just_pressed("jump")
	if next or not choices.has(spectating):
		spectating = choices[(choices.find(spectating) + 1) % choices.size()]
		_orbit = Vector2.ZERO
	camera.top_level = true
	var pivot := spectating.global_position + Vector3.UP * 1.75
	var turn := Basis.from_euler(Vector3(clampf(_orbit.y - 0.15, -1.2, 0.8), spectating.global_rotation.y + _orbit.x, 0))
	var spot := pivot + turn * Vector3(0.45, 0.1, 2.5)
	var wall := _raycast(pivot, spot, WORLD_MASK)
	if wall:
		spot = pivot.lerp(wall.position, 0.9)
	var weight := 1.0 - exp(-12.0 * delta)
	if camera.global_position.distance_to(spot) > 6.0:
		weight = 1.0
	camera.global_position = camera.global_position.lerp(spot, weight)
	camera.global_basis = Basis(camera.global_basis.get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), weight))


# --- Reactions ---

func _on_weapon_changed() -> void:
	if weapon() == null:
		return
	if view_model.gun != null and view_model.gun.data == weapon().data and view_model.gun.attachments == weapon().attachments:
		if not weapon().is_reloading():
			view_model.cancel_reload()
		return
	_aim_latched = false
	aiming = false
	view_model.set_weapon(weapon().data, false, weapon().attachments)
	Sfx.play(&"knife_draw" if weapon().data.is_knife() else &"draw", 1.0, -10.0)


func _on_reload_started(seconds: float, empty: bool) -> void:
	_aim_latched = false
	aiming = false
	view_model.reload(seconds, empty)


func _on_shot_fired(data: WeaponData) -> void:
	# Preserves 0.1.0 snappy recoil feel with attachment recoil modifiers.
	var damp := float(StrikeCore.recoil_damp(crouching, weapon().attachments.recoil_factor()))
	_recoil_pending += Vector2(randf_range(-0.4, 0.4), 1.15) * deg_to_rad(data.recoil) * damp
	shake(0.075 + data.recoil * 0.055)
	view_model.fire(data)
	if not is_scoped() and data.reload_style != WeaponData.Reload.CYLINDER and not data.pump_action:
		var side := (camera.global_basis.x * view_model.scale.x - camera.global_basis.z * 0.45).normalized()
		controller.effects.eject_casing(view_model.ejector_position(), side, velocity)


func _on_hurt(amount: float, from: Vector3) -> void:
	_hurt_from = from
	var local := to_local(from).normalized()
	var punch := clampf(amount / 45.0, 0.2, 1.0)
	_hurt_punch += Vector2(local.x * 0.06, 0.038) * punch * Settings.camera_shake
	Sfx.play(&"hit_flesh", randf_range(0.75, 0.9), -2.5)
	shake(clampf(amount / 60.0, 0.22, 0.68))


func _on_landed_hit(headshot: bool, killed: bool, _amount: float) -> void:
	if killed:
		_hit_fov_punch = -2.2 if headshot else -1.3
	elif headshot:
		_hit_fov_punch = -1.1
	if not Settings.hit_sound:
		return
	if killed:
		Sfx.play(&"marker_kill", 1.0, -2.5)
	Sfx.play(&"marker_head" if headshot else &"marker", randf_range(0.96, 1.05), -5.0 if headshot else -6.5)


func blind(seconds: float, by: Combatant) -> void:
	super(seconds, by)
	if is_blind():
		Sfx.play(&"ear_ring", 1.0, clampf(-14.0 + seconds * 3.0, -14.0, -4.0))


func _die(killer: Combatant, headshot: bool, cause: StringName) -> void:
	controller.drop_weapon(self, Transform3D(Basis(Vector3.UP, rotation.y), global_position + Vector3.UP * 1.1))
	holding_grenade = false
	_slide_left = 0.0
	view_model.task = ViewModel.Task.NONE
	super(killer, headshot, cause)
