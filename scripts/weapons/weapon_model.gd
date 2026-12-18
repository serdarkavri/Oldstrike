class_name WeaponModel
extends Node3D
## A held gun. Origin = centre of the pistol grip, barrel along -Z.
## Supports modular procedural 3D attachments: Optics (Red Dot / Holo / ACOG),
## Barrel (Silencer / Muzzle Brake), and a live RayCast3D Green/Red Laser Sight.

var data: WeaponData
var attachments := AttachmentData.new()
var support_point: Vector3
var magazine_point: Vector3
var muzzle_point: Vector3
var ejector_point: Vector3
var sight_point: Vector3

var _seat: Transform3D
var _magazine: Node3D
var _bolt: Node3D
var _flash: Node3D
var _light: OmniLight3D
var _flash_left := 0.0
var _laser_origin: Node3D
var _laser_beam: MeshInstance3D
var _laser_dot: MeshInstance3D
var _laser_active := false

static var _flash_material: StandardMaterial3D
static var _matte_metal: StandardMaterial3D


static func build(weapon: WeaponData, att: AttachmentData = null) -> WeaponModel:
	var gun := WeaponModel.new()
	gun._setup(weapon, att)
	return gun


func _setup(weapon: WeaponData, att: AttachmentData) -> void:
	data = weapon
	attachments = att if att != null else AttachmentData.new()
	name = "Gun"
	var model := weapon.load_model().instantiate() as Node3D
	var s := maxf(weapon.model_scale, 0.01)
	if weapon.is_knife():
		var turn := GunHold.blade(weapon.reverse_grip)
		_seat = Transform3D(turn.scaled(Vector3.ONE * s), turn * Vector3(0, -weapon.grip.y, weapon.grip.x) * s)
	else:
		_seat = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(0, -weapon.grip.y * s, weapon.grip.x * s))
	model.transform = _seat
	add_child(model)
	_calm_metal(model)
	_magazine = model.get_node_or_null("Mag")
	_bolt = model.get_node_or_null("Bolt")
	support_point = _point(weapon.support)
	magazine_point = _point(weapon.magazine_point)
	muzzle_point = _point(weapon.muzzle)
	ejector_point = _point(weapon.ejector) + Vector3(0.025, 0, 0)
	sight_point = _point(Vector2(0, weapon.sight_height)) + Vector3(weapon.sight_side, 0, 0)
	if not weapon.is_knife():
		_build_attachments()
	_build_flash()


