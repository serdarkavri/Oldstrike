class_name GunHold
extends RefCounted
## Where both hands belong on a gun, at rest and during reloads.
## Built on oldstrike-debug's hand_motion.res (arms.glb wrist-space poses)
## and extended for all 27 weapons (bullpups, top-mag P90, bolt-action, knives).

const HANDS := preload("res://assets/characters/hand_motion.res")
const SUPPORT_POINT := Vector3(0.0, 0.082, -0.282)
const MAGAZINE_POINT := Vector3(0.0, -0.025, -0.157)
const SHELL_CYCLES := 4
const MAGAZINE_FRAME := 63

# Results of rest() and reload().
var tilt := Transform3D.IDENTITY
var left := Transform3D.IDENTITY
var fingers: Dictionary = {}
var pump := 0.0


static func right(gun: WeaponModel) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(gun.data.grip_tilt)), Vector3.ZERO) * HANDS.right_hand


## Turns a blade modelled along -Z so it leaves the thumb side of the closed
## right hand, or the bottom side in a reverse grip (karambit), edge forward.
static func blade(reverse: bool) -> Basis:
	if reverse:
		return (Basis(Vector3.RIGHT, -1.65) * Basis(Vector3.BACK, 0.25)).orthonormalized()
	return Basis(Vector3.RIGHT, 0.32).orthonormalized()


## Right hand while cycling a bolt-action sniper rifle. `amount` runs 0..1.
func work_bolt(gun: WeaponModel, amount: float) -> Transform3D:
	var travel := smoothstep(0.32, 0.5, amount) * (1.0 - smoothstep(0.54, 0.7, amount))
	var lift := smoothstep(0.2, 0.32, amount) * (1.0 - smoothstep(0.7, 0.8, amount))
	gun.set_bolt(travel)
	var grip := right(gun)
	var knob := gun.ejector_point + Vector3(0.035, 0.015 + 0.03 * lift, 0.09 + gun.data.bolt_travel * travel)
	var held := Transform3D(Basis(Vector3.BACK, 0.55 + 0.3 * lift) * grip.basis, knob)
	return grip.interpolate_with(held, smoothstep(0.0, 0.2, amount) * (1.0 - smoothstep(0.8, 1.0, amount)))


static func support(gun: WeaponModel) -> Transform3D:
	if gun.data.pistol_grip:
		var p := HANDS.left_on_grip.translated(Vector3(0.026, -0.020, -0.028))
		p.basis = Basis(Vector3.UP, -0.45) * Basis(Vector3.BACK, -0.30) * p.basis
		return p)
	var base := (HANDS.clips.reload.left[0] as Transform3D).translated(gun.support_point - SUPPORT_POINT)
	base.origin += Vector3(-0.006, -0.022, -0.015)
	base.basis = Basis(Vector3.BACK, -0.20) * base.basis
	return base


static func support_fingers(gun: WeaponModel) -> Dictionary:
	return HANDS.left_on_grip_fingers if gun.data.pistol_grip else HANDS.clips.reload.fingers[0]


static func on_magazine(gun: WeaponModel) -> Transform3D:
	return (HANDS.clips.reload.left[MAGAZINE_FRAME] as Transform3D).translated(gun.magazine_point - MAGAZINE_POINT)


static func blend_fingers(from: Dictionary, to: Dictionary, amount: float) -> Dictionary:
	if amount <= 0.0 or amount >= 1.0:
		return from if amount <= 0.0 else to
	var result := {}
	for bone: String in to:
		if from.has(bone):
			result[bone] = (from[bone] as Quaternion).slerp(to[bone], amount)
		else:
			result[bone] = to[bone]
	return result


func rest(gun: WeaponModel) -> void:
	tilt = Transform3D.IDENTITY
	left = support(gun)
	fingers = support_fingers(gun)
	pump = 0.0


## `progress` runs from 0 to 1. `empty` also closes the bolt.
func reload(gun: WeaponModel, progress: float, empty: bool) -> void:
	rest(gun)
	match gun.data.reload_style:
		WeaponData.Reload.SHELLS:
			_turn(Vector3(0.3, -0.12, -0.5), Vector3(-0.035, 0.06, -0.03),
				smoothstep(0.0, 0.1, progress) * (1.0 - smoothstep(0.86, 1.0, progress)))
			_shells(gun, progress)
			pump = _pulse(progress, 0.91, 0.06)
		WeaponData.Reload.CYLINDER:
			_tilt(smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.88, 1.0, progress)))
			gun.open_cylinder(smoothstep(0.08, 0.18, progress) * (1.0 - smoothstep(0.8, 0.87, progress)))
			var reach := smoothstep(0.1, 0.25, progress) * (1.0 - smoothstep(0.84, 0.97, progress))
			var fetch := _pulse(progress, 0.42, 0.14)
			left = left.interpolate_with(on_magazine(gun).translated(
				Vector3(-0.045, -0.01, 0) + Vector3(-0.06, -0.3, 0.12) * fetch), reach)
			fingers = blend_fingers(fingers, HANDS.clips.reload.fingers[MAGAZINE_FRAME], reach)
		WeaponData.Reload.TOP:
			_top_magazine(gun, progress)
		_:
			_magazine(gun, progress, empty)


