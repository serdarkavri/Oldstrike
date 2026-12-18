class_name FireArea
extends Node3D
## Burning floor left by a Molotov. Smoke puts it out.

const RADIUS := 3.0
const SECONDS := 7.0
const DAMAGE_PER_SECOND := 38.0
const TICK := 0.25

var thrower: Combatant

var _left := SECONDS
var _next_tick := 0.0
var _flames: CPUParticles3D
var _light: OmniLight3D
var _glow: MeshInstance3D
var _sound: AudioStreamPlayer3D


static func create(at: Vector3, owner_: Combatant) -> FireArea:
	var area := FireArea.new()
	area.position = at
	area.thrower = owner_
	return area


func _ready() -> void:
	add_to_group("fire")
	var effects := get_parent() as Effects
	Sfx.play_at(&"molotov_break", global_position, 1.0, 4.0)
	_flames = effects.flames(RADIUS)
	add_child(_flames)
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * RADIUS * 2.3
	var heat := StandardMaterial3D.new()
	heat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	heat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	heat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	heat.albedo_texture = Effects.puff_texture()
	heat.albedo_color = Color(1.0, 0.36, 0.08, 0.45)
	disc.material = heat
	_glow = MeshInstance3D.new()
	_glow.mesh = disc
	_glow.position.y = 0.03
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.omni_range = RADIUS * 2.4
	_light.position.y = 0.9
	add_child(_light)
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = Sfx.stream_of(&"fire_loop")
	_sound.bus = &"World"
	_sound.unit_size = 5.0
	_sound.max_distance = 40.0
	add_child(_sound)
	_sound.play()


func burns(at: Vector3) -> bool:
	var offset := at - global_position
	return _left > 0.0 and absf(offset.y) < 1.2 and Vector2(offset.x, offset.z).length() < RADIUS


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= -1.0:
		queue_free()
		return
	for cloud: SmokeCloud in get_tree().get_nodes_in_group("smoke"):
		if cloud.density() > 0.5 and cloud.global_position.distance_to(global_position) < SmokeCloud.RADIUS + 1.0:
			_left = minf(_left, 0.0)
	_flames.emitting = _left > 0.4
	_light.light_energy = clampf(_left, 0.0, 1.0) * randf_range(1.6, 2.4)
	_glow.transparency = 1.0 - clampf(_left, 0.0, 1.0) * randf_range(0.8, 1.0)
	_sound.volume_db = linear_to_db(clampf(_left * 2.0, 0.001, 1.0))
	_next_tick -= delta
	if _left <= 0.0 or _next_tick > 0.0:
		return
	_next_tick = TICK
	for node in get_tree().get_nodes_in_group("combatants"):
		var target := node as Combatant
		if target.alive and burns(target.global_position):
			target.take_damage(DAMAGE_PER_SECOND * TICK, thrower, Combatant.Zone.BURN, &"molotov", global_position)
