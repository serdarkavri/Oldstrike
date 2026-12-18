class_name ViewModel
extends Node3D
## First-person arms and weapon (oldstrike-debug arms.glb + ArmIK):
## preserves 0.1.0 animation feel (sprint, slide, springs) while adding all 0.2.0
## features (27 weapons, knives, 4 grenades, C4, bolt-action, inspect, FOV override)
## and fixing hand-to-gun grip alignment across every weapon.

enum Task { NONE, PLANT, DEFUSE }

const ARMS := preload("res://assets/characters/arms.glb")
const DEFAULT_ARMS_PATH := "res://assets/characters/arms.glb"
const BOMB := preload("res://assets/weapons/c4.glb")
const HIP := Vector3(0.115, -0.185, -0.235)
const HIP_SHORT := Vector3(0.105, -0.165, -0.315)
const HIP_KNIFE := Vector3(0.155, -0.145, -0.31)
const KNIFE_TURN := Vector3(-0.18, 0.45, 0.22)
const HIP_CLAW := Vector3(0.16, -0.125, -0.36)
const CLAW_TURN := Vector3(0.32, 0.25, -1.05)
const AIM_FOV := 50.0
const MELEE_TIME := 0.45
const THROW_TIME := 0.44
const PUMP_TIME := 0.42
const INSPECT_TIME := 2.6
## The knuckles sit above the grip of a held knife.
const KNIFE_GRIP_OFFSET := Vector3(0.0, 0.045, 0.012)
const SWINGS: Array[Array] = [
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.16, Vector3(0.07, 0.07, 0.04), Vector3(0.3, -0.7, -0.6)],
		[0.42, Vector3(-0.26, -0.02, -0.12), Vector3(-0.75, 0.7, 0.75)], [1.0, Vector3.ZERO, Vector3.ZERO]],
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.18, Vector3(-0.25, 0.05, -0.04), Vector3(-0.3, 0.9, 0.95)],
		[0.44, Vector3(0.09, -0.02, -0.12), Vector3(-0.7, -0.55, -0.4)], [1.0, Vector3.ZERO, Vector3.ZERO]],
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.26, Vector3(0.03, 0.03, 0.12), Vector3(-0.5, -0.1, -0.2)],
		[0.42, Vector3(-0.12, 0.05, -0.26), Vector3(-0.95, 0.1, 0.0)], [1.0, Vector3.ZERO, Vector3.ZERO]],
]

var gun: WeaponModel
var aim_blend := 0.0
var world_fov := 75.0
var task := Task.NONE
var slide_open := false

var _agent: AgentData
var _arms: Node3D
var _arms_path := ""
var _is_canonical_arms := false
var _ik: ArmIK
var _skeleton: Skeleton3D
var _hold := GunHold.new()
var _knife: Node3D
var _grenades: Array[Node3D] = []
var _bomb: Node3D
var _materials: Array[BaseMaterial3D] = []
var _arms_materials: Array[BaseMaterial3D] = []
var _fov := 0.0
# Damped springs: gun offset (metres) and gun rotation (radians).
var _offset := Vector3.ZERO
var _offset_speed := Vector3.ZERO
var _tilt := Vector3.ZERO
var _tilt_speed := Vector3.ZERO
var _sway := Vector2.ZERO
var _bob := 0.0
var _sprint_blend := 0.0
var _crouch_blend := 0.0
var _task_blend := 0.0
var _reload_left := 0.0
var _reload_total := 1.0
var _reload_empty := false
var _draw_left := 0.0
var _draw_total := 0.4
var _melee_left := 0.0
var _swing_left := 0.0
var _swing_total := 0.5
var _swing := 0
var _inspect_left := 0.0
var _action_left := 0.0
var _action_total := PUMP_TIME
var _grenade := 0
var _cocked := false
var _cock_blend := 0.0
var _throw_left := 0.0


func _ready() -> void:
	_rebuild_arms(DEFAULT_ARMS_PATH)
	for kind in Grenade.Kind.size():
		_grenades.append(_prop(Grenade.model(kind), Grenade.CENTRES[kind]))
	_bomb = _prop(BOMB, Vector3.ZERO)


