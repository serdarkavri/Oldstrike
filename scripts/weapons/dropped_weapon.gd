class_name DroppedWeapon
extends Node3D
## A weapon lying on the floor, with its ammo, until somebody takes it.

const REACH := 1.5

var state: WeaponState

var _gun: WeaponModel


static func create(weapon: WeaponState, from: Transform3D, ground: float, push: Vector3) -> DroppedWeapon:
	var drop := DroppedWeapon.new()
	drop.state = weapon
	drop.transform = from.orthonormalized()
	drop._fall.call_deferred(ground, push)
	return drop


func _ready() -> void:
	add_to_group("dropped")
	_gun = WeaponModel.build(state.data)
	add_child(_gun)
	# The camera of somebody who just died lies right next to their own gun.
	for mesh: GeometryInstance3D in _gun.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_begin = 0.95


func _fall(ground: float, push: Vector3) -> void:
	var lying := Vector3(0, rotation.y + randf_range(-0.9, 0.9), PI * 0.5)
	var spot := Vector3(position.x + push.x, ground + 0.03, position.z + push.z)
	var seconds := clampf(sqrt(maxf(position.y - ground, 0.1) / 9.0), 0.15, 0.7)
	var tween := create_tween()
	tween.tween_property(self, "position:y", spot.y, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(self, "position:x", spot.x, seconds)
	tween.parallel().tween_property(self, "position:z", spot.z, seconds)
	tween.parallel().tween_property(self, "rotation", lying, seconds)


## Nearest weapon within reach that the person could use, or null.
static func near(who: Combatant) -> DroppedWeapon:
	var best: DroppedWeapon = null
	var best_distance := REACH
	for drop: DroppedWeapon in who.get_tree().get_nodes_in_group("dropped"):
		var distance := drop.global_position.distance_to(who.global_position)
		if distance < best_distance and not drop.is_queued_for_deletion():
			best = drop
			best_distance = distance
	return best
