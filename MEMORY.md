# Proje hafızası: Project Strike

**Geliştirme bu klasörde yapılır.** `../strike_godot` ayrı bir projedir (0.2.0 arşivi); üzerinde çalışılmıyor, oradan dosya kopyalama.

**Bu klasörün içeriği tam sürüm:** 5 mod (Bomba İmha dahil), 27 silah, 10 perk, 4 bomba türü, 8 ajan (CT/T), 71 ayar, TR/EN arayüz, satın alma, ekipman, seri ödülleri, strikeold görselleri (ragdoll, kanonik ajan modelleri ve kollar) ve Rust çekirdeği. Sürüm 0.3.0 (kod 3), paket `org.strike.prototype.old`.

## 18 Aralık — silah kavrama düzeltmesi (ilk şahıs ve botlar)
- Şikâyet: telefonda silahı kavramıyor, parmaklar dışarı kayıyor, bıçak yumruktan kopuk duruyor (Screenshots klasöründeki 5 ekran görüntüsü).
- **Kök neden:** kanonik ajan kollarının (Sketchfab) el çerçevesi, `hand_motion.res` ile yazılmış Mixamo (`arms.glb`) kollarının el çerçevesiyle uyuşmuyordu. `CANON_WRIST` elle tutulmuş bir dönüşümdu ve parmak kıvrımı her ekleme tam açıyla (toplam ~198°) uygulanıyordu; ayrıca sağ elin kıvrım yönü ters çıkıyordu.
- **Çözüm:** `arm_ik.gd` artık her kanonik rigi kemik dinlenme pozundan ölçüyor (parmak yönü, avuç normali, kıvrım ekseni, avuç noktası) ve `REF_FRAME` (Mixamo `arms.glb` ölçümü) ile eşleştiriyor. Bilek hedefi avuç noktasına göre kaydırılıyor, parmak kıvrımı üç ekleme bölüştürülüyor ve eksen rigin kendi avuç normalinden geliyor.
- Bıçak da avuca sabitlendi (`_anchor_knife`), artık yumruktan kopuk durmuyor.
- `asset_test` artık avuç-grip mesafesini (5.5 cm) ve parmak yönünün Mixamo duruşuna uyumunu (15° eşiği) denetliyor. Eski `CANON_WRIST` ile bu test 37° sapmayı yakalıyor.
- `asset_test` sızıntı kontrolü kararsızdı: ilk maç statik önbellekleri doldurduğu için nesne sayısı 80 sıçrayıp testi bozuyordu. Artık ilk maç ısınma turu, ölçüm dört maç sonrası.

