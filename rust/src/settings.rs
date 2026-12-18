use base64::Engine as _;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use godot::classes::ConfigFile;
use godot::global::Error;
use godot::prelude::*;

pub const CODE_PREFIX: &str = "STRK-";

fn value_to_f64(value: &Variant) -> Option<f64> {
    value
        .try_to::<f64>()
        .ok()
        .or_else(|| value.try_to::<i64>().ok().map(|v| v as f64))
}

pub fn checksum(data: &[u8]) -> u8 {
    let mut sum: u32 = 73;
    for value in data {
        sum = (sum * 31 + u32::from(*value)) % 251;
    }
    sum as u8
}

pub fn crosshair_encode(data: &[u8]) -> String {
    let mut bytes = Vec::with_capacity(data.len() + 1);
    bytes.extend_from_slice(data);
    bytes.push(checksum(data));
    format!("{CODE_PREFIX}{}", URL_SAFE_NO_PAD.encode(bytes))
}

/// Decodes and verifies the checksum. Returns None for malformed or corrupted codes.
pub fn crosshair_decode(code: &str) -> Option<Vec<u8>> {
    let code = code.trim();
    let body = code.strip_prefix(CODE_PREFIX)?;
    if !(8..=64).contains(&body.len()) {
        return None;
    }
    if !body
        .bytes()
        .all(|byte| byte.is_ascii_alphanumeric() || byte == b'-' || byte == b'_')
    {
        return None;
    }
    let bytes = URL_SAFE_NO_PAD.decode(body).ok()?;
    let (sum, payload) = bytes.split_last()?;
    if checksum(payload) != *sum {
        return None;
    }
    Some(payload.to_vec())
}

pub fn vertical_fov(horizontal_fov: f64) -> f64 {
    let half = (horizontal_fov.to_radians() * 0.5).tan();
    (2.0 * (half * 9.0 / 16.0).atan()).to_degrees()
}

pub fn viewmodel_vertical_fov(fov: f64) -> f64 {
    let half = (fov.to_radians() * 0.5).tan();
    (2.0 * (half * 0.75).atan()).to_degrees()
}

pub fn load_settings_file(
    path: &str,
    schema: &VarDictionary,
    defaults: &VarDictionary,
    actions: &VarArray,
    default_keys: &VarDictionary,
) -> VarDictionary {
    let mut out = VarDictionary::new();
    let mut file = ConfigFile::new_gd();
    let loaded = file.load(path) == Error::OK;

    let mut options = VarDictionary::new();
    let mut bindings = VarDictionary::new();
    let mut touch = VarDictionary::new();

    // Defaults are always returned so GDScript can copy them without a second bridge.
    let schema_keys = schema.keys_array();
    for index in 0..schema_keys.len() {
        let Some(key) = schema_keys.get(index) else {
            continue;
        };
        let Some(option_value) = schema.get(&key) else {
            continue;
        };
        let Ok(option) = option_value.try_to::<VarDictionary>() else {
            continue;
        };
        let Some(default_value) = defaults.get(&key) else {
            continue;
        };
        let kind = option
            .get("kind")
            .and_then(|value| value.try_to::<String>().ok())
            .unwrap_or_default();

        let raw = if loaded {
            let id = key
                .try_to::<StringName>()
                .map(|value| value.to_string())
                .unwrap_or_default();
            file.get_value("options", id.as_str())
        } else {
            Variant::nil()
        };

        if raw.is_nil() {
            options.set(&key, &default_value);
            continue;
        }

        let Some(normalized) = normalize_option(&kind, &raw, &option) else {
            options.set(&key, &default_value);
            continue;
        };
        options.set(&key, &normalized);
    }

    for index in 0..actions.len() {
        let Some(action_value) = actions.get(index) else {
            continue;
        };
        let Ok(action) = action_value.try_to::<StringName>() else {
            continue;
        };
        let action_key = action.to_variant();
        let default_code = default_keys
            .get(&action_key)
            .and_then(|value| value.try_to::<i64>().ok())
            .unwrap_or(0);
        let mut code = default_code;
        if loaded {
            let raw = file.get_value("keys", action.to_string().as_str());
            if let Ok(value) = raw.try_to::<i64>() {
                if value != 0 {
                    code = value;
                }
            }
        }
        bindings.set(&action_key, code);
    }

    if loaded && file.has_section("touch") {
        for key in file.get_section_keys("touch").as_slice() {
            let value = file.get_value("touch", key);
            if let Ok(spot) = value.try_to::<Vector3>() {
                let id = StringName::from(key);
                touch.set(&id.to_variant(), &spot.to_variant());
            }
        }
    }

    out.set("options", &options.to_variant());
    out.set("bindings", &bindings.to_variant());
    out.set("touch", &touch.to_variant());
    out
}

