class_name SoldierRig
extends Node3D
## Third-person soldier with canonical agent models, procedural gear, and a
## world-scale CS-style physics Ragdoll. Legacy soldier.glb stays available.

const SOLDIER := preload("res://assets/characters/soldier.glb")
const SOLDIER_PATH := "res://assets/characters/soldier.glb"
const ANIMATIONS := preload("res://assets/characters/soldier_anims.res")
const CANON_ANIMATIONS_PATH := "res://assets/characters/canon_soldier_anims.res"
const BOMB := preload("res://assets/weapons/c4.glb")
const MODEL_SCALE := 1.0
const WALK_SPEED := 2.2
const JOG_SPEED := 3.6
const SPRINT_SPEED := 5.4
const CROUCH_SPEED := 1.7
const THROW_TIME := 0.6
const MELEE_TIME := 0.5
const PUMP_TIME := 0.42

var gun: WeaponModel
var relaxed := false
var at_ease := false
var working := false

var _agent: AgentData
var _model: Node3D
var _loaded_model_path := ""
var _is_canonical := false
var _base_yaw := PI
var _skeleton: Skeleton3D
var _animation: AnimationPlayer
var _ik: ArmIK
var _hold := GunHold.new()
var _bomb: Node3D
var _head_bone := -1
var _ragdoll: Ragdoll
var _cloth: Array[StandardMaterial3D] = []
var _head_gear: Node3D
var _torso_gear: Node3D
var _bone_cache: Dictionary[String, int] = {}
var _scale_factor := MODEL_SCALE
var _uniform_color := Color(0.3, 0.34, 0.26)
static var _canon_lib: AnimationLibrary

var _pitch := 0.0
var _leg_yaw := 0.0
var _flinch := Vector2.ZERO
var _kick := 0.0
var _relax := 0.0
var _work := 0.0
var _dead := false
var _reload_left := 0.0
var _reload_total := 1.0
var _reload_empty := false
var _throw_left := 0.0
var _melee_left := 0.0
var _swing_left := 0.0
var _swing_total := 0.5
var _action_left := 0.0
var _action_total := PUMP_TIME


func _ready() -> void:
	_rebuild_model(_resolve_model_path())
	if _agent != null:
		if not _is_canonical:
			set_color(_agent.uniform_color)
		_build_agent_gear()


func _resolve_model_path() -> String:
	if _agent != null and _agent.model_path != "" and ResourceLoader.exists(_agent.model_path):
		return _agent.model_path
	return SOLDIER_PATH


static func _get_canon_animations() -> AnimationLibrary:
	if _canon_lib == null and ResourceLoader.exists(CANON_ANIMATIONS_PATH):
		_canon_lib = load(CANON_ANIMATIONS_PATH) as AnimationLibrary
	return _canon_lib


