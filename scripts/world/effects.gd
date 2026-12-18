class_name Effects
extends Node3D
## Pooled combat visuals: impacts, bullet holes, casings, tracers, smoke, fire,
## directional blood spray, wall/floor blood splatters, bleeding drops, and
## expanding corpse blood pools.

enum Surface { CONCRETE, METAL, WOOD }

const MAX_HOLES := 70
const MAX_SPLATTERS := 80
const MAX_POOLS := 18
const MAX_TRACERS := 32
const MAX_EXPLOSIONS := 6
const BURSTS := 16
const CASINGS := 20
const TRACER_SPEED := 260.0

static var _flash: ImageTexture
static var _soft: ImageTexture
static var _hole: ImageTexture
static var _splatter: ImageTexture
static var _pool: ImageTexture
static var _puff: ImageTexture
static var _flame: ImageTexture
static var _tracer: BoxMesh
static var _tracer_blue: BoxMesh

var _pools: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}
var _holes: Array[MeshInstance3D] = []
var _next_hole := 0
var _splatters: Array[MeshInstance3D] = []
var _next_splatter := 0
var _blood_pools: Array[MeshInstance3D] = []
var _pool_tweens: Array[Tween] = []
var _next_pool := 0
var _tracers: Array[MeshInstance3D] = []
var _tracer_from: Array[Vector3] = []
var _tracer_dir: Array[Vector3] = []
var _tracer_dist: Array[float] = []
var _tracer_len: Array[float] = []
var _tracer_prog: Array[float] = []
var _next_tracer := 0
var _exp_lights: Array[OmniLight3D] = []
var _exp_light_left: Array[float] = []
var _exp_light_max: Array[float] = []
var _next_exp_light := 0
var _casings: Array[MeshInstance3D] = []
var _casing_speed: Array[Vector3] = []
var _casing_floor: Array[float] = []
var _casing_age: Array[float] = []
var _next_casing := 0


