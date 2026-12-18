extends SceneTree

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


func _init() -> void:
	var hands: Resource = load("res://assets/characters/hand_motion.res")
	var rest: Dictionary = hands.get("arms_rest")
	var grip_l: Dictionary = hands.get("left_on_grip_fingers")
	var grip_r: Dictionary = hands.get("right_hand", {}) # placeholder
	print("left_on_grip_fingers keys:", grip_l.keys())
	var clips: Dictionary = hands.get("clips")
	var reload_fingers: Dictionary = clips["reload"].fingers[0]
	print("reload fingers keys:", reload_fingers.keys())

	# Mixamo rest local rotations of finger chains (relative to parent).
	var mixamo_axes := {}
	for side in ["Left"]:
		for finger in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
			var rest_chain := Basis.IDENTITY
			var posed_chain := Basis.IDENTITY
			for k in [1, 2, 3]:
				var bname := "%sHand%s%d" % [side, finger, k]
				var t: Transform3D = rest[ bname ] if rest.has(bname) else Transform3D.IDENTITY
				rest_chain = rest_chain * t.basis.orthonormalized()
				var q: Quaternion = grip_l.get(bname, Quaternion.IDENTITY)
				posed_chain = posed_chain * Basis(q)
			var delta := posed_chain * rest_chain.inverse()
			var qd := delta.get_rotation_quaternion()
			var ax := Vector3(qd.x, qd.y, qd.z)
			var ang := 2.0 * atan2(ax.length(), absf(qd.w))
			var axis := ax.normalized() if ax.length() > 0.0001 else Vector3.ZERO
			if qd.w < 0.0:
				ang = TAU - ang
				axis = -axis
			mixamo_axes[finger] = axis
			print("mixamo ", finger, " grip delta axis=", axis, " angle_deg=", rad_to_deg(ang))

	# Canonical hands: measure like _measure_hand, plus compare curl axis.
	for file in ["arms_ct_fg.glb", "arms_ct_gear.glb", "arms_t_balaclava.glb"]:
		var packed := load("res://assets/characters/agents/" + file) as PackedScene
		var inst := packed.instantiate()
		var skel := inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for side in ["Left", "Right"]:
			var key := side.substr(0, 1)
			var hand := skel.find_bone(side + "Hand")
			var middle := skel.find_bone(side + "HandMiddle1")
			var thumb := skel.find_bone(side + "HandThumb1")
			var to_local := skel.get_bone_rest(hand).basis.inverse()
			var finger := (to_local * skel.get_bone_rest(middle).origin).normalized()
			var thumb_dir := (to_local * skel.get_bone_rest(thumb).origin).normalized()
			var normal := finger.cross(thumb_dir).normalized()
			var sign_ := -1.0 if side == "Left" else 1.0
			var local_palm := (finger.cross(thumb_dir) * sign_).normalized()
			var local_curl := local_palm.cross(finger).normalized()
			var source := Basis(finger, normal, finger.cross(normal))
			var target := Basis(REF_FRAME[key]["finger"], REF_FRAME[key]["normal"], (REF_FRAME[key]["finger"] as Vector3).cross(REF_FRAME[key]["normal"]))
			var fix := target * source.inverse()
			var curl_in_mixamo := (fix * local_curl).normalized()
			var ref_axis: Vector3 = mixamo_axes["Middle"]
			print(file, " ", side, " canonical curl_mixamo=", curl_in_mixamo, " dot(middle)=", curl_in_mixamo.dot(ref_axis),
					" dot(index)=", curl_in_mixamo.dot(mixamo_axes["Index"]))
			# Rest check for posed chain direction: print rest basis of Index1.
		inst.queue_free()
	quit()
