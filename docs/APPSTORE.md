# App Store'a gönderim rehberi (1.0.0)

Bu dosya App Store Connect'e girilecek metinleri ve form cevaplarını tek yerde toplar.
Uygulamadaki gizlilik bildirimi (`ios/Runner/PrivacyInfo.xcprivacy`) ile buradaki
**App Privacy** cevapları AYNI olmalı.

---

## 1. Uygulama Bilgileri (App Information)

| Alan | Değer |
|---|---|
| Ad (Name, ≤30) | `Erdek Şehir Rehberi` |
| Alt başlık (Subtitle, ≤30) | `Eczane, vakit, feribot, rehber` |
| Birincil kategori | **Seyahat** (Travel) |
| İkincil kategori | **Navigasyon** (Navigation) |
| İçerik hakları | "Üçüncü taraf içerik içeriyor" → **Evet**, kullanma hakkım var (aşağıdaki kaynaklar) |
| Yaş derecelendirmesi | Tüm sorulara **Hayır / Yok** → **4+**. Reklam sorusu varsa: **Evet** (yerel işletmelerin kendi banner'ları). Sınırsız web erişimi: **Hayır** (bağlantılar Safari'de açılır). |
| Gizlilik Politikası URL'si | https://srcnckncom-hue.github.io/erdek-sehir-rehberi/legal/gizlilik.html |
| Destek URL'si | https://srcnckncom-hue.github.io/erdek-sehir-rehberi/legal/destek.html |
| Pazarlama URL'si | (boş bırakılabilir) |
| Telif hakkı (Copyright) | `2026 <adınız soyadınız>` |
| Fiyat | Ücretsiz |
| Satış bölgeleri | En azından Türkiye (tüm ülkeler de seçilebilir) |
| Cihaz | Yalnızca iPhone (iPad ekran görüntüsü gerekmez) |

## 2. Sürüm sayfası (1.0.0)

### Tanıtım metni (Promotional Text, ≤170)
```
Erdek'te ihtiyacınız olan her şey tek uygulamada: bugünün nöbetçi eczanesi, namaz vakitleri, feribot ve otobüs saatleri, kesintiler, etkinlikler ve daha fazlası.
```

### Açıklama (Description)
```
Erdek Şehir Rehberi, Erdek'te yaşayanlar ve Erdek'e gelenler için hazırlanmış bağımsız bir şehir rehberidir. Günlük hayatta en çok aradığınız bilgiler tek dokunuş uzağınızda.

NÖBETÇİ ECZANE
• Bugünün ve önümüzdeki günlerin nöbetçi eczaneleri
• Tek dokunuşla arama, yol tarifi ve WhatsApp'ta paylaşma
• Nöbet sabah 08:30'da değişir; uygulama bunu sizin yerinize hesaplar

NAMAZ VAKİTLERİ
• Sıradaki vakit ve geri sayım, aylık imsakiye
• Vakitlerden önce hatırlatma bildirimi
• Ramazan'da sahur ve iftar geri sayımı

ULAŞIM
• Avşa, Marmara, Ekinlik ve Balıklı feribot saatleri
• Erdek–Bandırma otobüsü ve şehir içi hatlar, durak listeleri
• "Sıradaki sefer" ve kalkıştan önce hatırlatma

ŞEHİR REHBERİ
• Önemli telefonlar ve Acil Durum sayfası
• Duyurular, su/elektrik kesintileri ve "Mahallem" uyarısı
• Etkinlik takvimi, semt pazarları
• İşletmeler, gezilecek yerler, plajlar ve gezi rotaları
• Erdek haritası ve "Yakınımdakiler"

HAVA VE DENİZ
• 10 günlük hava tahmini, rüzgâr (poyraz, lodos…) ve deniz suyu sıcaklığı
• "Bugün denize girilir mi?" puanı

WIDGET VE SIRI
• Ana ekran ve kilit ekranı widget'ları: sıradaki vakit, nöbetçi eczane, sıradaki sefer
• "Siri, nöbetçi eczane hangisi?"

GİZLİLİK
Üyelik yok. Takip yok. Konumunuz yalnızca istediğinizde ve telefonunuzda kullanılır.

Not: Bu uygulama resmi bir kurum uygulaması değildir; Erdek Belediyesi, Balıkesir Büyükşehir Belediyesi veya Balıkesir Eczacı Odası ile bağlantısı yoktur. Bilgiler ilgili kurumların yayımladığı kaynaklardan derlenir; önemli durumlarda ilgili kurumdan teyit ediniz. Acil durumlarda 112'yi arayınız.
```