func _rebuild_arms(target_path: String) -> void:
	if is_instance_valid(_arms) and _arms_path == target_path:
		return
	if is_instance_valid(_arms):
		remove_child(_arms)
		_arms.queue_free()
		_arms = null
		_materials = _materials.filter(func(material: BaseMaterial3D) -> bool:
			return is_instance_valid(material) and not material.has_meta("arms"))
	var packed: PackedScene = ARMS
	var resolved := DEFAULT_ARMS_PATH
	if target_path != "" and target_path != DEFAULT_ARMS_PATH and ResourceLoader.exists(target_path):
		var loaded := load(target_path) as PackedScene
		if loaded != null:
			packed = loaded
			resolved = target_path
	_arms_path = resolved
	_is_canonical_arms = resolved != DEFAULT_ARMS_PATH
	_arms = packed.instantiate() as Node3D
	add_child(_arms)
	_apply_arms_for(gun.data if is_instance_valid(gun) and gun.data != null else null)
	_skeleton = _arms.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_ik = ArmIK.new()
	_ik.active = false
	_ik.local_root = self
	_ik.elbows_from_pose = not _is_canonical_arms
	_ik.max_shoulder_shift = 0.6
	_skeleton.add_child(_ik)
	_ik.setup(_skeleton, {})
	for mesh: MeshInstance3D in _arms.find_children("*", "MeshInstance3D", true, false):
		mesh.extra_cull_margin = 4.0
	_arms_materials = WeaponModel.prepare_first_person(_arms, maxf(_fov, Settings.viewmodel_vertical_fov()))
	for material in _arms_materials:
		material.set_meta("arms", true)
		if not _is_canonical_arms:
			material.albedo_color = Color(0.8, 0.75, 0.72)
			material.metallic = 0.45
			material.roughness = 0.78
			if material.normal_enabled:
				material.normal_scale = 1.45
		_materials.append(material)
	_fov = 0.0


func _apply_arms_for(data: WeaponData) -> void:
	if not is_instance_valid(_arms):
		return
	var extra_drop := 0.08 if (data != null and data.is_knife()) else (data.arms_drop if data != null else 0.0)
	if _is_canonical_arms:
		_arms.transform = Transform3D(Basis.from_euler(Vector3(0.0, -0.24, 0.0)), Vector3(-0.015, -1.60 - extra_drop, 0.14))
	else:
		var z_shift := 0.0
		if data != null:
			z_shift = clampf(-(data.aim_distance - 0.2) * 0.85, -0.18, 0.0)
		_arms.transform = ArmIK.HANDS.arms_root.translated(Vector3(0, -extra_drop, z_shift))


func set_sleeve_color(color: Color) -> void:
	if _is_canonical_arms:
		return
	for material in _arms_materials:
		if is_instance_valid(material):
			material.albedo_color = color


func _prop(scene: PackedScene, offset: Vector3) -> Node3D:
	var holder := Node3D.new()
	var model := scene.instantiate() as Node3D
	model.position = offset
	holder.add_child(model)
	add_child(holder)
	_materials.append_array(WeaponModel.prepare_first_person(holder))
	holder.visible = false
	return holder


func set_knife(data: WeaponData) -> void:
	if _knife != null:
		_knife.queue_free()
	_knife = _prop(data.load_model(), Vector3(0, -data.grip.y, data.grip.x))
	_fov = 0.0


func set_agent(agent: AgentData) -> void:
	_agent = agent
	var target_arms := agent.arms_path if agent != null and agent.arms_path != "" else DEFAULT_ARMS_PATH
	_rebuild_arms(target_arms)
	if agent != null and not _is_canonical_arms:
		set_sleeve_color(agent.sleeve_color)


func set_weapon(data: WeaponData, instant := false, att: AttachmentData = null) -> void:
	_reload_left = 0.0
	_inspect_left = 0.0
	_action_left = 0.0
	_swing_left = 0.0
	if not is_instance_valid(gun) or gun.data != data or (att != null and gun.attachments != att):
		_show_gun(data, att)
	_draw_total = clampf(data.draw_time * 0.5, 0.25, 0.55)
	_draw_left = 0.0 if instant else _draw_total


func fire(data: WeaponData) -> void:
	_inspect_left = 0.0
	var strength := data.recoil
	var damp := lerpf(1.0, 0.55, aim_blend)
	_offset_speed += Vector3(randf_range(-0.12, 0.12), 0.1, 1.05 + strength * 0.5) * damp
	_tilt_speed += Vector3(1.5 + strength * 1.6, randf_range(-0.8, 0.8), randf_range(-1.6, 1.6)) * damp
	gun.fire_flash(true)
	if data.pump_action:
		_action_total = maxf(data.seconds_per_shot() * 0.85, PUMP_TIME)
		_action_left = _action_total


