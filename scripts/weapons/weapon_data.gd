class_name WeaponData
extends Resource
## Static tuning for one weapon. Edit the .tres files in res://data/weapons.

enum Kind { PISTOL, SMG, SHOTGUN, RIFLE, SNIPER, MACHINE_GUN, KNIFE }
enum Slot { PRIMARY, SECONDARY, MELEE }
enum Reload { MAGAZINE, SHELLS, CYLINDER, TOP }
enum Scope { NONE, OPTIC, SNIPER }
enum Buyer { BOTH, CT, T }

@export var id: StringName
@export var display_name := ""
@export var kind: Kind = Kind.RIFLE
@export var slot: Slot = Slot.PRIMARY

@export_group("Economy")
## Which side can buy it in Bomb Defusal.
@export var buyer: Buyer = Buyer.BOTH
@export var price := 0
@export var kill_reward := 300

@export_group("Damage")
@export var damage := 25.0
@export var headshot_multiplier := 4.0
## Share of the damage that goes through body armour.
@export_range(0.0, 1.0, 0.005) var armour_ratio := 0.7
## Share of the damage left after every 12 metres.
@export_range(0.5, 1.0, 0.01) var falloff := 0.97
@export var pellets := 1
@export var max_range := 120.0

@export_group("Handling")
@export var automatic := true
@export var rounds_per_minute := 650.0
@export var magazine := 30
@export var reserve := 90
@export var reload_time := 2.4
## Seconds before a drawn weapon can fire.
@export var draw_time := 0.9
## Cone half-angles in degrees: standing still, aiming, and added at full speed.
@export var hip_spread := 0.6
@export var aim_spread := 0.2
@export var move_spread := 3.5
## Added per shot while the trigger stays down, up to ten shots.
@export var bloom := 0.1
## Camera kick per shot in degrees, and how far a spray wanders sideways.
@export var recoil := 0.7
@export var recoil_side := 0.35
@export var aim_fov := 50.0
## Running speed compared with carrying a knife.
@export var move_multiplier := 0.9
@export var scope: Scope = Scope.NONE
@export var silenced := false

@export_group("Model")
## Barrel along -Z, rear end at the origin, real size. Optional child meshes
## "Mag" and "Bolt" are animated. Loaded when first used.
@export_file("*.glb") var model_path := ""
## Uniform scale of the model around the grip (pistols are enlarged to fit the hands).
@export var model_scale := 1.0
## Points on the gun in metres: x = distance from the rear end, y = height
## above the middle of the model's bounding box.
@export var grip := Vector2(0.268, -0.045)
@export var support := Vector2(0.55, 0.037)
@export var magazine_point := Vector2(0.425, -0.07)
@export var ejector := Vector2(0.4, 0.06)
## Centre of the sight picture; sight_side moves it left or right.
@export var sight_height := 0.14
@export var sight_side := 0.0
@export var muzzle := Vector2(0.86, 0.065)
## Degrees the firing hand is rolled forward on stocks without a pistol grip.
@export var grip_tilt := 0.0
## Both hands go on the grip.
@export var pistol_grip := false
## Rests in the shoulder. Without a stock the gun is held out in front.
@export var stock := true
## Knives: the blade leaves the bottom of the fist, like a karambit.
@export var reverse_grip := false
@export var reload_style: Reload = Reload.MAGAZINE
## Metres the "Bolt" mesh travels: a pump, a bolt handle, or a slide.
@export var bolt_travel := 0.0
## Worked by hand after every shot: a pump, or the bolt of a sniper rifle.
@export var pump_action := false
## Metres from the eye to the grip while aiming.
@export var aim_distance := 0.2
## Metres the first-person shoulders are lowered, to keep forearms out of view.
@export var arms_drop := 0.0
## Extra first-person offset for bulky guns.
@export var hip_offset := Vector3.ZERO

@export_group("Sound")
@export var shot_sounds := 2
@export var reload_sound: StringName = &"reload_rifle"

static var _scenes: Dictionary[String, PackedScene] = {}

var _icon: Texture2D


func seconds_per_shot() -> float:
	return float(StrikeCore.weapon_seconds_per_shot(rounds_per_minute))


func is_knife() -> bool:
	return kind == Kind.KNIFE


func has_scope() -> bool:
	return scope != Scope.NONE


func load_model() -> PackedScene:
	if not _scenes.has(model_path):
		_scenes[model_path] = load(model_path)
	return _scenes[model_path]


## Kept in memory, or it would be freed before a canvas item has drawn it.
func icon() -> Texture2D:
	if _icon == null:
		_icon = load("res://assets/ui/weapons/%s.png" % id)
	return _icon


## `side` is 0 for CT and 1 for T.
func can_buy(side: int) -> bool:
	return bool(StrikeCore.weapon_can_buy(price, buyer, side))


## Damage after `distance` metres, before armour and hit location.
func damage_at(distance: float) -> float:
	return float(StrikeCore.weapon_damage_at(damage, falloff, distance))