func _rebuild_model(target_path: String) -> void:
	_clear_ragdoll()
	_bone_cache.clear()
	_cloth.clear()
	_head_gear = null
	_torso_gear = null
	_bomb = null
	_head_bone = -1
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
		_model = null
	_loaded_model_path = target_path
	var packed: PackedScene = SOLDIER
	if target_path != SOLDIER_PATH and ResourceLoader.exists(target_path):
		var loaded := load(target_path) as PackedScene
		if loaded != null:
			packed = loaded
		else:
			_loaded_model_path = SOLDIER_PATH
	else:
		_loaded_model_path = SOLDIER_PATH
	_is_canonical = _loaded_model_path != SOLDIER_PATH
	_base_yaw = 0.0 if _is_canonical else PI
	var custom_scale := _agent.model_scale if (_agent != null and _agent.model_scale > 0.1) else MODEL_SCALE
	_model = packed.instantiate() as Node3D
	_model.scale = Vector3.ONE * custom_scale
	add_child(_model)
	_model.rotation = Vector3(0, _base_yaw, 0)
	_animation = AnimationPlayer.new()
	_model.add_child(_animation)
	_animation.root_node = _animation.get_path_to(_model)
	var lib: AnimationLibrary = _get_canon_animations() if _is_canonical else ANIMATIONS
	if lib == null:
		lib = ANIMATIONS
	_animation.add_animation_library("", lib)
	_animation.playback_default_blend_time = 0.18
	_animation.play("Idle")
	_skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_head_bone = _skeleton.find_bone("Head")
	_ik = ArmIK.new()
	_ik.max_shoulder_shift = 0.22
	_skeleton.add_child(_ik)
	_ik.setup(_skeleton, ArmIK.CANON_WRIST if _is_canonical else ArmIK.HANDS.soldier_wrist)
	_ik.place_gun = _place_gun
	_apply_hand_fingers(gun.data.is_knife() or gun.data.pistol_grip if is_instance_valid(gun) and gun.data != null else false)
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		# Skinned bounds stay at the standing T-pose; give plenty of room for ragdoll falls.
		mesh.extra_cull_margin = 3.5
		if _is_canonical or mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.resource_name == "Cloth":
				var copy := material.duplicate() as StandardMaterial3D
				copy.roughness_texture = null
				copy.roughness = 0.92
				copy.metallic = 0.0
				mesh.set_surface_override_material(surface, copy)
				_cloth.append(copy)
	if _is_canonical:
		_scale_factor = custom_scale
	else:
		_scale_factor = maxf(_skeleton.global_transform.basis.get_scale().x * 100.0, 0.8)
	_attach_bomb()
	if _agent != null:
		if not _is_canonical:
			set_color(_agent.uniform_color)
		_build_agent_gear()


func _attach_bomb() -> void:
	if _skeleton == null:
		return
	var back := BoneAttachment3D.new()
	back.bone_name = "Spine2"
	_skeleton.add_child(back)
	_bomb = BOMB.instantiate()
	var s := 1.0 if _is_canonical else 100.0
	_bomb.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.12 * s, 0.04 * s)) \
			* Transform3D(Basis.from_scale(Vector3.ONE * (0.85 * s)), Vector3.ZERO)
	_bomb.visible = false
	back.add_child(_bomb)


func _apply_hand_fingers(pistol: bool) -> void:
	if _ik == null:
		return
	if _is_canonical:
		_ik.set_canonical_fingers(1.05 if pistol else 0.78, 1.15)
	else:
		_ik.set_fingers(ArmIK.HANDS.soldier_fingers["grip" if pistol else "rest"])


func _exit_tree() -> void:
	_clear_ragdoll()


func set_agent(agent: AgentData) -> void:
	_agent = agent
	var wanted_path := _resolve_model_path()
	if _model == null:
		if is_inside_tree():
			_rebuild_model(wanted_path)
		return
	if wanted_path != _loaded_model_path:
		_rebuild_model(wanted_path)
	elif agent != null:
		if not _is_canonical and not _cloth.is_empty():
			set_color(agent.uniform_color)
		_build_agent_gear()


func set_color(color: Color) -> void:
	_uniform_color = color
	if _is_canonical:
		return
	for material in _cloth:
		material.albedo_color = color


func _bone_world(bone_name: String) -> Vector3:
	if _skeleton == null:
		return global_position
	if not _bone_cache.has(bone_name):
		_bone_cache[bone_name] = _skeleton.find_bone(bone_name)
	var idx: int = _bone_cache[bone_name]
	if idx < 0:
		return global_position
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(idx).origin


func carry_bomb(value: bool) -> void:
	if _bomb != null:
		_bomb.visible = value


func head_position() -> Vector3:
	if _dead and is_instance_valid(_ragdoll):
		return _ragdoll.head_position()
	if _skeleton != null and _head_bone >= 0:
		var pose := _skeleton.get_bone_global_pose(_head_bone)
		return _skeleton.global_transform * pose.origin + Vector3.UP * 0.08 * _scale_factor
	return global_position + Vector3.UP * 1.65


func torso_position() -> Vector3:
	if _dead and is_instance_valid(_ragdoll):
		return _ragdoll.torso_position()
	if _skeleton != null:
		return _bone_world("Spine2")
	return global_position + Vector3.UP * 1.1


