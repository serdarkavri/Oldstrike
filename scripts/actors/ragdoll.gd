class_name Ragdoll
extends Node3D
## World-scale (1:1) articulated physics ragdoll ported from oldstrike-debug.
## Drives the Mixamo Skeleton3D directly with world-space RigidBody3D parts and
## ConeTwistJoint3D joints, so it cannot inherit the 0.01 armature scale glitch.
## Tuned for CS-style collapse: the body drops where it stood, weapons and
## helmet separate, and the corpse settles quickly.

## [bone_name, child_bone_for_axis, parent_body_name, radius, mass, swing_rad, twist_rad]
const PARTS: Array[Array] = [
	["Hips", "Spine2", "", 0.14, 15.0, 0.0, 0.0],
	["Spine2", "Neck", "Hips", 0.16, 22.0, 0.55, 0.35],
	["Head", "HeadTop_End", "Spine2", 0.115, 5.0, 0.75, 0.55],
	["LeftArm", "LeftForeArm", "Spine2", 0.07, 3.2, 1.15, 0.65],
	["LeftForeArm", "LeftHand", "LeftArm", 0.06, 2.2, 1.1, 0.35],
	["RightArm", "RightForeArm", "Spine2", 0.07, 3.2, 1.15, 0.65],
	["RightForeArm", "RightHand", "RightArm", 0.06, 2.2, 1.1, 0.35],
	["LeftUpLeg", "LeftLeg", "Hips", 0.095, 7.5, 0.95, 0.4],
	["LeftLeg", "LeftFoot", "LeftUpLeg", 0.075, 4.5, 1.05, 0.25],
	["RightUpLeg", "RightLeg", "Hips", 0.095, 7.5, 0.95, 0.4],
	["RightLeg", "RightFoot", "RightUpLeg", 0.075, 4.5, 1.05, 0.25],
]

var _skeleton: Skeleton3D
var _bodies: Dictionary[String, RigidBody3D] = {}
var _bone_ids: Dictionary[String, int] = {}
## Basis of the bone in its driving RigidBody's local space at start (zero pop).
var _bone_in_body: Dictionary[String, Basis] = {}
## Offset from RigidBody centre back to the bone's joint pivot in body local space.
var _pivot_in_body: Dictionary[String, Vector3] = {}
var _age := 0.0
var _settled := false
var _scale_factor := 1.0
var _rest_torso := Vector3.ZERO
var _rest_head := Vector3.ZERO


static func spawn(parent: Node, skeleton: Skeleton3D, base_velocity: Vector3, hit_pos: Vector3,
		hit_impulse: Vector3, hit_zone: Variant = &"chest") -> Ragdoll:
	var rag := Ragdoll.new()
	rag.top_level = true
	rag._skeleton = skeleton
	parent.add_child(rag)
	return rag._build(base_velocity, hit_pos, hit_impulse, _normalize_zone(hit_zone))


static func _normalize_zone(zone: Variant) -> StringName:
	if zone is StringName:
		return zone
	if zone is String:
		return StringName(zone)
	var code := int(zone)
	match code:
		1: return &"head"
		2: return &"chest"
		3: return &"stomach"
		4: return &"limb"
		5: return &"burn"
	return &"chest"


