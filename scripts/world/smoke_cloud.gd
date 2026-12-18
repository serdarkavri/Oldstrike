class_name SmokeCloud
extends Node3D
## Opaque smoke for 16 seconds. Bots cannot see through it.

const RADIUS := 3.5
const SECONDS := 16.0
const FADE := 3.0

static var _material: StandardMaterial3D

var _age := 0.0
var _puffs: Array[MeshInstance3D] = []
var _spots: Array[Vector3] = []


static func create(at: Vector3) -> SmokeCloud:
	var cloud := SmokeCloud.new()
	cloud.position = at + Vector3.UP * 1.3
	return cloud


## 0 when clear, 1 when a full-sized opaque cloud.
func density() -> float:
	return smoothstep(0.0, 0.9, _age) * (1.0 - smoothstep(SECONDS, SECONDS + FADE, _age))


func radius() -> float:
	return RADIUS * smoothstep(0.0, 1.1, _age + 0.15)


## Whether the straight line between two points passes through the cloud.
func hides(from: Vector3, to: Vector3) -> bool:
	if density() < 0.6:
		return false
	var nearest := Geometry3D.get_closest_point_to_segment(global_position, from, to)
	return nearest.distance_to(global_position) < radius() * 0.85


func _ready() -> void:
	add_to_group("smoke")
	Sfx.play_at(&"smoke_pop", global_position, 1.0, 2.0)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RADIUS * 1.5
	quad.material = _smoke_material()
	var count := 22 if Settings.effects > 0 else 14
	for index in count:
		var puff := MeshInstance3D.new()
		puff.mesh = quad
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		_puffs.append(puff)
		# Evenly spread over a flattened ball (golden spiral), larger ones inside.
		var height := 1.0 - 2.0 * (index + 0.5) / count
		var angle := index * 2.39996
		var ring := sqrt(1.0 - height * height)
		_spots.append(Vector3(cos(angle) * ring, height * 0.72, sin(angle) * ring) * RADIUS * (0.35 if index % 3 == 0 else 0.68))
	_place()


func _process(delta: float) -> void:
	_age += delta
	if _age > SECONDS + FADE:
		queue_free()
		return
	_place()


func _place() -> void:
	var grown := radius() / RADIUS
	var alpha := density()
	for index in _puffs.size():
		var drift := Vector3(sin(_age * 0.31 + index), sin(_age * 0.23 + index * 2.0) * 0.5, cos(_age * 0.27 + index)) * 0.22
		_puffs[index].position = (_spots[index] + drift) * grown
		_puffs[index].scale = Vector3.ONE * lerpf(0.35, 1.0, grown) * (0.9 + 0.2 * sin(index * 1.7))
		_puffs[index].transparency = 1.0 - alpha


static func _smoke_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_material.billboard_keep_scale = true
		_material.albedo_texture = Effects.puff_texture()
		_material.albedo_color = Color(0.74, 0.76, 0.77, 0.95)
		_material.disable_fog = true
	return _material