func is_cycling() -> bool:
	return _action_left > 0.0 and is_instance_valid(gun) and gun.data.kind == WeaponData.Kind.SNIPER


func reload(seconds: float, empty := false) -> void:
	_inspect_left = 0.0
	_reload_empty = empty
	_reload_left = seconds
	_reload_total = seconds


func cancel_reload() -> void:
	_reload_left = 0.0


func melee() -> void:
	_inspect_left = 0.0
	_melee_left = MELEE_TIME


func swing(seconds: float, heavy: bool) -> void:
	_inspect_left = 0.0
	_swing = 2 if heavy else (1 if _swing == 0 else 0)
	_swing_total = seconds
	_swing_left = seconds


func hold_grenade(kind: int) -> void:
	_inspect_left = 0.0
	_grenade = kind
	_cocked = true


func throw_grenade() -> void:
	_cocked = false
	_throw_left = THROW_TIME


func cancel_grenade() -> void:
	_cocked = false


func inspect() -> void:
	if _reload_left <= 0.0 and _draw_left <= 0.0 and not _cocked:
		_inspect_left = INSPECT_TIME


func land(speed: float) -> void:
	_offset_speed.y -= clampf(speed * 0.14, 0.0, 1.4)
	_tilt_speed.x -= clampf(speed * 0.2, 0.0, 2.0)


func muzzle_position() -> Vector3:
	return _in_world(gun.to_global(gun.muzzle_point))


func ejector_position() -> Vector3:
	return _in_world(gun.to_global(gun.ejector_point))


func _in_world(point: Vector3) -> Vector3:
	var camera := get_parent() as Node3D
	if camera == null:
		return point
	var local := camera.to_local(point)
	var scale_ := tan(deg_to_rad(world_fov) * 0.5) / tan(deg_to_rad(maxf(_fov, 1.0)) * 0.5)
	return camera.to_global(Vector3(local.x * scale_, local.y * scale_, local.z))