func _build(base_velocity: Vector3, hit_pos: Vector3, hit_impulse: Vector3, hit_zone: StringName) -> Ragdoll:
	var skel_xf := _skeleton.global_transform
	var skel_rot := skel_xf.basis.orthonormalized()
	var raw_scale := skel_xf.basis.get_scale().x
	_scale_factor = clampf(raw_scale * 100.0 if raw_scale < 0.1 else raw_scale, 0.8, 1.6)
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.02

	for spec in PARTS:
		var bone_name: String = spec[0]
		var child_name: String = spec[1]
		var radius: float = (spec[3] as float) * _scale_factor
		var mass_kg: float = spec[4]
		var idx := _skeleton.find_bone(bone_name)
		var child_idx := _skeleton.find_bone(child_name)
		if idx < 0:
			continue
		_bone_ids[bone_name] = idx
		var pose := _skeleton.get_bone_global_pose(idx)
		var start_w := skel_xf * pose.origin
		var end_w := skel_xf * _skeleton.get_bone_global_pose(child_idx).origin if child_idx >= 0 else start_w + Vector3.UP * 0.2 * _scale_factor
		var seg := end_w - start_w
		var length := clampf(seg.length(), 0.14 * _scale_factor, 0.55 * _scale_factor)
		var axis := seg.normalized() if seg.length() > 0.01 else Vector3.UP
		var mid := start_w + axis * (length * 0.5)
		# Lift slightly above floor so feet/legs don't start penetrating y=0.
		if mid.y < radius + 0.02:
			mid.y = radius + 0.02

		var body := RigidBody3D.new()
		body.mass = mass_kg
		body.collision_layer = 0
		body.collision_mask = 1
		body.physics_material_override = mat
		body.linear_damp = 2.4
		body.angular_damp = 4.0
		body.continuous_cd = false
		body.can_sleep = true

		var body_basis := _basis_y_along(axis)
		body.global_transform = Transform3D(body_basis, mid)
		var col := CollisionShape3D.new()
		if bone_name == "Head":
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			col.shape = sphere
		else:
			var cap := CapsuleShape3D.new()
			cap.radius = radius
			cap.height = maxf(length, radius * 2.1)
			col.shape = cap
		body.add_child(col)
		add_child(body)
		_bodies[bone_name] = body

		var bone_world_basis := (skel_rot * pose.basis.orthonormalized()).orthonormalized()
		_bone_in_body[bone_name] = body_basis.inverse() * bone_world_basis
		_pivot_in_body[bone_name] = body_basis.inverse() * (start_w - mid)

		# CS-style collapse: keep almost no run/jump momentum so the body falls in place.
		var carry := Vector3(base_velocity.x, 0.0, base_velocity.z) * 0.06
		body.linear_velocity = carry + Vector3(randf_range(-0.08, 0.08), randf_range(-0.02, 0.05), randf_range(-0.08, 0.08))

	# Link bodies with ConeTwistJoint3D at each child's anatomical joint pivot.
	for spec in PARTS:
		var bone_name: String = spec[0]
		var parent_name: String = spec[2]
		if parent_name == "" or not _bodies.has(bone_name) or not _bodies.has(parent_name):
			continue
		var child_body := _bodies[bone_name]
		var parent_body := _bodies[parent_name]
		var joint := ConeTwistJoint3D.new()
		var joint_pos := child_body.global_transform * _pivot_in_body[bone_name]
		joint.global_transform = Transform3D(child_body.global_basis, joint_pos)
		joint.node_a = parent_body.get_path()
		joint.node_b = child_body.get_path()
		joint.swing_span = spec[5]
		joint.twist_span = spec[6]
		joint.softness = 0.85
		joint.relaxation = 0.85
		add_child(joint)

	_apply_hit_impulse(hit_pos, hit_impulse, hit_zone)
	return self


func _apply_hit_impulse(hit_pos: Vector3, hit_impulse: Vector3, hit_zone: StringName) -> void:
	if hit_impulse.length_squared() < 0.001:
		return
	var strength := hit_impulse.length()
	var dir := hit_impulse / strength
	# Explosive / heavy blast launches the whole ragdoll; bullets keep it in place.
	if hit_zone == &"burn" or strength > 95.0:
		var launch := clampf(strength * 0.055, 1.5, 7.0)
		for bone_name in _bodies:
			var body := _bodies[bone_name]
			body.linear_velocity += (dir + Vector3.UP * 0.35).normalized() * launch
		return

	var target_name := "Spine2"
	match hit_zone:
		&"head":
			target_name = "Head"
		&"chest":
			target_name = "Spine2"
		&"stomach":
			target_name = "Hips"
		&"limb":
			target_name = "LeftUpLeg" if randf() < 0.5 else "RightUpLeg"

	var primary := _bodies.get(target_name, _bodies.get("Spine2")) as RigidBody3D
	if primary != null:
		var offset := (hit_pos - primary.global_position).limit_length(0.18)
		# CS feel: a short snap on the hit zone, almost no sliding across the floor.
		var main_push := clampf(strength, 2.0, 16.0)
		if hit_zone == &"head":
			primary.apply_impulse((dir + Vector3.UP * 0.1).normalized() * main_push * 0.24, offset)
			var chest := _bodies.get("Spine2") as RigidBody3D
			if chest != null:
				chest.apply_central_impulse((dir + Vector3.UP * 0.05).normalized() * main_push * 0.18)
		else:
			primary.apply_impulse((dir + Vector3.UP * 0.08).normalized() * main_push * 0.34, offset)
			var hips := _bodies.get("Hips") as RigidBody3D
			if hips != null and hips != primary:
				hips.apply_central_impulse(dir * main_push * 0.06)


