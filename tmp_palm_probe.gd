extends SceneTree

const STEP := 1.0 / 60.0


func _init() -> void:
	_run()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var view := ViewModel.new()
	camera.add_child(view)
	for i in 10:
		await process_frame
	view.set_agent(load("res://data/agents/ct_swat.tres"))
	for i in 10:
		await process_frame
	for id: String in ["m4a1", "usp", "deagle", "akm", "knife"]:
		var data: WeaponData = load("res://data/weapons/%s.tres" % id)
		view.set_weapon(data, true)
		for i in 40:
			view.update(STEP, Vector2.ZERO, 0.0, false, false, true, false)
			await process_frame
		var palm := view._ik.palm_position(false)
		var grip := view.gun.transform.origin
		print(id, " right palm off grip: ", (palm - grip) * 100.0, " cm  |left palm: ",
				view._ik.palm_position(true) * 100.0, " |wrist err: ", view._ik.error() * 100.0, " cm")
	quit()