func set_weapon(data: WeaponData) -> void:
	_reload_left = 0.0
	_action_left = 0.0
	_swing_left = 0.0
	if is_instance_valid(gun):
		if gun.data == data and gun.get_parent() == self:
			return
		gun.queue_free()
	gun = WeaponModel.build(data)
	add_child(gun)
	_apply_hand_fingers(data.pistol_grip or data.is_knife())


func reset() -> void:
	_dead = false
	_clear_ragdoll()
	_flinch = Vector2.ZERO
	_kick = 0.0
	_reload_left = 0.0
	_throw_left = 0.0
	_melee_left = 0.0
	_swing_left = 0.0
	_action_left = 0.0
	working = false
	if is_instance_valid(_head_gear):
		_head_gear.visible = true
	if _skeleton != null:
		_skeleton.reset_bone_poses()
	if _ik != null:
		_ik.weight = 1.0
		_ik.active = true
		_ik.twist = 0.0
	if _model != null:
		_model.rotation = Vector3(0, _base_yaw, 0)
	_leg_yaw = 0.0
	if _animation != null:
		_animation.active = true
		_animation.speed_scale = 1.0
		_animation.play("Idle", 0.0)


func start_reload(seconds: float, empty := false) -> void:
	_reload_left = seconds
	_reload_total = seconds
	_reload_empty = empty


func fire() -> void:
	_kick = 1.0
	if is_instance_valid(gun):
		gun.fire_flash(true)
		if gun.data.pump_action:
			_action_total = maxf(gun.data.seconds_per_shot() * 0.85, PUMP_TIME)
			_action_left = _action_total


func swing(seconds: float) -> void:
	_swing_total = seconds
	_swing_left = seconds


func throw_grenade() -> void:
	_throw_left = THROW_TIME


func melee() -> void:
	_melee_left = MELEE_TIME


func flinch(from: Vector3, amount: float) -> void:
	var local := to_local(from).normalized()
	var strength := clampf(amount / 35.0, 0.4, 1.15)
	_flinch += Vector2(-local.z * -0.6, local.x * -0.5) * strength
	_flinch = _flinch.limit_length(0.95)


func die(from: Vector3, hit_pos := Vector3.INF, hit_impulse := Vector3.ZERO, hit_zone := 2, base_velocity := Vector3.ZERO) -> void:
	if _dead:
		return
	_dead = true
	_reload_left = 0.0
	_throw_left = 0.0
	_melee_left = 0.0
	_swing_left = 0.0
	_action_left = 0.0
	if is_instance_valid(_head_gear):
		_head_gear.visible = false
	if _ik != null:
		_ik.weight = 0.0
		_ik.active = false
		_ik.twist = 0.0
	if _animation != null:
		_animation.stop()
		_animation.active = false
	if is_instance_valid(gun):
		gun.queue_free()
		gun = null
	var impulse := hit_impulse
	if impulse.length_squared() < 0.01:
		var away := (global_position - from) * Vector3(1, 0, 1)
		var dir := away.normalized() if away.length() > 0.05 else -global_basis.z
		impulse = dir * 4.0
	var impact_point := hit_pos if hit_pos != Vector3.INF else global_position + Vector3.UP * 1.2 * _scale_factor
	_clear_ragdoll()
	if _skeleton != null and is_inside_tree():
		_ragdoll = Ragdoll.spawn(self, _skeleton, base_velocity, impact_point, impulse, hit_zone)


func is_dead() -> bool:
	return _dead


func hold_error() -> float:
	return _ik.error() if _ik != null else 0.0