func sync(delta: float) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton) or _settled:
		return
	_age += delta
	var skel_inv := _skeleton.global_transform.affine_inverse()
	var skel_rot_inv := _skeleton.global_transform.basis.orthonormalized().inverse()
	var total_speed := 0.0

	# 1. Drive Hips position + rotation first, then upper/lower limbs.
	if _bodies.has("Hips"):
		var hips_body := _bodies["Hips"]
		total_speed += hips_body.linear_velocity.length()
		var pivot_w := hips_body.global_transform * _pivot_in_body["Hips"]
		var bone_rot_w := hips_body.global_basis.orthonormalized() * _bone_in_body["Hips"]
		_skeleton.set_bone_global_pose(_bone_ids["Hips"],
				Transform3D(skel_rot_inv * bone_rot_w, skel_inv * pivot_w))

	# 2. Interpolate Spine & Spine1 smoothly between Hips and Spine2.
	if _bodies.has("Hips") and _bodies.has("Spine2"):
		var hips_q := _skeleton.get_bone_global_pose(_bone_ids["Hips"]).basis.orthonormalized().get_rotation_quaternion()
		var chest_body := _bodies["Spine2"]
		var chest_rot_s := skel_rot_inv * (chest_body.global_basis.orthonormalized() * _bone_in_body["Spine2"])
		var chest_q := chest_rot_s.orthonormalized().get_rotation_quaternion()
		for pair: Array in [["Spine", 0.33], ["Spine1", 0.66]]:
			var idx := _skeleton.find_bone(pair[0])
			if idx >= 0:
				var p := _skeleton.get_bone_global_pose(idx)
				p.basis = Basis(hips_q.slerp(chest_q, pair[1]))
				_skeleton.set_bone_global_pose(idx, p)

	# 3. Drive remaining physical bones (rotation only so connected limbs never stretch apart).
	for spec in PARTS:
		var bone_name: String = spec[0]
		if bone_name == "Hips" or not _bodies.has(bone_name):
			continue
		var body := _bodies[bone_name]
		total_speed += body.linear_velocity.length()
		var idx := _bone_ids[bone_name]
		var pose := _skeleton.get_bone_global_pose(idx)
		pose.basis = skel_rot_inv * (body.global_basis.orthonormalized() * _bone_in_body[bone_name])
		_skeleton.set_bone_global_pose(idx, pose)

	# 4. Smooth Neck between Spine2 and Head.
	var neck_idx := _skeleton.find_bone("Neck")
	if neck_idx >= 0 and _bone_ids.has("Spine2") and _bone_ids.has("Head"):
		var c_q := _skeleton.get_bone_global_pose(_bone_ids["Spine2"]).basis.orthonormalized().get_rotation_quaternion()
		var h_q := _skeleton.get_bone_global_pose(_bone_ids["Head"]).basis.orthonormalized().get_rotation_quaternion()
		var np := _skeleton.get_bone_global_pose(neck_idx)
		np.basis = Basis(c_q.slerp(h_q, 0.5))
		_skeleton.set_bone_global_pose(neck_idx, np)

	# Put settled corpses to rest and remove their physics parts to save CPU.
	if _age > 3.0 or (_age > 1.3 and total_speed < 0.22):
		_rest_torso = torso_position()
		_rest_head = head_position()
		_settled = true
		_bodies.clear()
		_bone_ids.clear()
		_bone_in_body.clear()
		_pivot_in_body.clear()
		for child in get_children():
			child.queue_free()


func is_settled() -> bool:
	return _settled


func body_count() -> int:
	return _bodies.size()


func torso_position() -> Vector3:
	if _bodies.has("Spine2"):
		return _bodies["Spine2"].global_position
	if _bodies.has("Hips"):
		return _bodies["Hips"].global_position
	if _settled and _rest_torso != Vector3.ZERO:
		return _rest_torso
	return global_position


func head_position() -> Vector3:
	if _bodies.has("Head"):
		return _bodies["Head"].global_position
	if _settled and _rest_head != Vector3.ZERO:
		return _rest_head
	return torso_position() + Vector3.UP * 0.2


static func _basis_y_along(up_dir: Vector3) -> Basis:
	var y := up_dir.normalized()
	var ref := Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z).orthonormalized()
