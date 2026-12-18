class_name ArmIK
extends SkeletonModifier3D
## Two-bone analytical arm IK and upper-body spine aim for Mixamo-style rigs
## (arms.glb and soldier.glb). Fixes shoulder-detachment over-reach, pole
## singularities, forearm roll twist, and mirrored left-hand viewmodel space.

const HANDS := GunHold.HANDS
const SUPPORT_POINT := GunHold.SUPPORT_POINT
const MAGAZINE_POINT := GunHold.MAGAZINE_POINT

## Hand frame of the Mixamo arms rig, measured from its rest pose: the finger
## direction, the palm normal (out of the palm) and the palm point relative to
## the wrist bone. The canonical agent arm rigs are matched to this frame, so
## every rig puts the weapon in the hand the same way.
const REF_FRAME: Dictionary = {
	"R": {
		"finger": Vector3(0.533037, 0.821995, 0.200491),
		"normal": Vector3(0.643575, -0.240076, -0.726756),
		"palm": Vector3(0.056232, 0.107249, 0.034487),
	},
	"L": {
		"finger": Vector3(-0.242013, 0.914342, 0.324667),
		"normal": Vector3(0.668366, -0.085466, 0.738906),
		"palm": Vector3(-0.031801, 0.122158, 0.053800),
	},
}
## Share of the total curl each finger joint takes.
const CURL_SHARE: Array[float] = [0.45, 0.32, 0.23]

## Wrist targets in world space (or ViewModel local space when `local_root != null`).
var right_hand := Transform3D.IDENTITY
var left_hand := Transform3D.IDENTITY
var weight := 1.0
## World-space spine corrections, in radians.
var aim_pitch := 0.0
var twist := 0.0
var flinch := Vector2.ZERO
## Called after the spine is bent and before the arms are solved, so the owner
## can place the gun relative to the shoulders.
var place_gun := Callable()
## First-person arms keep the elbow direction of their authored rest pose.
var elbows_from_pose := false
## When set (first-person ViewModel), hand targets are given in this node's
## local space so negative X mirroring (left-handed mode) never corrupts bases.
var local_root: Node3D
## Pulls the left hand along this local axis (barrel +Z) if a long handguard
## exceeds natural reach instead of detaching the shoulder.
var left_slide_axis := Vector3.ZERO
## Maximum shoulder follow distance in world metres when target exceeds arm length.
var max_shoulder_shift := 0.055

var _skeleton: Skeleton3D
var _sides: Array[Dictionary] = []
var _spine: Array[int] = []
var _world_scale := 1.0
var _solved_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func setup(skeleton: Skeleton3D, wrist_fix: Dictionary = {}) -> void:
	_skeleton = skeleton
	_spine.clear()
	_sides.clear()
	for bone: String in ["Spine", "Spine1", "Spine2"]:
		var idx := skeleton.find_bone(bone)
		if idx >= 0:
			_spine.append(idx)
	_update_scale()
	for side: String in ["Right", "Left"]:
		var key := side.substr(0, 1)
		var profile := _measure_hand(side, key)
		var fix: Basis = profile["fix"] if not profile.is_empty() else wrist_fix.get(key, Basis.IDENTITY)
		_sides.append({
			"upper": skeleton.find_bone(side + "Arm"),
			"lower": skeleton.find_bone(side + "ForeArm"),
			"hand": skeleton.find_bone(side + "Hand"),
			"fix": fix,
			"key": key,
			"profile": profile,
			"outward": 1.0 if side == "Right" else -1.0,
			"is_left": side == "Left",
		})


## Reads the hand frame of a canonical agent arm rig from its rest pose: the
## finger direction, the palm normal, the curl axis and the palm point. The
## Mixamo rigs have four finger joints and keep their own wrist correction.
func _measure_hand(side: String, key: String) -> Dictionary:
	if _skeleton == null or _skeleton.find_bone(side + "HandIndex4") >= 0:
		return {}
	var hand := _skeleton.find_bone(side + "Hand")
	var middle := _skeleton.find_bone(side + "HandMiddle1")
	var thumb := _skeleton.find_bone(side + "HandThumb1")
	if hand < 0 or middle < 0 or thumb < 0:
		return {}
	var to_local := _skeleton.get_bone_rest(hand).basis.inverse()
	var finger := (to_local * _skeleton.get_bone_rest(middle).origin).normalized()
	var thumb_dir := (to_local * _skeleton.get_bone_rest(thumb).origin).normalized()
	var normal := finger.cross(thumb_dir).normalized()
	var knuckles := Vector3.ZERO
	var count := 0
	for name: String in ["Index1", "Middle1", "Ring1", "Pinky1"]:
		var idx := _skeleton.find_bone(side + "Hand" + name)
		if idx >= 0:
			knuckles += to_local * _skeleton.get_bone_rest(idx).origin
			count += 1
	if count == 0:
		return {}
	knuckles /= float(count)
	var local_finger := _skeleton.get_bone_rest(middle).origin.normalized()
	var local_thumb := _skeleton.get_bone_rest(thumb).origin.normalized()
	var palm_sign := 1.0 if side == "Left" else -1.0
	var local_palm := (local_finger.cross(local_thumb) * palm_sign).normalized()
	var local_curl := local_finger.cross(local_palm).normalized()
	var local_thumb_curl := local_thumb.cross(local_palm).normalized()
	var ref: Dictionary = REF_FRAME[key]
	var source := Basis(finger, normal, finger.cross(normal))
	var target := Basis(ref["finger"], ref["normal"], (ref["finger"] as Vector3).cross(ref["normal"]))
	return {
		"finger": finger,
		"normal": normal,
		"curl": local_curl,
		"thumb": local_thumb_curl,
		"thumb_tuck": local_palm * (-palm_sign),
		"palm": knuckles * _world_scale,
		"fix": target * source.inverse(),
	}


