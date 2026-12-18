extends SceneTree


func _init() -> void:
	var hands: Resource = load("res://assets/characters/hand_motion.res")
	var rest: Dictionary = hands.get("arms_rest")
	var pose: Dictionary = hands.get("left_on_grip_fingers")
	var hand: Transform3D = rest["LeftHand"]
	var inv := hand.basis.orthonormalized().inverse()
	var finger_dir := ((inv * (rest["LeftHandMiddle1"] as Transform3D).origin)).normalized()
	for finger: String in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		var chain := Basis.IDENTITY
		var rest_a := Basis.IDENTITY
		for k in [1, 2, 3]:
			var bname: String = "LeftHand" + finger + str(k)
			var q: Quaternion = pose[bname]
			chain = chain * Basis(q)
			rest_a = rest_a * (rest[bname] as Transform3D).basis.orthonormalized()
			print("  ", bname, " pose q=", q, " rest basis=", (rest[bname] as Transform3D).basis)
		var delta := chain * rest_a.inverse()
		var qd := delta.get_rotation_quaternion()
		var v := Vector3(qd.x, qd.y, qd.z)
		var ang := 2.0 * atan2(v.length(), qd.w)
		var axis := v.normalized() if v.length() > 0.00001 else Vector3.ZERO
		print(finger, " angle_deg=", rad_to_deg(ang), " axis=", axis)
		print("   finger_dir posed -> ", delta * finger_dir)
	# Also reload fingers[0] for comparison.
	var clips: Dictionary = hands.get("clips")
	var rf: Dictionary = clips["reload"].fingers[0]
	print("reload fingers[0] sample Middle1=", rf["LeftHandMiddle1"], " rest=", (rest["LeftHandMiddle1"] as Transform3D).basis)
	quit()
