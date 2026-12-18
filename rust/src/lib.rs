mod combat;
mod profile;
mod rules;
mod settings;
mod weapons;

use godot::prelude::*;

pub use weapons::StrikeWeaponState;

/// Backend singleton for gameplay rules, persistence, weapons and combat math.
/// Scenes, UI and Godot nodes remain in GDScript.
#[derive(GodotClass)]
#[class(init, singleton)]
struct StrikeCore {
    base: Base<Object>,
}

// --- Settings ---

#[godot_api]
impl StrikeCore {
    #[func]
    fn settings_load(
        &self,
        path: String,
        schema: VarDictionary,
        defaults: VarDictionary,
        actions: VarArray,
        default_keys: VarDictionary,
    ) -> VarDictionary {
        settings::load_settings_file(&path, &schema, &defaults, &actions, &default_keys)
    }

    #[func]
    fn settings_save(
        &self,
        path: String,
        options: VarDictionary,
        bindings: VarDictionary,
        touch: VarDictionary,
    ) -> VarDictionary {
        settings::save_settings_file(&path, &options, &bindings, &touch)
    }

    #[func]
    fn crosshair_encode(&self, data: PackedByteArray) -> String {
        settings::crosshair_encode(data.as_slice())
    }

    #[func]
    fn crosshair_decode(&self, code: String) -> PackedByteArray {
        match settings::crosshair_decode(&code) {
            Some(bytes) => PackedByteArray::from(bytes),
            None => PackedByteArray::new(),
        }
    }

    #[func]
    fn vertical_fov(&self, horizontal_fov: f64) -> f64 {
        settings::vertical_fov(horizontal_fov)
    }

    #[func]
    fn viewmodel_vertical_fov(&self, fov: f64) -> f64 {
        settings::viewmodel_vertical_fov(fov)
    }

    // --- Profile and progression ---

    #[func]
    fn profile_load(&self, path: String) -> VarDictionary {
        profile::load_profile_file(&path)
    }

    #[func]
    fn profile_save(&self, path: String, data: VarDictionary) -> VarDictionary {
        profile::save_profile_file(&path, &data)
    }

    #[func]
    fn level(&self, xp: i64) -> i64 {
        rules::level(xp)
    }

    #[func]
    fn xp_for_level(&self, value: i64) -> i64 {
        rules::xp_for_level(value)
    }

    #[func]
    fn rank_index(&self, value: i64) -> i64 {
        rules::rank_index(value)
    }

    #[func]
    fn favourite_weapon(&self, weapon_kills: VarDictionary) -> StringName {
        profile::favourite_weapon(&weapon_kills)
    }

    // --- Weapons and attachments ---

    #[func]
    fn weapon_seconds_per_shot(&self, rounds_per_minute: f64) -> f64 {
        weapons::seconds_per_shot(rounds_per_minute)
    }

    #[func]
    fn weapon_damage_at(&self, damage: f64, falloff: f64, distance: f64) -> f64 {
        weapons::damage_at(damage, falloff, distance)
    }

    #[func]
    fn weapon_can_buy(&self, price: i64, buyer: i64, side: i64) -> bool {
        weapons::can_buy(price, buyer, side)
    }

    #[func]
    fn attachment_spread_factor(&self, optic: i64, barrel: i64, laser: i64, aiming: bool) -> f64 {
        weapons::attachment_spread_factor(optic, barrel, laser, aiming)
    }

    #[func]
    fn attachment_recoil_factor(&self, barrel: i64) -> f64 {
        weapons::attachment_recoil_factor(barrel)
    }

    #[func]
    fn attachment_is_silenced(&self, base_silenced: bool, barrel: i64) -> bool {
        weapons::attachment_is_silenced(base_silenced, barrel)
    }

    #[func]
    fn attachment_aim_fov(&self, optic: i64, base_aim_fov: f64, data_scope: i64) -> f64 {
        weapons::attachment_aim_fov(optic, base_aim_fov, data_scope)
    }

    #[func]
    fn attachment_effective_scope(&self, optic: i64, data_scope: i64) -> i64 {
        weapons::attachment_effective_scope(optic, data_scope)
    }

    #[func]
    fn new_weapon_state(
        &self,
        magazine: i64,
        reserve: i64,
        reload_time: f64,
        seconds_per_shot: f64,
        is_knife: bool,
    ) -> Gd<StrikeWeaponState> {
        let mut state = StrikeWeaponState::new_gd();
        state.bind_mut().setup(
            magazine,
            reserve,
            reload_time,
            seconds_per_shot,
            is_knife,
        );
        state
    }