func _magazine(gun: WeaponModel, progress: float, empty: bool) -> void:
	var clip: Dictionary = HANDS.clips["reload_empty" if empty else "reload"]
	var frames: int = (clip.gun as Array).size()
	var at := progress * (frames - 1)
	var index := mini(int(at), frames - 2)
	var blend := at - index
	tilt = (clip.gun[index] as Transform3D).interpolate_with(clip.gun[index + 1], blend)
	if gun.magazine_point.z > 0.0:
		# Bullpups carry the magazine behind the grip: lift it into view.
		tilt.origin += Vector3(-0.02, 0.05, -0.05) * smoothstep(0.0, 0.14, progress) * (1.0 - smoothstep(0.8, 1.0, progress))
	var hand := (clip.left[index] as Transform3D).interpolate_with(clip.left[index + 1], blend)
	gun.set_magazine((clip.magazine[index] as Transform3D).interpolate_with(clip.magazine[index + 1], blend))
	if empty:
		gun.set_bolt(1.0 - smoothstep(0.72, 0.75, progress))
	var away := smoothstep(0.0, 0.1, hand.origin.distance_to((clip.left[0] as Transform3D).origin))
	left = left.interpolate_with(hand.translated(gun.magazine_point - MAGAZINE_POINT), away)
	fingers = blend_fingers(fingers, clip.fingers[index], away) if gun.data.pistol_grip else clip.fingers[index]


func _top_magazine(gun: WeaponModel, progress: float) -> void:
	var showing := smoothstep(0.0, 0.12, progress) * (1.0 - smoothstep(0.82, 0.97, progress))
	_turn(Vector3(0.1, 0.3, 0.45), Vector3(-0.03, 0.0, -0.09), showing)
	var lifted := smoothstep(0.16, 0.25, progress) * (1.0 - smoothstep(0.66, 0.72, progress))
	var away := smoothstep(0.24, 0.4, progress) * (1.0 - smoothstep(0.46, 0.64, progress))
	var motion := Transform3D(Basis.from_euler(Vector3(0.12 * lifted, 0, 0.5 * away)),
		Vector3(0, 0.05, 0.015) * lifted + Vector3(-0.24, -0.34, 0.12) * away)
	gun.move_magazine(motion)
	var over := Transform3D(Basis(Vector3.BACK, -PI * 0.5), gun.magazine_point) \
			* (HANDS.clips.reload.left[MAGAZINE_FRAME] as Transform3D).translated(-MAGAZINE_POINT)
	var reach := smoothstep(0.03, 0.15, progress) * (1.0 - smoothstep(0.76, 0.92, progress))
	left = left.interpolate_with(motion * over, reach)
	fingers = blend_fingers(fingers, HANDS.clips.reload.fingers[MAGAZINE_FRAME], reach)


func _shells(gun: WeaponModel, progress: float) -> void:
	var port := on_magazine(gun).translated(Vector3(0.012, -0.015, 0.03))
	var belt := port.translated(Vector3(-0.1, -0.28, 0.16))
	var phase := fposmod((progress - 0.1) / 0.72 * SHELL_CYCLES, 1.0)
	var lift := smoothstep(0.15, 0.6, phase) * (1.0 - smoothstep(0.85, 1.0, phase))
	var hand := belt.interpolate_with(port, lift)
	hand.origin.z -= 0.03 * _pulse(phase, 0.75, 0.12)
	left = left.interpolate_with(hand, smoothstep(0.02, 0.12, progress) * (1.0 - smoothstep(0.8, 0.88, progress)))


func _turn(turn: Vector3, shift: Vector3, amount: float) -> void:
	tilt = Transform3D.IDENTITY.interpolate_with(Transform3D(Basis.from_euler(turn), shift), amount)


func _tilt(amount: float) -> void:
	tilt = Transform3D.IDENTITY.interpolate_with(HANDS.clips.reload.gun[MAGAZINE_FRAME], amount)


func _pulse(value: float, centre: float, width: float) -> float:
	return maxf(1.0 - absf(value - centre) / width, 0.0)