### Anahtar kelimeler (Keywords, ≤100, virgülle, boşluksuz)
```
erdek,nöbetçi,eczane,namaz,vakit,feribot,avşa,marmara,otobüs,kapıdağ,balıkesir,plaj,rehber,kesinti
```

### Bu sürümdeki yenilikler
İlk sürümde gerekmez.

### Ekran görüntüleri
- **iPhone 6.9"** (1320×2868): CI'nin "screenshots" çıktısındaki `*_16promax` görselleri bu boyuttadır.
- Önerilen sıra (en fazla 10): Ana sayfa · Nöbetçi eczane · Vakitler · Ulaşım · Erdek'te bugün / Kesintiler · Etkinlikler · Hava ve deniz · Harita · Widget
- Ekran görüntülerinde ÖRNEK veri görünmemeli.

## 3. App Privacy (Uygulama Gizliliği) formu

"Veri topluyor musunuz?" → **Evet**. Yalnızca şu ikisi:

| Veri türü | Kullanım amacı | Kişiyle ilişkilendiriliyor mu? | Takip? |
|---|---|---|---|
| **Tanımlayıcılar → Cihaz Kimliği** (yalnızca "Önemli duyurular" açılırsa, bildirim anahtarı) | Uygulama İşlevselliği | Hayır | Hayır |
| **Kullanım Verileri → Ürün Etkileşimi** (kendi reklamlarımızın toplam gösterim/tıklama sayısı) | Analiz | Hayır | Hayır |

