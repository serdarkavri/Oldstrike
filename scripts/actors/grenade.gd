class_name Grenade
extends RigidBody3D
## A thrown grenade. All of them bounce; what they do next depends on the kind.

enum Kind { FRAG, FLASH, SMOKE, FIRE }

const IDS: Array[StringName] = [&"frag", &"flash", &"smoke", &"molotov"]
const NAME_KEYS: Array[String] = ["GRENADE_FRAG", "GRENADE_FLASH", "GRENADE_SMOKE", "GRENADE_FIRE"]
const PRICES: Array[int] = [300, 200, 300, 400]
## How many of each kind one person can carry.
const LIMITS: Array[int] = [1, 2, 1, 1]
## From the model's rear face to its middle.
const CENTRES: Array[Vector3] = [Vector3(0, 0, 0.033), Vector3(0, 0, 0.026), Vector3(0, 0, 0.036), Vector3(0, 0, 0.03)]
const FUSES: Array[float] = [1.7, 1.5, 3.0, 2.4]
const THROW_SPEED := 17.0
const RADIUS := 8.0
const DAMAGE := 125.0
const FLASH_RANGE := 28.0

var kind := Kind.FRAG
var thrower: Combatant
var _fuse_left := 1.7
var _age := 0.0


static func model(which: int) -> PackedScene:
	return load("res://assets/weapons/%s.glb" % IDS[which])


## Velocity of a throw in that direction. `lob` is the short underhand throw.
static func launch(direction: Vector3, carried: Vector3, lob: bool) -> Vector3:
	return direction * THROW_SPEED * (0.5 if lob else 1.0) + Vector3.UP * (2.2 if lob else 3.0) + carried * 0.5


func _ready() -> void:
	_fuse_left = FUSES[kind]
	collision_layer = 4
	collision_mask = 1
	mass = 0.4
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.38
	physics_material_override.friction = 0.8
	angular_damp = 3.0
	linear_damp = 0.15
	var sphere := SphereShape3D.new()
	sphere.radius = 0.06
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	add_child(shape)
	var view := model(kind).instantiate() as Node3D
	view.position = CENTRES[kind]
	add_child(view)
	angular_velocity = Vector3(randf_range(-9, 9), randf_range(-4, 4), randf_range(-9, 9))
	body_entered.connect(_on_touched)


func _physics_process(delta: float) -> void:
	_age += delta
	_fuse_left -= delta
	# Smoke waits until the can lies still.
	if kind == Kind.SMOKE and _age > 0.8 and linear_velocity.length() < 0.4:
		_fuse_left = 0.0
	if _fuse_left <= 0.0:
		_go_off()


func _on_touched(_body: Node) -> void:
	if kind == Kind.FIRE:
		var floor_ := _ground(0.5)
		if floor_:
			_go_off.call_deferred()
			return
	Sfx.play_at(&"bounce", global_position, 1.0, -8.0)


func _ground(depth: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.1, global_position + Vector3.DOWN * depth, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _go_off() -> void:
	if is_queued_for_deletion():
		return
	var root := get_parent() as Effects
	match kind:
		Kind.FRAG:
			explode(root, global_position, RADIUS, DAMAGE, thrower, &"frag")
		Kind.FLASH:
			_flash(root)
		Kind.SMOKE:
			var ground := _ground(4.0)
			root.add_child(SmokeCloud.create(ground.position if ground else global_position))
		Kind.FIRE:
			var ground := _ground(6.0)
			if ground:
				root.add_child(FireArea.create(ground.position, thrower))
	queue_free()


## Radial damage with wall occlusion. Also used by the airstrike and the bomb.
static func explode(root: Effects, at: Vector3, radius: float, damage: float, owner_: Combatant, cause: StringName) -> void:
	root.explosion(at, radius)
	Sfx.play_at(&"explosion", at, 1.0, 6.0)
	for node in root.get_tree().get_nodes_in_group("combatants"):
		var target := node as Combatant
		var distance := at.distance_to(target.chest_position())
		if target is Player:
			(target as Player).shake(clampf(1.4 - distance / (radius * 3.0), 0.0, 1.0))
		if target.alive and distance <= radius and not root.blocked(at + Vector3.UP * 0.15, target.chest_position()):
			var falloff := float(StrikeCore.blast_falloff(distance, radius))
			var blast_dir := (target.chest_position() - at).normalized()
			var impulse := (blast_dir + Vector3.UP * 0.45).normalized() * float(StrikeCore.blast_impulse(damage, falloff))
			root.blood(target.chest_position(), blast_dir, clampf(falloff * 1.6, 0.7, 1.8), false)
			target.take_damage(damage * falloff, owner_, Combatant.Zone.CHEST, cause, at, 0.6, target.chest_position(), impulse)


## Blinds everyone who can see the flash; looking away helps a lot.
func _flash(root: Effects) -> void:
	root.flash_burst(global_position)
	Sfx.play_at(&"flash_bang", global_position, 1.0, 4.0)
	for node in get_tree().get_nodes_in_group("combatants"):
		var target := node as Combatant
		var eye := target.eye_position()
		var distance := global_position.distance_to(eye)
		if not target.alive or distance > FLASH_RANGE or root.blocked(global_position + Vector3.UP * 0.1, eye) \
				or root.in_smoke(global_position, eye):
			continue
		var facing := target.look_direction().dot((global_position - eye).normalized())
		target.blind(float(StrikeCore.flash_blind_seconds(distance, FLASH_RANGE, facing)), thrower)
