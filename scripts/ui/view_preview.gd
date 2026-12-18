class_name ViewPreview
extends SubViewportContainer
## Small live picture for the camera settings: the player's gun and hands in
## front of a street, drawn with the chosen fields of view.

var _camera := Camera3D.new()
var _arms := ViewModel.new()


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.5, 0.63, 0.74)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.8, 0.86, 0.95)
	world.environment.ambient_light_energy = 0.6
	view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	view.add_child(sun)
	_box(view, Vector3(0, -0.5, -20), Vector3(30, 1, 60), Color(0.42, 0.4, 0.36))
	for depth in 4:
		_box(view, Vector3(-5.5, 1.6, -3.0 - depth * 8), Vector3(3, 3.2, 6), Color(0.6, 0.55, 0.45))
		_box(view, Vector3(5.5, 1.3, -6.0 - depth * 8), Vector3(3, 2.6, 5), Color(0.36, 0.46, 0.52))
	_box(view, Vector3(-1.6, 0.5, -9), Vector3(1, 1, 1), Color(0.5, 0.36, 0.22))
	_box(view, Vector3(0, 2, -36), Vector3(16, 4, 1), Color(0.5, 0.48, 0.44))
	_camera.position = Vector3(0, 1.65, 2)
	_camera.near = 0.02
	view.add_child(_camera)
	_camera.make_current()
	_camera.add_child(_arms)
	_arms.set_agent(Game.agent(AgentData.Team.CT))
	_arms.set_weapon(Game.weapon(Game.primary), true)


func _box(parent: Node, at: Vector3, extent: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = extent
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	parent.add_child(view)


func _process(delta: float) -> void:
	_camera.fov = Settings.vertical_fov()
	_arms.world_fov = _camera.fov
	_arms.update(delta, Vector2.ZERO, 2.4, false, false, true)