func set_fingers(pose: Dictionary) -> void:
	if _skeleton == null:
		return
	for bone: String in pose:
		var idx := _skeleton.find_bone(bone)
		if idx >= 0:
			_skeleton.set_bone_pose_rotation(idx, pose[bone])


## Curls or relaxes the right index finger for knife fists vs gun trigger grip.
func set_right_fist(closed: bool) -> void:
	if _skeleton == null:
		return
	var rest_map: Dictionary = HANDS.arms_rest
	for seg: String in ["1", "2", "3"]:
		var idx := _skeleton.find_bone("RightHandIndex" + seg)
		if idx < 0:
			continue
		if closed:
			var mid_key := "RightHandMiddle" + seg
			if rest_map.has(mid_key):
				var mid: Transform3D = rest_map[mid_key]
				_skeleton.set_bone_pose_rotation(idx, mid.basis.get_rotation_quaternion())
		else:
			var idx_key := "RightHandIndex" + seg
			if rest_map.has(idx_key):
				var rest_t: Transform3D = rest_map[idx_key]
				_skeleton.set_bone_pose_rotation(idx, rest_t.basis.get_rotation_quaternion())


## Curls the fingers of canonical first-person/third-person agent arm rigs.
## The curl axis is the rig's own hand-local axis, turned into each joint's
## parent frame, and every joint keeps its rest rotation.
func set_canonical_fingers(left_curl: float, right_curl: float, closed_right_index := false) -> void:
	if _skeleton == null:
		return
	for pair: Array in [["Left", left_curl, 1], ["Right", right_curl, 0]]:
		var prefix: String = pair[0]
		var curl: float = pair[1]
		var profile: Dictionary = _sides[pair[2]].profile
		var hand_curl_axis: Vector3 = profile.get("curl", Vector3.BACK)
		var hand_thumb_axis: Vector3 = profile.get("thumb", Vector3.BACK)
		for f: String in ["Index", "Middle", "Ring", "Pinky"]:
			var amount := curl
			if f == "Index" and prefix == "Right" and not closed_right_index:
				amount = curl * 0.45
			var parent_basis := Basis.IDENTITY
			for k in 3:
				var idx := _skeleton.find_bone("%sHand%s%d" % [prefix, f, k + 1])
				if idx < 0:
					continue
				var rest_b := _skeleton.get_bone_rest(idx).basis.orthonormalized()
				var local_axis := (parent_basis.inverse() * hand_curl_axis).normalized()
				var delta_q := Quaternion(local_axis, amount * CURL_SHARE[k])
				_skeleton.set_bone_pose_rotation(idx, delta_q * rest_b.get_rotation_quaternion())
				parent_basis = parent_basis * rest_b
		var hand_tuck_axis: Vector3 = profile.get("thumb_tuck", Vector3.UP)
		var thumb_parent := Basis.IDENTITY
		for k in 3:
			var tidx := _skeleton.find_bone("%sHandThumb%d" % [prefix, k + 1])
			if tidx < 0:
				continue
			var rest_b := _skeleton.get_bone_rest(tidx).basis.orthonormalized()
			var local_axis := (thumb_parent.inverse() * hand_thumb_axis).normalized()
			var delta_q := Quaternion(local_axis, curl * 0.75 * CURL_SHARE[k])
			if k == 0:
				delta_q = Quaternion(hand_tuck_axis, -0.22 * curl) * delta_q
			_skeleton.set_bone_pose_rotation(tidx, delta_q * rest_b.get_rotation_quaternion())
			thumb_parent = thumb_parent * rest_b


