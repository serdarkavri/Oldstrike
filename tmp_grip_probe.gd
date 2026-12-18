extends SceneTree


func _init() -> void:
	_probe("res://assets/characters/arms.glb")
	for file in ["arms_ct_fg.glb", "arms_ct_gear.glb", "arms_ct_suit.glb", "arms_ct_soldier.glb",
			"arms_t_balaclava.glb", "arms_t_enforcer.glb", "arms_t_stalker.glb", "arms_t_insurgent.glb"]:
		var path: String = "res://assets/characters/agents/" + file
		if ResourceLoader.exists(path):
			_probe(path)
	quit()


func _probe(path: String) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		print("!! ", path)
		return
	var inst := packed.instantiate()
	var found := inst.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		print("!! no skeleton ", path)
		inst.queue_free()
		return
	var skel := found[0] as Skeleton3D
	var scale_v := skel.global_transform.basis.get_scale()
	print("== ", path, " scale=", scale_v, " bones=", skel.get_bone_count())
	for side: String in ["Right", "Left"]:
		var hand := skel.find_bone(side + "Hand")
		var middle := skel.find_bone(side + "HandMiddle1")
		var thumb := skel.find_bone(side + "HandThumb1")
		if hand < 0 or middle < 0 or thumb < 0:
			print("   ", side, " missing bones")
			continue
		var hand_rest := skel.get_bone_rest(hand)
		var to_local := hand_rest.basis.inverse()
		var middle_dir := (to_local * skel.get_bone_rest(middle).origin).normalized()
		var thumb_dir := (to_local * skel.get_bone_rest(thumb).origin).normalized()
		var knuckles := Vector3.ZERO
		var count := 0
		for finger: String in ["Index1", "Middle1", "Ring1", "Pinky1"]:
			var idx := skel.find_bone(side + "Hand" + finger)
			if idx >= 0:
				knuckles += to_local * skel.get_bone_rest(idx).origin
				count += 1
		knuckles /= float(count)
		var normal := middle_dir.cross(thumb_dir).normalized()
		var curl_axis := normal.cross(middle_dir).normalized()
		var s := scale_v.x
		print("   ", side,
				" finger=", middle_dir, " thumb=", thumb_dir,
				" palm_normal=", normal, " curl_axis=", curl_axis)
		print("      palm_offset_local=", knuckles * s,
				" len=", knuckles.length() * s)
	inst.queue_free()