    // --- Combat formulas ---

    #[func]
    fn resolve_damage(
        &self,
        amount: f64,
        armour: f64,
        helmet: bool,
        zone: i64,
        armour_ratio: f64,
        health: f64,
        kevlar: bool,
    ) -> VarDictionary {
        let result = combat::resolve_damage(
            amount,
            armour,
            helmet,
            zone,
            armour_ratio,
            health,
            kevlar,
        );
        let mut out = VarDictionary::new();
        out.set("amount", result.amount);
        out.set("armour", result.armour);
        out.set("dealt", result.dealt);
        out.set("covered", result.covered);
        out
    }

    #[func]
    fn zone_factor(&self, zone: i64) -> f64 {
        combat::zone_factor(zone)
    }

    #[func]
    fn bleed_amount(&self, dealt: f64, headshot: bool) -> f64 {
        combat::bleed_amount(dealt, headshot)
    }

    #[func]
    fn bleed_interval(&self, urgency: f64, moving: bool) -> f64 {
        combat::bleed_interval(urgency, moving)
    }

    #[func]
    fn compute_spread(
        &self,
        hip_spread: f64,
        aim_spread: f64,
        aiming: bool,
        attachment_factor: f64,
        horizontal_speed: f64,
        on_floor: bool,
        crouching: bool,
    ) -> f64 {
        combat::compute_spread(
            hip_spread,
            aim_spread,
            aiming,
            attachment_factor,
            horizontal_speed,
            on_floor,
            crouching,
        )
    }

    #[func]
    fn recoil_damp(&self, crouching: bool, attachment_recoil: f64) -> f64 {
        combat::recoil_damp(crouching, attachment_recoil)
    }

    #[func]
    fn blast_falloff(&self, distance: f64, radius: f64) -> f64 {
        combat::blast_falloff(distance, radius)
    }

    #[func]
    fn blast_damage(&self, distance: f64, radius: f64, base_damage: f64) -> f64 {
        combat::blast_damage(distance, radius, base_damage)
    }

    #[func]
    fn blast_impulse(&self, damage: f64, falloff: f64) -> f64 {
        combat::blast_impulse(damage, falloff)
    }

    #[func]
    fn flash_strength(&self, distance: f64, range: f64, facing: f64) -> f64 {
        combat::flash_strength(distance, range, facing)
    }

    #[func]
    fn flash_blind_seconds(&self, distance: f64, range: f64, facing: f64) -> f64 {
        combat::flash_blind_seconds(distance, range, facing)
    }

    // --- Match and economy rules ---

    #[func]
    fn career_xp_gain(&self, score: i64, won: bool, complete: bool) -> i64 {
        rules::career_xp_gain(score, won, complete)
    }

    #[func]
    fn streak_threshold(&self, base_kills: i64, accelerate: bool) -> i64 {
        rules::streak_threshold(base_kills, accelerate)
    }

    #[func]
    fn loss_comfort(&self, losses: i64) -> i64 {
        rules::loss_comfort(losses)
    }

    #[func]
    fn round_prize(&self, reason: String) -> i64 {
        rules::round_prize(&reason)
    }

    #[func]
    fn clamp_money(&self, money: i64) -> i64 {
        rules::clamp_money(money)
    }

    #[func]
    fn helmet_price(
        &self,
        has_helmet: bool,
        armour: f64,
        vest_price: i64,
        helmet_price: i64,
    ) -> i64 {
        rules::helmet_price(has_helmet, armour, vest_price, helmet_price)
    }

    #[func]
    fn multikill_chain(&self, count: f64, last_time: f64, clock: f64, window: f64) -> Vector2 {
        let (next, time) = rules::multikill_chain(count, last_time, clock, window);
        Vector2::new(next as f32, time as f32)
    }

    #[func]
    fn multikill_bonus(&self, chain_count: i64) -> i64 {
        rules::multikill_bonus(chain_count)
    }

    #[func]
    fn multikill_tier(&self, chain_count: i64) -> i64 {
        rules::multikill_tier(chain_count)
    }

    #[func]
    fn score_limit(
        &self,
        mode: i64,
        tdm_limit: i64,
        ffa_limit: i64,
        conquest_limit: i64,
        rounds_to_win: i64,
        ladder_len: i64,
    ) -> i64 {
        rules::score_limit(
            mode,
            tdm_limit,
            ffa_limit,
            conquest_limit,
            rounds_to_win,
            ladder_len,
        )
    }
}

struct StrikeExtension;

#[gdextension]
unsafe impl ExtensionLibrary for StrikeExtension {}