- **Konum: TOPLANMIYOR**: Telefonda işleniyor, sunucuya gitmiyor. Apple'ın tanımında cihazdan çıkmayan veri "toplanmış" sayılmaz.
- Takvim, kişiler, fotoğraflar: kullanılmıyor (etkinlik, iOS'un kendi penceresiyle eklenir).
- Takip (tracking): **Hayır**. App Tracking Transparency izni istenmez.

## 4. Uygulama İnceleme Bilgileri (App Review Information)

- Oturum açma gerekli mi: **Hayır**
- İletişim: adınız, telefonunuz, hello@erdeksehirrehberi.com.tr
- Notlar (İngilizce yazın):

```
Erdek City Guide is an independent, unofficial local guide for the town of Erdek (Balıkesir, Türkiye). It is NOT affiliated with any government body or the pharmacists' chamber; this is stated in the app (Settings > About) and in the description.

No account or login is required. All features are available immediately.

Data sources:
- On-duty pharmacies: the public list published by the Balıkesir Chamber of Pharmacists, collected twice a day by our server.
- Prayer times: Presidency of Religious Affairs (Diyanet) data.
- Ferry/bus timetables: published timetables of the operators (Gestaş, Balıkesir Metropolitan Municipality).
- Weather: MET Norway (CC BY 4.0). Chance of rain/snow (3-hourly): OpenWeather. Sea temperature/waves: E.U. Copernicus Marine Service.
- Live rain map (radar + satellite, past hour and 2-hour nowcast): Rainbow Weather tiles API. Satellite cloud layer: EUMETSAT EUMETView (Meteosat). Both attributed on screen.
- "Feels like" temperature is calculated on the device from temperature, humidity and wind.
- Fishing "solunar" times and moon phase are calculated on the device (astronomy formulas, no network).
- Local football club fixtures: public pages of Balıkesir ASKF.
- Other content (phone numbers, announcements, events, places) is entered by us through our own admin panel.

Permissions (all optional, asked only when the related feature is used):
- Location: "Nearby" page, map and Emergency page; processed on device only, never sent to a server.
- Notifications: prayer-time reminders, departure reminders, optional announcement push notifications (Firebase Cloud Messaging topics, no personal data).
- Calendar: "Add to calendar" for an event uses the system event editor (write-only).

Siri / Shortcuts: App Shortcuts (App Intents) for "on-duty pharmacy", "next ferry" and "next prayer time". No SiriKit permission is requested.

Ads: banners are from local businesses and are published by us. No third-party ad network, no tracking, no IDFA.

The app is designed for iPhone in portrait orientation.
```

## 5. Gönderim öncesi kontrol listesi

- [x] Supabase'de `supabase/manual/2026-11-30_yayin_oncesi_temizlik.sql` çalıştırıldı (30.11 kontrol: panel belgelerinde ÖRNEK / sahte numara yok).
- [ ] Telefonlar: "sercan çeken" (kişisel cep, "Kamu Kurumları" altında) silindi.
- [ ] İşletmeler ve Etkinlikler boş değil (en az birkaç gerçek kayıt) — boş bölüm "eksik uygulama" (2.1) reddi riskidir.
- [ ] Panelde gerçek dışı numara / ÖRNEK yazısı kalmadı (Telefonlar, Duyurular, Ulaşım, Gezilecek Yerler).
- [ ] Codemagic "iOS TestFlight" yeşil. Adımda `✓ ... panelden güncellendi` satırları görünüyor.
- [ ] TestFlight'ta: ilk açılış (tanıtım), internet kapalıyken açılış, eczane, vakit bildirimi, widget, harita/konum izni, takvime ekle, reklam.
- [ ] Ekran görüntüleri yüklendi (6.9").
- [ ] App Privacy formu yukarıdaki gibi dolduruldu.
- [ ] Fotoğrafların (ana sayfa, gezilecek yerler, hikâyeler) kullanım hakkı var.
- [ ] Sürüm 1.0.0 → derleme seçildi → **İncelemeye Gönder**.

---

## 6. TAHMİNİ girilen sefer saatleri (yayından sonra panelden düzeltilecek)

Bu iki hatta resmi dönüş saati yoktu. Saatler, karşı yöndeki hattın kalkışlarına göre **tahmin** edilerek girildi.
Uygulamada bu hatlarda **"Saatler tahminidir; durakta teyit ediniz."** notu görünür.

**1) Havuzlu Meydan → Kurbağalıdere** (`sehirici-havuzlu-kurbagalidere`)
Kural: Kurbağalıdere → Havuzlu Meydan kalkışlarının **20 dk sonrası**.
- Her gün: 08:50, 09:50, 10:50, 11:50, 13:50, 14:50, 16:50, 17:50, 18:50, 19:50, 20:50, 21:50
- Hafta içi: 12:30, 13:00, 13:25, 16:05
- Hafta sonu: 12:50, 15:50

**2) Kızarandere → Havuzlu Meydan** (`sehirici-kizarandere-havuzlu`)
Kural: Havuzlu Meydan → Kızarandere kalkışlarının **25 dk sonrası**.
- Her gün: 08:25, 09:25, 10:25, 11:25, 11:55, 12:25, 12:55, 13:25, 13:55, 14:25, 14:55, 15:25, 15:55, 16:25, 16:55, 17:25, 17:55, 18:25, 18:55, 19:25, 20:25, 21:25, 22:25
- Hafta içi: 08:55

Düzeltince hattın notunu da değiştirin (Panel → Ulaşım → hat → düzenle → Not).