fn normalize_option(kind: &str, raw: &Variant, option: &VarDictionary) -> Option<Variant> {
    match kind {
        "slider" => {
            let mut value = value_to_f64(raw)?;
            let min = option.get("min").and_then(|v| value_to_f64(&v)).unwrap_or(0.0);
            let max = option.get("max").and_then(|v| value_to_f64(&v)).unwrap_or(value);
            value = value.clamp(min, max);
            Some(value.to_variant())
        }
        "choice" => {
            let value = raw.try_to::<i64>().ok()?;
            let count = option
                .get("names")
                .and_then(|v| v.try_to::<VarArray>().ok())
                .map(|names| names.len() as i64)
                .unwrap_or(1);
            Some(value.clamp(0, (count - 1).max(0)).to_variant())
        }
        "toggle" => raw.try_to::<bool>().ok().map(|value| value.to_variant()),
        _ => None,
    }
}

pub fn save_settings_file(
    path: &str,
    options: &VarDictionary,
    bindings: &VarDictionary,
    touch: &VarDictionary,
) -> VarDictionary {
    let mut file = ConfigFile::new_gd();

    let option_keys = options.keys_array();
    for index in 0..option_keys.len() {
        let Some(key) = option_keys.get(index) else {
            continue;
        };
        let Some(value) = options.get(&key) else {
            continue;
        };
        let id = key
            .try_to::<StringName>()
            .map(|value| value.to_string())
            .unwrap_or_default();
        file.set_value("options", id.as_str(), &value);
    }

    let binding_keys = bindings.keys_array();
    for index in 0..binding_keys.len() {
        let Some(key) = binding_keys.get(index) else {
            continue;
        };
        let Some(value) = bindings.get(&key) else {
            continue;
        };
        let id = key
            .try_to::<StringName>()
            .map(|value| value.to_string())
            .unwrap_or_default();
        file.set_value("keys", id.as_str(), &value);
    }

    let touch_keys = touch.keys_array();
    for index in 0..touch_keys.len() {
        let Some(key) = touch_keys.get(index) else {
            continue;
        };
        let Some(value) = touch.get(&key) else {
            continue;
        };
        let id = key
            .try_to::<StringName>()
            .map(|value| value.to_string())
            .unwrap_or_default();
        file.set_value("touch", id.as_str(), &value);
    }

    let error = file.save(path);
    let mut out = VarDictionary::new();
    out.set("ok", error == Error::OK);
    out.set("code", error.ord() as i64);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn crosshair_roundtrip_and_rejection() {
        let data = vec![1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21];
        let code = crosshair_encode(&data);
        assert!(code.starts_with("STRK-"));
        assert_eq!(crosshair_decode(&code).as_deref(), Some(data.as_slice()));

        let mut corrupt = code.clone();
        let last = corrupt.pop().unwrap();
        corrupt.push(if last == 'A' { 'B' } else { 'A' });
        assert!(crosshair_decode(&corrupt).is_none());
        assert!(crosshair_decode("STRK-").is_none());
        assert!(crosshair_decode("CSGO-AAAAA-BBBBB").is_none());
        assert!(crosshair_decode("STRK-!!!!!!!!!!").is_none());
        assert!(crosshair_decode(&(code.clone() + "AAAA")).is_none());
    }

    #[test]
    fn fov_matches_gdscript_formula() {
        let fov90 = vertical_fov(90.0);
        assert!((fov90 - 58.715).abs() < 0.01);
        assert!(vertical_fov(120.0) > 80.0);
        assert!(viewmodel_vertical_fov(68.0) > 50.0);
    }

    #[test]
    fn checksum_matches_gdscript() {
        let data = [0u8, 1, 2, 200];
        let mut sum: u32 = 73;
        for b in data {
            sum = (sum * 31 + u32::from(b)) % 251;
        }
        assert_eq!(checksum(&data), sum as u8);
    }
}
