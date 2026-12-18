use godot::classes::ConfigFile;
use godot::global::Error;
use godot::prelude::*;

// Profile persistence and validation. GDScript Game autoload keeps the public
// registry/autoload API; the saved format and clamping rules live here.

fn put(dict: &mut VarDictionary, key: &str, value: Variant) {
    dict.set(key, &value);
}

fn file_int(file: &Gd<ConfigFile>, section: &str, key: &str, default: i64) -> i64 {
    file.get_value(section, key)
        .try_to::<i64>()
        .unwrap_or(default)
}

fn file_bool(file: &Gd<ConfigFile>, section: &str, key: &str, default: bool) -> bool {
    file.get_value(section, key)
        .try_to::<bool>()
        .unwrap_or(default)
}

fn file_string_name(
    file: &Gd<ConfigFile>,
    section: &str,
    key: &str,
    default: &str,
) -> StringName {
    file.get_value(section, key)
        .try_to::<StringName>()
        .unwrap_or_else(|_| StringName::from(default))
}

fn clamp_non_negative(value: i64) -> i64 {
    value.max(0)
}

pub fn load_profile_file(path: &str) -> VarDictionary {
    let mut file = ConfigFile::new_gd();
    if file.load(path) != Error::OK {
        return VarDictionary::new();
    }

    let mut out = VarDictionary::new();
    for (key, default) in [
        ("xp", 0_i64),
        ("kills", 0),
        ("deaths", 0),
        ("headshots", 0),
        ("matches", 0),
        ("wins", 0),
        ("planted", 0),
        ("defused", 0),
    ] {
        out.set(
            key,
            clamp_non_negative(file_int(&file, "profile", key, default)),
        );
    }
    let name: String = file
        .get_value("profile", "name")
        .try_to::<String>()
        .unwrap_or_default()
        .chars()
        .take(16)
        .collect();
    put(&mut out, "name", name.to_variant());

    let mut kills = VarDictionary::new();
    if file.has_section("weapons") {
        for key in file.get_section_keys("weapons").as_slice() {
            let id = StringName::from(key);
            let count = file
                .get_value("weapons", key)
                .try_to::<i64>()
                .unwrap_or(0);
            if count > 0 {
                kills.set(&id.to_variant(), &count.to_variant());
            }
        }
    }
    put(&mut out, "weapon_kills", kills.to_variant());

    out.set(
        "game_mode",
        file_int(&file, "match", "game_mode", 0).clamp(0, 4),
    );
    out.set("bots", file_int(&file, "match", "bots", 9).clamp(1, 11));
    out.set(
        "difficulty",
        file_int(&file, "match", "difficulty", 1).clamp(0, 3),
    );
    out.set("side", file_int(&file, "match", "side", 2).clamp(0, 2));
    out.set(
        "rounds",
        file_int(&file, "match", "rounds", 6).clamp(2, 13),
    );
    out.set("hardcore", file_bool(&file, "match", "hardcore", false));
    out.set("perk", file_int(&file, "match", "perk", 0).clamp(0, 9));
    put(
        &mut out,
        "primary",
        file_string_name(&file, "match", "primary", "m4a1").to_variant(),
    );
    put(
        &mut out,
        "secondary",
        file_string_name(&file, "match", "secondary", "usp").to_variant(),
    );
    put(
        &mut out,
        "knife",
        file_string_name(&file, "match", "knife", "knife").to_variant(),
    );
    out.set(
        "primary_optic",
        file_int(&file, "match", "primary_optic", 0).clamp(0, 3),
    );
    out.set(
        "primary_barrel",
        file_int(&file, "match", "primary_barrel", 0).clamp(0, 2),
    );
    out.set(
        "primary_laser",
        file_int(&file, "match", "primary_laser", 0).clamp(0, 2),
    );
    out.set(
        "secondary_optic",
        file_int(&file, "match", "secondary_optic", 0).clamp(0, 3),
    );
    out.set(
        "secondary_barrel",
        file_int(&file, "match", "secondary_barrel", 0).clamp(0, 2),
    );
    out.set(
        "secondary_laser",
        file_int(&file, "match", "secondary_laser", 0).clamp(0, 2),
    );
    put(
        &mut out,
        "agent_0",
        file_string_name(&file, "match", "agent_0", "ct_swat").to_variant(),
    );
    put(
        &mut out,
        "agent_1",
        file_string_name(&file, "match", "agent_1", "t_balaclava").to_variant(),
    );
    out
}

