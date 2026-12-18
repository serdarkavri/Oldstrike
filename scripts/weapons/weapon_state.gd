class_name WeaponState
extends RefCounted
## Runtime ammo, cooldown, spray, reload, and modular attachment state for one carried weapon.

var data: WeaponData
var attachments := AttachmentData.new()
var _runtime: StrikeWeaponState

var max_magazine: int:
	get:
		return int(_runtime.get_max_magazine())
	set(value):
		_runtime.set_max_magazine(value)
var ammo: int:
	get:
		return int(_runtime.get_ammo())
	set(value):
		_runtime.set_ammo(value)
var reserve: int:
	get:
		return int(_runtime.get_reserve())
	set(value):
		_runtime.set_reserve(value)
var cooldown: float:
	get:
		return float(_runtime.get_cooldown())
	set(value):
		_runtime.set_cooldown(value)
var reload_left: float:
	get:
		return float(_runtime.get_reload_left())
	set(value):
		_runtime.set_reload_left(value)
var spray: float:
	get:
		return float(_runtime.get_spray())
	set(value):
		_runtime.set_spray(value)


func _init(weapon: WeaponData, att: AttachmentData = null) -> void:
	data = weapon
	attachments = att if att != null else AttachmentData.new()
	_runtime = StrikeCore.new_weapon_state(
			data.magazine, data.reserve, data.reload_time, data.seconds_per_shot(), data.is_knife())


func apply_extended_mag() -> void:
	_runtime.apply_extended_mag()


func is_silenced() -> bool:
	return attachments.is_silenced(data.silenced)


func refill() -> void:
	_runtime.refill()


func is_reloading() -> bool:
	return _runtime.is_reloading()


func can_fire() -> bool:
	return _runtime.can_fire()


func consume_shot() -> void:
	_runtime.consume_shot()


func start_reload(speed := 1.0) -> bool:
	return _runtime.start_reload(speed)


func cancel_reload() -> void:
	_runtime.cancel_reload()


func tick(delta: float, trigger_held: bool) -> bool:
	return _runtime.tick(delta, trigger_held)