func update_motion(local_velocity: Vector3, pitch: float, crouching: bool, on_floor: bool, delta: float) -> void:
	if _model == null:
		return
	_flinch = _flinch.lerp(Vector2.ZERO, 1.0 - exp(-9.0 * delta))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-18.0 * delta))
	if _dead:
		if is_instance_valid(_ragdoll):
			_ragdoll.sync(delta)
		return
	_reload_left = maxf(_reload_left - delta, 0.0)
	_throw_left = maxf(_throw_left - delta, 0.0)
	_melee_left = maxf(_melee_left - delta, 0.0)
	_swing_left = maxf(_swing_left - delta, 0.0)
	_action_left = maxf(_action_left - delta, 0.0)
	_pitch = pitch
	var speed := Vector2(local_velocity.x, local_velocity.z).length()
	var lowered := (at_ease or (relaxed and speed > 3.0)) and _reload_left <= 0.0 and _throw_left <= 0.0
	_relax = lerpf(_relax, 1.0 if lowered else 0.0, 1.0 - exp((-5.0 if lowered else -12.0) * delta))
	_work = lerpf(_work, 1.0 if working else 0.0, 1.0 - exp(-8.0 * delta))

	var yaw := 0.0
	var backwards := false
	if speed > 0.35:
		yaw = atan2(-local_velocity.x, -local_velocity.z)
		if absf(yaw) > 1.75:
			backwards = true
			yaw = wrapf(yaw + PI, -PI, PI)
	_leg_yaw = lerp_angle(_leg_yaw, yaw, 1.0 - exp(-10.0 * delta))
	_model.rotation.y = _base_yaw + _leg_yaw

	var clip := "Idle"
	var rate := 1.0
	var is_crouching := crouching or working
	if not on_floor:
		clip = "Jump"
	elif is_crouching:
		clip = "Crouch_Fwd" if speed > 0.35 else "Crouch_Idle"
		rate = speed / CROUCH_SPEED if speed > 0.35 else 1.0
	elif speed > SPRINT_SPEED:
		clip = "Sprint"
		rate = speed / SPRINT_SPEED
	elif speed > 2.6:
		clip = "Jog_Fwd"
		rate = speed / JOG_SPEED
	elif speed > 0.35:
		clip = "Walk"
		rate = speed / WALK_SPEED
	if _animation.current_animation != clip:
		_animation.play(clip)
	_animation.speed_scale = clampf(rate, 0.65, 1.85) * (-1.0 if backwards else 1.0)
	_ik.aim_pitch = pitch
	_ik.twist = -_leg_yaw
	_ik.flinch = _flinch


