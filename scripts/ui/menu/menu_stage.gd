class_name MenuStage
extends Node3D
## The scene behind the main menu: a dim freight yard with the chosen agent, or
## the chosen weapon turning slowly.

const CONTAINER := preload("res://assets/props/container.glb")
const CRATE := preload("res://assets/props/crate.glb")
const BARREL := preload("res://assets/props/barrel.glb")
const FLOOR := preload("res://assets/textures/floor_color.jpg")
const AGENT_SPOT := Vector3(0.95, 0, 0)
## Room for the weapon, in 720-line units: right of the list, above the numbers.
const GUN_LEFT := 620.0
const GUN_MARGIN := 44.0
const GUN_MIDDLE := 250.0
const GUN_DEPTH := 2.6

var _rig := SoldierRig.new()
var _gun_pivot := Node3D.new()
var _gun: WeaponModel
var _rim := SpotLight3D.new()
var _back := SpotLight3D.new()
var _camera := Camera3D.new()
var _showing_gun := false
var _turn := 0.0
var _swipe := 0.0


func _ready() -> void:
	_build_yard()
	_build_lights()
	_camera.fov = 38
	_camera.near = 0.05
	_camera.position = Vector3(0, 1.28, 3.9)
	add_child(_camera)
	_camera.make_current()
	_rig.position = AGENT_SPOT
	_rig.at_ease = true
	add_child(_rig)
	add_child(_gun_pivot)


func show_agent(agent: AgentData, weapon: WeaponData) -> void:
	_showing_gun = false
	_back.light_energy = 3.5
	_rig.visible = true
	_gun_pivot.visible = false
	_rig.set_agent(agent)
	_rig.set_weapon(weapon)
	_rig.reset()
	_turn = 0.0
	_rim.light_color = MatchController.TEAM_COLORS[agent.team]
	for frame in 40:
		_rig.update_motion(Vector3.ZERO, 0.0, false, true, 1.0 / 30.0)


func show_weapon(data: WeaponData) -> void:
	_showing_gun = true
	# A dark background keeps the outline of the gun clear.
	_back.light_energy = 0.8
	_rig.visible = false
	_gun_pivot.visible = true
	_turn = 0.0
	if _gun != null:
		_gun.queue_free()
	_gun = WeaponModel.build(data, Game.attachments_for(data.slot))
	_gun_pivot.add_child(_gun)
	if data.is_knife():
		# Show the blade itself, not the way it lies in the hand.
		(_gun.get_child(0) as Node3D).transform = Transform3D(Basis.IDENTITY, Vector3(0, -data.grip.y, data.grip.x))
	var box := AABB()
	for mesh: MeshInstance3D in _gun.get_child(0).find_children("*", "MeshInstance3D", true, false):
		var part := _gun.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	var view := get_viewport().get_visible_rect().size
	var metres := 2.0 * GUN_DEPTH * tan(deg_to_rad(_camera.fov) * 0.5) / view.y
	var room := (view.x - GUN_LEFT - GUN_MARGIN) * metres
	var factor := minf(room * 0.86 / box.size.z, 0.6 / box.size.y)
	_gun.scale = Vector3.ONE * factor
	_gun.position = -box.get_center() * factor
	_gun_pivot.position = _camera.project_position(Vector2((GUN_LEFT + view.x - GUN_MARGIN) * 0.5, GUN_MIDDLE), GUN_DEPTH)


## Dragging over the stage turns what stands on it.
func swipe(amount: float) -> void:
	_swipe += amount * 0.008


func _process(delta: float) -> void:
	_turn += _swipe
	_swipe = lerpf(_swipe, 0.0, 1.0 - exp(-6.0 * delta))
	if _showing_gun:
		_turn += delta * 0.35
		_gun_pivot.rotation = Vector3(0.1, PI * 0.5 + _turn, 0)
	else:
		_rig.rotation.y = PI + 0.42 + _turn
		_rig.update_motion(Vector3.ZERO, 0.0, false, true, delta)


func _build_yard() -> void:
	var world := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = Color(0.045, 0.06, 0.075)
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color(0.55, 0.66, 0.78)
	look.ambient_light_energy = 0.32
	look.fog_enabled = true
	look.fog_light_color = Color(0.05, 0.07, 0.09)
	look.fog_density = 0.055
	look.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = look
	add_child(world)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 30)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_texture = FLOOR
	concrete.albedo_color = Color(0.62, 0.66, 0.7)
	concrete.uv1_scale = Vector3(16, 12, 1)
	concrete.roughness = 0.75
	plane.material = concrete
	floor_.mesh = plane
	floor_.position.z = -6
	add_child(floor_)
	_prop(CONTAINER, Vector3(-1.7, 0, -6.2), 1.45, Color(0.9, 0.34, 0.2))
	var lower := _prop(CONTAINER, Vector3(4.6, 0, -6.6), 1.68, Color(0.26, 0.5, 0.82))
	_prop(CONTAINER, Vector3(3.6, lower.y, -6.7), 1.6, Color(0.95, 0.7, 0.24))
	var crate := _prop(CRATE, Vector3(2.5, 0, -2.4), 0.3)
	_prop(CRATE, Vector3(-0.75, 0, -3.2), -0.25)
	_prop(CRATE, Vector3(2.45, crate.y, -2.45), 0.62)
	_prop(BARREL, Vector3(3.5, 0, -1.7), 0.4)


## Stands a model on `spot`, whatever its own origin is, and returns its size.
func _prop(scene: PackedScene, spot: Vector3, yaw: float, tint := Color.WHITE) -> Vector3:
	var model := scene.instantiate() as Node3D
	var mesh := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var bounds := mesh.mesh.get_aabb()
	var holder := Node3D.new()
	holder.position = spot
	holder.rotation.y = yaw
	model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	holder.add_child(model)
	if tint != Color.WHITE:
		var paint := mesh.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		paint.albedo_color = tint
		mesh.material_override = paint
	add_child(holder)
	return bounds.size


func _build_lights() -> void:
	var key := SpotLight3D.new()
	key.position = Vector3(-0.9, 2.9, 4.4)
	key.light_color = Color(1.0, 0.94, 0.85)
	key.light_energy = 15.0
	key.spot_range = 14.0
	key.spot_angle = 34.0
	key.shadow_enabled = true
	key.shadow_bias = 0.12
	key.shadow_normal_bias = 2.5
	add_child(key)
	key.look_at(Vector3(0.9, 1.0, 0))
	_rim.position = Vector3(3.2, 2.9, -2.4)
	_rim.light_energy = 9.0
	_rim.spot_range = 12.0
	_rim.spot_angle = 42.0
	add_child(_rim)
	_rim.look_at(Vector3(0.8, 1.1, 0.4))
	var back := _back
	back.position = Vector3(-0.5, 5.0, -1.0)
	back.light_color = Color(0.7, 0.82, 1.0)
	back.spot_range = 14.0
	back.spot_angle = 55.0
	add_child(back)
	back.look_at(Vector3(1.0, 0.8, -7.0))
