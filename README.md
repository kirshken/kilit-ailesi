# Kilit Ailesi

Namaz vakti kilidi ve bağımlılık bırakma uygulamaları için ortak iOS altyapısı.

Namaz uygulamasının adı **Vakit Geldi** (App Store: "Vakit Geldi: Ezan ve İmsakiye"). Kod, hedef ve paket kimlikleri eski `NamazKilidi` adıyla kalır.
İş planı: "Namaz vakti kilidi: iş planı" dokümanı.

## Yapı

```
Packages/KilitKit/          Ortak Swift paketi (her uygulama bunu kullanır)
  KilitCore                 Vakit, kilit penceresi, seri, acil açma, paylaşılan durum (her platformda derlenir, testli)
  KilitBlocking             Ekran Süresi sarmalayıcıları: izin, uygulama seçimi, kilit, zamanlama (yalnız iOS)
  KilitDesign               Tasarım sistemi: tema, boşluklar, düğme ve kart bileşenleri (SwiftUI)
Apps/NamazKilidi/           İlk uygulama + 3 Ekran Süresi eklentisi + widget (XcodeGen ile proje üretilir)
  Extensions/Monitor        Vakit girince kilitler, pencere bitince açar
  Extensions/Shield         Kilit ekranının görünümü ("Öğle vakti", "Kıldım", "Acil durum")
  Extensions/ShieldAction   Kilit ekranı düğmeleri
  Extensions/Widget         Ana ekran ve kilit ekranı widget'ı (sıradaki vakit)
Apps/OdakKilidi/            İkinci uygulama (planlama aşamasında)
```

## Nasıl çalışır

1. Uygulama, önümüzdeki 10 kilit penceresini Ekran Süresi izleyicisine kaydeder (her pencere en az 15 dakika; Apple daha kısasını kabul etmiyor).
2. Pencere başlayınca `MonitorExtension` seçilen uygulamaları kilitler. Uygulama kapalı olsa da sistem çalıştırır.
3. Kullanıcı kilitli bir uygulamayı açınca kilit ekranı görünür. "Kıldım" vakti işaretler ve kilidi açar; "Acil durum" kısa bir beklemeden sonra (10 saniye, katı modda 30) günlük haktan düşerek açar (normal modda 3, katı modda 1).
4. Pencere bitince kilit kendiliğinden kalkar. Uygulama her açıldığında plan tazelenir.

Tüm veriler (seçilen uygulamalar, namaz geçmişi, ayarlar) App Group içinde, cihazda kalır. Hesap yok, sunucu yok. Namaz geçmişi KVKK'da özel nitelikli veri sayılabileceği için bu bilinçli bir tercih.

**Aile modu** (isteğe bağlı): aile hatmi, Ramazan'da iftar sofrası kilidi ve ebeveynin 13-17 yaş çocuğun kilit zamanlarını yönetmesi. Veri Apple'ın iCloud paylaşımıyla (CloudKit) yalnız aile üyeleri arasında taşınır; namaz geçmişi ve seçilen uygulamalar paylaşılmaz. Tasarım: `Apps/NamazKilidi/Yayin/aile-modu.md`. Ayarlar > "Verilerimi sil" telefondaki ve iCloud'daki kendi verilerini siler.

## Mac'te çalıştırma

Proje dosyası depoda hazır; kurulum komutu gerekmez.

1. Depoyu indirin (GitHub'da **Code > Download ZIP** ya da `git clone`).
2. `Apps/NamazKilidi/NamazKilidi.xcodeproj` dosyasını çift tıklayıp Xcode'da açın.
3. Üstten bir iPhone simülatörü seçip Çalıştır (▶) düğmesine basın.

Gerçek iPhone'da denemek için: Xcode'da beş hedefin (NamazKilidi, KilitMonitor, KilitShield, KilitShieldAction, KilitWidget) **Signing & Capabilities** sekmesinde ekibinizi seçin. Kimlikler `com.saglam.namazkilidi` ile başlar. Ekran Süresi kilidi simülatörde çalışmaz; yalnızca gerçek iPhone'da denenebilir.

`project.yml` değişirse proje dosyası yeniden üretilmeli: `brew install xcodegen && cd Apps/NamazKilidi && xcodegen generate`. GitHub Actions'taki elle başlatılan iPhone derlemesi bunu kendisi yapar ve dala ekler.

## Yayın öncesi zorunlu adımlar

- **Ekran Süresi dağıtım izni:** 29 Aralık 2026'da geldi. Yayın `NamazKilidi` hedefinden yapılır; `NamazKilidiLite` yalnız yedek. Developer hesabında ana uygulama ve 3 eklenti kimliğinin (`.monitor`, `.shield`, `.shieldaction`) her birinde "Family Controls (Distribution)" görünmeli; görünmeyen için ayrı başvuru gerekir.
- **iCloud ve bildirim (aile modu):** `com.saglam.namazkilidi` kimliğinde iCloud (CloudKit, kap `iCloud.com.saglam.namazkilidi`) ve Push Notifications açık olmalı. App Store'a göndermeden önce CloudKit Console'da şema üretime aktarılmalı (Deploy Schema Changes).
- **App Review notları:** `Apps/NamazKilidi/Yayin/app-review-notlari.md`.
- **Hava durumu:** Apple Developer hesabında App ID için WeatherKit hem App Services hem App Capabilities sekmesinde açık olmalı.
- **Widget:** Apple Developer hesabında `com.saglam.namazkilidi.widget` kimliğine `group.com.saglam.namazkilidi` App Group'u bağlı olmalı.
- **Gizlilik:** Politika `docs/gizlilik` içinde 9 dilde yayında; iletişim e-postası doldurulmalı. KVKK aydınlatma metni taslağı `Apps/NamazKilidi/Yayin/kvkk-aydinlatma-taslak.md` (web'de yayınlanmaz); hukukçuya okutulmalı.

## Testler

```bash
swift test --package-path Packages/KilitKit
```

GitHub Actions her gönderimde çekirdek testleri Linux'ta çalıştırır. iPhone derlemesi (macOS makinesi) dakika kotası harcamamak için Actions sekmesinden elle başlatılır.

## Telif

© 2026 Fatih Sağlam. Tüm hakları saklıdır. Bu depodaki kod ve içerik izinsiz kopyalanamaz, değiştirilemez ve dağıtılamaz.

## Sıradaki işler

- Abonelik ve ödeme ekranı (RevenueCat)