func _build_attachments() -> void:
	var dark := _dark_metal()
	# Barrel attachment at muzzle_point (Silencer or Muzzle Brake).
	if attachments.barrel == AttachmentData.Barrel.SILENCER and not data.silenced:
		var length := 0.14 if not data.stock else 0.19
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.017
		cyl.bottom_radius = 0.018
		cyl.height = length
		cyl.radial_segments = 10
		cyl.material = dark
		var tube := MeshInstance3D.new()
		tube.mesh = cyl
		tube.rotation.x = PI * 0.5
		tube.position = muzzle_point + Vector3(0, 0, -length * 0.48)
		add_child(tube)
		muzzle_point.z -= length * 0.96
	elif attachments.barrel == AttachmentData.Barrel.BRAKE:
		var brake := BoxMesh.new()
		brake.size = Vector3(0.028, 0.026, 0.055)
		brake.material = dark
		var view := MeshInstance3D.new()
		view.mesh = brake
		view.position = muzzle_point + Vector3(0, 0, -0.025)
		add_child(view)
		muzzle_point.z -= 0.052

	# Top-rail optic attachment around sight_point (Red Dot / Holo / ACOG).
	if attachments.optic != AttachmentData.Optic.NONE and data.scope != WeaponData.Scope.SNIPER:
		var optic_root := Node3D.new()
		var rail_z := clampf(support_point.z * 0.35, -0.14, -0.04)
		optic_root.position = Vector3(sight_point.x, sight_point.y, rail_z)
		add_child(optic_root)
		var base := BoxMesh.new()
		base.size = Vector3(0.026, 0.01, 0.055)
		base.material = dark
		var base_view := MeshInstance3D.new()
		base_view.mesh = base
		base_view.position = Vector3(0, -0.017, 0)
		optic_root.add_child(base_view)
		if attachments.optic == AttachmentData.Optic.ACOG:
			var scope := CylinderMesh.new()
			scope.top_radius = 0.018
			scope.bottom_radius = 0.015
			scope.height = 0.115
			scope.radial_segments = 10
			scope.material = dark
			var scope_view := MeshInstance3D.new()
			scope_view.mesh = scope
			scope_view.rotation.x = PI * 0.5
			optic_root.add_child(scope_view)
		else:
			# Open Coyote / Holo frame + glowing reticle dot inside the window.
			var width := 0.026 if attachments.optic == AttachmentData.Optic.RED_DOT else 0.032
			var height := 0.022 if attachments.optic == AttachmentData.Optic.RED_DOT else 0.026
			for sx: float in [-1.0, 1.0]:
				var post := BoxMesh.new()
				post.size = Vector3(0.003, height, 0.038 if attachments.optic == AttachmentData.Optic.HOLO else 0.016)
				post.material = dark
				var pv := MeshInstance3D.new()
				pv.mesh = post
				pv.position = Vector3(sx * width * 0.5, 0, 0)
				optic_root.add_child(pv)
			var top := BoxMesh.new()
			top.size = Vector3(width + 0.003, 0.003, 0.038 if attachments.optic == AttachmentData.Optic.HOLO else 0.016)
			top.material = dark
			var tv := MeshInstance3D.new()
			tv.mesh = top
			tv.position = Vector3(0, height * 0.5, 0)
			optic_root.add_child(tv)
			var dot_mesh := SphereMesh.new()
			dot_mesh.radius = 0.0016
			dot_mesh.height = 0.0032
			var dot_mat := StandardMaterial3D.new()
			dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dot_mat.albedo_color = Color(1.0, 0.2, 0.12) if attachments.optic == AttachmentData.Optic.RED_DOT else Color(0.25, 1.0, 0.55)
			dot_mesh.material = dot_mat
			var dot := MeshInstance3D.new()
			dot.mesh = dot_mesh
			dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			optic_root.add_child(dot)

	# Side-rail live Green/Red Laser module + beam + wall impact dot.
	if attachments.laser != AttachmentData.Laser.NONE:
		var laser_color := attachments.laser_color()
		var box := BoxMesh.new()
		box.size = Vector3(0.018, 0.018, 0.052)
		box.material = dark
		var box_view := MeshInstance3D.new()
		var side_pos := Vector3(0.024, muzzle_point.y - 0.008, clampf(muzzle_point.z * 0.65, -0.35, -0.1))
		box_view.mesh = box
		box_view.position = side_pos
		add_child(box_view)

		_laser_origin = Node3D.new()
		_laser_origin.position = side_pos + Vector3(0, 0, -0.028)
		add_child(_laser_origin)

		var beam_mat := StandardMaterial3D.new()
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		beam_mat.albedo_color = Color(laser_color, 0.35)
		var beam_mesh := CylinderMesh.new()
		beam_mesh.top_radius = 0.0014
		beam_mesh.bottom_radius = 0.0014
		beam_mesh.height = 1.0
		beam_mesh.radial_segments = 5
		beam_mesh.rings = 1
		beam_mesh.material = beam_mat
		_laser_beam = MeshInstance3D.new()
		_laser_beam.mesh = beam_mesh
		_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_laser_beam.rotation.x = PI * 0.5
		_laser_beam.visible = false
		_laser_origin.add_child(_laser_beam)

		var dot_mat := StandardMaterial3D.new()
		dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dot_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		dot_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		dot_mat.albedo_texture = Effects.soft_texture()
		dot_mat.albedo_color = laser_color
		var dot_quad := QuadMesh.new()
		dot_quad.size = Vector2(0.08, 0.08)
		dot_quad.material = dot_mat
		_laser_dot = MeshInstance3D.new()
		_laser_dot.mesh = dot_quad
		_laser_dot.top_level = true
		_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_laser_dot.visible = false
		_laser_origin.add_child(_laser_dot)
		_laser_active = true


## Updates the live 3D laser beam and glowing wall dot along the aim ray.
func update_laser(enabled: bool, world_origin := Vector3.INF, world_dir := Vector3.ZERO, skip: Array[RID] = []) -> void:
	if not _laser_active or _laser_beam == null:
		return
	if not enabled or not is_visible_in_tree():
		_laser_beam.visible = false
		_laser_dot.visible = false
		return
	var from := world_origin if world_origin != Vector3.INF else _laser_origin.global_position
	var dir := world_dir.normalized() if world_dir.length_squared() > 0.001 else -_laser_origin.global_basis.z.normalized()
	var max_dist := 45.0
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * max_dist, 1 | 2, skip)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var dist := from.distance_to(hit.position) if not hit.is_empty() else max_dist
	var visual_len := clampf(dist, 0.25, 18.0)
	_laser_beam.visible = true
	_laser_beam.scale = Vector3(1.0, visual_len, 1.0)
	_laser_beam.position = Vector3(0, 0, -visual_len * 0.5)
	if not hit.is_empty():
		_laser_dot.visible = true
		_laser_dot.global_position = hit.position + hit.normal * 0.015
		var s := clampf(dist * 0.025, 0.65, 2.2)
		_laser_dot.scale = Vector3.ONE * s
	else:
		_laser_dot.visible = false