func _place_gun() -> void:
	if _dead or not is_instance_valid(gun):
		return
	var right_sh := _ik.shoulder_position()
	var left_sh := _ik.left_shoulder_position()
	var mid_sh := (right_sh + left_sh) * 0.5
	var body_basis := global_basis.orthonormalized()
	var aim := body_basis * Basis(Vector3.RIGHT, _pitch + _kick * 0.04)

	if gun.data.stock:
		# Anchor grip at a physically reachable distance from the right shoulder pocket.
		var relaxed_aim := body_basis * Basis(Vector3.UP, 0.36 * _relax) \
				* Basis(Vector3.RIGHT, _pitch * (1.0 - _relax) - 0.5 * _relax + _kick * 0.04) \
				* Basis(Vector3.BACK, 0.1 * _relax)
		var grip_z := clampf(gun.data.grip.x * 0.85, 0.2, 0.25)
		var hold := Vector3(-0.045, -0.055, -grip_z + _kick * 0.03)
		gun.global_transform = Transform3D(relaxed_aim, right_sh + relaxed_aim * hold)
	elif gun.data.is_knife():
		var cut := 0.0
		var wind := 0.0
		if _swing_left > 0.0:
			var progress := 1.0 - _swing_left / _swing_total
			wind = smoothstep(0.0, 0.2, progress) * (1.0 - smoothstep(0.2, 0.45, progress))
			cut = smoothstep(0.2, 0.45, progress) * (1.0 - smoothstep(0.6, 1.0, progress))
		var turn := Basis.from_euler(Vector3(-0.45 - 0.5 * cut, 0.25 - 0.7 * wind + 0.9 * cut, 0.15 + 0.5 * cut))
		gun.global_transform = Transform3D(aim * turn, mid_sh + aim * (Vector3(0.16, -0.14, -0.28)
				+ Vector3(0.1, 0.14, 0.1) * wind + Vector3(-0.22, 0.08, -0.18) * cut))
	else:
		var pistol_aim := body_basis * Basis(Vector3.RIGHT, _pitch * (1.0 - _relax) - 0.65 * _relax + _kick * 0.1)
		gun.global_transform = Transform3D(pistol_aim, right_sh + pistol_aim * Vector3(-0.11, -0.01 + 0.06 * _relax, -0.32 + 0.06 * _relax + _kick * 0.03))

	if _reload_left > 0.0:
		_hold.reload(gun, 1.0 - _reload_left / _reload_total, _reload_empty)
		gun.global_transform = gun.global_transform * Transform3D.IDENTITY.interpolate_with(_hold.tilt, 0.75)
	else:
		_hold.rest(gun)

	var gun_xf := gun.global_transform
	var right_target := gun_xf * GunHold.right(gun)
	var left_target := gun_xf * _hold.left
	if gun.data.is_knife():
		left_target = Transform3D(body_basis * Basis.from_euler(Vector3(0.7, -0.5, -0.4)),
				mid_sh + body_basis * Vector3(-0.14, -0.18, -0.28)) * ArmIK.HANDS.left_on_grip
	elif _action_left > 0.0:
		var progress := 1.0 - _action_left / _action_total
		if gun.data.kind == WeaponData.Kind.SNIPER:
			right_target = gun_xf * _hold.work_bolt(gun, progress)
		else:
			var pump := sin(PI * progress ** 1.6)
			gun.set_bolt(pump)
			left_target = gun_xf * _hold.left.translated(Vector3(0, 0, pump * gun.data.bolt_travel))

	if _throw_left > 0.0:
		var progress := 1.0 - _throw_left / THROW_TIME
		var lob := smoothstep(0.35, 0.65, progress)
		var blend := smoothstep(0.0, 0.2, progress) * (1.0 - smoothstep(0.75, 1.0, progress))
		var reach := Vector3(-0.3, 0.12, 0.08).lerp(Vector3(-0.1, 0.16, -0.4), lob)
		var held := Transform3D(body_basis * Basis(Vector3.RIGHT, 1.2 - lob * 1.8), mid_sh + body_basis * reach)
		left_target = left_target.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend)
	elif _melee_left > 0.0:
		var progress := 1.0 - _melee_left / MELEE_TIME
		var slash := smoothstep(0.2, 0.55, progress)
		var blend := smoothstep(0.0, 0.15, progress) * (1.0 - smoothstep(0.7, 1.0, progress))
		var reach := Vector3(-0.36, 0.05, -0.18).lerp(Vector3(0.14, -0.02, -0.52), slash)
		var held := Transform3D(body_basis * Basis(Vector3.UP, 0.6 - slash * 1.4), mid_sh + body_basis * reach)
		left_target = left_target.interpolate_with(held * ArmIK.HANDS.left_on_grip, blend)

	if _work > 0.01:
		var work_r := Transform3D(body_basis * Basis(Vector3.BACK, -0.2) * Basis(Vector3.UP, 1.2), global_position + body_basis * Vector3(0.13, 0.42, -0.45))
		var work_l := Transform3D(body_basis * Basis(Vector3.BACK, 0.2) * Basis(Vector3.UP, -1.2), global_position + body_basis * Vector3(-0.13, 0.42, -0.47))
		right_target = right_target.interpolate_with(work_r, _work)
		left_target = left_target.interpolate_with(work_l, _work)
		gun.visible = _work < 0.4
	else:
		gun.visible = true

	_ik.left_slide_axis = Vector3.ZERO
	_ik.right_hand = right_target
	_ik.left_hand = left_target


func _clear_ragdoll() -> void:
	if is_instance_valid(_ragdoll):
		_ragdoll.queue_free()
	_ragdoll = null


