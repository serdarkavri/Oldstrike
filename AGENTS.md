# Project Strike: ajan kuralları

Bu dosya bütün yapay zekâ araçları için ortak kaynaktır. Kural değişecekse burada değiştir.
İşe başlamadan önce `MEMORY.md` ve `ROADMAP.md` dosyalarını oku.

**Bu klasörde geliştirme yapılır.** `../strike_godot` (0.2.0) arşivdir, üzerinde çalışılmıyor; oradan dosya kopyalama, iki sürümün `scripts/` dosyaları aynı adlarla farklı içerik taşır.

## Proje
- Godot 4.8 ile yazılmış, CT'ye karşı T birinci şahıs nişancı oyunu. Tipli GDScript, `gl_compatibility`.
- Hedef: Android arm64, dokunmatik. Klavye ve fare de çalışır.
- 5 mod: Bomba İmha, Takım Ölüm Maçı, Herkes Tek, Silah Yarışı, Bölge Kontrolü.
- 27 silah (3'ü bıçak), 10 perk, 4 bomba türü, 8 karakter (4 CT, 4 T), 71 ayar (8 sayfa), Türkçe ve İngilizce.
- Satın alma, ekipman (optic/barrel/laser), seri ödülleri, ragdoll ve ajan başına kanonik model/kollar var.
- Rakipler bot. Çevrim içi oyun yok.

## Klasörler
| Yol | İçerik |
|---|---|
| `scripts/core/` | Autoload'lar: `Settings` (71 ayar), `Game` (mod, silah, ajan, profil), `Sfx` |
| `scripts/match/` | `match_controller.gd` maç akışı, `bomb_rounds.gd` raunt, para ve bot taktiği, `bomb.gd` |
| `scripts/actors/` | `combatant.gd` ortak taban, `player.gd`, `bot.gd`, `soldier_rig.gd` üçüncü şahıs, `view_model.gd` ilk şahıs, `gun_hold.gd` el yerleşimi, `arm_ik.gd` parmak IK, `ragdoll.gd` ölüm fiziği, `grenade.gd` |
| `scripts/weapons/` | Silah verisi, mermi durumu, model, ekipman, yerdeki silah |
| `scripts/world/` | `arena.gd` harita, `effects.gd` |
| `scripts/ui/` | Menü (5 sayfa), HUD, mini harita, dokunmatik katman, satın alma |
| `data/weapons/`, `data/agents/` | Silah ve karakter ayarları (`.tres`) |
| `data/i18n/ui.csv` | Bütün arayüz metinleri (`keys,tr,en`) |
| `rust/` | Rust çekirdeği (GDExtension): kurallar, kalıcılık, formüller |
| `addons/strike_rust/` | GDExtension tanımı ve Android `.so` |
| `tests/` | Otomatik testler, APK'ya girmez |

Silahlar: `usp`, `g18`, `m9`, `fn57`, `tec9`, `python`, `deagle` (ikincil), `mac10`, `mp5`, `ump45`, `vector`, `p90`, `m870`, `m1014`, `galil`, `vhs2`, `akm`, `m4a1`, `aug`, `sv98`, `svd`, `awm`, `m60`, `m249`, `knife`, `bayonet`, `karambit` (bıçak).

## Komutlar
Godot 4.8 stable gerekir. APK için Android dışa aktarma şablonları, JDK ve Android SDK da gerekir.

```
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 res://tests/asset_test.tscn
godot --headless --path . --fixed-fps 60 res://tests/smoke_test.tscn
godot --headless --path . --export-debug Android build/oldstrike-debug.apk
```

İki test de son satırda `RESULT: PASS` ya da `RESULT: FAIL` yazar.

## Rust çekirdeği
- Oyun kuralları, profil, silah ve hasar matematiği Rust'ta: `rust/src/`. GDScript tek noktadan `StrikeCore` singleton'ı ile konuşur.
- `cargo` bu telefonda kurulu değil; kütüphane önceden derlenmiş gelir. `rust/src/*.rs` değiştirilecekse önce Termux'e Rust kur, sonra `bash rust/build.sh release`.
- Termux'ta test için `.so` `~/.local/share/strike_rust/libstrike_rust.so` yolunda olmalı; Android APK için `addons/strike_rust/bin/libstrike_rust.so` gerekir.
- Rust'u değiştirdikten sonra `godot --headless --path . --import` bir kez çalıştır, sonra iki testi koştur.
- Aynı sayının iki yerde yaşamasına izin verme: formülü Rust'ta tut, GDScript'ten çağır.

## Kod kuralları
- Her değişken, parametre ve dönüş değeri tipli. Girinti tab.
- Kod ve yorumlar İngilizce. Oyuncunun gördüğü her metin `data/i18n/ui.csv` içinde iki dilde (`tr`, `en`) durur, kodda `tr("KEY")` ile çağrılır.
- Testlerde `Game.save_enabled` ve `Settings.save_enabled` `false` olmalı.

## Sınırlar
- Bullet Force, SkillWarz / `skll` ya da başka bir ticari oyundan kod, model, doku veya ses alma.
- Dışarıdan alınan her varlığı `assets/licenses/CREDITS.md` ve `scripts/ui/credits.gd` içine kaynağıyla yaz.
- Anahtar, parola, token veya keystore dosyasını projeye koyma.
- `build/oldstrike-debug.apk` üzerine yazmadan önce kopyasını ayır.
- İstenmeden commit, push veya yayın yapma.