static func _dark_metal() -> StandardMaterial3D:
	if _matte_metal == null:
		_matte_metal = StandardMaterial3D.new()
		_matte_metal.albedo_color = Color(0.11, 0.12, 0.13)
		_matte_metal.metallic = 0.35
		_matte_metal.roughness = 0.52
	return _matte_metal


static func _calm_metal(model: Node) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if material != null and not material.has_meta("calm"):
				material.set_meta("calm", true)
				material.metallic = minf(material.metallic, 0.4)
				material.metallic_specular = 0.2


func _point(along: Vector2) -> Vector3:
	var s := maxf(data.model_scale, 0.01)
	return Vector3(0, (along.y - data.grip.y) * s, (data.grip.x - along.x) * s)


func move_magazine(motion: Transform3D) -> void:
	if _magazine != null:
		_magazine.transform = _seat.affine_inverse() * motion * _seat


func set_magazine(motion: Transform3D) -> void:
	var shift := magazine_point - GunHold.MAGAZINE_POINT
	move_magazine(Transform3D(Basis.IDENTITY, shift) * motion * Transform3D(Basis.IDENTITY, -shift))


func open_cylinder(amount: float) -> void:
	if _magazine == null:
		return
	var hinge := Vector3(-0.004, data.magazine_point.y - 0.022, 0)
	_magazine.transform = Transform3D(Basis.IDENTITY, hinge) * Transform3D(Basis(Vector3.BACK, amount * 1.5)) \
			* Transform3D(Basis.IDENTITY, -hinge)


func set_bolt(amount: float) -> void:
	if _bolt != null:
		_bolt.position.z = amount * data.bolt_travel


func fire_flash(with_light: bool) -> void:
	var quiet := attachments.is_silenced(data.silenced)
	var flash_scale := 1.0
	if not quiet:
		if data.pellets > 1:
			flash_scale = 1.35
		elif data.scope == WeaponData.Scope.SNIPER:
			flash_scale = 1.2
		elif data.kind == WeaponData.Kind.PISTOL:
			flash_scale = 0.85
		elif data.rounds_per_minute > 780.0:
			flash_scale = 0.8
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.8, 1.25) * (0.28 if quiet else flash_scale)
	_flash.visible = true
	_light.visible = with_light and not quiet
	_flash_left = 0.045


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash.visible = false
			_light.visible = false


func make_first_person(fov := 75.0) -> Array[BaseMaterial3D]:
	return prepare_first_person(self, fov)


## First-person copies render on the main camera with z_clip and viewmodel FOV
## override, keeping full world lighting and sharp anisotropic textures.
static func prepare_first_person(root: Node, fov := 75.0) -> Array[BaseMaterial3D]:
	var changed: Array[BaseMaterial3D] = []
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.top_level:
			continue
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null:
				continue
			var material := source.duplicate() as BaseMaterial3D
			material.use_z_clip_scale = true
			material.z_clip_scale = 0.35
			material.use_fov_override = true
			material.fov_override = fov
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				material.metallic = 0.45
			if material.normal_enabled:
				material.normal_scale = maxf(material.normal_scale, 1.15)
			mesh.set_surface_override_material(surface, material)
			changed.append(material)
	return changed


func _build_flash() -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flash_material.albedo_texture = Effects.flash_texture()
		_flash_material.albedo_color = Color(1.0, 0.82, 0.5)
	var size := 0.3 if data.stock else 0.2
	_flash = Node3D.new()
	_flash.position = muzzle_point + Vector3(0, 0, -0.03)
	add_child(_flash)
	for index in 3:
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size if index == 0 else Vector2(size * 1.7, size * 0.6)
		quad.material = _flash_material
		var view := MeshInstance3D.new()
		view.mesh = quad
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if index > 0:
			view.rotation = Vector3(0, PI * 0.5, 0)
			view.position.z = -size * 0.6
			view.basis = Basis(Vector3.BACK, PI * 0.5 * index) * view.basis
		_flash.add_child(view)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.light_energy = 3.0
	_light.omni_range = 7.0
	_light.position = muzzle_point + Vector3(0, 0.05, -0.15)
	add_child(_light)
	_flash.visible = false
	_light.visible = false