func _ready() -> void:
	_make_pool(&"dust", _particles(10, 0.55, Color(0.72, 0.69, 0.64, 0.5), 0.2, 1.6, -0.6, false, soft_texture()))
	_make_pool(&"chips", _particles(9, 0.5, Color(0.5, 0.48, 0.44), 0.03, 4.0, -11.0, false, null))
	_make_pool(&"sparks", _particles(12, 0.28, Color(1.0, 0.75, 0.35), 0.022, 6.5, -9.0, true, null))
	_make_pool(&"splinters", _particles(9, 0.5, Color(0.5, 0.33, 0.18), 0.035, 3.6, -10.0, false, null))
	# Rich multi-layer blood: droplets, mist, high-velocity arterial burst, and bleeding drips.
	_make_pool(&"blood", _particles(18, 0.48, Color(0.52, 0.02, 0.02, 0.95), 0.075, 3.8, -9.5, false, soft_texture()))
	_make_pool(&"mist", _particles(8, 0.42, Color(0.48, 0.025, 0.025, 0.52), 0.28, 1.2, -1.2, false, soft_texture()))
	_make_pool(&"arterial", _particles(22, 0.58, Color(0.62, 0.015, 0.015, 0.98), 0.055, 6.2, -11.0, false, soft_texture()))
	_make_pool(&"drip", _particles(4, 0.45, Color(0.45, 0.015, 0.015, 0.92), 0.038, 0.7, -9.8, false, soft_texture()))
	# Pooled explosion bursts (zero runtime instantiate() during firefights for 240 FPS budget).
	var exp_fire := _particles(26, 0.55, Color(1.0, 0.55, 0.18, 0.95), 1.5, 8.0, 1.0, true, soft_texture())
	exp_fire.spread = 85.0
	_make_pool(&"exp_fire", exp_fire, MAX_EXPLOSIONS)
	var exp_smoke := _particles(22, 2.2, Color(0.2, 0.19, 0.18, 0.75), 2.2, 4.0, 1.4, false, soft_texture())
	exp_smoke.spread = 85.0
	_make_pool(&"exp_smoke", exp_smoke, MAX_EXPLOSIONS)
	var exp_debris := _particles(26, 1.1, Color(0.2, 0.18, 0.16), 0.07, 13.0, -16.0, false, null)
	exp_debris.spread = 85.0
	_make_pool(&"exp_debris", exp_debris, MAX_EXPLOSIONS)
	var flash_sparks := _particles(18, 0.4, Color(1.0, 0.95, 0.85), 0.05, 9.0, -8.0, true, null)
	flash_sparks.spread = 180.0
	_make_pool(&"flash_sparks", flash_sparks, MAX_EXPLOSIONS)

	for i in MAX_TRACERS:
		_tracers.append(_hidden_mesh(_tracer_mesh(false)))
		_tracer_from.append(Vector3.ZERO)
		_tracer_dir.append(Vector3.FORWARD)
		_tracer_dist.append(0.0)
		_tracer_len.append(1.0)
		_tracer_prog.append(-1.0)
	for i in MAX_EXPLOSIONS:
		var light := OmniLight3D.new()
		light.visible = false
		add_child(light)
		_exp_lights.append(light)
		_exp_light_left.append(0.0)
		_exp_light_max.append(1.0)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	var material := StandardMaterial3D.new()
	material.albedo_texture = _hole_texture()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0
	quad.material = material
	for i in MAX_HOLES:
		_holes.append(_hidden_mesh(quad))

	var splat_quad := QuadMesh.new()
	splat_quad.size = Vector2(0.55, 0.55)
	var splat_mat := StandardMaterial3D.new()
	splat_mat.albedo_texture = _splatter_texture()
	splat_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splat_mat.roughness = 0.28
	splat_mat.metallic = 0.05
	splat_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	splat_quad.material = splat_mat
	for i in MAX_SPLATTERS:
		_splatters.append(_hidden_mesh(splat_quad))

	var pool_quad := QuadMesh.new()
	pool_quad.size = Vector2(1.0, 1.0)
	var pool_mat := StandardMaterial3D.new()
	pool_mat.albedo_texture = _pool_texture()
	pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_mat.roughness = 0.18
	pool_mat.metallic = 0.08
	pool_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pool_quad.material = pool_mat
	for i in MAX_POOLS:
		_blood_pools.append(_hidden_mesh(pool_quad))
		_pool_tweens.append(null)

	var shell := CylinderMesh.new()
	shell.top_radius = 0.0027
	shell.bottom_radius = 0.0033
	shell.height = 0.018
	shell.radial_segments = 6
	shell.rings = 1
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.62, 0.25)
	brass.metallic = 0.8
	brass.roughness = 0.35
	shell.material = brass
	for i in CASINGS:
		_casings.append(_hidden_mesh(shell))
		_casing_speed.append(Vector3.ZERO)
		_casing_floor.append(0.0)
		_casing_age.append(99.0)


func _process(delta: float) -> void:
	for i in MAX_TRACERS:
		if _tracer_prog[i] < 0.0:
			continue
		_tracer_prog[i] += delta * TRACER_SPEED
		if _tracer_prog[i] >= _tracer_dist[i]:
			_tracer_prog[i] = -1.0
			_tracers[i].visible = false
		else:
			_tracers[i].global_position = _tracer_from[i] + _tracer_dir[i] * (_tracer_prog[i] + _tracer_len[i] * 0.5)
	for i in MAX_EXPLOSIONS:
		if _exp_light_left[i] <= 0.0:
			continue
		_exp_light_left[i] = maxf(_exp_light_left[i] - delta, 0.0)
		_exp_lights[i].light_energy = _exp_light_max[i] * (_exp_light_left[i] / 0.35)
		if _exp_light_left[i] <= 0.0:
			_exp_lights[i].visible = false
	for i in CASINGS:
		if _casing_age[i] > 2.5:
			_casings[i].visible = false
			continue
		_casing_age[i] += delta
		_casing_speed[i].y -= 9.8 * delta
		var casing := _casings[i]
		casing.position += _casing_speed[i] * delta
		casing.rotate_object_local(Vector3.RIGHT, _casing_speed[i].length() * 6.0 * delta)
		if casing.position.y < _casing_floor[i] and _casing_speed[i].y < 0.0:
			casing.position.y = _casing_floor[i]
			_casing_speed[i] = Vector3(_casing_speed[i].x * 0.4, _casing_speed[i].y * -0.35, _casing_speed[i].z * 0.4)


