extends SceneTree


func _init() -> void:
	var packed := load("res://assets/characters/arms.glb") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	var skel := inst.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	print("arms.glb skeleton global scale: ", skel.global_transform.basis.get_scale())
	print("arms.glb skeleton global origin: ", skel.global_transform.origin)
	var hand := skel.find_bone("RightHand")
	print("RightHand global rest: ", skel.get_bone_global_rest(hand))
	var fore := skel.find_bone("RightForeArm")
	print("RightForeArm global rest: ", skel.get_bone_global_rest(fore))
	var index := skel.find_bone("RightHandIndex1")
	print("RightHandIndex1 global rest: ", skel.get_bone_global_rest(index))
	inst.queue_free()
	quit()
