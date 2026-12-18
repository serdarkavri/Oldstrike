class_name Bomb
extends Node3D
## The C4 of Bomb Defusal: carried, dropped or ticking.

enum State { CARRIED, DROPPED, PLANTED, DEFUSED, GONE }

const FUSE := 40.0
const PICKUP_RADIUS := 1.2

var state := State.CARRIED
var carrier: Combatant
## Index into Arena.BOMB_SITES once planted.
var site := -1
var left := FUSE

var _beep_left := 0.0
var _model: Node3D
var _lamp: MeshInstance3D
var _light: OmniLight3D
var _clock: Label3D


func _ready() -> void:
	_model = (preload("res://assets/weapons/c4.glb") as PackedScene).instantiate()
	add_child(_model)
	var bulb := SphereMesh.new()
	bulb.radius = 0.007
	bulb.height = 0.014
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.15, 0.1)
	bulb.material = red
	_lamp = MeshInstance3D.new()
	_lamp.mesh = bulb
	_lamp.position = Vector3(0.05, 0.095, 0.02)
	add_child(_lamp)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.2, 0.15)
	_light.omni_range = 1.8
	_light.position = Vector3(0, 0.3, 0)
	add_child(_light)
	_clock = Label3D.new()
	_clock.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_clock.pixel_size = 0.0016
	_clock.position = Vector3(0, 0.26, 0)
	_clock.modulate = Color(1.0, 0.35, 0.25)
	_clock.outline_size = 10
	add_child(_clock)
	carry(null)


func carry(who: Combatant) -> void:
	state = State.CARRIED
	carrier = who
	visible = false


func drop(at: Vector3) -> void:
	state = State.DROPPED
	carrier = null
	visible = true
	global_position = at
	_lamp.visible = false
	_light.visible = false
	_clock.visible = false


func plant(at: Vector3, which_site: int, yaw: float) -> void:
	state = State.PLANTED
	carrier = null
	site = which_site
	left = FUSE
	_beep_left = 0.0
	visible = true
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_clock.visible = true


func defuse() -> void:
	state = State.DEFUSED
	_lamp.visible = false
	_light.visible = false
	_clock.visible = false


func explode() -> void:
	state = State.GONE
	visible = false


func _process(delta: float) -> void:
	if state != State.PLANTED:
		return
	_beep_left -= delta
	# The beeps come faster and faster.
	if _beep_left <= 0.0:
		_beep_left = 0.12 + 0.88 * maxf(left, 0.0) / FUSE
		Sfx.play_at(&"bomb_beep", global_position, 1.0, 0.0)
		_lamp.visible = true
		_light.visible = true
		_light.light_energy = 1.6
	else:
		_light.light_energy = move_toward(_light.light_energy, 0.0, delta * 12.0)
		_lamp.visible = _light.light_energy > 0.4
	_clock.text = "%02d:%02d" % [int(left) / 60, int(left) % 60]