## Real palm point of a solved hand, in the space of the reference root.
func palm_position(is_left: bool) -> Vector3:
	if _skeleton == null or _sides.size() < 2:
		return Vector3.ZERO
	var prefix := "Left" if is_left else "Right"
	var knuckles := Vector3.ZERO
	var count := 0
	for name: String in ["Index1", "Middle1", "Ring1", "Pinky1"]:
		var idx := _skeleton.find_bone(prefix + "Hand" + name)
		if idx >= 0:
			knuckles += _skeleton.get_bone_global_pose(idx).origin
			count += 1
	if count == 0:
		return Vector3.ZERO
	return _skeleton_to_ref() * (knuckles / float(count))


## Wrist bone of a solved hand, in the space of the reference root.
func wrist_position(is_left: bool) -> Vector3:
	if _skeleton == null or _sides.size() < 2:
		return Vector3.ZERO
	var index := 1 if is_left else 0
	return _skeleton_to_ref() * _skeleton.get_bone_global_pose(_sides[index].hand).origin


## Where the palm of a hand target sits, in the same space as the target.
func palm_point(target: Transform3D, is_left: bool) -> Vector3:
	var index := 1 if is_left else 0
	if _sides.size() <= index:
		return target.origin
	var side: Dictionary = _sides[index]
	var profile: Dictionary = side.profile
	if profile.is_empty():
		return target.origin
	return target.origin + (target.basis.orthonormalized() * (side.fix as Basis)) * (profile["palm"] as Vector3)


## Wrist target that puts the palm at `palm`, keeping the given wrist basis.
func wrist_for_palm(palm: Vector3, wrist_basis: Basis, is_left: bool) -> Transform3D:
	var index := 1 if is_left else 0
	if _sides.size() <= index:
		return Transform3D(wrist_basis, palm)
	var side: Dictionary = _sides[index]
	var profile: Dictionary = side.profile
	if profile.is_empty():
		return Transform3D(wrist_basis, palm)
	var fix := side.fix as Basis
	return Transform3D(wrist_basis, palm - (wrist_basis * fix) * (profile["palm"] as Vector3))


func _process_modification_with_delta(_delta: float) -> void:
	apply()


## Also called directly for the first-person arms, which play no animation.
func apply() -> void:
	if _skeleton == null or weight <= 0.0:
		return
	_update_scale()
	_bend_spine()
	if place_gun.is_valid():
		place_gun.call()
	_solve(_sides[0], right_hand)
	_solve(_sides[1], left_hand)


func shoulder_position() -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_sides[0].upper).origin


func left_shoulder_position() -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_sides[1].upper).origin


## Largest distance between a wrist and its solved grip target in metres, for tests.
func error() -> float:
	if _skeleton == null or _sides.size() < 2:
		return 0.0
	var worst := 0.0
	var to_ref := _skeleton_to_ref()
	for i in 2:
		var at := to_ref * _skeleton.get_bone_global_pose(_sides[i].hand).origin
		worst = maxf(worst, at.distance_to(_solved_targets[i]))
	return worst


func _update_scale() -> void:
	var xf := _skeleton_to_ref()
	_world_scale = maxf(xf.basis.get_scale().x, 0.0001)


func _skeleton_to_ref() -> Transform3D:
	if local_root != null:
		# Compute transform chain from local_root down to _skeleton without world scale distortion.
		var chain := Transform3D.IDENTITY
		var node: Node = _skeleton
		while node != null and node != local_root:
			if node is Node3D:
				chain = (node as Node3D).transform * chain
			node = node.get_parent()
		return chain
	return _skeleton.global_transform


func _bend_spine() -> void:
	if _spine.is_empty() or (is_zero_approx(aim_pitch) and is_zero_approx(twist) and flinch.is_zero_approx()):
		return
	var to_local := _skeleton.global_transform.basis.orthonormalized().inverse()
	var owner_basis := (_skeleton.owner as Node3D).get_parent_node_3d().global_basis.orthonormalized()
	var up := (to_local * Vector3.UP).normalized()
	var right := (to_local * owner_basis.x).normalized()
	var ahead := (to_local * -owner_basis.z).normalized()
	var share := weight / _spine.size()
	var turn := Quaternion(up, twist * share) * Quaternion(right, (aim_pitch * 0.7 + flinch.x) * share) \
			* Quaternion(ahead, flinch.y * share)
	for bone in _spine:
		var pose := _skeleton.get_bone_global_pose(bone)
		pose.basis = Basis(turn) * pose.basis
		_skeleton.set_bone_global_pose(bone, pose)


