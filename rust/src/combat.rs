// Combat formula mirror of scripts/actors/combatant.gd and grenade.gd.

#[allow(dead_code)]
pub const ZONE_NONE: i64 = 0;
pub const ZONE_HEAD: i64 = 1;
pub const ZONE_CHEST: i64 = 2;
pub const ZONE_STOMACH: i64 = 3;
pub const ZONE_LEGS: i64 = 4;
#[allow(dead_code)]
pub const ZONE_BURN: i64 = 5;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct DamageResult {
    pub amount: f64,
    pub armour: f64,
    pub dealt: f64,
    pub covered: bool,
}

pub fn resolve_damage(
    amount: f64,
    armour: f64,
    helmet: bool,
    zone: i64,
    armour_ratio: f64,
    health: f64,
    kevlar: bool,
) -> DamageResult {
    let mut amount = amount;
    if kevlar {
        amount *= 0.85;
    }
    let covered =
        armour > 0.0 && (zone == ZONE_CHEST || zone == ZONE_STOMACH || (zone == ZONE_HEAD && helmet));
    let mut new_armour = armour;
    if covered {
        let mut through = amount * armour_ratio;
        let mut absorbed = (amount - through) * 0.5;
        if absorbed > new_armour {
            through = amount - new_armour * 2.0;
            absorbed = new_armour;
        }
        new_armour -= absorbed;
        amount = through;
    }
    let dealt = amount.min(health);
    DamageResult {
        amount,
        armour: new_armour,
        dealt,
        covered,
    }
}

pub fn zone_factor(zone: i64) -> f64 {
    match zone {
        ZONE_STOMACH => 1.25,
        ZONE_LEGS => 0.75,
        _ => 1.0,
    }
}

pub fn bleed_amount(dealt: f64, headshot: bool) -> f64 {
    (dealt * 0.08).clamp(2.0, 5.5) + if headshot { 2.0 } else { 0.0 }
}

pub fn bleed_interval(urgency: f64, moving: bool) -> f64 {
    let base = 0.52 + (urgency - 0.0).clamp(0.0, 1.0) * (0.22 - 0.52);
    base * if moving { 0.75 } else { 1.0 }
}

pub fn compute_spread(
    hip_spread: f64,
    aim_spread: f64,
    aiming: bool,
    attachment_factor: f64,
    horizontal_speed: f64,
    on_floor: bool,
    crouching: bool,
) -> f64 {
    let mut spread = if aiming { aim_spread } else { hip_spread };
    spread *= attachment_factor;
    spread *= 1.0 + horizontal_speed * if aiming { 0.04 } else { 0.12 };
    if !on_floor {
        spread *= 1.8;
    }
    if crouching {
        spread *= 0.75;
    }
    spread
}

pub fn recoil_damp(crouching: bool, attachment_recoil: f64) -> f64 {
    (if crouching { 0.72 } else { 1.0 }) * attachment_recoil
}

pub fn blast_falloff(distance: f64, radius: f64) -> f64 {
    if radius <= 0.0 {
        return 0.0;
    }
    let ratio = distance / radius;
    (-4.5 * ratio * ratio).exp()
}

pub fn blast_damage(distance: f64, radius: f64, base_damage: f64) -> f64 {
    base_damage * blast_falloff(distance, radius)
}

pub fn blast_impulse(damage: f64, falloff: f64) -> f64 {
    (damage * falloff * 1.4).clamp(100.0, 185.0)
}

fn remap(value: f64, in_min: f64, in_max: f64, out_min: f64, out_max: f64) -> f64 {
    out_min + (value - in_min) * (out_max - out_min) / (in_max - in_min)
}

pub fn flash_strength(distance: f64, range: f64, facing: f64) -> f64 {
    let falloff = (1.25 - distance / range).clamp(0.0, 1.0);
    falloff * remap(facing.clamp(-0.2, 0.6), -0.2, 0.6, 0.22, 1.0)
}

pub fn flash_blind_seconds(distance: f64, range: f64, facing: f64) -> f64 {
    flash_strength(distance, range, facing) * 3.6
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn damage_armour_and_helmet() {
        let r = resolve_damage(33.3, 0.0, false, ZONE_CHEST, 0.7, 100.0, false);
        assert!((r.amount - 33.3).abs() < 1e-9);
        let r = resolve_damage(33.3, 100.0, false, ZONE_CHEST, 0.7, 100.0, false);
        assert!((r.amount - 23.31).abs() < 1e-6);
        assert!((r.armour - 95.005).abs() < 1e-6);
        assert!(r.covered);
        let r = resolve_damage(100.0, 10.0, true, ZONE_HEAD, 0.7, 100.0, false);
        assert!((r.amount - 80.0).abs() < 1e-9);
        assert!((r.armour - 0.0).abs() < 1e-9);
        assert_eq!(r.dealt, 80.0);
    }

    #[test]
    fn spread_is_stable() {
        let still = compute_spread(0.5, 0.17, false, 1.0, 0.0, true, false);
        let run = compute_spread(0.5, 0.17, false, 1.0, 5.0, true, false);
        let crouch = compute_spread(0.5, 0.17, false, 1.0, 5.0, true, true);
        assert_eq!(still, 0.5);
        assert!(run > still);
        assert!(crouch < run);
    }

    #[test]
    fn blast_and_flash() {
        assert!((blast_damage(0.0, 19.0, 450.0) - 450.0).abs() < 1e-9);
        assert!(blast_damage(19.0, 19.0, 450.0) < 10.0);
        assert!(flash_strength(0.0, 28.0, 0.6) > flash_strength(0.0, 28.0, -0.2));
    }
}
