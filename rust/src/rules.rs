// Progression, match and economy rules.

pub const RANKS: i64 = 10;
pub const MAX_MONEY: i64 = 16_000;
pub const LOSS_MONEY: i64 = 1_400;
pub const LOSS_STEP: i64 = 500;
pub const WIN_MONEY: i64 = 3_250;
pub const OBJECTIVE_MONEY: i64 = 3_500;
#[allow(dead_code)]
pub const VEST_PRICE: i64 = 650;
#[allow(dead_code)]
pub const HELMET_PRICE: i64 = 350;

pub fn level(xp: i64) -> i64 {
    1 + ((xp.max(0) as f64 / 500.0).sqrt().floor() as i64)
}

pub fn xp_for_level(value: i64) -> i64 {
    500 * (value - 1) * (value - 1)
}

pub fn rank_index(value: i64) -> i64 {
    ((value - 1) / 3).clamp(0, RANKS - 1)
}

pub fn career_xp_gain(score: i64, won: bool, complete: bool) -> i64 {
    score + if complete { if won { 500 } else { 100 } } else { 0 }
}

pub fn streak_threshold(base_kills: i64, accelerate: bool) -> i64 {
    (base_kills - if accelerate { 1 } else { 0 }).max(1)
}

pub fn loss_comfort(losses: i64) -> i64 {
    LOSS_MONEY + LOSS_STEP * (losses.clamp(1, 5) - 1)
}

pub fn round_prize(reason: &str) -> i64 {
    if reason == "ROUND_EXPLODED" || reason == "ROUND_DEFUSED" {
        OBJECTIVE_MONEY
    } else {
        WIN_MONEY
    }
}

pub fn clamp_money(money: i64) -> i64 {
    money.clamp(0, MAX_MONEY)
}

pub fn helmet_price(
    has_helmet: bool,
    armour: f64,
    vest_price: i64,
    helmet_price: i64,
) -> i64 {
    if has_helmet && armour >= 100.0 {
        -1
    } else if armour >= 100.0 {
        helmet_price
    } else {
        vest_price + helmet_price
    }
}

/// Returns (new chain count, new timestamp) for MatchController._multikill.
pub fn multikill_chain(count: f64, last_time: f64, clock: f64, window: f64) -> (f64, f64) {
    let next = if clock - last_time <= window {
        count + 1.0
    } else {
        1.0
    };
    (next, clock)
}

pub fn multikill_bonus(chain_count: i64) -> i64 {
    if chain_count < 2 {
        0
    } else {
        25 * chain_count
    }
}

pub fn multikill_tier(chain_count: i64) -> i64 {
    (chain_count - 2).clamp(0, 2)
}

pub fn score_limit(
    mode: i64,
    tdm_limit: i64,
    ffa_limit: i64,
    conquest_limit: i64,
    rounds_to_win: i64,
    ladder_len: i64,
) -> i64 {
    match mode {
        0 => rounds_to_win, // BOMB
        1 => tdm_limit,     // TEAM_DEATHMATCH
        2 => ffa_limit,     // FREE_FOR_ALL
        3 => ladder_len,    // GUN_GAME
        4 => conquest_limit,// CONQUEST
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn xp_and_rank_curve() {
        assert_eq!(level(0), 1);
        assert_eq!(level(1999), 2);
        assert_eq!(level(2000), 3);
        assert_eq!(xp_for_level(3), 2000);
        assert_eq!(rank_index(1), 0);
        assert_eq!(rank_index(28), 9);
        assert_eq!(career_xp_gain(1200, true, true), 1700);
        assert_eq!(career_xp_gain(1200, false, false), 1200);
    }

    #[test]
    fn economy_rules() {
        assert_eq!(loss_comfort(1), 1400);
        assert_eq!(loss_comfort(3), 2400);
        assert_eq!(loss_comfort(9), 3400);
        assert_eq!(round_prize("ROUND_EXPLODED"), 3500);
        assert_eq!(round_prize("ROUND_KILLS"), 3250);
        assert_eq!(helmet_price(false, 100.0, 650, 350), 350);
        assert_eq!(helmet_price(true, 100.0, 650, 350), -1);
        assert_eq!(helmet_price(false, 0.0, 650, 350), 1000);
    }

    #[test]
    fn streaks_and_multikills() {
        assert_eq!(streak_threshold(4, false), 4);
        assert_eq!(streak_threshold(4, true), 3);
        assert_eq!(streak_threshold(1, true), 1);
        assert_eq!(multikill_chain(2.0, 10.0, 12.0, 4.0), (3.0, 12.0));
        assert_eq!(multikill_chain(3.0, 10.0, 15.0, 4.0), (1.0, 15.0));
        assert_eq!(multikill_bonus(3), 75);
        assert_eq!(multikill_tier(5), 2);
    }
}