func _solve(side: Dictionary, target_ref: Transform3D) -> void:
	var ref_to_skel := _skeleton_to_ref().affine_inverse()
	var turn := ref_to_skel.basis.orthonormalized()
	var wanted_ref := target_ref.basis.orthonormalized() * (side.fix as Basis)
	# The wrist target points at the wrist bone. Put the palm where the Mixamo
	# arms would put it, so the weapon ends up inside the hand.
	var profile: Dictionary = side.profile
	if not profile.is_empty():
		var ref: Dictionary = REF_FRAME[side.key]
		var palm_ref := target_ref.origin + target_ref.basis * (ref["palm"] as Vector3)
		var palm_now := target_ref.origin + wanted_ref * (profile["palm"] as Vector3)
		target_ref.origin += palm_ref - palm_now
	var target := ref_to_skel * target_ref.origin
	var upper := _skeleton.get_bone_global_pose(side.upper)
	var lower := _skeleton.get_bone_global_pose(side.lower)
	var hand := _skeleton.get_bone_global_pose(side.hand)
	target = hand.origin.lerp(target, weight)
	var l1 := upper.origin.distance_to(lower.origin)
	var l2 := lower.origin.distance_to(hand.origin)
	var old_elbow := lower.origin
	var reach := (l1 + l2) * 0.985

	# If the support hand is slightly out of reach on a long gun, slide it back
	# along the handguard first before shifting the shoulder.
	if side.is_left and left_slide_axis.length_squared() > 0.001:
		var slide_dir := (turn * left_slide_axis).normalized()
		for _iter in 3:
			var over := target.distance_to(upper.origin) - reach
			if over <= 0.0:
				break
			target += slide_dir * over * 1.15

	var side_idx := 1 if side.is_left else 0
	_solved_targets[side_idx] = _skeleton_to_ref() * target

	var offset := target - upper.origin
	if offset.length() > reach:
		var excess := offset.length() - reach
		var max_shift := max_shoulder_shift / _world_scale
		var shift_len := minf(excess, max_shift)
		var shift := offset.normalized() * shift_len
		upper.origin += shift
		old_elbow += shift
		offset = target - upper.origin
		if offset.length() > reach:
			target = upper.origin + offset.normalized() * reach
			offset = target - upper.origin

	var distance := clampf(offset.length(), absf(l1 - l2) * 1.05, reach)
	var direction := offset.normalized()
	var pole := old_elbow - upper.origin
	if not elbows_from_pose:
		var frame := (_skeleton.owner as Node3D).get_parent_node_3d().global_basis.orthonormalized()
		pole = turn * (frame * Vector3(0.55 * side.outward, -1.0, 0.25))
	pole = pole - direction * pole.dot(direction)
	if pole.length_squared() < 0.0001:
		var fallback := Vector3.DOWN if absf(direction.y) < 0.9 else Vector3.RIGHT
		pole = fallback - direction * fallback.dot(direction)
	pole = pole.normalized()

	var cosine := clampf((l1 * l1 + distance * distance - l2 * l2) / (2.0 * l1 * distance), -1.0, 1.0)
	var elbow := upper.origin + direction * l1 * cosine + pole * l1 * sqrt(maxf(1.0 - cosine * cosine, 0.0))

	var old_upper_dir := (old_elbow - upper.origin).normalized()
	var new_upper_dir := (elbow - upper.origin).normalized()
	upper.basis = Basis(Quaternion(old_upper_dir, new_upper_dir)) * upper.basis
	_skeleton.set_bone_global_pose(side.upper, upper)

	lower = _skeleton.get_bone_global_pose(side.lower)
	var wrist := _skeleton.get_bone_global_pose(side.hand).origin
	var old_lower_dir := (wrist - lower.origin).normalized()
	var new_lower_dir := (target - lower.origin).normalized()
	lower.basis = Basis(Quaternion(old_lower_dir, new_lower_dir)) * lower.basis

	# Share half of the wrist roll into the forearm so wrists never twist unnaturally.
	var wanted := turn * wanted_ref
	var delta_q := (lower.basis.orthonormalized().inverse() * wanted.orthonormalized()).get_rotation_quaternion()
	var twist_axis := lower.basis.orthonormalized().inverse() * new_lower_dir
	var proj := Vector3(delta_q.x, delta_q.y, delta_q.z).dot(twist_axis)
	var twist_q := Quaternion(twist_axis.x * proj, twist_axis.y * proj, twist_axis.z * proj, delta_q.w).normalized()
	var half_twist := Quaternion.IDENTITY.slerp(twist_q, 0.45 * weight)
	lower.basis = lower.basis * Basis(half_twist)
	_skeleton.set_bone_global_pose(side.lower, lower)

	var final := _skeleton.get_bone_global_pose(side.hand)
	final.basis = final.basis.orthonormalized().slerp(wanted.orthonormalized(), weight)
	_skeleton.set_bone_global_pose(side.hand, final)


static func grip_pose(gun: WeaponModel) -> Transform3D:
	return GunHold.right(gun)


static func support_pose(gun: WeaponModel) -> Transform3D:
	return GunHold.support(gun)


static func magazine_pose(gun: WeaponModel) -> Transform3D:
	return GunHold.on_magazine(gun)
