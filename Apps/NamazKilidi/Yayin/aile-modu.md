# Aile modu: tasarım

Durum: ilk sürüm kodda (dal `ios-derleme`). İki telefonla denenmedi; aşağıdaki "Denenecekler" listesine bakın.

## Amaç

- **Çocuk kilidi:** Ebeveyn, 13-17 yaş çocuğunun namaz kilidini kendi telefonundan ayarlar.
- **Aile hatmi:** 30 cüz aile üyelerine dağıtılır, okunanlar işaretlenir.
- **İftar sofrası kilidi:** Ramazan'da iftar vakti, ailenin seçtiği uygulamalar kilitlenir.

Uygulama 13 yaş ve üzeri içindir; aile modu da yalnız 13 yaş ve üzeri çocuklar içindir.

## Roller

| Rol | Kim | Ne yapar |
|---|---|---|
| Kurucu (`organizer`) | Aileyi kuran yetişkin | Davet eder, çocuk ekler, çocuğun kilit planını belirler, iftar sofrasını açar, hatim başlatır ve dağıtır |
| Yetişkin üye (`member`) | Eş, büyük kardeş | Hatme katılır, iftar sofrası kilidine kendi telefonunda katılmayı seçer. Kendi kilit ayarları kendisinde kalır |
| Çocuk (`child`) | 13-17 yaş, Apple Aile Paylaşımı'nda çocuk hesabı | Kilit zamanları ebeveynden gelir. Kilitlenecek uygulamaları kendi telefonunda (ebeveyn izin verdiyse) seçer. Hatme katılır |

## Akışlar

