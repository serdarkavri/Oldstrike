use godot::prelude::*;

// AttachmentData enum values (kept in sync with scripts/weapons/attachment_data.gd).
pub const OPTIC_NONE: i64 = 0;
pub const OPTIC_RED_DOT: i64 = 1;
pub const OPTIC_HOLO: i64 = 2;
pub const OPTIC_ACOG: i64 = 3;

#[allow(dead_code)]
pub const BARREL_NONE: i64 = 0;
pub const BARREL_SILENCER: i64 = 1;
pub const BARREL_BRAKE: i64 = 2;

pub const LASER_NONE: i64 = 0;

// WeaponData enum values.
#[allow(dead_code)]
pub const SCOPE_NONE: i64 = 0;
pub const SCOPE_OPTIC: i64 = 1;
pub const SCOPE_SNIPER: i64 = 2;

pub const BUYER_BOTH: i64 = 0;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct WeaponRuntime {
    magazine: i64,
    reserve_base: i64,
    reload_time: f64,
    shot_time: f64,
    is_knife: bool,
    max_magazine: i64,
    ammo: i64,
    reserve: i64,
    cooldown: f64,
    reload_left: f64,
    spray: f64,
}

impl WeaponRuntime {
    fn new(magazine: i64, reserve: i64, reload_time: f64, shot_time: f64, is_knife: bool) -> Self {
        Self {
            magazine,
            reserve_base: reserve,
            reload_time,
            shot_time,
            is_knife,
            max_magazine: magazine,
            ammo: magazine,
            reserve,
            cooldown: 0.0,
            reload_left: 0.0,
            spray: 0.0,
        }
    }

    fn apply_extended_mag(&mut self) {
        if self.is_knife || self.magazine <= 0 {
            return;
        }
        self.max_magazine = ((self.magazine as f64 * 1.35).round() as i64).max(self.magazine + 2);
        self.ammo = self.max_magazine;
        self.reserve = self.reserve.max((self.reserve_base as f64 * 1.35).round() as i64);
    }

    fn refill(&mut self) {
        self.ammo = self.max_magazine;
        self.reserve = self.reserve_base;
        self.cooldown = 0.0;
        self.reload_left = 0.0;
        self.spray = 0.0;
    }

    fn is_reloading(&self) -> bool {
        self.reload_left > 0.0
    }

    fn can_fire(&self) -> bool {
        self.ammo > 0 && self.cooldown <= 0.0 && !self.is_reloading()
    }

    fn consume_shot(&mut self) {
        self.ammo -= 1;
        self.spray += 1.0;
        self.cooldown += self.shot_time;
    }

    fn start_reload(&mut self, speed: f64) -> bool {
        if self.is_reloading() || self.ammo >= self.max_magazine || self.reserve <= 0 {
            return false;
        }
        self.reload_left = self.reload_time / speed;
        true
    }

    fn cancel_reload(&mut self) {
        self.reload_left = 0.0;
    }

    fn tick(&mut self, delta: f64, trigger_held: bool) -> bool {
        self.cooldown -= delta;
        if !trigger_held || self.ammo == 0 {
            self.cooldown = self.cooldown.max(0.0);
        } else {
            self.cooldown = self.cooldown.max(-delta);
        }
        if self.cooldown <= 0.0 || !trigger_held {
            self.spray = (self.spray - delta * (10.0 + self.spray * 2.0)).max(0.0);
        }
        if self.reload_left > 0.0 {
            self.reload_left -= delta;
            if self.reload_left <= 0.0 {
                self.reload_left = 0.0;
                let moved = (self.max_magazine - self.ammo).min(self.reserve);
                self.ammo += moved;
                self.reserve -= moved;
                return true;
            }
        }
        false
    }
}

pub fn seconds_per_shot(rounds_per_minute: f64) -> f64 {
    60.0 / rounds_per_minute
}

pub fn damage_at(damage: f64, falloff: f64, distance: f64) -> f64 {
    damage * falloff.powf(distance / 12.0)
}

pub fn can_buy(price: i64, buyer: i64, side: i64) -> bool {
    price > 0 && (buyer == BUYER_BOTH || buyer == side + 1)
}

pub fn attachment_spread_factor(optic: i64, barrel: i64, laser: i64, aiming: bool) -> f64 {
    let mut factor = 1.0;
    if barrel == BARREL_BRAKE {
        factor *= 0.88;
    } else if barrel == BARREL_SILENCER {
        factor *= 0.94;
    }
    if laser != LASER_NONE && !aiming {
        factor *= 0.75;
    }
    if optic != OPTIC_NONE && aiming {
        factor *= 0.88;
    }
    factor
}

pub fn attachment_recoil_factor(barrel: i64) -> f64 {
    if barrel == BARREL_BRAKE {
        0.82
    } else if barrel == BARREL_SILENCER {
        0.92
    } else {
        1.0
    }
}

pub fn attachment_is_silenced(base_silenced: bool, barrel: i64) -> bool {
    base_silenced || barrel == BARREL_SILENCER
}

