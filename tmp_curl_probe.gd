extends SceneTree


func _init() -> void:
	var hands: Resource = load("res://assets/characters/hand_motion.res")
	var rest: Dictionary = hands.get("arms_rest")
	var pose: Dictionary = hands.get("left_on_grip_fingers")
	var hand: Transform3D = rest["LeftHand"]
	var inv := hand.basis.orthonormalized().inverse()
	# Finger rest directions and knuckle positions in Mixamo left-hand local space.
	var knuckle_sum := Vector3.ZERO
	var knuckle_n := 0
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		var p1: Vector3 = inv * (rest["LeftHand" + finger + "1"] as Transform3D).origin
		var p2: Vector3 = inv * (rest["LeftHand" + finger + "2"] as Transform3D).origin
		var local_rest: Transform3D = rest["LeftHand" + finger + "1"]
		var local2: Transform3D = rest["LeftHand" + finger + "2"]
		var fdir := (inv * (hand * local_rest * local2).origin - p1).normalized()
		print(finger, " ptr1=", p1, " fdir=", fdir)
		knuckle_sum += p1
		knuckle_n += 1
	knuckle_sum /= float(knuckle_n)
	var thumb_dir := (inv * (rest["LeftHandThumb1"] as Transform3D).origin).normalized()
	var finger_dir := ((inv * (rest["LeftHandMiddle1"] as Transform3D).origin)).normalized()
	var normal := finger_dir.cross(thumb_dir).normalized()
	print("finger_dir=", finger_dir, " thumb_dir=", thumb_dir, " normal(f x t)=", normal, " knuckles=", knuckle_sum)
	print("thumb origin=", inv * (rest["LeftHandThumb1"] as Transform3D).origin)

	# Posed finger movement vs normal.
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		var chain := Basis.IDENTITY
		for k in [1, 2, 3]:
			var bname: String = "LeftHand" + finger + str(k)
			chain = chain * Basis(pose[bname] as Quaternion)
		var rest_a := Basis.IDENTITY
		for k in [1, 2, 3]:
			var bname: String = "LeftHand" + finger + str(k)
			rest_a = rest_a * (rest[bname] as Transform3D).basis.orthonormalized()
		var delta := chain * rest_a.inverse()
		var q := delta.get_rotation_quaternion()
		var v := Vector3(q.x, q.y, q.z)
		var ang := 2.0 * atan2(v.length(), q.w)
		print(finger, " net_rot deg=", rad_to_deg(ang), " axis=", (v.normalized() if v.length() > 0.00001 else Vector3.ZERO))
		# Where does the rest finger direction go?
		var moved := delta * finger_dir
		print("    dot(moved - rest, normal)=", (moved - finger_dir).dot(normal))
	quit()