func update(delta: float, look: Vector2, speed: float, aiming: bool, sprinting: bool, on_floor: bool, crouching := false) -> void:
	if not is_instance_valid(gun):
		return
	_advance_timers(delta)
	var knife := gun.data.is_knife()
	var busy := _reload_left > 0.0 or _draw_left > _draw_total * 0.4 or is_cycling() or _cocked or task != Task.NONE
	aim_blend = move_toward(aim_blend, 1.0 if aiming and not busy and not knife else 0.0, delta * 6.5)
	if aiming:
		_inspect_left = 0.0
	_sprint_blend = move_toward(_sprint_blend, 1.0 if sprinting and not busy and not aiming else 0.0, delta * 5.0)
	_crouch_blend = move_toward(_crouch_blend, 1.0 if crouching else 0.0, delta * 5.0)
	_task_blend = move_toward(_task_blend, 0.0 if task == Task.NONE else 1.0, delta * 4.0)
	_cock_blend = move_toward(_cock_blend, 1.0 if _cocked else 0.0, delta * 8.0)
	var aim := smoothstep(0.0, 1.0, aim_blend)
	_set_fov(lerpf(Settings.viewmodel_vertical_fov(), AIM_FOV, aim))
	scale.x = -1.0 if Settings.left_handed else 1.0
	_step_springs(delta)
	var mirrored := Vector2(look.x * scale.x, look.y)
	_sway = _sway.lerp((mirrored / maxf(delta, 0.001) * 0.012).limit_length(0.06), 1.0 - exp(-10.0 * delta))
	if on_floor:
		_bob += speed * delta * 1.75
	var stride := minf(speed / 5.0, 1.5) * (1.0 - aim * 0.88) * Settings.view_bob
	var breathe := Time.get_ticks_msec() * 0.0014
	var bob := Vector3(cos(_bob) * 0.01, -absf(sin(_bob)) * 0.012, 0) * stride \
			+ Vector3(0, sin(breathe) * 0.0016, 0) * (1.0 - aim * 0.7)

	var claw := knife and gun.data.reverse_grip
	var hip := HIP_CLAW if claw else (HIP_KNIFE if knife else (HIP if gun.data.stock else HIP_SHORT))
	hip += gun.data.hip_offset + Settings.viewmodel_offset * 0.01 + Vector3(-0.006, 0.008, 0.012) * _crouch_blend
	var sights := Vector3(-gun.sight_point.x, -gun.sight_point.y, -gun.data.aim_distance)
	var at := hip.lerp(sights, aim)
	var rest_turn := CLAW_TURN if claw else (KNIFE_TURN if knife else Vector3(deg_to_rad(-1.0), deg_to_rad(3.0), deg_to_rad(-1.2)))
	var turn := rest_turn * (1.0 - aim)
	at += bob + _offset + Vector3(_sway.x, -_sway.y, 0) * (0.45 - aim * 0.35)
	turn += _tilt + Vector3(_sway.y * -1.0, _sway.x * 1.1, _sway.x * 1.6 + cos(_bob) * 0.012 * stride) * (1.0 - aim * 0.75)

	# 0.1.0 sprint carry pose: gun tucked low and across the chest.
	var run := smoothstep(0.0, 1.0, _sprint_blend)
	at += Vector3(-0.03, -0.045, 0.03) * run
	turn += Vector3(-0.28, 0.58, 0.2) * run

	if _draw_left > 0.0:
		var raise := _draw_left / _draw_total
		at += Vector3(0.025, -0.24, 0.06) * raise * raise
		turn += Vector3(0.55, 0.4, 0.45) * raise * raise * smoothstep(0.0, 0.3, raise)

	var offhand := sin(PI * (1.0 - _melee_left / MELEE_TIME)) if _melee_left > 0.0 else 0.0
	offhand = maxf(offhand, maxf(_cock_blend, _throw_left / THROW_TIME) * 0.75)
	at += Vector3(0.05, -0.1, 0.03) * offhand
	turn += Vector3(-0.35, -0.15, -0.3) * offhand

	if _swing_left > 0.0:
		var strike := _keyed(SWINGS[_swing], 1.0 - _swing_left / _swing_total)
		at += strike[0]
		turn += strike[1]
	if _inspect_left > 0.0:
		var progress := 1.0 - _inspect_left / INSPECT_TIME
		var one := smoothstep(0.02, 0.2, progress) * (1.0 - smoothstep(0.45, 0.6, progress))
		var two := smoothstep(0.45, 0.62, progress) * (1.0 - smoothstep(0.86, 1.0, progress))
		at += Vector3(-0.045, 0.035, 0.0) * one + Vector3(-0.07, 0.02, 0.03) * two
		turn += Vector3(0.16, 0.75, 0.55) * one + Vector3(0.22, -0.55, -0.75) * two

	var put_away := smoothstep(0.0, 0.6, _task_blend)
	at += Vector3(0.04, -0.4, 0.1) * put_away
	turn += Vector3(-0.8, 0.2, 0.0) * put_away
	_pose(Transform3D(Basis.from_euler(turn), at))