pub fn attachment_aim_fov(optic: i64, base_aim_fov: f64, data_scope: i64) -> f64 {
    if data_scope == SCOPE_SNIPER {
        return base_aim_fov;
    }
    match optic {
        OPTIC_RED_DOT => base_aim_fov.min(54.0),
        OPTIC_HOLO => base_aim_fov.min(48.0),
        OPTIC_ACOG => 32.0,
        _ => base_aim_fov,
    }
}

pub fn attachment_effective_scope(optic: i64, data_scope: i64) -> i64 {
    if data_scope == SCOPE_SNIPER {
        SCOPE_SNIPER
    } else if optic == OPTIC_ACOG {
        SCOPE_OPTIC
    } else {
        data_scope
    }
}

/// Runtime ammo/reload state owned by Rust. GDScript WeaponState is a thin wrapper.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct StrikeWeaponState {
    base: Base<RefCounted>,
    runtime: WeaponRuntime,
}

impl Default for WeaponRuntime {
    fn default() -> Self {
        Self::new(0, 0, 1.0, 1.0, false)
    }
}

#[godot_api]
impl StrikeWeaponState {
    #[func]
    pub fn setup(
        &mut self,
        magazine: i64,
        reserve: i64,
        reload_time: f64,
        seconds_per_shot: f64,
        is_knife: bool,
    ) {
        self.runtime = WeaponRuntime::new(
            magazine,
            reserve,
            reload_time,
            seconds_per_shot,
            is_knife,
        );
    }

    #[func]
    pub fn apply_extended_mag(&mut self) {
        self.runtime.apply_extended_mag();
    }

    #[func]
    pub fn refill(&mut self) {
        self.runtime.refill();
    }

    #[func]
    pub fn is_reloading(&self) -> bool {
        self.runtime.is_reloading()
    }

    #[func]
    pub fn can_fire(&self) -> bool {
        self.runtime.can_fire()
    }

    #[func]
    pub fn consume_shot(&mut self) {
        self.runtime.consume_shot();
    }

    #[func]
    pub fn start_reload(&mut self, speed: f64) -> bool {
        self.runtime.start_reload(speed)
    }

    #[func]
    pub fn cancel_reload(&mut self) {
        self.runtime.cancel_reload();
    }

    #[func]
    pub fn tick(&mut self, delta: f64, trigger_held: bool) -> bool {
        self.runtime.tick(delta, trigger_held)
    }

    #[func]
    pub fn get_max_magazine(&self) -> i64 {
        self.runtime.max_magazine
    }

    #[func]
    pub fn set_max_magazine(&mut self, value: i64) {
        self.runtime.max_magazine = value;
    }

    #[func]
    pub fn get_ammo(&self) -> i64 {
        self.runtime.ammo
    }

    #[func]
    pub fn set_ammo(&mut self, value: i64) {
        self.runtime.ammo = value;
    }

    #[func]
    pub fn get_reserve(&self) -> i64 {
        self.runtime.reserve
    }

    #[func]
    pub fn set_reserve(&mut self, value: i64) {
        self.runtime.reserve = value;
    }

    #[func]
    pub fn get_cooldown(&self) -> f64 {
        self.runtime.cooldown
    }

    #[func]
    pub fn set_cooldown(&mut self, value: f64) {
        self.runtime.cooldown = value;
    }

    #[func]
    pub fn get_reload_left(&self) -> f64 {
        self.runtime.reload_left
    }

    #[func]
    pub fn set_reload_left(&mut self, value: f64) {
        self.runtime.reload_left = value;
    }

    #[func]
    pub fn get_spray(&self) -> f64 {
        self.runtime.spray
    }

    #[func]
    pub fn set_spray(&mut self, value: f64) {
        self.runtime.spray = value;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reload_and_fire_cycle() {
        let mut state = WeaponRuntime::new(30, 90, 2.5, 0.1, false);
        assert!(state.can_fire());
        state.consume_shot();
        assert_eq!(state.ammo, 29);
        assert!(!state.can_fire());
        assert!(!state.tick(0.05, false));
        assert!(!state.can_fire());
        assert!(!state.tick(0.06, false));
        assert!(state.can_fire());
    }

    #[test]
    fn extended_mag_and_reload() {
        let mut state = WeaponRuntime::new(30, 90, 2.5, 0.1, false);
        state.apply_extended_mag();
        assert_eq!(state.max_magazine, 41); // round(40.5)=41
        assert_eq!(state.ammo, 41);
        assert_eq!(state.reserve, 122); // round(90*1.35)=122
        state.ammo = 0;
        assert!(state.start_reload(1.0));
        assert!(!state.start_reload(1.0));
        assert!(!state.tick(2.4, false));
        assert!(state.tick(0.2, false));
        assert_eq!(state.ammo, 41);
        assert_eq!(state.reserve, 81);
    }

    #[test]
    fn spread_and_damage_match_gdscript() {
        assert!((damage_at(33.0, 0.97, 0.0) - 33.0).abs() < 1e-9);
        assert!((attachment_spread_factor(1, 2, 1, true) - 0.88 * 0.88).abs() < 1e-9);
        assert_eq!(attachment_aim_fov(3, 60.0, 0), 32.0);
        assert_eq!(attachment_effective_scope(3, 0), 1);
        assert!(can_buy(2900, 1, 0));
        assert!(!can_buy(2900, 2, 0));
    }
}