fn dict_i64(data: &VarDictionary, key: &str, default: i64) -> i64 {
    data.get(key)
        .and_then(|value| value.try_to::<i64>().ok())
        .unwrap_or(default)
}

fn dict_bool(data: &VarDictionary, key: &str, default: bool) -> bool {
    data.get(key)
        .and_then(|value| value.try_to::<bool>().ok())
        .unwrap_or(default)
}

fn dict_string_name(data: &VarDictionary, key: &str, default: &str) -> StringName {
    data.get(key)
        .and_then(|value| value.try_to::<StringName>().ok())
        .unwrap_or_else(|| StringName::from(default))
}

pub fn save_profile_file(path: &str, data: &VarDictionary) -> VarDictionary {
    let mut file = ConfigFile::new_gd();
    for (key, default) in [
        ("xp", 0_i64),
        ("kills", 0),
        ("deaths", 0),
        ("headshots", 0),
        ("matches", 0),
        ("wins", 0),
        ("planted", 0),
        ("defused", 0),
    ] {
        let value = dict_i64(data, key, default);
        file.set_value("profile", key, &value.to_variant());
    }
    let name: String = data
        .get("name")
        .and_then(|value| value.try_to::<String>().ok())
        .unwrap_or_default();
    file.set_value("profile", "name", &name.to_variant());

    if let Some(weapons) = data
        .get("weapons")
        .and_then(|value| value.try_to::<VarDictionary>().ok())
    {
        let keys = weapons.keys_array();
        for index in 0..keys.len() {
            let Some(key) = keys.get(index) else {
                continue;
            };
            let Ok(id) = key.try_to::<StringName>() else {
                continue;
            };
            let Some(value) = weapons.get(&key) else {
                continue;
            };
            let Ok(count) = value.try_to::<i64>() else {
                continue;
            };
            if count > 0 {
                file.set_value("weapons", id.to_string().as_str(), &count.to_variant());
            }
        }
    }

    for (key, default) in [
        ("game_mode", 0_i64),
        ("bots", 9),
        ("difficulty", 1),
        ("side", 2),
        ("rounds", 6),
        ("perk", 0),
        ("primary_optic", 0),
        ("primary_barrel", 0),
        ("primary_laser", 0),
        ("secondary_optic", 0),
        ("secondary_barrel", 0),
        ("secondary_laser", 0),
    ] {
        let value = dict_i64(data, key, default);
        file.set_value("match", key, &value.to_variant());
    }
    let hardcore = dict_bool(data, "hardcore", false);
    file.set_value("match", "hardcore", &hardcore.to_variant());
    for (key, default) in [
        ("primary", "m4a1"),
        ("secondary", "usp"),
        ("knife", "knife"),
        ("agent_0", "ct_swat"),
        ("agent_1", "t_balaclava"),
    ] {
        let value = dict_string_name(data, key, default);
        file.set_value("match", key, &value.to_variant());
    }

    let error = file.save(path);
    let mut out = VarDictionary::new();
    out.set("ok", error == Error::OK);
    out.set("code", error.ord() as i64);
    out
}

pub fn favourite_weapon(weapon_kills: &VarDictionary) -> StringName {
    let keys = weapon_kills.keys_array();
    let mut best = StringName::from("");
    let mut best_count: Option<i64> = None;
    for index in 0..keys.len() {
        let Some(key) = keys.get(index) else {
            continue;
        };
        let Ok(id) = key.try_to::<StringName>() else {
            continue;
        };
        let Some(count) = weapon_kills
            .get(&key)
            .and_then(|value| value.try_to::<i64>().ok())
        else {
            continue;
        };
        if best_count.is_none_or(|value| count > value) {
            best = id;
            best_count = Some(count);
        }
    }
    best
}