func blocked(from: Vector3, to: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func in_smoke(from: Vector3, to: Vector3) -> bool:
	for cloud: SmokeCloud in get_tree().get_nodes_in_group("smoke"):
		if cloud.hides(from, to):
			return true
	return false


func impact(at: Vector3, normal: Vector3, surface: Surface, with_hole := true) -> void:
	var sound := &"hit_concrete"
	match surface:
		Surface.METAL:
			_emit(&"sparks", at, normal)
			sound = &"hit_metal"
		Surface.WOOD:
			_emit(&"splinters", at, normal)
			_emit(&"dust", at, normal)
			sound = &"hit_wood"
		_:
			_emit(&"chips", at, normal)
			_emit(&"dust", at, normal)
	if not with_hole:
		return
	Sfx.play_at(sound, at, 1.0, -11.0)
	var hole := _holes[_next_hole]
	_next_hole = (_next_hole + 1) % MAX_HOLES
	hole.visible = true
	hole.global_position = at + normal * 0.008
	_face(hole, normal)
	hole.rotate_object_local(Vector3.BACK, randf() * TAU)
	hole.scale = Vector3.ONE * randf_range(0.75, 1.2)


## Flesh impact: directional entry/exit spray + automatic wall/floor splatter.
func blood(at: Vector3, direction: Vector3, intensity := 1.0, headshot := false) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	if Settings.blood:
		_emit(&"blood", at, dir)
		_emit(&"mist", at, dir)
		if headshot or intensity >= 1.25:
			# Exit spray along bullet travel direction (-dir) plus bright arterial burst.
			_emit(&"arterial", at, -dir)
			_emit(&"blood", at, -dir)
		blood_splatter(at, -dir, intensity * (1.45 if headshot else 1.0))
	else:
		_emit(&"dust", at, dir)
	Sfx.play_at(&"hit_flesh", at, randf_range(0.92, 1.08), -2.5 if headshot else -4.0)


## Projects blood splatter decals onto nearby walls behind the wound and the floor below.
func blood_splatter(at: Vector3, exit_dir: Vector3, intensity := 1.0) -> void:
	if not Settings.blood or not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var dir := exit_dir.normalized() if exit_dir.length_squared() > 0.001 else Vector3.DOWN
	# 1. Exit splatter on wall/crate/container behind target.
	var wall_query := PhysicsRayQueryParameters3D.create(at, at + (dir + Vector3(randf_range(-0.22, 0.22), randf_range(-0.25, 0.12), randf_range(-0.22, 0.22))).normalized() * 3.6, 1)
	var wall_hit := space.intersect_ray(wall_query)
	if not wall_hit.is_empty():
		var dist_scale := clampf(1.2 - at.distance_to(wall_hit.position) * 0.2, 0.55, 1.2)
		_stamp_splatter(wall_hit.position, wall_hit.normal, randf_range(0.75, 1.35) * intensity * dist_scale)
	# 2. Floor splatter droplets beneath and slightly behind impact.
	var floor_dir := (dir * 0.55 + Vector3.DOWN + Vector3(randf_range(-0.25, 0.25), 0, randf_range(-0.25, 0.25))).normalized()
	var floor_query := PhysicsRayQueryParameters3D.create(at, at + floor_dir * 3.4, 1)
	var floor_hit := space.intersect_ray(floor_query)
	if not floor_hit.is_empty():
		_stamp_splatter(floor_hit.position, floor_hit.normal, randf_range(0.5, 0.95) * intensity)


## Bleeding droplet while a wounded combatant moves or stands injured.
func blood_drip(at: Vector3, leave_stain := true) -> void:
	if not Settings.blood or not is_inside_tree():
		return
	_emit(&"drip", at, Vector3.DOWN)
	if not leave_stain:
		return
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 3.0, 1))
	if not hit.is_empty():
		_stamp_splatter(hit.position, hit.normal, randf_range(0.22, 0.42))