func _pose(gun_at: Transform3D) -> void:
	var right := GunHold.right(gun)
	var pump := 0.0
	if _action_left > 0.0:
		var progress := 1.0 - _action_left / _action_total
		if gun.data.kind == WeaponData.Kind.SNIPER:
			right = _hold.work_bolt(gun, progress)
			gun_at = gun_at * Transform3D(Basis(Vector3.BACK, 0.1 * sin(PI * progress)), Vector3(0, -0.02, 0) * sin(PI * progress))
		else:
			pump = sin(PI * progress ** 1.6)
			gun_at = gun_at * Transform3D(Basis(Vector3.RIGHT, 0.07 * pump), Vector3(0, -0.006, 0.01) * pump)
	if _reload_left > 0.0:
		_hold.reload(gun, 1.0 - _reload_left / _reload_total, _reload_empty)
		gun_at = gun_at * _hold.tilt
		pump = maxf(pump, _hold.pump)
	else:
		_hold.rest(gun)
		if gun.data.reload_style in [WeaponData.Reload.MAGAZINE, WeaponData.Reload.TOP]:
			gun.move_magazine(Transform3D.IDENTITY)
			if _action_left <= 0.0:
				gun.set_bolt(1.0 if slide_open and not gun.data.stock else 0.0)
	var left := gun_at * _hold.left
	if gun.data.pump_action and gun.data.kind != WeaponData.Kind.SNIPER:
		gun.set_bolt(pump)
		left = gun_at * _hold.left.translated(Vector3(0, 0, pump * gun.data.bolt_travel))
	if gun.data.is_knife():
		left = Transform3D(Basis.from_euler(Vector3(0.28, 0.25, -0.55)), Vector3(-0.145, -0.155, -0.33)) * ArmIK.HANDS.left_on_grip
		_hold.fingers = ArmIK.HANDS.left_on_grip_fingers
	gun.transform = gun_at
	gun.visible = _task_blend < 0.7 and maxf(_cock_blend, _throw_left / THROW_TIME) < 0.65
	right = gun_at * right
	left = _offhand_pose(left)
	_bomb.visible = task == Task.PLANT and _task_blend > 0.25
	if _task_blend > 0.0:
		var work := _task_pose()
		right = right.interpolate_with(work[1], smoothstep(0.2, 1.0, _task_blend))
		left = left.interpolate_with(work[0], smoothstep(0.2, 1.0, _task_blend))

	if _is_canonical_arms:
		_skeleton.reset_bone_poses()
	else:
		for bone: String in ArmIK.HANDS.arms_rest:
			var index := _skeleton.find_bone(bone)
			if index >= 0:
				var rest: Transform3D = ArmIK.HANDS.arms_rest[bone]
				_skeleton.set_bone_pose_position(index, rest.origin)
				_skeleton.set_bone_pose_rotation(index, rest.basis.get_rotation_quaternion())
				_skeleton.set_bone_pose_scale(index, Vector3.ONE)
	var left_curl := 3.1 if gun.data.pistol_grip else 2.65
	var right_curl := 3.35
	if _reload_left > 0.0:
		var reload_p := 1.0 - _reload_left / _reload_total
		var curl_pulse := maxf(1.0 - absf(reload_p - 0.5) / 0.35, 0.0)
		left_curl = lerpf(2.2, 3.3, curl_pulse)
	if _cock_blend > 0.1 or _throw_left > 0.0:
		left_curl = 3.5
	if gun.data.is_knife():
		left_curl = 0.75
		right_curl = 3.9
	if _is_canonical_arms:
		_ik.set_canonical_fingers(left_curl, right_curl, gun.data.is_knife())
	else:
		_ik.set_fingers(_hold.fingers)
		_ik.set_right_fist(gun.data.is_knife())
	# Keep both hands glued to the weapon: no support-hand sliding along the handguard.
	_ik.left_slide_axis = Vector3.ZERO
	_ik.right_hand = right
	_ik.left_hand = left
	_ik.apply()


## Moves the knife so that its grip sits in the fist of the given hand target.
func _anchor_knife(left_target: Transform3D) -> void:
	if _knife == null or not is_instance_valid(gun) or gun.data == null:
		return
	var palm := _ik.palm_point(left_target, true)
	var grip := _knife.transform * Vector3(0, -gun.data.grip.y, gun.data.grip.x)
	_knife.transform = _knife.transform.translated(palm - KNIFE_GRIP_OFFSET - grip)


func _task_pose() -> Array[Transform3D]:
	var raise := smoothstep(0.2, 1.0, _task_blend)
	var tap := Time.get_ticks_msec() * 0.011
	var press := maxf(sin(tap), 0.0) ** 3 * 0.018
	var spot := Vector3(0.0, -0.36 + 0.215 * raise, -0.46)
	_bomb.transform = Transform3D(Basis.from_euler(Vector3(0.75, 0.05, 0.02)), spot + Vector3(0, -0.05, 0))
	_hold.fingers = ArmIK.HANDS.clips.reload.fingers[0]
	var key := Vector3(sin(floorf(tap / TAU) * 2.4) * 0.025, 0.035 - press, 0.035)
	var right := Transform3D(Basis.from_euler(Vector3(-0.2, 0.5, 0.0)) * Basis(Vector3.BACK, 1.2) * (ArmIK.HANDS.right_hand as Transform3D).basis,
		spot + key + Vector3(0.055, 0.02, 0.02))
	var left := Transform3D(Basis.from_euler(Vector3(0.2, -0.3, 0.0)) * (ArmIK.HANDS.clips.reload.left[0] as Transform3D).basis,
		spot + Vector3(-0.105, -0.045, 0.03))
	return [left, right]


func _keyed(keys: Array, progress: float) -> Array[Vector3]:
	for index in keys.size() - 1:
		if progress <= keys[index + 1][0]:
			var blend := smoothstep(keys[index][0], keys[index + 1][0], progress)
			return [(keys[index][1] as Vector3).lerp(keys[index + 1][1], blend), (keys[index][2] as Vector3).lerp(keys[index + 1][2], blend)]
	return [Vector3.ZERO, Vector3.ZERO]


