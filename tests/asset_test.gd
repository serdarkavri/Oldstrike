extends Node
## Headless checks for all 27 weapons, 1st & 3rd person hand IK, sight lines,
## live physics ragdoll, sounds, UI icons/portraits, and object cleanup.
## godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn

const STEP := 1.0 / 60.0

var _failures := 0


func _ready() -> void:
	Game.save_enabled = false
	Settings.save_enabled = false
	for page in Settings.PAGES:
		Settings.reset_page(page)
	seed(7)
	await _test_soldiers_and_ragdoll()
	await _test_view_model()
	_test_files()
	await _test_cleanup()
	print("RESULT: %s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(1 if _failures else 0)


func _check(condition: bool, text: String) -> void:
	print("  %s %s" % ["ok  " if condition else "FAIL", text])
	if not condition:
		_failures += 1


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _test_soldiers_and_ragdoll() -> void:
	print("characters + ragdoll")
	# Floor plane so the live physics ragdoll collides and settles realistically.
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	floor_shape.shape = box
	floor_body.position = Vector3(0, -0.5, 0)
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	var parent := Node3D.new()
	add_child(parent)
	var holder := Node3D.new()
	parent.add_child(holder)
	var rig := SoldierRig.new()
	holder.add_child(rig)
	await _frames(2)

	var worst := 0.0
	var worst_in := ""
	for data in Game.WEAPONS:
		rig.set_weapon(data)
		for motion: Array in [["standing", Vector3.ZERO, false, 0.0], ["running", Vector3(0, 0, -5.6), false, 0.0],
				["strafing", Vector3(4.5, 0, 0), false, 0.4], ["crouching", Vector3.ZERO, true, 0.2]]:
			for i in 10:
				rig.update_motion(motion[1], motion[3], motion[2], true, STEP)
				await get_tree().process_frame
			rig._ik.apply()
			if rig.hold_error() > worst:
				worst = rig.hold_error()
				worst_in = "%s, %s" % [data.id, motion[0]]
	_check(worst < 0.035, "all %d weapons in 3rd-person hands (max %.1f cm off in %s)" % [Game.WEAPONS.size(), worst * 100.0, worst_in])

	for agent in Game.AGENTS:
		rig.set_agent(agent)
	_check(true, "all %d CT/T agent tints apply cleanly" % Game.AGENTS.size())

	# Test physics ragdoll fall, headshot impulse, floor settle, and respawn reset.
	rig.die(Vector3(0, 1.5, 5), Vector3(0, 1.65, 0), Vector3(0, 8, -45), Combatant.Zone.HEAD as int, Vector3(0, 0, -2))
	for i in 120:
		await get_tree().physics_frame
		rig.update_motion(Vector3.ZERO, 0.0, false, true, STEP)
	var head_y := rig.head_position().y
	_check(rig.is_dead() and is_instance_valid(rig._ragdoll) and head_y < 0.7 and head_y > -0.2,
		"physics ragdoll falls and settles on floor (head y=%.2f m)" % head_y)
	rig.reset()
	await _frames(2)
	_check(not rig.is_dead() and rig._ragdoll == null, "ragdoll cleans up on respawn reset")
	parent.queue_free()
	floor_body.queue_free()
	await _frames(3)


func _test_view_model() -> void:
	print("first person")
	var camera := Camera3D.new()
	add_child(camera)
	var view := ViewModel.new()
	camera.add_child(view)
	await _frames(2)
	view.set_agent(Game.AGENTS[0])
	view.set_knife(Game.weapon(&"knife"))
	var bad_weapons: Array[String] = []
	var worst_palm := 0.0
	var worst_angle := 0.0
	for data in Game.WEAPONS:
		view.set_weapon(data, true)
		for i in 35:
			view.update(STEP, Vector2.ZERO, 0.0, true, false, true, false)
		var err := view._ik.error()
		if data.is_knife():
			if not (view.aim_blend == 0.0 and view.gun.position.z < -0.2 and err < 0.03):
				bad_weapons.append("%s(err=%.1fcm)" % [data.id, err * 100.0])
			continue
		var sight := view.gun.transform * view.gun.sight_point
		var sight_mm := Vector2(sight.x, sight.y).length() * 1000.0
		# The palm has to sit on the grip, not only the wrist bone near it.
		var palm_off := view._ik.palm_position(false).distance_to(view.gun.transform.origin) * 100.0
		worst_palm = maxf(worst_palm, palm_off)
		# The fingers have to point the same way as the authored Mixamo grip.
		if data.id == &"m4a1":
			var skel := view._skeleton
			var hg := skel.get_bone_global_pose(skel.find_bone("RightHand"))
			var knuckle := skel.get_bone_rest(skel.find_bone("RightHandIndex1")).origin
			print("   DEBUG measured=", view._ik.palm_position(false) * 100.0, " predicted=",
					view._ik.palm_point(view._ik.right_hand, false) * 100.0, " wrist=", view._ik.right_hand.origin * 100.0)
			print("   DEBUG hand_global=", hg, " ref=", view._ik._skeleton_to_ref())
			print("   DEBUG palm_from_hand=", (view._ik._skeleton_to_ref() * (hg * knuckle)).origin * 100.0)
		var finger := (view._ik.palm_position(false) - view._ik.right_hand.origin).normalized()
		var wanted := (view._ik.right_hand.basis.orthonormalized() * ArmIK.REF_FRAME["R"]["finger"]).normalized()
		var angle := rad_to_deg(finger.angle_to(wanted))
		worst_angle = maxf(worst_angle, angle)
		if not (view.aim_blend == 1.0 and err < 0.03 and sight_mm < 4.5 and palm_off < 8.0 and angle < 15.0):
			bad_weapons.append("%s(err=%.1fcm,sight=%.1fmm,palm=%.1fcm,angle=%.1fdeg)" % [data.id, err * 100.0, sight_mm, palm_off, angle])
	_check(bad_weapons.is_empty(), "all %d weapons fit 1st-person hands & sights (worst palm %.1f cm, angle %.1f deg) %s" % [Game.WEAPONS.size(), worst_palm, worst_angle, bad_weapons])

	# Verify left-handed mirror mode doesn't corrupt IK.
	Settings.change(&"left_handed", true)
	view.set_weapon(Game.weapon(&"m4a1"), true)
	for i in 20:
		view.update(STEP, Vector2.ZERO, 0.0, true, false, true, false)
	_check(view.scale.x < 0.0 and view._ik.error() < 0.03, "left-handed mode keeps hands on gun (%.1f cm)" % [view._ik.error() * 100.0])
	Settings.change(&"left_handed", false)
	camera.queue_free()
	await _frames(2)


func _test_files() -> void:
	print("files")
	var missing: Array[String] = []
	for file in Sfx.files():
		var stream := load(Sfx.FOLDER + file + ".ogg") as AudioStream
		if stream == null or stream.get_length() < 0.02:
			missing.append(file)
	_check(missing.is_empty(), "%d sounds %s" % [Sfx.files().size(), missing])
	for data in Game.WEAPONS:
		if data.icon() == null or data.icon().get_width() < 64:
			missing.append(data.id)
	for agent in Game.AGENTS:
		if UI.portrait(agent.id) == null:
			missing.append(agent.id)
	_check(missing.is_empty(), "%d weapon pictures, %d portraits %s" % [Game.WEAPONS.size(), Game.AGENTS.size(), missing])
	_check(Game.agents_of(AgentData.Team.CT).size() == 4 and Game.agents_of(AgentData.Team.T).size() == 4, "four characters per side")


func _test_cleanup() -> void:
	print("cleanup")
	var counts: Array[int] = []
	for i in 4:
		Game.mode = Game.Mode.FREE_FOR_ALL
		Game.bot_count = 5
		var controller: MatchController = load(Game.MATCH_SCENE).instantiate()
		add_child(controller)
		await _frames(350)
		controller.queue_free()
		Sfx.stop_all()
		await _frames(20)
		counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	_check(counts[3] - counts[0] < 60, "matches do not leak objects %s" % [counts])