## Expanding dark crimson blood pool beneath a fallen corpse.
func blood_pool(at: Vector3) -> void:
	if not Settings.blood or not is_inside_tree():
		return
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 3.5, 1))
	if hit.is_empty():
		return
	var idx := _next_pool
	_next_pool = (_next_pool + 1) % MAX_POOLS
	if _pool_tweens[idx] != null and _pool_tweens[idx].is_valid():
		_pool_tweens[idx].kill()
	var pool := _blood_pools[idx]
	pool.visible = true
	pool.global_position = hit.position + hit.normal * (0.011 + float(idx) * 0.0002)
	_face(pool, hit.normal)
	pool.rotate_object_local(Vector3.BACK, randf() * TAU)
	pool.scale = Vector3.ONE * 0.14
	var target_size := randf_range(1.05, 1.48)
	var tween := pool.create_tween()
	tween.tween_property(pool, "scale", Vector3.ONE * target_size, randf_range(2.6, 4.0)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_pool_tweens[idx] = tween


func _stamp_splatter(at: Vector3, normal: Vector3, scale_factor: float) -> void:
	var idx := _next_splatter
	_next_splatter = (_next_splatter + 1) % MAX_SPLATTERS
	var decal := _splatters[idx]
	decal.visible = true
	decal.global_position = at + normal * (0.009 + float(idx % 12) * 0.0003)
	_face(decal, normal)
	decal.rotate_object_local(Vector3.BACK, randf() * TAU)
	decal.scale = Vector3(scale_factor * randf_range(0.85, 1.15), scale_factor * randf_range(0.85, 1.15), 1.0)


func clear_decals() -> void:
	for splat in _splatters:
		splat.visible = false
	for i in MAX_POOLS:
		if _pool_tweens[i] != null and _pool_tweens[i].is_valid():
			_pool_tweens[i].kill()
		_blood_pools[i].visible = false
	for hole in _holes:
		hole.visible = false


func tracer(from: Vector3, to: Vector3, blue := false) -> void:
	var length := from.distance_to(to)
	if length < 4.0 or not Settings.tracers:
		return
	var idx := _next_tracer
	_next_tracer = (_next_tracer + 1) % MAX_TRACERS
	var streak := minf(length * 0.4, 5.0)
	var view := _tracers[idx]
	view.mesh = _tracer_mesh(blue)
	view.visible = true
	var direction := (to - from) / length
	_tracer_from[idx] = from
	_tracer_dir[idx] = direction
	_tracer_dist[idx] = maxf(length - streak, 0.1)
	_tracer_len[idx] = streak
	_tracer_prog[idx] = 0.0
	view.global_position = from + direction * streak * 0.5
	view.look_at(view.global_position + direction, Vector3.RIGHT if absf(direction.y) > 0.99 else Vector3.UP)
	view.scale = Vector3(1, 1, streak)


func eject_casing(at: Vector3, side: Vector3, carried: Vector3) -> void:
	var index := _next_casing
	_next_casing = (_next_casing + 1) % CASINGS
	_casings[index].visible = true
	_casings[index].global_position = at
	_casings[index].rotation = Vector3(randf() * TAU, randf() * TAU, 0)
	_casing_speed[index] = side * randf_range(1.6, 2.5) + Vector3.UP * randf_range(1.2, 2.0) + carried
	_casing_age[index] = 0.0
	var query := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_casing_floor[index] = (hit.position.y if hit else at.y - 8.0) + 0.006


func explosion(at: Vector3, radius: float) -> void:
	_emit(&"exp_fire", at, Vector3.UP)
	_emit(&"exp_smoke", at, Vector3.UP)
	_emit(&"exp_debris", at, Vector3.UP)
	_flash_light(at + Vector3.UP * 0.6, Color(1.0, 0.65, 0.3), 9.0, radius * 2.2, 0.35)


func flash_burst(at: Vector3) -> void:
	_emit(&"flash_sparks", at, Vector3.UP)
	_flash_light(at + Vector3.UP * 0.3, Color.WHITE, 16.0, 22.0, 0.22)


func _flash_light(at: Vector3, color: Color, energy: float, range_m: float, duration: float) -> void:
	var idx := _next_exp_light
	_next_exp_light = (_next_exp_light + 1) % MAX_EXPLOSIONS
	var light := _exp_lights[idx]
	light.light_color = color
	light.light_energy = energy
	light.omni_range = range_m
	light.global_position = at
	light.visible = true
	_exp_light_max[idx] = energy
	_exp_light_left[idx] = duration


func flames(radius: float) -> CPUParticles3D:
	var fire := _particles(90 if Settings.effects > 0 else 45, 0.7, Color.WHITE, 0.8, 0.5, 1.6, true, flame_texture())
	(fire.mesh as QuadMesh).size = Vector2(0.62, 1.15)
	(fire.mesh as QuadMesh).center_offset = Vector3(0, 0.45, 0)
	fire.angle_min = -9.0
	fire.angle_max = 9.0
	fire.scale_amount_min = 0.55
	fire.scale_amount_max = 1.25
	var growth := Curve.new()
	growth.add_point(Vector2(0.0, 0.35))
	growth.add_point(Vector2(0.3, 1.0))
	growth.add_point(Vector2(1.0, 0.45))
	fire.scale_amount_curve = growth
	var heat := Gradient.new()
	heat.offsets = PackedFloat32Array([0.0, 0.2, 0.6, 1.0])
	heat.colors = PackedColorArray([Color(1.0, 0.8, 0.35, 0.0), Color(1.0, 0.62, 0.2, 0.75), Color(0.95, 0.3, 0.06, 0.55), Color(0.5, 0.08, 0.02, 0.0)])
	fire.color_ramp = heat
	fire.one_shot = false
	fire.explosiveness = 0.0
	fire.direction = Vector3.UP
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	fire.emission_ring_axis = Vector3.UP
	fire.emission_ring_height = 0.1
	fire.emission_ring_radius = radius * 0.95
	fire.emission_ring_inner_radius = 0.0
	fire.position.y = 0.05
	return fire


func _emit(kind: StringName, at: Vector3, direction: Vector3) -> void:
	var pool: Array = _pools[kind]
	var burst: CPUParticles3D = pool[_next[kind]]
	_next[kind] = (_next[kind] + 1) % pool.size()
	burst.global_position = at
	_face(burst, direction)
	burst.restart()
	burst.emitting = true


func _make_pool(kind: StringName, template: CPUParticles3D, count := BURSTS) -> void:
	var pool := [template]
	add_child(template)
	for i in count - 1:
		var copy := template.duplicate() as CPUParticles3D
		add_child(copy)
		pool.append(copy)
	_pools[kind] = pool
	_next[kind] = 0


func _particles(amount: int, life: float, color: Color, size: float, speed: float, gravity: float,
		glow: bool, texture: Texture2D) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.explosiveness = 0.95
	burst.amount = amount
	burst.lifetime = life
	burst.local_coords = false
	burst.direction = Vector3.BACK
	burst.spread = 42.0
	burst.initial_velocity_min = speed * 0.35
	burst.initial_velocity_max = speed
	burst.gravity = Vector3(0, gravity, 0)
	burst.damping_min = speed * 0.4
	burst.damping_max = speed * 0.8
	burst.scale_amount_min = 0.5
	burst.scale_amount_max = 1.3
	burst.angle_max = 360.0
	burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	burst.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if glow:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = material
	burst.mesh = quad
	return burst


func _hidden_mesh(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visible = false
	add_child(view)
	return view


func _face(node: Node3D, direction: Vector3) -> void:
	var dir := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.UP
	var up := Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	node.global_basis = Basis.looking_at(-dir, up)


static func _tracer_mesh(blue := false) -> BoxMesh:
	if blue:
		if _tracer_blue == null:
			var bmat := StandardMaterial3D.new()
			bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			bmat.albedo_color = Color(0.28, 0.72, 1.0, 0.92)
			_tracer_blue = BoxMesh.new()
			_tracer_blue.size = Vector3(0.022, 0.022, 1.0)
			_tracer_blue.material = bmat
		return _tracer_blue
	if _tracer == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.albedo_color = Color(1.0, 0.8, 0.45, 0.75)
		_tracer = BoxMesh.new()
		_tracer.size = Vector3(0.014, 0.014, 1.0)
		_tracer.material = material
	return _tracer


static func puff_texture() -> ImageTexture:
	if _puff == null:
		var noise := FastNoiseLite.new()
		noise.seed = 4
		noise.frequency = 1.6
		noise.fractal_octaves = 4
		_puff = _paint(128, func(x: float, y: float) -> float:
			var radius := Vector2(x, y).length() + noise.get_noise_2d(x, y) * 0.42
			return smoothstep(0.92, 0.3, radius))
	return _puff


static func flame_texture() -> ImageTexture:
	if _flame == null:
		var noise := FastNoiseLite.new()
		noise.seed = 11
		noise.frequency = 1.3
		_flame = _paint(96, func(x: float, y: float) -> float:
			var height := (1.0 - y) * 0.5
			var width := 0.66 * pow(1.0 - height, 0.75) * smoothstep(0.0, 0.22, height) + 0.001
			var waver := noise.get_noise_2d(3.0, height * 2.4) * height * 0.7 + noise.get_noise_2d(x * 2.0, y * 1.6) * 0.16
			return smoothstep(1.0, 0.15, absf(x + waver) / width) * smoothstep(1.0, 0.8, height))
	return _flame


static func flash_texture() -> ImageTexture:
	if _flash == null:
		_flash = _paint(96, func(x: float, y: float) -> float:
			var radius := Vector2(x, y).length()
			var angle := atan2(y, x)
			var spikes := 0.35 + 0.65 * pow(absf(cos(angle * 2.5 + sin(angle * 3.0) * 0.4)), 3.0)
			return clampf((1.0 - radius / spikes) * 1.7, 0.0, 1.0) + clampf(1.0 - radius * 3.2, 0.0, 1.0))
	return _flash


static func soft_texture() -> ImageTexture:
	if _soft == null:
		_soft = _paint(48, func(x: float, y: float) -> float:
			return pow(clampf(1.0 - Vector2(x, y).length(), 0.0, 1.0), 1.6))
	return _soft


## Organic multi-droplet crimson blood splatter decal texture.
static func _splatter_texture() -> ImageTexture:
	if _splatter == null:
		var noise := FastNoiseLite.new()
		noise.seed = 29
		noise.frequency = 3.2
		noise.fractal_octaves = 3
		var drops: Array[Vector3] = [
			Vector3(0.0, 0.0, 0.34), Vector3(0.32, 0.18, 0.16), Vector3(-0.28, 0.22, 0.14),
			Vector3(0.16, -0.34, 0.13), Vector3(-0.36, -0.18, 0.12), Vector3(0.55, -0.12, 0.08),
			Vector3(-0.14, 0.56, 0.075), Vector3(0.46, 0.44, 0.07), Vector3(-0.54, 0.38, 0.065),
			Vector3(-0.42, -0.52, 0.07), Vector3(0.28, -0.62, 0.06), Vector3(0.66, 0.14, 0.055),
		]
		var size := 96
		var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var half := (size - 1) * 0.5
		for py in size:
			for px in size:
				var x := (px - half) / half
				var y := (py - half) / half
				var n := noise.get_noise_2d(x * 1.8, y * 1.8) * 0.14
				var alpha := 0.0
				for d in drops:
					var dist := Vector2(x - d.x, y - d.y).length() + n
					alpha = maxf(alpha, smoothstep(d.z, d.z * 0.55, dist))
				var dark := lerpf(0.26, 0.48, clampf(1.0 - Vector2(x, y).length(), 0.0, 1.0))
				image.set_pixel(px, py, Color(dark, 0.015, 0.015, clampf(alpha * 0.9, 0.0, 0.92)))
		_splatter = ImageTexture.create_from_image(image)
	return _splatter


## Dark glossy organic blood pool texture for corpses.
static func _pool_texture() -> ImageTexture:
	if _pool == null:
		var noise := FastNoiseLite.new()
		noise.seed = 41
		noise.frequency = 2.1
		noise.fractal_octaves = 3
		var size := 96
		var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var half := (size - 1) * 0.5
		for py in size:
			for px in size:
				var x := (px - half) / half
				var y := (py - half) / half
				var r := Vector2(x, y).length() + noise.get_noise_2d(x * 1.5, y * 1.5) * 0.22
				var alpha := smoothstep(0.86, 0.58, r)
				var core := smoothstep(0.65, 0.0, r)
				var red := lerpf(0.32, 0.14, core)
				image.set_pixel(px, py, Color(red, 0.008, 0.008, alpha * 0.92))
		_pool = ImageTexture.create_from_image(image)
	return _pool


static func _hole_texture() -> ImageTexture:
	if _hole == null:
		var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for py in 48:
			for px in 48:
				var radius := Vector2(px - 23.5, py - 23.5).length() / 24.0
				var core := clampf((0.34 - radius) * 12.0, 0.0, 1.0)
				var ring := clampf((0.8 - radius) * 1.6, 0.0, 0.6)
				var shade := lerpf(0.42, 0.02, core)
				image.set_pixel(px, py, Color(shade, shade * 0.96, shade * 0.9, maxf(core, ring)))
		_hole = ImageTexture.create_from_image(image)
	return _hole


static func _paint(size: int, alpha: Callable) -> ImageTexture:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := (size - 1) * 0.5
	for y in size:
		for x in size:
			image.set_pixel(x, y, Color(1, 1, 1, clampf(alpha.call((x - half) / half, (y - half) / half), 0.0, 1.0)))
	return ImageTexture.create_from_image(image)
