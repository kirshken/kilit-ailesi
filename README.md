# Kilit Ailesi

Namaz vakti kilidi ve bağımlılık bırakma uygulamaları için ortak iOS altyapısı.
İş planı: "Namaz vakti kilidi: iş planı" dokümanı.

## Yapı

```
Packages/KilitKit/          Ortak Swift paketi (her uygulama bunu kullanır)
  KilitCore                 Vakit, kilit penceresi, seri, acil açma, paylaşılan durum (her platformda derlenir, testli)
  KilitBlocking             Ekran Süresi sarmalayıcıları: izin, uygulama seçimi, kilit, zamanlama (yalnız iOS)
  KilitDesign               Tasarım sistemi: tema, boşluklar, düğme ve kart bileşenleri (SwiftUI)
Apps/NamazKilidi/           İlk uygulama + 3 Ekran Süresi eklentisi (XcodeGen ile proje üretilir)
  Extensions/Monitor        Vakit girince kilitler, pencere bitince açar
  Extensions/Shield         Kilit ekranının görünümü ("Öğle vakti", "Kıldım", "Acil durum")
  Extensions/ShieldAction   Kilit ekranı düğmeleri
Apps/OdakKilidi/            İkinci uygulama (planlama aşamasında)
```

## Nasıl çalışır

1. Uygulama, önümüzdeki 10 kilit penceresini Ekran Süresi izleyicisine kaydeder (her pencere en az 15 dakika; Apple daha kısasını kabul etmiyor).
2. Pencere başlayınca `MonitorExtension` seçilen uygulamaları kilitler. Uygulama kapalı olsa da sistem çalıştırır.
3. Kullanıcı kilitli bir uygulamayı açınca kilit ekranı görünür. "Kıldım" vakti işaretler ve kilidi açar; "Acil durum" günlük hak varsa açar (normal modda 3, katı modda 1).
4. Pencere bitince kilit kendiliğinden kalkar. Uygulama her açıldığında plan tazelenir.

Tüm veriler (seçilen uygulamalar, namaz geçmişi, ayarlar) App Group içinde, cihazda kalır. Hesap yok, sunucu yok. Namaz geçmişi KVKK'da özel nitelikli veri sayılabileceği için bu bilinçli bir tercih.

## Mac'te çalıştırma

Proje dosyası depoda hazır; kurulum komutu gerekmez.

1. Depoyu indirin (GitHub'da **Code > Download ZIP** ya da `git clone`).
2. `Apps/NamazKilidi/NamazKilidi.xcodeproj` dosyasını çift tıklayıp Xcode'da açın.
3. Üstten bir iPhone simülatörü seçip Çalıştır (▶) düğmesine basın.

Gerçek iPhone'da denemek için: Xcode'da dört hedefin (NamazKilidi, KilitMonitor, KilitShield, KilitShieldAction) **Signing & Capabilities** sekmesinde ekibinizi seçin. Kimlikler `com.saglam.namazkilidi` ile başlar. Ekran Süresi kilidi simülatörde çalışmaz; yalnızca gerçek iPhone'da denenebilir.

`project.yml` değişirse proje dosyası yeniden üretilmeli: `brew install xcodegen && cd Apps/NamazKilidi && xcodegen generate`. GitHub Actions'taki elle başlatılan iPhone derlemesi bunu kendisi yapar ve dala ekler.

## Yayın öncesi zorunlu adımlar

- **Ekran Süresi dağıtım izni:** TestFlight ve App Store için Apple'a ayrı başvuru gerekir. Uygulama ve 3 eklentinin her biri için ayrı istenir. Bekleme haftalar sürebilir; erken başvurun.
- **Gerçek vakitler:** `NamazKilidi/DemoPrayerTimes.swift` sabit deneme verisidir. Diyanet'in vakit servisine erişim alınınca bir `PrayerTimeProvider` yazılacak ve `PrayerTimeCache` ile ayın vakitleri indirilecek.
- **Gizlilik:** Gizlilik politikası ve KVKK aydınlatma metni.

## Testler

```bash
swift test --package-path Packages/KilitKit
```

GitHub Actions her gönderimde çekirdek testleri Linux'ta çalıştırır. iPhone derlemesi (macOS makinesi) dakika kotası harcamamak için Actions sekmesinden elle başlatılır.

## Sıradaki işler

- Diyanet vakit servisi istemcisi
- Abonelik ve ödeme ekranı (RevenueCat)
- Widget ve kilit ekranı widget'ı (sonraki vakte geri sayım)
- Arka planda plan tazeleme
- Acil açmada birkaç saniyelik bekleme ekranı
- Ramazan modu