1. **Aile kurma:** Ayarlar > Aile > ailenin adı ve kendi adınız > "Aileyi kur". Kurucunun iCloud'unda `Aile` adlı bir bölge (CloudKit custom zone) açılır ve bölge paylaşılır (zone-wide `CKShare`, herkese açık değil).
2. **Davet:** "Aileye davet et" Apple'ın paylaşım ekranını (`UICloudSharingController`) açar. Bağlantı Mesajlar ya da Mail ile gider.
3. **Katılma:** Davet bağlantısına dokunulunca uygulama açılır (`CKSharingSupported`, sahne temsilcisinde `userDidAcceptCloudKitShareWith`), paylaşım kabul edilir. Kişi adını ve "Yetişkin / Çocuk" seçer. Çocuksa ebeveynin eklediği çocuk kayıtlarından kendini seçer.
4. **Çocuk kurulumu (çocuğun telefonunda, ebeveyn yanında):**
   1. "Ebeveyn onayını iste" → `AuthorizationCenter.requestAuthorization(for: .child)`. Ebeveyn kendi Apple hesabıyla onaylar. Bundan sonra çocuk izni ve uygulamayı ebeveyn onayı olmadan kaldıramaz (Apple'ın kuralı).
   2. Kilitlenecek uygulamalar seçilir (`FamilyActivityPicker`). Seçim çocuğun telefonundan çıkmaz.
   3. Çocuk telefonu aileye yalnız "kilit kuruldu" bilgisini yazar.
5. **Ebeveyn planı:** Kurucu, Aile > çocuk > vakitler, başlangıç, süre, katı mod, duraklatma, "uygulamaları değiştirebilsin" → "Kaydet ve gönder". Plan çocuk kaydına yazılır; çocuk telefonu sessiz bildirimle (CloudKit veritabanı aboneliği) ya da uygulama açılınca/arka plan yenilemesinde okur, uygular ve kilitleri yeniden planlar. Çocuk telefonunda vakit, süre ve duraklatma ayarları kilitlidir.
6. **İftar sofrası:** Kurucu açar ve dakikaları seçer (iftardan 0-30 dk önce, 15-90 dk sonra; en geç yatsıda biter). Kurucunun ve çocukların telefonunda kendiliğinden, yetişkin üyelerde "Ben de katılıyorum" ile açılır. Yalnız Ramazan günlerinde çalışır. O gün akşam kilidinin yerine geçer; akşam kilidi daha uzunsa onunla biter. Kilit ekranında "İftar sofrası" yazar; "Tamam" yalnız ekranı kapatır, kilit sofra vakti bitince kalkar. Acil açma hakkı her zamanki gibi geçerlidir.
7. **Hatim:** Herkes hatim başlatabilir. Cüze dokununca: "Okudum", "Bu cüzü ben okuyayım", "Boşa çıkar". "Bana bir cüz ver" boştaki ilk cüzü verir. Kurucu boş cüzleri aileye sırayla dağıtabilir ve hatmi silebilir.
8. **Ayrılma / kapatma:** Üye ayrılınca kendi üye kaydı silinir, okumadığı cüzler boşa düşer ve paylaşımdan çıkar (paylaşılan bölge silinir). Kurucu "Aileyi kapat" deyince bölge ve paylaşım iCloud'dan silinir. Ebeveyn çocuğu çıkarırsa çocuğun telefonundaki ayarlar son hâliyle kalır, yönetim çocuğa geçer.
9. **Verilerimi sil:** Ayarlar > Verileriniz. Önce iCloud'daki kendi aile kayıtları (kurucuda bütün aile), sonra telefondaki her şey silinir; kilitler kaldırılır, Ekran Süresi izni geri alınır.

## Veri

Hepsi kurucunun iCloud'undaki tek bölgede, her kayıtta tek `json` alanı:

| Kayıt türü | Ad | İçerik |
|---|---|---|
| `Aile` | `aile` | Ailenin adı, iftar sofrası ayarı |
| `Uye` | rastgele kimlik | Görünen ad, rol, çocukta bağlı çocuk kaydı ve "kilit kuruldu" |
| `CocukPlani` | rastgele kimlik | Çocuğun adı, kilitlenecek vakitler, başlangıç, süre, katı mod, duraklatma, seçim izni |
| `Hatim` | rastgele kimlik | Başlık, oluşturulma ve hedef tarihi |
| `HatimCuz` | `<hatim>.<cüz>` | Cüzü kimin okuyacağı, okundu mu. Her cüz ayrı kayıt: iki kişi aynı anda farklı cüz işaretlerse çakışmaz. Aynı cüzde son yazan kazanır |

**Ailede paylaşılmayanlar:** namaz geçmişi ("Kıldım" işaretleri), seri, kaza ve zikir sayıları, konum, seçilen uygulamalar (Apple'ın şifreli belirteçleri), acil açma geçmişi. Bunlar her telefonda kalır.

Telefonda: `FamilyMembership` (rol, ad, bölge), çocukta son uygulanan plan, iftar sofrası ayarı. Hepsi App Group deposunda; Ekran Süresi eklentileri buradan okur.

## Gizlilik

- Hesap yok, geliştiricinin sunucusu yok, analiz ya da reklam yok. Veri yalnız Apple'ın iCloud'unda, aile üyeleri arasında. Geliştirici kullanıcıların iCloud verisini göremez.
- Paylaşım herkese açık değil (`publicPermission = .none`); yalnız davet edilenler katılır.
- Ekran Süresi verisi (hangi uygulamalar, ne kadar kullanım) hiçbir yere gitmez. Ebeveyn yalnızca kilit zamanlarını gönderir ve "kilit kuruldu" bilgisini görür.
- Gizlilik politikası 9 dilde güncellendi (`docs/gizlilik`). KVKK aydınlatma taslağına aile modu eklenmeli (hukukçu).

### Bilinen sınır

Bölge paylaşımında izin bölgenin tamamı için verilir. Hatim için herkesin yazabilmesi gerektiğinden paylaşım okuma-yazmadır; bu yüzden çocuk, teknik olarak kendi plan kaydına yazabilecek durumdadır. Uygulama çocuğa bunu yapacak bir ekran göstermez. Gerekirse sonraki sürümde çocuk planları ayrı, salt okunur bir paylaşıma taşınır.

## App Review notları

İngilizce metin: `Yayin/app-review-notlari.md`. Özet: Family Controls yalnız kullanıcının kendi seçtiği uygulamaları namaz vaktinde kilitlemek için; aile modunda 13-17 yaş çocuk için ebeveyn onayıyla `.child` izni; veri yalnız Apple servislerinde (CloudKit); hesap yok; veri silme uygulama içinde.

## Apple Developer ve Xcode'da yapılacaklar (Fatih)

1. **Ekran Süresi dağıtım izni dört kimlikte de olmalı:** developer.apple.com > Certificates, Identifiers & Profiles > Identifiers. `com.saglam.namazkilidi`, `.monitor`, `.shield`, `.shieldaction` için "Additional Capabilities" sekmesinde **Family Controls (Distribution)** görünmeli. Onay yalnız ana uygulama için geldiyse üç eklenti için de ayrı başvuru gerekir.
2. **iCloud:** `com.saglam.namazkilidi` kimliğinde iCloud'u açın, CloudKit'i seçin ve `iCloud.com.saglam.namazkilidi` kabını oluşturup bağlayın. (Xcode > NamazKilidi hedefi > Signing & Capabilities > iCloud > CloudKit > kap listesinde bu adı işaretlemek de olur.)
3. **Push Notifications:** Aynı kimlikte açın (sessiz bildirim için). Xcode otomatik imzada kendisi açar.
4. **Profiller:** Otomatik imzada Xcode yeniler. Elle imzalıyorsanız dört kimlik için App Store profillerini yeniden oluşturun.
5. **CloudKit şeması:** İlk denemeden sonra CloudKit Console'da (icloud.developer.apple.com) kayıt türleri geliştirme ortamında oluşur. App Store'a göndermeden önce **Deploy Schema Changes** ile üretime aktarılmalı; yoksa yayındaki uygulamada aile modu çalışmaz.

## Denenecekler (gerçek telefon)

Simülatörde Ekran Süresi ve paylaşım çalışmaz.

- [ ] Tek telefon: aile kur, davet ekranı açılıyor, hatim başlat, cüz işaretle.
- [ ] İki telefon (iki farklı Apple hesabı): davet bağlantısı uygulamayı açıyor, yetişkin olarak katılım, hatimde iki tarafın işaretleri birbirine geçiyor.
- [ ] Çocuk hesabıyla (Aile Paylaşımı'nda 13-17): "Ebeveyn onayını iste" ebeveyn şifresini soruyor, onaydan sonra uygulama silinemiyor.
- [ ] Ebeveyn planı değiştirince çocuk telefonunda birkaç dakika içinde uygulanıyor (uygulama kapalıyken de).
- [ ] İftar sofrası: Ramazan dışında denemek için geçici olarak bir test sürümünde tarih değiştirilmeli; kilit ekranında "İftar sofrası" yazıyor, "Tamam" kilidi açmıyor.
- [ ] Verilerimi sil: kilitler kalkıyor, Ekran Süresi izni geri alınıyor, uygulama karşılama ekranına dönüyor; kurucuda aile iCloud'dan siliniyor.
