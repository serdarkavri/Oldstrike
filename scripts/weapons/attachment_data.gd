class_name AttachmentData
extends RefCounted
## Modular weapon attachments (optics, barrels, lasers) applied cleanly as stat
## multipliers and 3D socket accessories without mutating base WeaponData .tres files.

enum Optic { NONE, RED_DOT, HOLO, ACOG }
enum Barrel { NONE, SILENCER, BRAKE }
enum Laser { NONE, GREEN, RED }

const OPTIC_KEYS: Array[String] = ["ATT_NONE", "ATT_RED_DOT", "ATT_HOLO", "ATT_ACOG"]
const BARREL_KEYS: Array[String] = ["ATT_NONE", "ATT_SILENCER", "ATT_BRAKE"]
const LASER_KEYS: Array[String] = ["ATT_NONE", "ATT_LASER_GREEN", "ATT_LASER_RED"]

var optic: Optic = Optic.NONE
var barrel: Barrel = Barrel.NONE
var laser: Laser = Laser.NONE


static func make(o: int = 0, b: int = 0, l: int = 0) -> AttachmentData:
	var att := AttachmentData.new()
	att.optic = clampi(o, 0, Optic.size() - 1) as Optic
	att.barrel = clampi(b, 0, Barrel.size() - 1) as Barrel
	att.laser = clampi(l, 0, Laser.size() - 1) as Laser
	return att


func spread_factor(aiming: bool) -> float:
	return float(StrikeCore.attachment_spread_factor(optic, barrel, laser, aiming))


func recoil_factor() -> float:
	return float(StrikeCore.attachment_recoil_factor(barrel))


func is_silenced(base_silenced: bool) -> bool:
	return bool(StrikeCore.attachment_is_silenced(base_silenced, barrel))


func aim_fov_for(data: WeaponData) -> float:
	return float(StrikeCore.attachment_aim_fov(optic, data.aim_fov, data.scope))


func effective_scope(data: WeaponData) -> WeaponData.Scope:
	return int(StrikeCore.attachment_effective_scope(optic, data.scope)) as WeaponData.Scope


func laser_color() -> Color:
	return Color(0.18, 1.0, 0.45) if laser == Laser.GREEN else Color(1.0, 0.16, 0.14)
