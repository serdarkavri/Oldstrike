# Yol haritası: Project Strike

Geliştirme bu klasörde sürüyor. `../strike_godot` (0.2.0) arşivdir, üzerinde çalışılmıyor.

## Sıradaki iş
- [ ] APK'yı telefona kur, açılışı ve maçı doğrula.
- [ ] Telefonda silah tutuşunu kontrol et: parmaklar kavramayı sarıyor mu, bıçak yumrukta mı.
- [ ] Termux'e Rust (cargo) kur; Rust çekirdeğini bu telefonda yeniden derle.
- [ ] APK derleme ortamını kur (JDK, Android SDK, Godot Android export şablonu) ve APK'yı telefonda üret.

## Bu klasörde yapılabilecekler
- [ ] Telefonda çıkan hataları düzelt.
- [ ] Silah, hasar ve geri tepmeyi oynayarak dengele.

## Biten
- [x] 0.1.0: 4 mod, 8 silah, botlar, dokunmatik kontroller.
- [x] Kaynak yedekten geri açıldı, APK yeniden derlendi.
- [x] 18 Aralık: strikeold ragdoll/grafik/silah tutuşu/kanonik ajan kolları entegre edildi; tabancalar ×1.36; iki test PASS; APK 272 MB (yedek: `oldstrike-debug-pre-strikeold.apk`).
- [x] 18 Aralık (akşam): paket adı `org.strike.prototype.old` yapıldı; Rust kütüphanesi Termux'e yerleştirildi; `asset_test` ve `smoke_test` tekrar PASS.
- [x] 18 Aralık (gece): silah kavrama hatası düzeltildi (kanonik kollar Mixamo el çerçevesine eşlendi, avuç silaha sabitlendi, parmak kıvrımı düzeltildi, bıçak avuca sabitlendi).