func _build_agent_gear() -> void:
	if _skeleton == null or _agent == null:
		return
	for old in _skeleton.find_children("FactionHeadGear*", "BoneAttachment3D", false, false):
		old.queue_free()
	for old in _skeleton.find_children("FactionTorsoGear*", "BoneAttachment3D", false, false):
		old.queue_free()
	_head_gear = null
	_torso_gear = null
	var head_attach := BoneAttachment3D.new()
	head_attach.name = "FactionHeadGear"
	head_attach.bone_name = "Head"
	_skeleton.add_child(head_attach)
	_head_gear = Node3D.new()
	head_attach.add_child(_head_gear)

	var torso_attach := BoneAttachment3D.new()
	torso_attach.name = "FactionTorsoGear"
	torso_attach.bone_name = "Spine2"
	_skeleton.add_child(torso_attach)
	_torso_gear = Node3D.new()
	torso_attach.add_child(_torso_gear)

	# Canonical agent GLBs use 1.0 meter bone coordinates; legacy soldier.glb uses 0.01 armature scale (100x bone space).
	var s := 1.0 if _is_canonical else 100.0
	var fwd := -1.0 if _is_canonical else 1.0
	var is_sas := _agent.team == AgentData.Team.CT
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = _agent.helmet_color
	dark_mat.roughness = 0.68
	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = _agent.accent_color
	accent_mat.roughness = 0.45
	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = Color(0.12, 0.30, 0.48) if is_sas else Color(0.78, 0.50, 0.18)
	lens_mat.metallic = 0.72
	lens_mat.roughness = 0.18
	var style := _agent.gear_style

	if is_sas:
		var visor := BoxMesh.new()
		visor.size = Vector3(0.16 * s, 0.048 * s, 0.055 * s)
		visor.material = lens_mat
		var visor_m := MeshInstance3D.new()
		visor_m.mesh = visor
		visor_m.position = Vector3(0, 0.075 * s, 0.092 * s * fwd)
		_head_gear.add_child(visor_m)

		var comms := CylinderMesh.new()
		comms.top_radius = 0.026 * s
		comms.bottom_radius = 0.026 * s
		comms.height = 0.036 * s
		comms.material = dark_mat
		var comms_m := MeshInstance3D.new()
		comms_m.mesh = comms
		comms_m.rotation.z = PI * 0.5
		comms_m.position = Vector3(0.095 * s, 0.07 * s, 0.005 * s * fwd)
		_head_gear.add_child(comms_m)

		if style == "sas_vanguard":
			# Quad-tube panoramic NVG mount + IR strobe
			for ox: float in [-0.045, -0.016, 0.016, 0.045]:
				var tube := CylinderMesh.new()
				tube.top_radius = 0.012 * s
				tube.bottom_radius = 0.013 * s
				tube.height = 0.055 * s
				tube.material = dark_mat
				var tm := MeshInstance3D.new()
				tm.mesh = tube
				tm.rotation.x = PI * 0.5
				tm.position = Vector3(ox * s, 0.135 * s, 0.115 * s * fwd)
				_head_gear.add_child(tm)
		elif style == "sas_eod":
			# EOD blast collar + rear radio antenna pack
			var collar := CylinderMesh.new()
			collar.top_radius = 0.145 * s
			collar.bottom_radius = 0.165 * s
			collar.height = 0.075 * s
			collar.material = dark_mat
			var cm := MeshInstance3D.new()
			cm.mesh = collar
			cm.position = Vector3(0, 0.18 * s, 0.0)
			_torso_gear.add_child(cm)
			var pack := BoxMesh.new()
			pack.size = Vector3(0.22 * s, 0.26 * s, 0.10 * s)
			pack.material = dark_mat
			var pm := MeshInstance3D.new()
			pm.mesh = pack
			pm.position = Vector3(0, 0.05 * s, -0.145 * s * fwd)
			_torso_gear.add_child(pm)
		elif style == "sas_heavy":
			# Heavy breach backpack + chest trauma plate
			var hpack := BoxMesh.new()
			hpack.size = Vector3(0.25 * s, 0.30 * s, 0.13 * s)
			hpack.material = dark_mat
			var hpm := MeshInstance3D.new()
			hpm.mesh = hpack
			hpm.position = Vector3(0, 0.04 * s, -0.155 * s * fwd)
			_torso_gear.add_child(hpm)
		elif style == "sas_recon":
			# Marksman rangefinder hood + antenna whip
			var whip := CylinderMesh.new()
			whip.top_radius = 0.004 * s
			whip.bottom_radius = 0.005 * s
			whip.height = 0.34 * s
			whip.material = dark_mat
			var wm := MeshInstance3D.new()
			wm.mesh = whip
			wm.position = Vector3(-0.10 * s, 0.24 * s, -0.13 * s * fwd)
			_torso_gear.add_child(wm)

		var patch := BoxMesh.new()
		patch.size = Vector3(0.095 * s, 0.036 * s, 0.018 * s)
		patch.material = accent_mat
		var patch_m := MeshInstance3D.new()
		patch_m.mesh = patch
		patch_m.position = Vector3(0, 0.08 * s, 0.132 * s * fwd)
		_torso_gear.add_child(patch_m)
	else:
		var band := BoxMesh.new()
		band.size = Vector3(0.175 * s, 0.045 * s, 0.185 * s)
		band.material = accent_mat
		var band_m := MeshInstance3D.new()
		band_m.mesh = band
		band_m.position = Vector3(0, 0.115 * s, 0.0)
		_head_gear.add_child(band_m)

		var goggle := BoxMesh.new()
		goggle.size = Vector3(0.15 * s, 0.04 * s, 0.048 * s)
		goggle.material = lens_mat
		var goggle_m := MeshInstance3D.new()
		goggle_m.mesh = goggle
		goggle_m.position = Vector3(0, 0.082 * s, 0.092 * s * fwd)
		_head_gear.add_child(goggle_m)

		if style == "guerrilla_sapper":
			# Demolition backpack + strapped C4 blocks
			var dpack := BoxMesh.new()
			dpack.size = Vector3(0.24 * s, 0.28 * s, 0.13 * s)
			dpack.material = dark_mat
			var dpm := MeshInstance3D.new()
			dpm.mesh = dpack
			dpm.position = Vector3(0, 0.04 * s, -0.15 * s * fwd)
			_torso_gear.add_child(dpm)
			var c4b := BoxMesh.new()
			c4b.size = Vector3(0.08 * s, 0.12 * s, 0.045 * s)
			c4b.material = accent_mat
			var c4m := MeshInstance3D.new()
			c4m.mesh = c4b
			c4m.position = Vector3(0.07 * s, 0.03 * s, 0.14 * s * fwd)
			_torso_gear.add_child(c4m)
		elif style == "guerrilla_nomad":
			# Desert shoulder scarf mantle + sling pouch
			var mantle := CylinderMesh.new()
			mantle.top_radius = 0.135 * s
			mantle.bottom_radius = 0.175 * s
			mantle.height = 0.085 * s
			mantle.material = accent_mat
			var mm := MeshInstance3D.new()
			mm.mesh = mantle
			mm.position = Vector3(0, 0.175 * s, 0.0)
			_torso_gear.add_child(mm)
		elif style == "guerrilla_raider":
			# Rooftop sniper radio pack + spare mag pouch
			var spack := BoxMesh.new()
			spack.size = Vector3(0.20 * s, 0.24 * s, 0.10 * s)
			spack.material = dark_mat
			var spm := MeshInstance3D.new()
			spm.mesh = spack
			spm.position = Vector3(0, 0.05 * s, -0.14 * s * fwd)
			_torso_gear.add_child(spm)
		else:
			var rig_mesh := BoxMesh.new()
			rig_mesh.size = Vector3(0.26 * s, 0.055 * s, 0.22 * s)
			rig_mesh.material = dark_mat
			var rig_m := MeshInstance3D.new()
			rig_m.mesh = rig_mesh
			rig_m.rotation.z = 0.42
			rig_m.position = Vector3(0, 0.04 * s, 0.01 * s * fwd)
			_torso_gear.add_child(rig_m)