func _set_fov(value: float) -> void:
	if absf(value - _fov) < 0.02:
		return
	_fov = value
	for material in _materials:
		if is_instance_valid(material):
			material.fov_override = value


func _advance_timers(delta: float) -> void:
	_reload_left = maxf(_reload_left - delta, 0.0)
	_melee_left = maxf(_melee_left - delta, 0.0)
	_swing_left = maxf(_swing_left - delta, 0.0)
	_throw_left = maxf(_throw_left - delta, 0.0)
	_draw_left = maxf(_draw_left - delta, 0.0)
	_inspect_left = maxf(_inspect_left - delta, 0.0)
	if _action_left > 0.0:
		var sound_at := _action_total * 0.7
		if _action_left > sound_at and _action_left - delta <= sound_at:
			Sfx.play(&"bolt" if gun.data.kind == WeaponData.Kind.SNIPER else &"pump", 1.0, -8.0)
		_action_left = maxf(_action_left - delta, 0.0)
		if _action_left <= 0.0:
			gun.set_bolt(0.0)


func update_laser(enabled: bool, world_origin: Vector3, world_dir: Vector3, skip: Array[RID]) -> void:
	if is_instance_valid(gun):
		gun.update_laser(enabled and visible and _reload_left <= 0.0 and task == Task.NONE, world_origin, world_dir, skip)


func _show_gun(data: WeaponData, att: AttachmentData = null) -> void:
	if is_instance_valid(gun):
		gun.queue_free()
	gun = WeaponModel.build(data, att)
	add_child(gun)
	_materials = _materials.filter(func(material: BaseMaterial3D) -> bool: return is_instance_valid(material) and not material.has_meta("gun"))
	for material in gun.make_first_person(maxf(_fov, Settings.viewmodel_vertical_fov())):
		material.set_meta("gun", true)
		_materials.append(material)
	_fov = 0.0
	_apply_arms_for(data)


func _step_springs(delta: float) -> void:
	var steps := maxi(ceili(delta / 0.008), 1)
	var step := delta / steps
	for i in steps:
		_offset_speed += (-_offset * 420.0 - _offset_speed * 26.0) * step
		_offset += _offset_speed * step
		_tilt_speed += (-_tilt * 330.0 - _tilt_speed * 21.0) * step
		_tilt += _tilt_speed * step


func _offhand_pose(normal: Transform3D) -> Transform3D:
	var throwing := _throw_left > 0.0 or _cock_blend > 0.0
	if _knife != null:
		_knife.visible = false
	for kind in _grenades.size():
		_grenades[kind].visible = false
	if _melee_left <= 0.0 and not throwing:
		return normal
	_hold.fingers = ArmIK.HANDS.left_on_grip_fingers
	if _melee_left > 0.0:
		var progress := 1.0 - _melee_left / MELEE_TIME
		var slash := smoothstep(0.12, 0.5, progress)
		var held := Transform3D(Basis.from_euler(Vector3(0.5, 0.35 - slash * 1.15, 0.9)),
			Vector3(-0.28, -0.07, -0.36).lerp(Vector3(0.1, -0.15, -0.5), slash))
		var blend := smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.65, 1.0, progress))
		if _knife != null:
			_knife.transform = held * Transform3D(Basis(Vector3.RIGHT, 1.35), Vector3.ZERO)
			_knife.visible = blend > 0.5
			_anchor_knife(normal.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend))
		return normal.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend)
	var progress := 1.0 - _throw_left / THROW_TIME if _throw_left > 0.0 else 0.0
	var lob := smoothstep(0.0, 0.45, progress)
	var held := Transform3D(Basis.from_euler(Vector3(1.1 - lob * 1.3, 0.1, 0.4)),
		Vector3(-0.19, -0.125, -0.39).lerp(Vector3(-0.08, -0.04, -0.6), lob))
	var blend := (1.0 - smoothstep(0.55, 1.0, progress)) if _throw_left > 0.0 else smoothstep(0.0, 1.0, _cock_blend)
	var left_target := normal.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend)
	var palm := _ik.palm_point(left_target, true)
	_grenades[_grenade].transform = Transform3D(held.basis, palm + Vector3(0.025, 0.01, -0.015))
	_grenades[_grenade].visible = blend > 0.4 and progress < 0.35
	return left_target
