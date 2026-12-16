# ReservLib iOS

[ReservLib](https://github.com/selimgencc/BIL403-Grup10) (BIL403, Grup 10) web uygulamasının yerel SwiftUI iPhone sürümü:
kütüphanedeki grup çalışma odaları için rezervasyon ve check-in. Ürün listesindeki **US-14 mobil uygulama** maddesine karşılık gelir.

Uygulama sunucu gerektirmez; veri telefonda (`Application Support/ReservLib/library.json`) tutulur. İş kuralları web
sürümündeki `reservations/rules.py` ve `services.py` dosyalarından birebir taşındı, testleri de Swift'e çevrildi.

| Öğrenci | Görevli |
|---|---|
| <img src="ekranlar/02-odalar.png" width="220"> <img src="ekranlar/03-oda-secim.png" width="220"> <img src="ekranlar/05-checkin-penceresi.png" width="220"> | <img src="ekranlar/09-doluluk.png" width="220"> <img src="ekranlar/10-doluluk-tablo.png" width="220"> <img src="ekranlar/12-oda-yonetimi.png" width="220"> |

**Sunum için:** [teknik rapor (PDF)](docs/ReservLib-iOS-Teknik-Rapor.pdf) · [iş akışı şeması](docs/workflow-tr.png)

![İş akışı](docs/workflow-tr.png)

## Teknoloji yığını

| Katman | Teknoloji |
|---|---|
| Dil | Swift 6 derleyicisi (dil kipi 5) |
| Arayüz | SwiftUI (`NavigationStack`, `TabView`, `LazyVGrid`) |
| Durum | Observation (`@Observable`), tek durum kaynağı `AppStore` |
| İş mantığı | Swift Package `ReservLibCore` (arayüzden bağımsız, `swift test`) |
| Kalıcı veri | `Codable` + JSON, Application Support, iOS dosya koruması |
| Parola | CommonCrypto PBKDF2-HMAC-SHA256, rastgele tuz, 120.000 tur |
| Test | XCTest (46 birim), XCUITest (5 uçtan uca) |
| Proje | XcodeGen (`project.yml`), Xcode 27, iOS 17+ |

Üçüncü taraf bağımlılık yok.

## Özellikler

- **Öğrenci:** kayıt ve giriş; oda listesi (bugün kalan boş dilim), 8 günlük gün sekmeleri ve saat ızgarası, 1–3 saatlik
  rezervasyon; Rezervasyonlarım (yaklaşan / geçmiş, kalan dakikayla check-in kutusu, onaylı iptal); profil, gelmeme
  sayısı ve kısıt durumu, parola değiştirme.
- **Kütüphane görevlisi:** anlık doluluk (özet kartları, odalar şu an, saat × oda tablosu, günlük döküm, kısıtlılar,
  son 30 günün gelmeyenleri); oda ekleme, düzenleme, pasife alma (başlamamış rezervasyonlar cezasız iptal) ve silme.
- **Kurallar (web ile aynı):** 08.00–22.00 arası 1 saatlik dilimler; günde en fazla 3 saat; en fazla 7 gün sonrası;
  check-in başlangıçtan sonraki ilk 15 dakikada oda koduyla; yapılmazsa "Gelinmedi"; 30 günde 3 gelmeme → 7 gün kısıt
  (tetikleyen gelmemenin başlangıç + 15 dk'sından sayılır); 30 dakika boşta kalan oturum kapanır.
- **Demo:** ilk açılışta web'deki `demo_verisi` komutunun kurduğu uydurma veri yüklenir (4 oda; `ayse`, `mehmet`,
  `elif`, `can`, `gorevli`; parola `demo12345`). Giriş ekranındaki demo hesaplarına dokununca giriş yapılır.
  Profil → **Demo saati** ile uygulama saati ileri/geri alınabilir: sunumda check-in penceresini ve gelmemeyi canlı
  göstermek için.

## Çalıştırma

Gerekenler: Xcode 26 veya üstü (iOS 17+ hedef), [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
xcodegen generate            # ReservLib.xcodeproj üretir
open ReservLib.xcodeproj     # ReservLib şeması → bir simülatör ya da iPhone seç → ▶
```

Telefona kurmak için Xcode → ReservLib hedefi → Signing & Capabilities → Team alanında kendi Apple ID'nizi seçin.
Ücretsiz hesapla kurulan uygulama 7 günde bir yeniden kurulmalıdır.

## Testler

```bash
scripts/test.sh        # çekirdek: 46 test (kurallar, işlemler, sorgular, demo verisi), simülatörsüz
scripts/test.sh --ui   # + iPhone simülatöründe 5 uçtan uca arayüz testi (SIM="iPhone 16" ile cihaz seçilebilir)
```

Arayüz testleri uygulamayı sıfır veriyle ve sabit saatle (7 Aralık 2026, 10.05) açar: rezervasyon ve iptal, oda koduyla
check-in (yanlış/doğru kod), kısıtlı öğrenci, görevli doluluğu ve oda pasife alma, kayıt + saat ilerletilince "Gelinmedi".
Ekran görüntüleri `ekranlar/` klasöründe.

## Yapı

| Klasör | İçerik |
|---|---|
| `Core/` | Swift paketi `ReservLibCore`: `Rules.swift` (rules.py), `Library.swift` (services.py + hesaplar + oda yönetimi), `Queries.swift` (view'lardaki hesaplar), `Demo.swift` (demo verisi, JSON kayıt), `Password.swift` (PBKDF2-SHA256), testler |
| `App/` | SwiftUI arayüzü: `AppStore.swift` (durum, oturum, saat), `Theme.swift` (web'deki "kütüphane kartı" teması), `Views/` |
| `UITests/` | Uçtan uca arayüz testleri |
| `project.yml` | XcodeGen proje tanımı |

## Web sürümünden farklar

- Tek cihaz, sunucu yok: hesaplar ve rezervasyonlar yalnız o telefonda. Birden çok telefonun aynı veriyi görmesi için
  Django tarafına bir JSON API eklenip bu uygulama ona bağlanmalı (çekirdekteki kurallar sunucuda kalır, istemci yalnız gösterir).
- Görevli hesabı kayıt ekranından açılamaz; demo verisindeki `gorevli` hesabı kullanılır.
- Parola denetimleri Django'nun varsayılanlarına yakın (en az 8 karakter, tamamen sayısal olmasın, çok yaygın olmasın,
  kullanıcı adına benzemesin) ama birebir aynı liste değil.
