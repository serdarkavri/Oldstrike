extends SceneTree


func _init() -> void:
	_probe_hands()
	_probe_rigs()


func _probe_hands() -> void:
	var hands: Resource = load("res://assets/characters/hand_motion.res")
	print("== hand_motion.res")
	print("  right_hand: ", hands.get("right_hand"))
	print("  left_on_grip: ", hands.get("left_on_grip"))
	print("  arms_root: ", hands.get("arms_root"))
	var rest: Dictionary = hands.get("arms_rest")
	print("  arms_rest bones: ", rest.size(), " -> ", rest.keys())
	var clips: Dictionary = hands.get("clips")
	print("  clips: ", clips.keys())


func _probe_rigs() -> void:
	var paths := ["res://assets/characters/arms.glb"]
	var dir := DirAccess.open("res://assets/characters/agents")
	for file in dir.get_files():
		if file.ends_with(".glb") and file.begins_with("arms_"):
			paths.append("res://assets/characters/agents/" + file)
	for path in paths:
		var packed := load(path) as PackedScene
		if packed == null:
			print("!! cannot load ", path)
			continue
		var inst := packed.instantiate()
		var found := inst.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			print("!! no skeleton in ", path)
			inst.queue_free()
			continue
		var skel := found[0] as Skeleton3D
		print("== ", path, " bones=", skel.get_bone_count())
		for i in skel.get_bone_count():
			var bone := skel.get_bone_name(i)
			if bone.contains("Hand") or bone.ends_with("Arm") or bone.contains("ForeArm"):
				var rest := skel.get_bone_rest(i)
				print("   ", i, " ", bone, " parent=", skel.get_bone_parent(i),
						" rest_origin=", rest.origin, " rest_basis_x=", rest.basis.x,
						" y=", rest.basis.y, " z=", rest.basis.z)
		inst.queue_free()
	quit()