## Durum (18 Aralık 2026, akşam)
- Testler bu klasörde tekrar koştu: `asset_test` PASS (10 kontrol), `smoke_test` PASS (100 kontrol), hata yok.
- Sebep: Termux'ta Rust kütüphanesi `~/.local/share/strike_rust/libstrike_rust.so` yolunda değildi; `StrikeCore` yüklenmediği için `Game` autoload'u bozuk kalıyordu. Dosya yerine konunca `Game` ve `Sfx` düzeldi.
- `cargo` bu telefonda kurulu değil; Rust kütüphanesi önceden derlenmiş. `rust/src/*.rs` değişikliği yapılamaz, önce Termux'e Rust kurulmalı.
- Android export şablonu, JDK ve Android SDK bu telefonda yok; APK burada derlenemiyor.
- Paket adı `org.strike.prototype.old`, sürüm 0.3.0 (kod 3). `../strike_godot` ise `org.strike.prototype` (0.2.0). İkisi aynı telefonda yan yana kurulabilir.
- Rust çekirdeği 0.2.0'da da denenip `StrikeCore` üzerinden bağlandı; o kopya arşivde duruyor, profil orada GDScript'te kaldı (Rust profil API'si `perk` döndürmüyor).

## Durum (17 Aralık 2026)
- Bu klasör, 0.2.0 çalışması başlamadan alınan kaynak yedeğinden açıldı (338 dosya).
- APK: `build/oldstrike-debug.apk`, sürüm 0.1.0 (kod 1), 103 MB. İlk APK'nın üstüne yazıldığı için bu dosya aynı kaynaktan yeniden derlendi.
- Kaynak yedeklenmeden önce `asset_test` ve `smoke_test` (36/36) geçmişti. Yeniden derlemeden sonra tekrar koşturulmadı.
- Yedekten tek fark `export_presets.cfg` içindeki APK adı ve bu `.md` dosyaları.

## 18 Aralık — strikeold entegrasyonu (ragdoll, grafik, tutuş, kollar)
- **Ragdoll:** `scripts/actors/ragdoll.gd` strikeold sürümüyle değiştirildi: 11 `RigidBody3D` + `ConeTwistJoint3D`, düşük taşıma hızı (CS tarzı yerinde yığılma), yüksek sönümleme, hızlı oturma; oturunca fizik gövdeleri silinip son pozlar önbelleğe alınır (CPU tasarrufu). Kanonik ajan iskeletlerinde eksik `HeadTop_End` için yedek eksen kullanılır; `_scale_factor` hem 0.01 ölçekli `soldier.glb` hem 1.0 ölçekli kanonik modellerde doğru hesaplanır.
- **Grafik kalitesi:** Arena/gölge ayarları (`shadow_bias=0.03`, `shadow_normal_bias=0.9`, `shadow_blur=1.0`); dünya, prop, karakter ve 27 silah dokusunun tamamında `compress/high_quality=true` (ASTC/ETC2 yüksek kalite) açıldı; `WeaponModel.prepare_first_person` anizotropik filtre, `metallic=0.45`, `normal_scale>=1.15`, FOV override ile güncellendi; muzzle flash silah sınıfına göre ölçeklenir.
- **Ajan görselleri:** `assets/characters/agents/` (8 ajan GLB + dokuları, kanonik silah tutan kollar) ve `canon_soldier_anims.res` eklendi; `data/agents/*.tres` kanonik model/kol yolları, `model_scale=1.0`, `gear_style`, aksan/kask renkleriyle güncellendi. `SoldierRig` kanonik modeli `CANON_WRIST` ve prosedürel ekipmanla (vizör, telsiz, sırt çantası, atkı, C4) kullanıyor; ölçek 1.0 (kapsül/1.8 m boy ile uyumlu). `ct_swat` ilk şahıs kolları `arms_ct_gear.glb` kullanır.
- **Silah tutuşu & kollar:** `ViewModel` ajan başına kanonik kol modelini yükler, `ArmIK` `CANON_WRIST` + `set_canonical_fingers` eklendi; ilk şahıs duruş `HIP=(0.09,-0.18,-0.17)`, `HIP_SHORT=(0.09,-0.155,-0.28)`. Destek elinin namlu boyunca kayması (`left_slide_axis`) kaldırıldı; omuz takibi (`max_shoulder_shift=0.6`) ile eller tüm 27 silahta (%0.0 cm hata) silaha yapışık.
- **Tabanca boyutu:** `WeaponData.model_scale` eklendi; 7 tabancada (`usp`, `g18`, `m9`, `fn57`, `tec9`, `python`, `deagle`) `model_scale=1.36`. `WeaponModel` modeli kavrama göre ölçekler; tüm işaret/namlu/şarjör noktaları ve nişangâh hizası orantılı ölçeklenir.
- **Testler:** `asset_test` PASS (0 failures), `smoke_test` PASS (0 failures). `smoke_test` mod testlerine mod başına sabit tohum (`seed(12345 + int(mode))`) eklendi; 9 botlu maç sonucu önceki testlerin RNG tüketimine bağlı kalmiyor.
- **APK:** `build/oldstrike-debug.apk` (272 MB, v2/v3 imzalı, zip temiz, `lib/arm64-v8a/libstrike_rust.so` 3.0 MB ve `libgodot_android.so` dahil). Yedek: `build/oldstrike-debug-pre-strikeold.apk`. Not: Rust GDExtension çekirdeği paralel oturumda eklendi; APK'ya dahil.

## Durum (18 Aralık, öğleden sonra)
- Rust çekirdeği (`rust/`, `addons/strike_rust/`) 0.2.0'a (`../strike_godot`) da kopyalandı ve `StrikeCore` üzerinden bağlandı; o kopya arşivde duruyor.
- 0.2.0'da `asset_test` (54 kontrol) ve `smoke_test` (86 kontrol) PASS.
- Kullanıcı kararı: geliştirme bu klasörde sürüyor, `../strike_godot` üzerinde çalışılmıyor.

## Neden yeni sürüme geçildi
- Silahların tutuluşu ve karakterlerin koşusu beğenilmedi.
- Arayüz ve ayarlar yetersiz bulundu; Counter-Strike tarzı ayarlar istendi.
- Mavi ve kırmızı takım yerine CT ve T istendi.
- Bu isteklerin hepsi artık bu klasörde karşılandı (CT/T, Bomba İmha, satın alma, 71 ayar, TR/EN). `../strike_godot` ayrı proje olarak arşivde.

## Tuzaklar
- Paket adı `org.strike.prototype.old` (0.3.0, kod 3). `../strike_godot` ise `org.strike.prototype` (0.2.0) kullanıyor, ikisi aynı telefonda birlikte kurulabilir.
- `../strike_godot` çöp klasöründen geri alındı; ayrı projedir. İçindeki `scripts/` dosyaları aynı adlarla farklı içerik taşır; oradan dosya kopyalama.
- Silah kimlikleri burada CS tarzı: `m4a1`, `akm`, `usp`, `deagle`. Eski `ranger`/`hammer` gibi isimler yok.
- Karakterler ajan başına kanonik GLB + kol modeli kullanır (`assets/characters/agents/`); `soldier.glb` yalnız yedek/legacy yoldur. Kaynaklar `CREDITS.md` içinde.
