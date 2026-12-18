extends Node
## Autoload "Sfx". Plays the files in res://assets/sounds. Names ending in _0,
## _1, ... are variations of one sound and are picked at random.
## Buses (World, UI, Ambience) come from default_bus_layout.tres.

const FOLDER := "res://assets/sounds/"
const VOICES := 32
const FAR_DISTANCE := 22.0
## Every sound except the gunshots, which come from the weapon list.
const SOUNDS: Array[String] = [
	"step_0", "step_1", "step_2", "step_metal_0", "step_metal_1", "step_metal_2", "step_wood_0", "step_wood_1",
	"step_wood_2", "land", "hit_metal_0", "hit_metal_1", "hit_metal_2", "hit_wood_0", "hit_wood_1", "hit_wood_2",
	"hit_flesh_0", "hit_flesh_1", "hit_flesh_2", "hit_concrete_0", "hit_concrete_1", "hit_concrete_2", "hit_armour",
	"hit_helmet", "reload_rifle", "reload_pistol", "reload_shell", "pump", "bolt", "draw", "dry", "zoom",
	"knife_swing_0", "knife_swing_1", "knife_hit", "knife_stab", "knife_wall", "knife_draw",
	"pin", "throw", "bounce", "explosion", "flash_bang", "ear_ring", "smoke_pop", "molotov_break", "fire_loop",
	"bomb_beep", "bomb_keys", "bomb_planted", "bomb_defused", "bomb_explode", "defuse",
	"marker", "marker_head", "marker_kill", "ui_hover", "ui_click", "ui_back", "ui_confirm", "ui_buy", "ui_deny",
	"tick", "round_start", "round_win", "round_lose", "ambience",
]

var _streams: Dictionary[StringName, Array] = {}
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_flat: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_flat := 0
var _ambience: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for file in files():
		var stream := load(FOLDER + file + ".ogg") as AudioStream
		var group := file
		if file.right(1).is_valid_int():
			group = file.left(file.rfind("_"))
		if not _streams.has(group):
			_streams[StringName(group)] = []
		_streams[StringName(group)].append(stream)
	for sound: StringName in [&"fire_loop", &"ambience"]:
		(stream_of(sound) as AudioStreamOggVorbis).loop = true
	for i in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"World"
		voice.unit_size = 9.0
		voice.max_distance = 110.0
		voice.attenuation_filter_cutoff_hz = 7000.0
		add_child(voice)
		_voices_3d.append(voice)
	for i in 16:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices_flat.append(voice)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = &"Ambience"
	_ambience.stream = stream_of(&"ambience")
	add_child(_ambience)


func files() -> Array[String]:
	var names := SOUNDS.duplicate()
	for data in Game.WEAPONS:
		if data.is_knife():
			continue
		for index in data.shot_sounds:
			names.append("shot_%s_%d" % [data.id, index])
		names.append("shot_%s_far" % data.id)
	return names


func stream_of(sound: StringName) -> AudioStream:
	return _streams[sound].pick_random()


func play_at(sound: StringName, at: Vector3, pitch := 1.0, volume_db := 0.0) -> void:
	var voice := _voices_3d[_next_3d]
	_next_3d = (_next_3d + 1) % _voices_3d.size()
	voice.stream = stream_of(sound)
	voice.global_position = at
	voice.pitch_scale = pitch * randf_range(0.96, 1.04)
	voice.volume_db = volume_db
	voice.play()


## Sounds without a place in the world: the player's own and the interface.
func play(sound: StringName, pitch := 1.0, volume_db := 0.0, bus: StringName = &"World") -> void:
	var voice := _voices_flat[_next_flat]
	_next_flat = (_next_flat + 1) % _voices_flat.size()
	voice.stream = stream_of(sound)
	voice.pitch_scale = pitch
	voice.volume_db = volume_db
	voice.bus = bus
	voice.play()


func ui(sound: StringName, volume_db := 0.0) -> void:
	play(sound, 1.0, volume_db, &"UI")


## Gunshots: the player's own are full-range, others switch to the recording
## made at a distance when they are far away.
func shot(data: WeaponData, at: Vector3, own: bool, silenced := false) -> void:
	var sound := StringName("shot_" + data.id)
	var quiet := silenced or data.silenced
	if own:
		play(sound, randf_range(1.12, 1.2) if quiet and not data.silenced else randf_range(0.97, 1.03), -9.0 if quiet and not data.silenced else -3.0)
		return
	var camera := get_viewport().get_camera_3d()
	var far := camera != null and camera.global_position.distance_to(at) > FAR_DISTANCE
	play_at(StringName(sound + "_far") if far else sound, at, 1.15 if quiet and not data.silenced else 1.0, (-9.0 if quiet else 3.0) if far else (-7.0 if quiet and not data.silenced else -1.0))


func set_ambience(active: bool) -> void:
	if active and not _ambience.playing:
		_ambience.play()
	elif not active:
		_ambience.stop()


func stop_all() -> void:
	for voice in _voices_3d:
		voice.stop()
	for voice in _voices_flat:
		voice.stop()
	set_ambience(false)
