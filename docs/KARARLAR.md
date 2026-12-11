# Erdek Şehir Rehberi — Alınan kararlar

> Yeni bir Claude sohbetinde devam ederken önce bu dosyayı okut. Proje kuralları,
> tasarım, sürümler ve sıradaki adım burada. Kod ve veri bu repoda.
>
> Yeni sohbete başlarken: GitHub reposunu (srcnckncom-hue/erdek-sehir-rehberi) bağla,
> Claude masaüstü uygulamasında `Documents\GitHub\erdek-sehir-rehberi` klasörünü ekle
> (+ → Add folder) ve şunu yaz: "docs/KARARLAR.md'yi oku, Erdek Şehir Rehberi'ne
> kaldığımız yerden devam ediyoruz."
>
> Son güncelleme: 30.11.2026 — App Store gönderim hazırlığı (r40, docs/APPSTORE.md). Derleme artık Codemagic'te.

## Durum
- 1–4. adım TAMAM: iskelet + CI, veri katmanı, tasarım sistemi + bileşenler + golden, ana sayfa gerçek veriyle (AppShell, HomeScreen, AdSlot stub, nowProvider, AnnouncementsSeenStore, Launchers).
- 5. adım TAMAM: PharmacyScreen, PageHeader/GroupedCard, DateTexts, launchOrNotify.
- 6. adım TAMAM (prayer-sync çalıştı → data/prayer_times.json gerçek veri, 2026-11-01..2026-12-31, isSample:false): vakit çekme scripti + prayer-sync.yml, bildirim planlayıcı + flutter_local_notifications ^23.0.3 (timezone ^0.11.2), AppDelegate delegate, PrayerScreen + imsakiye + bildirim ayar sayfası, test/fixtures/data.
- 7. adım TAMAM: TransportScreen, transport_selection.dart, golden 06_ulasim. Gestaş feribot tarifesi GERÇEK (8 hat, gidiş/dönüş + varış saati, Kış tarifesi); geçerlilik tarihleri 2026-11-21..2027-03-31 YER TUTUCU.
- 8. adım TAMAM:
  - Rehber sekmesi: DirectoryScreen(isActive) → Telefonlar / Duyurular anahtarı (directory_selection.dart). Telefonlar: kırmızı 112 kartı + kategori GroupedCard + ContactRow. Duyurular: kategori hapları, AnnouncementCard ("Yeni" rozeti, tarih aralığı, bağlantı). Duyurular yalnızca sekme gerçekten görünürken okundu sayılır (announcementsLastSeenProvider). Alt reklam contacts_bottom.
  - Ana sayfa: zil → Duyurular (okunmamış sayısı), kutucuklar Rehber'e segment seçerek gider.
  - Arama: openSearch() tam ekran; TextSearch Türkçe büyük/küçük + aksan katlama; en az 2 karakter, bölüm başına en fazla 8 sonuç.
  - Ulaşım 3. tür "Şehir İçi" (TransportMode.city): Balıkesir Büyükşehir mahalle hatları ÖRNEK, rota düzeyinde isSample:true. Şehirlerarası otobüs de ÖRNEK.
  - Ortak: pill_selectors.dart (SegmentedPills, PillChoiceRow), Launchers.openUrl/formatPhone, golden 07_rehber.
- 8b ara adım (Keşfet) TAMAM (CI yeşil, ekran görüntüleri onaylandı):
  - Ana sayfada "Şehir Hizmetleri" altına "Keşfet" bölümü (Gezilecek Yerler aqua, Erdek Tarihi mor); ☰ menüde de var. Metinler ÖRNEK. Fotoğraf yok → tür ikonu + "Fotoğraf yakında" (hakkı bize ait fotoğraflar gelince eklenecek).
  - data/places.json (area erdek/kapidag; category plaj/tarihi/doga/koy/manzara/diger; summary, paragraphs, tips?, address?, latitude/longitude?) — 6 ÖRNEK yer. data/history.json (intro?, sections: id/title/period?/paragraphs) — 4 ÖRNEK dönem.
  - lib/features/explore: PlacesScreen, PlaceDetailScreen, HistoryScreen (Navigator.push). PageHeader'a onBack eklendi.
  - Arama gezilecek yerleri de arıyor. Bu sayfalarda reklam YOK.
  - Golden 08_gezilecek_yerler, 09_yer_ayrinti, 10_erdek_tarihi.
- 9. adım reklam sistemi BAŞLADI (21.11.2026):
  - Kararlar: geçiş (tam ekran) reklamı YOK. Banner = görsel (2:1, 1200×600) + başlık (+ isteğe bağlı reklam veren adı), köşede "Reklam" etiketi.
  - Supabase projesi: https://kzoydwxugwhorbbjqctb.supabase.co, bölge Europe. Publishable key (herkese açık) GitHub Secret SUPABASE_ANON_KEY olarak; SUPABASE_URL de secret. Secret key sohbete yapıştırıldığı için SİLİNDİ; secret key kullanılmıyor, asla sohbete yazılmaz. Proje ayarı: Data API açık, otomatik grant kapalı, otomatik RLS açık.
  - 9a TAMAM (CI yeşil; SQL çalıştırıldı, kullanıcı admin; GitHub Secrets SUPABASE_URL + SUPABASE_ANON_KEY eklendi): supabase/migrations/0001_ads.sql (admins, ad_slots [6 slot], ads, ad_placements, ad_stats_daily; RLS; uygulama yalnızca get_active_ads() ve record_ad_event() RPC'lerini çağırır; ad-images public kovası, yalnız admin yazar; is_admin()). Uygulama: features/ads (Ad, pickAd [en yüksek öncelik + oturum başına dönüş], AdsRepository dio ile REST/RPC, apikey başlığı, önbellek 'ads_active', örnek ayarlarda ağa çıkmaz), gerçek AdSlot (gösterim/tıklama sayımı, index parametresi), ana sayfa yenilemesi reklamları da yeniler.
  - 9b TAMAM (panel yayında, kullanıcı reklam yayınladı): admin/ ayrı Flutter Web projesi (http + package:web; supabase_flutter KULLANILMADI). Giriş (Supabase Auth şifre, oturum localStorage'da refresh token), admin kontrolü, reklam listesi (durum, alanlar, tarih, 30 günlük gösterim/tıklama/oran), ekle/düzenle/sil, görsel seçme (≤1 MB, JPG/PNG/WEBP) + Storage'a yükleme, alan seçimi, TR günü ile başlangıç/bitiş, öncelik, yayında anahtarı, günlük istatistik tablosu. Adres: https://srcnckncom-hue.github.io/erdek-sehir-rehberi/admin/. Kök analysis_options admin/** hariç; admin analizi build_pages.sh içinde. pages-deploy.yml'e secrets env eklendi (kullanıcı elle taşır).
  - 9c TAMAM (SQL çalıştı, panel çalışıyor) — Kullanıcı kararı: içerikler panelden yönetilecek (App Store güncellemesi olmadan):
    - supabase/migrations/0002_content.sql: content_docs (id: contacts/announcements/pharmacy/transport/places/history; doc = data/*.json ile aynı zarf), admin RLS, get_content(id) RPC (anon).
    - Uygulama: ContentJsonFetcher (lib/core/network) → bu 6 dosya için önce Supabase get_content, belge yoksa/ayarsızsa GitHub Pages; hata olursa önbellek/gömülü kopya (OfflineFirstLoader). Namaz vakitleri hep Pages.
    - Panel: NavigationRail (Reklamlar, Telefonlar, Duyurular, Nöbetçi Eczane, Gezilecek Yerler, Erdek Tarihi, Ulaşım[yakında]). ContentEditor: belge Supabase'te yoksa yayındaki kopyadan (../data/<id>.json) başlar; ÖRNEK uyarısı anahtarı, kaynak notu, Kaydet (updatedAt TR saati). form_kit: diyalog formları, telefon normalize (+90…), paragraflar boş satırla, ipuçları satır satır.
    - repo data/*.json artık yalnızca uygulamayla gelen yedek kopya (validate_data.py hâlâ kontrol eder).
  - 9d TAMAM: panel Ulaşım düzenleyicisi (admin/lib/content/transport_editor.dart): tür sekmeleri, hat ekle/düzenle (yön, işletme, telefon, not, ÖRNEK işareti), tarife ekle/kopyala/sil (tarih aralığı), sefer sayfası (kalkış, varış, günler [boş = her gün], not; toplu ekleme "07:30-09:00" satırlarıyla). Bununla 9. adım tamamlanır.
- 10. adım TAMAM (CI yeşil). Karar: küçük = sıradaki vakit, orta = vakit + nöbetçi eczane. Kullanıcının ücretli Apple Developer hesabı VAR (daha önce uygulama yayınlamış).
  - Bundle: com.erdek.sehirrehberi.erdekrehberi, widget: …erdekrehberi.widget, App Group: group.com.erdek.sehirrehberi.erdekrehberi (12. adımda Apple'da App ID'lere App Groups yetkisi + match profilleri İKİ bundle için).
  - Flutter: lib/features/home_widget_sync/widget_sync.dart (7 günlük vakitler + 08:30 nöbet pencereleri, ISO +03:00) → MethodChannel 'erdek/widget' → AppDelegate UserDefaults(suiteName) 'widget_data' + WidgetCenter.reloadAllTimelines. AppShell veri değişince ve uygulama öne gelince gönderir.
  - iOS: ios/ErdekWidget (SwiftUI, StaticConfiguration, küçük/orta, iOS 16+, iOS 17 containerBackground), Info.plist sürümleri $(FLUTTER_BUILD_NAME/NUMBER) Widget.xcconfig ile; Runner.entitlements.
  - Hedef Xcode projesine CI'da scripts/add_widget_target.rb (xcodeproj gem, tekrar çalıştırılabilir, embed fazı Thin Binary'den önce) ile eklenir — ios-ci'de adım var, ios-release'de de OLMALI.
- 11. adım TAMAM (CI yeşil) — NOT: bu logo 21.11.2026'da yenisiyle DEĞİŞTİRİLDİ (aşağıda "YENİ LOGO"): logo ONAYLANDI ("şimdilik"): Bursa şehir rehberi rozet stilinden ilham; kemer içinde gün batımı + Kapıdağ silueti + deniz + yelkenli + martılar, sol kenarda zeytin dalı (Düzlerspor'dan yalnızca fikir, kopya değil), mavi levhada ERDEK, turuncu kurdelede ŞEHİR REHBERİ, Poppins Bold. Kaynak: assets/images/logo.svg; logo.png (drawer). İkon: krem #FFF6EA zemin + logo (tüm AppIcon boyutları). Açılış: LaunchImage 240×210 pt, beyaz zemin. Not: küçük boyda alt yazı zor okunuyor; kullanıcı böyle kalsın dedi.
- 12. adım TAMAM (ios-signing-setup yeşil; certs/profiles erdek-certificates'ta; PAT adı erdek-match-2, süresi dolunca MATCH_GIT_URL yenilenmeli): Gemfile (fastlane), fastlane/Appfile, Matchfile (git storage, appstore), Fastfile (lane certificates: match appstore, APP + WIDGET, API key ile, readonly false). Workflow ios-signing-setup.yml (workflow_dispatch, macos-26). Secrets: APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (p8 içeriği), MATCH_PASSWORD, MATCH_GIT_URL (https://x-access-token:<fine-grained PAT>@github.com/srcnckncom-hue/erdek-certificates.git). Apple tarafı elle: App Group + iki App ID (App Groups yetkisi, gruba bağlı) + App Store Connect API anahtarı (App Manager).
- 13. adım TAMAM (ios-release yeşil, ilk derleme TestFlight'a gitti; widget betiği ios-release'de `bundle exec ruby` ile çalışır): pubspec version 1.0.0+1. Fastfile lane beta: match readonly → update_code_signing_settings (Runner + ErdekWidget, manual, Apple Distribution) → build no = latest_testflight_build_number+1 → ExportOptions (app-store-connect, manual, iki profil) → flutter build ipa --dart-define-from-file=config/env.json → upload_to_testflight (beklemeden). Workflow ios-release.yml (workflow_dispatch, macos-26, Xcode 26.6): make_env.sh (DATA_BASE_URL Pages, WEATHER_USER_AGENT "ErdekSehirRehberi/1.0 github.com/srcnckncom-hue/erdek-sehir-rehberi"), add_widget_target.rb, fastlane ios beta. App Store Connect'te uygulama kaydı açıldı.
- TestFlight geri bildirimi 1 (21.11.2026): ilk derleme kullanıcının iPhone'unda çalıştı. İstek: açılış animasyonu + 3 tanıtım ekranı. YAZILDI, CI + yeni TestFlight derlemesi bekleniyor:
  - Kararlar: slogan "Şehrin rehberi, cebinde". Logo animasyonu HER açılışta (~2,4 sn; "Hareketi azalt" açıkken 0,9 sn); tanıtım yalnız İLK açılışta ("Geç" / "Başla"). Tanıtım sayfaları: 1) nöbetçi eczane + namaz vakitleri, 2) feribot + otobüs, 3) rehber/duyurular/keşfet + widget; 3. sayfada vakit bildirimi anahtarı (iOS izni burada istenir, isteğe bağlı).
  - lib/app/launch: LaunchGate (MaterialApp.home; AppShell perdenin ARKASINDA baştan kurulur, veri animasyon sırasında yüklenir), LaunchSplash (gri → renkli ColorFilter doygunluk matrisi Rec.709, hafif büyüme, slogan kayarak + harf aralığı daralarak, altında mavi çizgi; zemin her temada BEYAZ), OnboardingScreen (PageView, noktalar, Key: onboarding_skip / onboarding_next).
  - iOS açılış ekranı (LaunchImage 1x/2x/3x) logonun GRİ hâli (aynı katsayılar) → Flutter'a boşluksuz geçiş. main() runApp'ten önce logoyu önbelleğe alır (en çok 2 sn).
  - core/settings/onboarding_store.dart: Hive 'settings' kutusu, anahtar onboarding_done_v1 (içerik köklü değişirse v2 ile herkese yeniden gösterilir). onboardingStoreProvider varsayılanı "görüldü" (testler); testScope(onboardingStore:) parametresi.
  - Reklam: AdImpressionGate (ad_slot.dart, InheritedWidget) perde açıkken gösterim SAYMAZ; perde kalkınca sayılır.
  - Testler: test/features/launch_test.dart. Golden 11_acilis_gri/renkli (yalnız açık), 12_tanitim_1..3.
  - Golden 11/12 kullanıcıya gösterildi, onaylandı. SE'de 3. sayfa sığmıyordu → görsel küçültüldü, 3. sayfa ve bildirim metni kısaltıldı.
- TestFlight geri bildirimi 2 (21.11.2026): YAZILDI, CI bekleniyor:
  - Tema: VARSAYILAN AÇIK (artık telefonu izlemiyor). ☰ menüde "Görünüm": Açık / Koyu / Sistem (SegmentedPills, Key theme_mode_selector). core/settings/theme_store.dart (Hive 'settings', anahtar theme_mode: light/dark/system), themeModeProvider + ThemeModeNotifier.setMode (app/providers.dart), ErdekApp ConsumerWidget. Açılış animasyonu zemini her temada beyaz kalır.
  - Gezilecek yerlere FOTOĞRAF: places.json'da isteğe bağlı photos: [{url (https), credit?}] en çok 10, ilki KAPAK. Şema + DATA.md güncellendi.
    - supabase/migrations/0003_content_images.sql: public "content-images" kovası (2 MB, JPG/PNG/WEBP), yalnız admin yazar. KULLANICI SQL'i ÇALIŞTIRMALI.
    - Panel (places_editor): her yer kartının altında fotoğraf şeridi: ekle (≤2 MB, isteğe bağlı sahibi/kaynak), "Kapak yap", sil; yükleme anında Storage'a gider ama yayına "Kaydet" ile çıkar. Silinen fotoğraf Storage'da kalır (kaydedilmemiş belgeyi bozmamak için). Api.uploadContentImage(folder: 'places') herkese açık adres döndürür.
    - Uygulama: liste kartında kapak (64×64), ayrıntıda 4:3 kaydırmalı galeri + noktalar + "Fotoğraf: …"; yüklenemezse/yoksa tür ikonu (PlaceIconTile, PlacePhotoImage, PlacePhotoGallery — explore/presentation/place_photos.dart).
    - Kural: yalnızca kullanım hakkı bize ait / izinli fotoğraflar.
- YENİ LOGO (21.11.2026, kullanıcı verdi): altın/bronz çizgisel amblem (zeytin dalı + yelkenli + güneş + dalgalar, çember), altında serif "ERDEK" ve "ŞEHİR REHBERİ", slogan "Şehrin rehberi, cebinde". Eski rozet logosu (logo.svg) ARTIK KULLANILMIYOR.
  - Kaynak görselden (JPG, beyaz zemin) parçalara ayrıldı, beyaz zemin saydamlaştırıldı (gölgeler atıldı): assets/images/logo_emblem.png (759×702), logo_erdek.png (860×197), logo_sehir.png (717×123); logo.png = üçü birlikte (☰ menüde, yükseklik 150).
  - Uygulama ikonu: beyaz zemin + amblem (%80), tüm AppIcon boyutları yeniden üretildi.
  - iOS açılış ekranı artık BOŞ BEYAZ (LaunchImage saydam) → animasyon beyazdan başlar.
  - Açılış animasyonu (LaunchSplash, 3,2 sn; "Hareketi azalt"ta 1,2 sn, dönme yok): amblem küçükten büyüyerek 3 TUR döner (easeOutCubic, ölçek easeOutBack) → üzerinden çapraz ışık geçer → "ERDEK" ortadan iki yana açılarak → "ŞEHİR REHBERİ" yukarı kayarak → slogan (Poppins 500, #1C2439, harf aralığı daralarak). Gri→renkli efekti KALDIRILDI. Slogan Flutter metni (testler 'Şehrin rehberi, cebinde' metnini arar).
  - Golden 11_acilis_donus / _yazilar / _son.
- LOGO YİNE DEĞİŞTİ (21.11.2026 16:00, KESİN): renkli amblem — yeşil zeytin dalı (yeşil + mor zeytinler), mavi çizgisel yelkenli + dalgalar, koyu yeşil/lacivert dağlar, turuncu güneş ve turuncu çift çember; altında mavi "ERDEK" (#258DC2, kalın sans), turuncu "ŞEHİR REHBERİ", lacivert slogan. Kaynak design/logo_kaynak.jpg. Altın logo artık KULLANILMIYOR.
  - Parçalar: logo_emblem.png (778×685), logo_emblem_line.png (amblemin gri ÇİZGİ hâli, kenar algılamayla üretildi, aynı boyut), logo_erdek.png (832×185), logo_sehir.png (715×123), logo.png (☰ menü). Aralıklar (px): amblem→ERDEK 53, ERDEK→ŞEHİR 23, ŞEHİR→slogan 37. Uygulama ikonu: beyaz zemin + renkli amblem %80.
  - Açılış (2,8 sn; "Hareketi azalt"ta 1 sn, çizim yok): 0–0,40 gri çizgiler tepeden saat yönünde çizilir (SweepGradient maskesi) → 0,32–0,50 gri tonlu dolgu → 0,48–0,62 renklenir → ERDEK (ortadan açılarak) 0,58 → ŞEHİR REHBERİ 0,66 → slogan 0,74 (Poppins 500 #142036). Dönme efekti KALDIRILDI. Golden 11_acilis_cizim / _gri / _yazilar / _son.
- NÖBETÇİ ECZANE OTOMATİK — ÇALIŞIYOR (21.11.2026: SQL, secret, dry-run ve gerçek çalıştırma yeşil; kullanıcı kararı; izin e-postası da önerildi, oda: yonetim@balikesireczaciodasi.org.tr):
  - Kaynak: https://www.balikesireczaciodasi.org.tr/nobetci-eczaneler . GET sayfası yalnız bugünü gösterir AMA sayfadaki form POST ile her günü verir: tarih1=YYYY-MM-DD, ilce=1356 (ERDEK), gnr=" NÖBETLERİ GÖSTER ". Sonuç kartları: class "nobet-kart", h4 "DD.MM.YYYY / ERDEK<br><strong>AD</strong>", fa-home adres, tel:, google maps?q=lat,lng. Oda listeyi önceden yayınlıyor (21.11'de 31.12'ye kadar dolu, Ocak boş). robots.txt izin veriyor; ayrı kullanım koşulu yok.
  - scripts/fetch_pharmacy_duty.py: bugün + 45 gün (1,5 sn arayla), get_content ile mevcut belgeyi okur, birleştirir (eczaneyi telefon/ad ile eşler, panelde düzeltilen ad/adres korunur, yalnız eksik konum tamamlanır; boş günlerde elle kayıt korunur; 60 günden eski nöbet atılır; isSample belge sıfırlanır), şemayla doğrular, sync_pharmacy_duty RPC ile yazar. --dry-run, --self-test (fixture scripts/fixtures/eczaci_odasi_ornek.html; data-validate.yml'de de çalışır). Notlar ("GECE 22:00'A KADAR") şimdilik yalnız loglanır, uygulamada gösterilmiyor.
  - supabase/migrations/0004_pharmacy_sync.sql: automation_tokens (yalnız SHA-256 özet, RLS kapalı-erişim), create_automation_token(name) (yalnız SQL Editor), sync_pharmacy_duty(p_token, p_doc) security definer, yalnız 'pharmacy' belgesi. Secret key YOK.
  - .github/workflows/pharmacy-sync.yml: her gün 07:41 ve 18:23 TSİ + elle (dry_run seçeneği). Secrets: SUPABASE_URL, SUPABASE_ANON_KEY, PHARMACY_SYNC_TOKEN (YENİ).
  - Menüdeki "Veri kaynakları" metni güncellendi (Eczacı Odası, otomatik). Oda logosu / "resmi" ibaresi YOK.
- İŞLETME EKLEME / ÜYELİK: ERTELENDİ (ilk sürüm sorunsuz çıksın). Yapılırsa: girişsiz "İşletmeni ekle" (e-posta + WhatsApp + panele düşen başvuru, admin onayı); uygulamada FİYAT/PAKET/ÖDEME bağlantısı YOK (Apple 3.1.3(g): aynı uygulamada gösterilecek reklam alımı IAP ister); ücret uygulama dışında.
- ÖZELLİK ADAYLARI (21.11.2026 listesi, kullanıcı seçecek): A) ilk sürüm öncesi: 1 Ayarlar/Hakkında (tema, bildirim, "resmi değil", kaynaklar, gizlilik/koşullar, sürüm), 2 nöbet notlarını eczane kartında göster ("22:00'a kadar"), 3 yarının nöbetçisi + 7 günlük liste, 4 "bugünkü son sefer" uyarısı, 5 paylaş + puanla (SKStoreReview), 6 "hata bildir" (mailto, adres gerekli). B) 1.1: 7 kilit ekranı widget'ı, 8 favoriler (cihazda), 9 Pazar Günleri + Etkinlikler sayfaları (panelden), 10 Ramazan sayfası (2027 Şubat), 11 hava 3–5 gün + rüzgar + deniz suyu (MET Norway), 12 İngilizce arayüz. C) sonra: 13 FCM bildirim, 14 konum (kıble/yakın eczane — ilk sürümde "konum yok" korunuyor), 15 işletme/üyelik, 16 Siri/Kısayollar. Önerilen ilk sürüm: 1, 2, 3.
- AŞAMA 1 (21.11.2026, yazıldı):
  - Ayarlar ve Hakkında (lib/features/settings/presentation/settings_screen.dart; ☰ menüden): Görünüm, Bildirimler (vakit bildirim ayarı), Destek (Hata bildir, Uygulamayı paylaş, [App Store kimliği varsa] Değerlendir), Hakkında (resmi değil notu, veri kaynakları, Gizlilik Politikası, Kullanım Koşulları, sürüm). ☰ menüde veri kaynakları kutusu kaldırıldı; yerine Ayarlar / Paylaş / Hata bildir satırları. Tema seçici menüde de duruyor.
  - Yasal sayfalar: docs/legal/gizlilik.html, kullanim-kosullari.html → Pages /legal/ (build_pages.sh zaten kopyalıyor). Uygulamadaki bağlantılar Env.dataBaseUrl + /legal/...; App Store'daki gizlilik URL'si de bu.
  - lib/app/app_info.dart: supportEmail hello@erdeksehirrehberi.com.tr, appStoreId (BOŞ — kullanıcıdan Apple Kimliği bekleniyor; boşken paylaşımda Pages adresi, Değerlendir gizli).
  - Yerel köprü: MethodChannel 'erdek/system' (AppDelegate.swift: share → UIActivityViewController, requestReview → SKStoreReviewController, appVersion → "1.0.0 (N)"); Dart: core/system/system_bridge.dart (Noop testlerde, Channel main'de). Paket EKLENMEDİ.
  - Puanlama penceresi: core/settings/usage_store.dart (Hive: usage_launch_count, usage_first_launch, usage_review_asked); en az 5. açılış + ilk açılıştan 3 gün; bir kez; tanıtım açılışında sorulmaz; LaunchGate perde kalkınca 4 sn sonra.
  - Hata bildir: Launchers.email (mailto, konu "Erdek Şehir Rehberi – Hata bildirimi: <bölüm>", metinde sürüm). ReportIssueLink ("Bu bilgi yanlış mı? Bildirin") eczane, ulaşım, yer ayrıntısı sayfalarının altında.
  - Nöbet notları: şema duties[].notes {eczaneId: metin} (isteğe bağlı); fetch_pharmacy_duty.py notu düzeltip yazar ("Gece 22:00'a kadar nöbetçidir."); PharmacyDuty.notes, PharmacyData.noteFor; eczane kartında turuncu uyarı kutusu, önümüzdeki günlerde parantez içinde. Panel bir günü düzenlerse o günün notu düşer; ertesi çalıştırmada geri gelir.
  - Eczane sayfası: önümüzdeki 7 gün (önce 6); ilk satır "Yarın · <gün>" vurgulu. Kaynak notu: otomatik Eczacı Odası listesi.
  - Ulaşım: sıradaki sefer kartında "Bugünkü son sefer HH:MM" (son sefer henüz kalkmadıysa) / "Bugünün son seferi".
  - Testler: settings_screen_test (bölümler, paylaş, puanlama zamanı), pharmacy/transport testleri güncellendi; fixture pharmacy.json'da 21.11 notu. Golden 13_ayarlar.
- TestFlight geri bildirimi 3 (21.11.2026 akşam):
  - Vakit bildirimleri sayfası (alt pencere): görünür "Kapat" düğmesi (Key notification_sheet_close) + useSafeArea.
  - Yazı boyutları küçültüldü: sectionTitle 20→17 (tüm bölüm başlıkları), "Tümünü Gör" caption 13 w500 + ok 16, tileLabel 13→12 (8 beyaz kutucuk), arama kutusu metni 13.5 + ikon 20.
  - Ana sayfadaki renkli kısayollar 3 → 2: Nöbetçi Eczane + Feribot Saatleri (Namaz Vakitleri çıkarıldı; alt sekmede ve kutucuklarda var). "Tüm Hizmetler" sayfasında da 2 sütun.
  - İNGİLİZCE (Aşama 3'ten öne alındı): lib/l10n/app_en.arb (tüm 218 metin). VARSAYILAN TÜRKÇE, telefon dilinden BAĞIMSIZ; Ayarlar → Dil (Türkçe / English). core/settings/locale_store.dart (Hive 'app_locale'), localeProvider + LocaleNotifier.setLocale. Bildirim metinleri kayıtlı dilde (dil değişince bir sonraki açılışta). Panelden gelen içerik ve iOS widget metinleri Türkçe kalır. Testler Türkçe (testApp locale tr).
- FIREBASE / ÖNEMLİ DUYURU BİLDİRİMLERİ (21.11.2026, kullanıcı istedi; YAZILDI, kurulum sürüyor):
  - Yalnızca FCM (firebase_core ^5.1.0, firebase_messaging ^17.0.1). Analytics/Crashlytics YOK. Konu (topic): "duyurular". Herkese aynı bildirim; kişiye özel değil.
  - Ayar: lib/app/firebase_config.dart (GoogleService-Info.plist değerleri; gizli değil; boşken Firebase hiç başlamaz). Kullanıcı plist'i config/ klasörüne koyar → Claude değerleri aktarır; plist .gitignore'da.
  - lib/features/push/push_service.dart: FirebasePushService.initialize (ön planda da göster), setAnnouncementsEnabled (izin → setAutoInitEnabled(true) → APNs anahtarını bekle → subscribe/unsubscribe); Hive 'push_announcements'; announcementsPushProvider (+ refresh açılışta LaunchGate'te); pushAvailableProvider (Firebase ayarlıysa true).
  - Varsayılan KAPALI. Ayarlar → Bildirimler → "Önemli duyurular" anahtarı; tanıtımın 3. sayfasında da ikinci anahtar. Info.plist FirebaseMessagingAutoInitEnabled=false (açılmadan kimlik üretilmez).
  - iOS: Runner.entitlements aps-environment=production; AppDelegate'te FLTFirebaseMessagingPlugin.configureNotificationCenterDelegate çalışma anında (NSClassFromString) çağrılır. Fastfile certificates lane: match force:true (Push yetkisiyle profil yeniden üretimi için ios-signing-setup tekrar çalıştırılmalı).
  - Apple: App ID'de Push Notifications açık; APNs anahtarı (.p8, "Erdek APNs", Sandbox & Production) Firebase'e yüklendi (kullanıcı yapar).
  - Gönderme (şimdilik): Firebase konsolu → Messaging → yeni kampanya → Hedef: Konu "duyurular". Panelden gönderme SONRA (Supabase Edge Function + servis hesabı).
  - Gizlilik politikası güncellendi. App Store "App Privacy": Identifiers → Device ID (Uygulama İşlevselliği, kullanıcıyla ilişkilendirilmez, izleme yok) eklenecek.
- İŞLETMELER + SOSYAL MEDYA + HAVA TAHMİNİ + PANEL TASARIMI (21.11.2026 gece, kullanıcı istedi; YAZILDI):
  - İşletmeler: data/businesses.json {categories:[{id,title,icon}], businesses:[{id,name,categoryId, summary?, description?, phone?, whatsapp?, address?, latitude?, longitude?, website?, instagram?, hours?, photos?}]}. Kategoriler panelden eklenir/sıralanır; ikon anahtarları food/cafe/hotel/market/shopping/service/car/health/beauty/other. Uygulamada yalnızca BOŞ OLMAYAN kategoriler filtre hapı olur. Uygulamayla gelen kopyada 8 varsayılan kategori, işletme YOK (uydurma işletme eklenmez). Ekranlar: lib/features/businesses (liste + ayrıntı: ara, WhatsApp wa.me, web, Instagram, yol tarifi, çalışma saatleri, fotoğraflar). Giriş: ana sayfa Keşfet (2×2) ve ☰ menü. Ücret/ödeme bağlantısı YOK (Apple 3.1.3). İşletme başvuru/üyelik formu YOK (ertelendi); işletmeleri admin ekler.
  - Sosyal medya: data/social.json {instagram?, facebook?, x?} (yalnızca https). Uygulamada ☰ menünün en altında ve Ayarlar → "Bizi takip edin" (boşsa gizli).
  - Supabase: 0005_businesses_social.sql (content_docs id listesine businesses, social). Fotoğraflar content-images/businesses/.
  - Hava: MET Norway compact ~10 gün veriyor → DailyForecast.fromMetTimeseries (Erdek günü UTC+3; min/maks, yerel öğlene en yakın simge, yağış mm, en yüksek rüzgâr). Sayfa: lib/features/weather/presentation/weather_screen.dart; hero sıcaklığına dokununca ve Keşfet kartından açılır. 15 GÜN İSTENDİ ama ücretsiz ve ticari kullanıma izin veren kaynak (MET) en çok ~10 gün veriyor; 15 gün için ücretli kaynak gerekir (Open-Meteo ticari abonelik vb.) — kullanıcı karar verecek.
  - Panel tasarımı: admin/lib/theme.dart (lacivert/mavi/turuncu), gruplu kenar çubuğu (Genel: Reklamlar, Duyurular, Sosyal Medya · Şehir Rehberi: Nöbetçi Eczane, Telefonlar, Ulaşım · Keşfet: İşletmeler, Gezilecek Yerler, Erdek Tarihi), logolu giriş, dar ekranda menü. Ortak fotoğraf şeridi admin/lib/content/photo_strip.dart.
  - Testler: businesses_test, weather_forecast_test, data_files_test (+2). Golden 14_isletmeler, 15_hava_durumu.
- 8 ÖZELLİK (21.11.2026 gece, kullanıcı hepsini istedi) — aşamalı:
  - AŞAMA 1 (YAZILDI): (a) Paylaş: eczane kartında yeşil WhatsApp düğmesi (wa.me/?text=; WhatsApp yoksa iOS paylaşım penceresi), metin: gün + ad + adres + tel + not + Apple Haritalar bağlantısı + "— Erdek Şehir Rehberi". Sefer satırına dokununca alt pencere: hatırlat / WhatsApp / diğer. lib/features/share/share_actions.dart. (b) Feribot/otobüs hatırlatıcısı: sefer satırında zil; kalkıştan 30 dk önce yerel bildirim; Hive 'departure_reminders'; geçmişler açılışta düşer. lib/features/reminders/. (c) Ramazan sayfası: lib/features/ramadan/ (2027: ilk oruç 8 Şubat, son 8 Mart, Kadir 5 Mart, Bayram 9 Mart — Diyanet; her yıl ramadanPeriods'a eklenir). Ramazan'a kalan gün / sahur–iftar geri sayımı, önemli günler, iftar bildirimi (varsayılan kapalı, Hive 'iftar_notifications', en fazla 7 gün önceden), Ramazan imsakiyesi (vakit verisi geldikçe dolar). Giriş: Vakitler sekmesinde kart + ☰ menü (başlangıçtan 90 gün önce → bayram).
  - Bildirim kimlikleri: vakit < 1e9 (en fazla 48), iftar 1.1e9+, sefer 1.5e9–2e9. Vakit bildirimleri yeniden kurulurken artık cancelAll DEĞİL, yalnızca vakit kimlikleri silinir.
  - AŞAMA 2 (YAZILDI): (a) Widget'lar: ios/ErdekWidget artık WidgetBundle — "Erdek Rehberi" (vakit; küçük/orta + kilit ekranı dikdörtgen/yuvarlak/satır), "Nöbetçi Eczane" (küçük + kilit dikdörtgen/satır), "Sıradaki Sefer" (önce feribot, yoksa otobüs; küçük + kilit dikdörtgen/satır). Veri: HomeWidgetSync snapshot version 2 + departures [{mode, route, at}] (bugün+yarın, en fazla 40). (b) Panel → Bildirim Gönder (önizleme + onay + son gönderilenler) ve Duyurular'da her duyurunun yanında ✈ "bildirim olarak gönder". Sunucu: supabase/functions/send-push (admin kontrolü is_admin, FCM HTTP v1, konu "duyurular", 24 saatte en fazla 10, push_log tablosu 0006). Firebase servis hesabı JSON → Supabase secret FIREBASE_SERVICE_ACCOUNT (kurulum docs/BILDIRIM_GONDER.md).
  - AŞAMA 3 (YAZILDI): (a) Yakınımdakiler: konum YALNIZCA bu sayfa açılınca istenir (AppDelegate 'erdek/location' kanalı, CoreLocation, paket yok); konum telefonda kalır. Bugünün nöbetçi eczaneleri + işletmeler + gezilecek yerler, haversine ile yakından uzağa; konumu olmayanlar sonda. Info.plist NSLocationWhenInUseUsageDescription eklendi; gizlilik politikasına "Konum" bölümü eklendi. App Store App Privacy: konum TOPLANMIYOR (cihazda işlenir). (b) Erdek haritası: Apple MapKit platform view ('erdek/map', AppDelegate içinde; iğne renkleri eczane kırmızı/işletme turuncu/yer mavi; balondaki (i) → ayrıntı). Süzgeç hapları; iOS dışında (testler) liste. Giriş: ana sayfa Keşfet 3. satır + ☰ menü.
  - DENİZ BİLGİSİ (YAZILDI): Copernicus Marine — su sıcaklığı: cmems_mod_blk_phy-tem_anfc_mrm-500m_P1D-m (Karadeniz modelinin Marmara 500 m alt alanı, thetao, yüzey); dalga: cmems_mod_glo_wav_anfc_0.083deg_PT3H-i (VHM0; Karadeniz dalga modeli 40.5°K'nin kuzeyini kapsadığı için Erdek dışında kalıyor → küresel model). Hedef 40.40K 27.78D, en yakın deniz hücresi. scripts/fetch_sea.py + _tasinacak/sea-sync.yml (her gün 07:23 TSİ, data/sea.json commit + Pages). Secrets: COPERNICUSMARINE_SERVICE_USERNAME / _PASSWORD. Uygulamada Hava Durumu sayfasında "Deniz" bölümü + zorunlu atıf "E.U. Copernicus Marine Service Information". MET Norway Oceanforecast Marmara'yı KAPSAMIYOR.
- HAVA/DENİZ/RÜZGÂR + HİKÂYELER (22.11.2026, kullanıcı istedi; YAZILDI):
  - Hava Durumu sayfası 3 sekme (SegmentedPills): Hava · Deniz · Rüzgâr. MET Norway artık locationforecast/2.0/COMPLETE (hamle wind_speed_of_gust için; yanıt biçimi aynı). CurrentWeather: windGustMs, windFromDegrees, hourly (25 saat); DailyForecast: maxWindGustMs, windFromDegrees (en kuvvetli rüzgârın yönü). Rüzgâr sekmesi: büyük kart (ok, km/s, Beaufort adı + bofor, "Kuzeydoğu (Poyraz) yönünden", hamle), saatlik yatay liste, günlük en kuvvetli rüzgâr. Yön adları 8 dilim + geleneksel Marmara rüzgâr adları (Yıldız, Poyraz, Gündoğusu, Keşişleme, Kıble, Lodos, Günbatısı, Karayel). Ok = estiği yön (geldiği yön + 180°). Deniz sekmesi veri yoksa "Deniz bilgisi hazırlanıyor".
  - Hikâyeler: data/stories.json {stories:[{id,title(≤24),cover,slides:[{url,caption?,link?(https),linkLabel?}],startsAt?,endsAt?}]}; Supabase 0007_stories.sql; panel → Hikâyeler (kapak + fotoğraf yükleme content-images/stories/, sıralama, yayın tarihleri, uygulama önizlemesi). Uygulama: ana sayfada Hızlı İşlemler'in ÜSTÜNDE yuvarlak şerit (başlık yuvarlağın ALTINDA; izlenmemiş = turuncu-pembe-mor halka, izlenmiş = gri; izlenmemişler önde). Tam ekran izleyici: ilerleme çubukları, 6 sn/sayfa, sağa dokun sonraki, sola önceki, basılı tut durdur, aşağı kaydır kapat, yana kaydır hikâye değiştir, alt yazı + bağlantı düğmesi. İzlenenler Hive 'stories_seen' (id:sayfaSayısı; sayfa eklenince yeniden "yeni").
- ANA SAYFA ARKA PLAN FOTOĞRAFI panelden (22.11.2026; YAZILDI): data/appearance.json {heroImages:[{url, credit?}]}; Supabase 0008_appearance.sql; panel → Genel → Görünüm (yükleme content-images/appearance/, sıralama, uygulama önizlemesi). Uygulama: HeroHeader.imageUrl — uygulamayla gelen hero_erdek.jpg her zaman altta, panel fotoğrafı inince üstünde belirir (inemezse/çevrimdışıysa gömülü fotoğraf kalır). Birden fazla fotoğraf → yılın gününe göre her gün sıradaki.
- SIRADAKİ:
  1. CI yeşil + 0003 SQL çalıştırıldı → panelden bir yere fotoğraf ekle + Kaydet → ios-release ile yeni derleme → TestFlight'ta açılış/tanıtım denemesi (tanıtımı yeniden görmek için uygulamayı silip kur). Sonra kalan kontroller: reklam, widget, panelden gelen içerikler. (TestFlight: Internal Testing grubu "Ben" kuruldu.)
  2. 14. adım App Store hazırlığı: ekran görüntüleri (golden 6.9" 1320×2868 tabanlı), açıklama/anahtar kelimeler/kategori, gizlilik politikası + kullanım koşulları (docs/legal → Pages /legal/), App Privacy formu (konum yok, takip yok; reklam sayımı anonim), destek URL'si, yaş derecelendirmesi, hero fotoğrafı kullanım hakkı teyidi, "resmi değil" ibaresi.
  3. Gerçek veriler panelden girilecek (telefonlar, eczane nöbetleri, şehir içi hatlar, gezilecek yerler, tarih).
  4. Ertelenenler: Firebase (Crashlytics + FCM, admin'den bildirim), Diyanet API'ye geçiş.

## Kullanıcıdan beklenen gerçek veriler
- Gestaş tarifesinin gerçek geçerlilik tarihleri ve telefonu.
- Erdek–Bandırma, Erdek–Balıkesir otobüs saatleri.
- Balıkesir Büyükşehir Erdek içi mahalle hatları (hat adı, mahalleler, saatler, gün tipleri).
- Önemli telefonlar, duyurular. (Nöbetçi eczane artık otomatik.)
- Gezilecek yerlerin ve Erdek tarihinin gerçek metinleri; kullanım hakkı olan fotoğraflar (artık panelden yüklenebilir).

## Kurallar (kullanıcının şartnamesinden)
- Gizli anahtarlar repoya girmez; CI'da secrets'tan üretilen dosya + --dart-define-from-file.
- Belediye / eczacı odası logosu veya "resmi" izlenimi KULLANILMAZ.
- Diyanet API'si uygulamadan doğrudan çağrılmaz, kimlik bilgisi gömülmez.
- Gerçek telefon / saat / işletme uydurulmaz. Emin olunmayan veri veya tasarım detayı sorulur ya da ÖRNEK/TODO işaretlenir.

## Namaz vakti kaynağı
- Hürriyet sayfası kazıma REDDEDİLDİ (telif/kırılganlık).
- Şimdilik ezanvakti.imsakiyem.com (Diyanet verisi, ücretsiz, anahtarsız). Uç nokta: /api/prayer-times/{districtId}/range?startDate&endDate&limit=100; Erdek id 17881.
- Kullanıcı Diyanet Awqat Salah başvurusunu sonra yapacak → fetch_diyanet() tamamlanacak, secrets AWQAT_USERNAME/AWQAT_PASSWORD, PRAYER_SOURCE=diyanet.

## Tasarım (onaylandı 21.11.2026)
- Görseller (design/02_ana_sayfa_v2.png) yalnızca GÖRSEL STİL kaynağı; içerik şartnameden. Görselden ek: hava durumu.
- Ana sayfa: hero · ☰ menü · 🔔 duyurular · hava · arama · 3 renkli kart (Nöbetçi Eczane peach, Namaz Vakitleri mint, Feribot Saatleri aqua) · 8 kutucuk · home_feed_1 reklamı · Şehir Hizmetleri (kırmızı eczane kartı, sıradaki vakit, feribot + otobüs) · Keşfet. Alt sekmeler: Ana Sayfa, Eczane, Vakitler, Ulaşım, Rehber. Aktif sekme zemini primary %10.
- Alt sayfalar: PageHeader (26/700 + ikincil satır, isteğe bağlı geri düğmesi), beyaz kartlar r20, GroupedCard, InfoBanner, hap seçiciler, segment anahtarı.
- Palet: primary #0057FC, heading #061826, body #0A0F1A, secondary #5F6779, bg #F4F5F9, surface #FFF, accentRed #C81C18, badge #E82430, peach #FCE0B5/#D06F04, mint #C0F4D8/#068A55, aqua #BAF0F0/#00808C, ikon renkleri mor #6545C4 mavi #0858C2 kırmızı #E0241A bordo #D01030 turuncu #F49022 somon #F07A6E. Koyu tema türetildi.
- Font: Poppins 400/500/600/700. Ölçek: pageTitle 26/700, display 56/700, cardTitle 22/700, section 20/600, greeting 17/500, label 15/500, body 15/400, tile 13/500, caption 13/400, tab 11/500.
- Ölçüler: kenar 14, boşluk 8, bölüm 24, chip h50 r14, tile h70 r16, arama h48, kart r20, hero ~295 alt köşe 28.
- Reklam: ana sayfada YALNIZCA home_feed_1 (2:1, 1200×600). Sayfa altları: pharmacy_bottom, prayer_bottom, transport_bottom, contacts_bottom; liste içi transport_list_inline (her 5 sefer).
- Logo: 21.11.2026 16:00'da KESİNLEŞTİ (renkli amblem; assets/images/logo_*.png). logo.svg ve altın logo kullanılmıyor. Hero fotoğrafının kullanım hakkı App Store öncesi teyit edilmeli.

## İkonlar
- phosphor_flutter KULLANMA. phosphoricons_flutter ^1.1.1; AppIconData + AppIcon; tek dosya app_icons.dart.

## Hava durumu
- Open-Meteo KULLANILMAZ (ücretsiz katman ticari değil). MET Norway: CC BY 4.0 atıf, User-Agent (WEATHER_USER_AGENT), Expires önbelleği.

## Veri katmanı
- Zarf: {schemaVersion:1, isSample, updatedAt, source, data}. data/*.json assets olarak gömülü ve GitHub Pages'te yayınlı; şemalar data/schemas, kontrol scripts/validate_data.py, açıklama docs/DATA.md.
- Yükleme: önbellek → uygulamayla gelen kopya → ağ (OfflineFirstLoader).
- Zaman hesapları Erdek saati ALANLARIYLA (CalendarDate/ClockTime). Tarih metinleri DateTexts (arb select).
- Elle fromJson. hive_ce_flutter ^2.5.0; kutular: json_cache, settings.

## Sürümler / dil kuralları
- Flutter 3.50.0 (Dart 3.14). Runner macos-26, Xcode 26.6. Min iOS 16.0.
- `package:material_ui/material_ui.dart`; analyze info'larda da fail.
- Lokalizasyon: [AppLocalizations.delegate, ...GlobalMaterialLocalizations.delegates]. arb placeholder adlarında `from` gibi kelimelerden kaçın.
- Lint dersleri: public `this.x` initializing formal; null-aware element (`?x`); parametre adı static üyeyle çakışmasın; doc yorumunda `<x>` backtick; buton metinleri Flexible + ellipsis; bekletilmeyen future'lar unawaited().
- Paket seçerken Flutter 3.44+/3.50 uyumluluğunu ve bağımlılık çakışmalarını kontrol et.
- Riverpod 3; testlerde testScope()/testApp(); test verisi test/fixtures/data, eşzamanlı File okuma. Testlerde bySemanticsLabel yerine Key kullan.

## Golden / ekran görüntüsü
- Cihazlar: iPhone SE 375×667@2, iPhone 16 Pro Max 440×956@3. Dosyalar 01–12.
- CI: `--exclude-tags golden` + `--tags golden --update-goldens` → "screenshots" artifact.

## Firebase (ERTELENDİ)
- Crashlytics + FCM (topic). Analytics kapalı. APNs key 12. adımda. Admin "Bildirim gönder" 9. adımda.

## Mimari
- riverpod 3, hive_ce_flutter, phosphoricons_flutter, dio, timezone ^0.11.2, url_launcher, flutter_local_notifications ^23.0.3.
- Admin paneli: Flutter Web. Pages: https://srcnckncom-hue.github.io/erdek-sehir-rehberi/
- iOS derleme/imzalama tamamen GitHub Actions macOS'ta (Mac yok); Xcode'da elle işlem yok.

## Çalışma düzeni
- Repo: github.com/srcnckncom-hue/erdek-sehir-rehberi (public). Windows + GitHub Desktop. Klon: C:\Users\sercan\Documents\GitHub\erdek-sehir-rehberi
- Claude dosyaları masaüstü uygulamasının klasör bağlantısıyla yazar; kullanıcı GitHub Desktop'ta commit + push eder, CI logunu yapıştırır.
- .github/workflows/ dosyaları uzaktan yazılamıyorsa Desktop\erdek-workflows\adimN klasörüne konur, kullanıcı elle taşır.
- Prayer-sync bot commit'lerinden sonra kullanıcı Pull yapmalı.
- Kullanıcı adım adım, kısa talimat istiyor; tam tıklama yolu ver.

## Acil Durum sayfası (r23)
- Ana sayfadaki "Acil" kutucuğu artık doğrudan 112'yi aramıyor; **Acil Durum** sayfasını açıyor (menüde de var).
- 112 büyük kırmızı düğme. 110/155/156/158/177/122'nin 112'ye bağlandığı notu (İçişleri Bakanlığı, 81 il).
- Ulusal hatlar koda gömülü (internetsiz): 114 Zehir Danışma, 184 SABİM, 183 Sosyal Destek, 185 Su arıza, 186 Elektrik arıza, 187 Doğal gaz.
- "Erdek'teki numaralar": Rehberin `acil` ve `kamu` kategorileri (panelden düzenlenir).
- "Konumumu bul": koordinat (112'ye okunur), WhatsApp / paylaş / kopyala. Harita bağlantısı Google Haritalar (karşı taraf Android de olabilir). Konum kaydedilmez; gizlilik metni güncellendi.
- e-Devlet AFAD toplanma alanı sorgulama bağlantısı.

## Favoriler (r24)
- İşletme, gezilecek yer ve eczane sayfalarında ☆ düğmesi; "Favorilerim" sayfası menüde.
- Cihazda saklanır (Hive, anahtar `favorites`), en yeni başta, en fazla 100. Sunucuya gönderilmez.
- Eczane favorisi bugün nöbetçiyse "Bugün nöbetçi" yazar; değilse adres.
- Panelden silinen yer listede görünmez (kayıt cihazda kalır, geri gelirse görünür).

## Arama genişletildi (r25)
- Yeni bölümler: **Sayfalar** (anahtar kelimeyle: "poyraz" → Rüzgâr, "iftar" → Ramazan, "avşa" → Feribot, "deprem" → Acil Durum…), **Acil ve önemli hatlar** (112 + ulusal hatlar, internetsiz), **İşletmeler** (ad, kategori, özet, açıklama, adres).
- Boş arama ekranında **Son aramalar** (cihazda, en fazla 8, Temizle) ve **Öneriler**.
- Bir sonuca dokununca ya da klavyede Ara'ya basınca sorgu son aramalara eklenir.
- Sayfa anahtar kelimeleri `SearchPage` (lib/features/search/domain/search_index.dart) içinde; yeni kelime eklemek için oraya yazılır.

## Bildirim konuları (r26)
- 4 FCM konusu: `duyurular` (Önemli duyurular, eski aboneler korunur), `kesintiler`, `ulasim`, `etkinlikler`.
- Uygulama: Ayarlar › Bildirim konuları (her biri ayrı anahtar). Eski sürümde "Önemli duyurular" açık olanlarda yeni konular da açık başlar; açılışta açık konulara abonelik tazelenir.
- Panel: Bildirim Gönder'de konu seçimi; Duyurular ✈ türüne göre konu seçer. send-push yalnızca bu 4 konuyu kabul eder, push_log.topic'e yazar. Günlük sınır tüm konular için toplam 10.

## Etkinlik takvimi (r28)
- Yeni içerik belgesi `events` (data/events.json, panel → Genel › Etkinlikler, SQL: 0009_events.sql). Fotoğraflar content-images/events/.
- Alanlar: başlık, tür (konser/festival/kultur/spor/cocuk/pazar/diger), tarih, son gün (çok günlü), başlangıç/bitiş saati (boşsa tüm gün), yer, enlem/boylam, kısa tanım, açıklama, düzenleyen, bağlantı (https), fotoğraflar.
- Uygulama: Etkinlikler sayfası (ana sayfadaki Etkinlik kutucuğu, menü, arama). Güne göre gruplu; süren çok günlü etkinlik "bugün" altında, "Şimdi sürüyor". Bitenler kendiliğinden kalkar.
- Ayrıntı: Takvime ekle (iOS EKEventEditViewController; iOS 17+ izin istemez, eskide bir kez takvim izni — Info.plist NSCalendars…), Hatırlat (2 saat önce; tüm gün ise 09:00; bildirim kimlikleri 2.000.000.000–2.099.999.999), Yol tarifi, WhatsApp'ta paylaş, bilet/ayrıntı bağlantısı.
- Etkinlik duyuruları (Duyurular › Etkinlik) yerinde kalır; Etkinlikler sayfasının altından ulaşılır.

## Kesintiler (r30)
- Yeni içerik belgesi `outages` (data/outages.json, panel → Şehir Rehberi › Kesintiler, SQL: 0010_outages.sql).
- Panel: mahalle listesi (her satıra bir) + kesintiler: tür (su/elektrik/dogalgaz/yol/diger), mahalleler (virgülle; boş = tüm Erdek), başlangıç, bitiş (boş = "giderilene kadar", uygulama 12 saat sonra kaldırır), sebep, kaynak, not. ✈ → "Kesintiler" konusuna bildirim.
- Uygulama: Kesintiler sayfası (Şu an süren / Planlı), ana sayfada uyarı şeridi (süren ya da 24 saat içinde başlayacak; Mahallem öncelikli), menü, arama ("su", "elektrik", "arıza"…). Ana sayfa "Kesinti" kutucuğu bu sayfayı açar; kesinti duyuruları sayfanın altından.
- Mahallem: cihazda (`my_area`). Mahalle eşleştirmesi "Mah./Mahallesi", büyük-küçük ve Türkçe harf farkına bakmaz.
- "Mahallemdeki kesintileri hatırlat": başlamadan 1 saat önce yerel bildirim (en fazla 10; kimlikler 2.100.000.000–2.100.000.999). Veri, mahalle ya da ayar değişince ve uygulama öne gelince yeniden kurulur.

## Plajlar ve yüzme puanı (r31)
- Plajlar = gezilecek yerlerde türü "plaj" olanlar. Yeni alan `amenities` (mavi_bayrak, cankurtaran, dus, wc, sezlong, otopark, engelli, sig, kum, cakil, restoran); panel → Gezilecek Yerler formunda çoklu seçim (form_kit: FieldKind.multiChoice).
- "Bugün denize girilir mi?" puanı (0–100): su sıcaklığı, hava (anlık/bugünkü en yüksek), dalga (Copernicus), rüzgâr, yağış/fırtına. ≥75 Harika, ≥55 Girilir, ≥35 İdare eder, altı Uygun değil. Kabaca; plaj uyarılarına uyulması notu.
- Görünür: Plajlar sayfası (menü, arama "plaj/yüzme/mavi bayrak", Hava › Deniz sekmesi), plaj ayrıntı sayfası.

## Semt pazarları (r32)
- Yeni içerik belgesi `markets` (data/markets.json, panel → Şehir Rehberi › Semt Pazarları, SQL: 0011_markets.sql).
- Alanlar: ad, gün (1 Pzt … 7 Paz), başlangıç/bitiş saati (bitiş yoksa 14:00), yer, konum, aylar (mevsimlik pazar; boşsa bütün yıl), not.
- Uygulama: Semt Pazarları sayfası (ana sayfadaki Pazar kutucuğu, menü, arama), bugünden başlayarak gün gün; kurulduğu gün ana sayfada "Bugün pazar var". Pazar duyuruları sayfanın altından.

## Gezi rotaları (r33)
- Yeni içerik belgesi `trips` (data/trips.json, panel → Keşfet › Gezi Rotaları, SQL: 0012_trips.sql; fotoğraflar content-images/trips/).
- Alanlar: ad, tür (yuruyus/bisiklet/tekne/arac/tarih), zorluk, km, dakika, en uygun dönem, özet, anlatım, ipuçları, duraklar (panelde satır satır "Ad | enlem, boylam | not"), isteğe bağlı çizgi (enlem, boylam satırları), fotoğraflar.
- Uygulama: Gezi Rotaları (menü, arama "rota/yürüyüş/kapıdağ"); ayrıntıda Apple Haritalar ile numaralı yeşil durak iğneleri + rota çizgisi (AppDelegate ErdekMapView: creationParams path/fit, iğne türü "stop"), "Rotayı haritada aç" (Google Haritalar yol tarifi, en fazla 9 ara durak), WhatsApp paylaşımı, güvenlik notu.

## Harita katmanları (r34)
- Yeni içerik belgesi `services` (data/services.json, panel → Şehir Rehberi › Harita Katmanları, SQL: 0013_services.sql).
- Türler: taksi, atm, otopark, wc, sarj, akaryakit. Alanlar: ad, enlem/boylam (zorunlu), not, saatler, telefon.
- Uygulama: Harita ve Yakınımdakiler süzgeçleri MapLayer'a geçti (eczane/işletme/yer her zaman; hizmet türleri verisi varsa). Dokununca bilgi penceresi (ara, yol tarifi). iOS iğneleri türüne göre renk/simge, sıkışınca önce gizlenir. Arama: "atm, taksi, otopark, tuvalet, şarj, benzin" → Yakınımdakiler.

## Yumuşak geçişler, Erdek'te bugün, ana sayfa düzeni, Siri (r35)
- Sayfa geçişi: SoftPageTransitionsBuilder (sağdan hafif kayarak belirme, alttaki sayfa solar; "Hareketi azalt" açıksa yok; sol kenardan sağa kaydırınca geri). Alt menüde sekme değişince içerik 260 ms'de belirir.
- Ana sayfa "Erdek'te bugün" kartı: kesinti (vurgulu), hava, deniz (mayıs–ekim), nöbetçi eczane, pazar, bugünkü etkinlik; ayrı kesinti/pazar şeritlerinin yerini aldı.
- Ana sayfayı düzenle: 16 kutucuktan istenenler, sürükleyerek sıra (cihazda `home_tiles`). "Tümünü gör" hepsini gösterir.
- Siri / Kısayollar (App Intents, AppDelegate.swift): nöbetçi eczane, sıradaki feribot (yoksa otobüs), sıradaki namaz vakti — widget App Group kaydından, uygulamayı açmadan. Proje developmentRegion = tr.

## Erdekspor, Atatürk ve Erdek, dil yan menüde (r36)
- Erdekspor: balikesiraskf.com/takim/erdekspor (fikstür, sonuçlar, sezon istatistikleri) ve ana ligin grup sayfası (puan durumu) uygulama içinde okunur (package:html). Grup bağlantısı fikstürdeki "Süper Amatör … Grubu" adına göre sitenin menüsünden bulunur (yeni sezonda kendiliğinden değişir; bulunamazsa 2026-2027 A Grubu). Ham HTML cihazda önbelleklenir; 20 dk'dan eskiyse yenilenir, aşağı çekince zorla yenilenir, çevrimdışıyken son kopya. Lig süzgeci (Süper Amatör / U12…), maça dokununca federasyondaki maç detayı.
- Atatürk ve Erdek sayfası (uygulama içi metin; kaynak: Özel Erdek, Bandırma Manşet). 24 Haziran ve 18 Eylül'de "Erdek'te bugün" kartında anma satırı.
- Dil seçimi Ayarlar'dan kaldırıldı, yan menüde Görünüm'ün altında.
- Yeni isteğe bağlı ana sayfa kutucukları: Erdekspor, Atatürk ve Erdek.

## r37 — Hat durakları

- Hatlara isteğe bağlı `stops` (durak adları, sırasıyla) eklendi. Ulaşım ekranında durak listesi (harita düğmesi kullanıcı isteğiyle kaldırıldı). Koordinat tutulmaz; durak kodları (ERD5 vb.) yazılmaz.
- Şehir içi Otogar ⇄ Kamplar (Ay Kamping) hattı gerçek tarifeyle eklendi; örnek şehir içi hatlar kaldırıldı.

## r38 — Yaşlı dostu düzen

- Şehir içi hat seçimi kaydırmalı satır yerine iki sütunlu, alt alta büyük kartlar ("A ›" / "B").
- Ana sayfada hikâyeler kaldırıldı (StoriesRow kodda duruyor, kullanılmıyor).
- Hızlı işlemler: Otobüs Saatleri tek geniş satır (şehir içi açılır), altında Nöbetçi Eczane ve Feribot Saatleri yan yana.

## r39 — Android

- Android sürümü: ortak Dart kodu + Kotlin yerel parçalar (docs/ANDROID.md). Harita OpenStreetMap (osmdroid), widget'lar AppWidget, konum LocationManager.
- Android'e özel dallar `isAndroidDevice` (dart:io Platform) ile; testler ana makinede çalıştığı için etkilenmez.
- Gradle dosyaları repoda değil; `scripts/setup_android.sh` derlemede üretir, `android/app/erdek.gradle` ekler.

## r40 — App Store gönderimi hazırlığı (30.11.2026)

- Tarama sonucu düzeltilenler: Apple gizlilik bildirimi (ios/Runner/PrivacyInfo.xcprivacy + ios/ErdekWidget/PrivacyInfo.xcprivacy; UserDefaults CA92.1 + 1C8F.1; toplanan veri: Cihaz Kimliği [FCM] + Ürün Etkileşimi [reklam sayıları], ikisi de kişiyle ilişkilendirilmez, takip yok). add_widget_target.rb bunları her derlemede hedeflere ekler.
- Yalnızca iPhone (TARGETED_DEVICE_FAMILY = 1, widget da) ve yalnızca dikey (Info.plist). CFBundleLocalizations tr + en. CFBundleName "Erdek Rehberi".
- Destek sayfası docs/legal/destek.html (Pages /legal/destek.html = App Store destek URL'si). Gizlilik politikası 30.11.2026: Eczacı Odası (sunucu okur), Balıkesir ASKF (telefon doğrudan bağlanır), Apple Haritalar / OpenStreetMap eklendi. Destek e-postası hello@erdeksehirrehberi.com.tr (kullanıcı çalıştığını teyit etti).
- Panel temizliği: supabase/manual/2026-11-30_yayin_oncesi_temizlik.sql (yedek tablo content_docs_yedek_20261130; ÖRNEK telefonları siler; ÖRNEK kaynak notlarını temizler; feribot "teyit edilecek" notunu kaldırır; iki şehir içi dönüş hattına TAHMİNİ saat + "Saatler tahminidir" notu; sonda kontrol sorgusu). Tahmini saatlerin listesi docs/APPSTORE.md §6 — kullanıcı yayından sonra düzeltecek.
- Uygulamayla gelen yedek veriler derleme anında panelden yenilenir: scripts/export_content.py (get_content; ÖRNEK/isSample olan belgeye dokunmaz) + validate_data.py.
- TestFlight derlemesi artık CODEMAGIC'te (GitHub Actions dakikası yok): codemagic.yaml → workflow "iOS TestFlight" (mac_mini_m2, Flutter 3.50.0, Xcode latest, env grubu erdek_ios: APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, MATCH_PASSWORD, MATCH_GIT_URL, SUPABASE_URL, SUPABASE_ANON_KEY). Aynı Fastfile beta lane (match readonly) kullanılır. .github/workflows/ios-release.yml duruyor ama kullanılmıyor.
- App Store metinleri, App Privacy cevapları, inceleme notu ve kontrol listesi: docs/APPSTORE.md.
- Açık konular: Eczacı Odası ve ASKF'den yazılı izin (öneri); fotoğrafların ve "Atatürk ve Erdek" metninin kullanım hakkı; hero fotoğrafı.

## r41 — Detaylı tahmin + yağış haritası (1.1 için, 30.11.2026)

- Kullanıcı isteği: Windy benzeri saatlik tablo + anlık yağmur bulutları.
- Lisans araştırması: Windy gömme (iframe) ticari uygulamada YASAK → yalnızca "Windy'de aç" (tarayıcı). RainViewer ücretsiz API yalnızca kişisel/eğitim + 2026'dan itibaren zoom ≤7 → KULLANILMAZ. MET Norway'de ani rüzgâr Türkiye için YOK (yalnız Nordik bölge). Gerçek radar ücretli (Foreca, meteoblue, OpenWeather Professional) — ileride karar.
- Seçilen: OpenWeather ücretsiz plan. Anahtar `OPENWEATHER_API_KEY`: GitHub Secrets (sea-sync, ani rüzgâr) + Codemagic erdek_ios (uygulama, harita kareleri). Repoya girmez; config/env.json'a make_env.sh yazar.
- Veri: scripts/fetch_sea.py artık `data.hours` (3 saatlik, ≤48): waveHeightM (VHM0), waveFromDeg (VMDR), wavePeriodS (VTPK) + OpenWeather 5 gün/3 saat `gustMs`/`windMs`. sea-sync günde 2 kez (07:23, 19:23). Şema güncellendi.
- Uygulama: HourlyWeather'a yağış/basınç/bulut/nem; CurrentWeather.timeline (MET saatlik adımlar, ≤72). DetailedForecastScreen (lib/features/weather/presentation/detailed_forecast_screen.dart): sabit başlık sütunu + yatay kayan 48 saat; satırlar: gün, saat, hava, rüzgâr yönü/hızı/ani (knot · km/s · bofor; renk knot eşikleri), bulut, yağış, basınç, sıcaklık, nem, deniz sıcaklığı, dalga boy/yön/periyot, güneş doğuş/batış (Diyanet güneş/akşam); altta ay evresi (moon.dart, cihazda hesap), yağış haritası, Windy bağlantısı, atıflar. Gelgit yok (Marmara'da anlamsız).
- RainMapScreen: yerel harita (iOS MapKit MKTileOverlay / Android osmdroid TilesOverlay; `tileUrl`, `spanDeg` parametreleri + `setTileUrl` kanalı) + OpenWeather precipitation_new / clouds_new. "Gerçek zamanlı radar değildir, ~3 saatte bir" notu ve "Harita katmanı: OpenWeather" atfı zorunlu.
- Hava sayfasında üstte "Saatlik detay" ve "Yağış haritası" düğmeleri. Gizlilik politikasına OpenWeather eklendi.
- r41b (aynı gün): Kullanıcı "10 dakikada bir yenilensin / yenile tuşu" ve "bulutlar anlık" istedi.
  - Detaylı tahmin: başlıkta ↻ düğmesi + ekran açıkken 10 dk'da bir otomatik yenileme; alt başlıkta "güncellendi HH:mm". MET koşulu gereği yeni istek yalnız Expires dolunca (model ~saatte bir güncellenir) — bu bilinçli.
  - Canlı bulut: MET Norway geosatellite 1.4 (Meteosat kızılötesi, EUMETSAT "Essential" veri, CC BY 4.0, User-Agent zorunlu). area=mediterranean (varsayılan) / europe; PNG, en az saatte bir, bazen 10 dk'da bir. "Uydu (canlı)" sekmesi: InteractiveViewer ile yakınlaştırma, Last-Modified'dan "Uydu görüntüsü: HH:mm", ↻ ile yeniden çekme. EUMETView WMS denendi: görüntüler saatlerce gecikmeli görünüyordu ve EPSG:3857 listelenmiyordu → kullanılmadı.
  - Ekran adı "Bulut ve yağış haritası"; katmanlar: Uydu (canlı) · Yağış · Bulut (OpenWeather, ~3 saat). Hava sayfası düğmesi "Uydu ve yağış".
  - Açık soru: mediterranean bölgesinin Marmara'yı kapsadığı TestFlight'ta doğrulanmalı; kapsamıyorsa varsayılan europe yapılacak.

## r42 — Balık için solunar tahmini (1.1, 30.11.2026)

- Kullanıcı isteği: "balık için solunar tahmini de ekleyelim".
- Yöntem: John Alden Knight solunar. Büyük dönem = Ay üst geçişi (tepe) ve alt geçişi (ayak altı) ±1 saat; küçük dönem = Ay doğuşu/batışı ±30 dk. Yeni ay/dolunaya ±2 gün → +1 puan.
- Hesap tamamen cihazda, ağ yok: lib/features/weather/domain/solunar.dart. Paul Schlyter düşük hassasiyetli Ay efemerisi (ana pertürbasyonlar + topo-merkezli paralaks), Erdek 40.3955 K / 27.793 D, 10 dk adımla tarama. Doğuş/batış eşiği −0,583°. Hassasiyet birkaç dakika (dönem pencereleri için yeterli). Harici API/kütüphane yok.
- Doğrulama: 1 Aralık 2026 (son dördün) Ay ~07:05'te tepede, ~00:23 doğar, ~13:34 batar, ~19:27 ayak altında — fiziksel beklentiyle uyumlu (son dördünde Ay güneş saatiyle ~06:00'da tepede; Erdek'te güneş öğlesi ~12:58). Testler ±15 dk tolerans.
- Arayüz: Detaylı tahmin tablosunda "Balık (solunar)" satırı — saat başına 0–3 balık ikonu (·: dönem dışı, 1: küçük, 2: büyük, 3: büyük + yeni ay/dolunay). Altta "Balık · solunar tahmini (bugün)" kartı: büyük/küçük dönem saat aralıkları + açıklama notu ("rüzgâr, dalga, su sıcaklığı da en az bunun kadar etkili").
- Solunar geleneksel/halk yöntemidir, bilimsel garanti değil; metin buna göre temkinli yazıldı.

## r42b — Kontroller Codemagic'e de taşındı (30.11.2026)

- GitHub Actions aylık dakikası bitti (ertesi gün sıfırlanıyor). Kullanıcı kararı: bundan sonra derleme/kontrol Codemagic üzerinden.
- codemagic.yaml: `ios-testflight` artık imzalamadan önce `flutter analyze` + `flutter test --exclude-tags golden` çalıştırır (hata varsa TestFlight'a gitmez). Yeni `checks` iş akışı: yalnız analyze + test, imzasız.
- GitHub'daki zamanlanmış veri işleri (eczane/namaz/deniz senkronu, Pages) dakika sıfırlanana kadar çalışmaz; uygulama son yayımlanan veriyi + panel (Supabase) verisini kullanmaya devam eder.
- r42c: Codemagic önbelleği eklendi (ios-testflight): ~/.pub-cache, CocoaPods önbelleği, vendor/bundle (fastlane gem'leri), Xcode derleme önbelleği (COMPILATION_CACHE_ENABLE_CACHING=YES + DerivedData/CompilationCache.noindex). İlk derleme önbelleği doldurur; sonrakiler daha kısa. Not: TestFlight'a her seferinde tam .ipa gider (Apple kısmi yükleme kabul etmez); kullanıcı tarafındaki App Store güncellemesi zaten yalnız farkı indirir.

## r43 — Bulut/yağış haritası Erdek merkezli + rüzgâr adları (30.11.2026)

- Kullanıcı: uydu Akdeniz/Avrupa'nın tamamını gösteriyor, Erdek görünmeli; "Yağış" sekmesinde anlık yağmur bulutları görünmeli; yenile ikonunun yanında "Yenile" yazısı; anasayfa hava özetinde rüzgâr adı (Poyraz, Lodos…).
- MET geosatellite yalnız sabit büyük bölgeler (africa, atlantic_ocean, europe, global, mediterranean) veriyor, projeksiyon bilgisi yok → kırpılamaz, KALDIRILDI.
- Yeni kaynak: EUMETSAT EUMETView WMS (https://view.eumetsat.int/geoserver/wms, anahtarsız). EPSG:3857 GetMap kabul ediyor (GetCapabilities katmanlarda yalnız 4326 listelese de). Katmanlar: `mtg_fd:ir105_hrfi` (MTG-I 0°, IR 10.5 µm, ~1 km, 10 dk) ve `mtg_fd:h40b` (H SAF karma GEO + LEO mikrodalga anlık yağış). TIME verilmez → en yeni görüntü. Not: GetCapabilities'teki "default" zaman saatlerce eski görünüyordu ama 14:00Z için GetFeatureInfo veri döndürdü (capabilities önbellekli).
- Ekran: üç katman, hepsi Erdek merkezli yerel haritada (spanDeg 1.4, Erdek iğnesi): Uydu (canlı, saydamlık 0.6) · Yağış (canlı, 0.85) · Yağış tahmini (OpenWeather, anahtar gerekir). "↻ Yenile" düğmesi (yazılı) + ekran açıkken 10 dk'da bir otomatik yenileme (önbellek aşmak için `&_=zaman`). "Son yenileme: HH:mm".
- Yerel harita: `{bbox}` şablonu (EPSG:3857 metre) iOS ErdekTileOverlay (MKTileOverlay alt sınıfı) ve Android getTileURLString'de; setTileUrl artık {url, alpha} da alıyor (eski String çağrısı da çalışır). Android'de kare önbelleği şablona göre ayrıldı (katmanlar karışmasın).
- Atıf: "© EUMETSAT (EUMETView), yağış ürünü: EUMETSAT H SAF". Gizlilik politikasına EUMETSAT eklendi.
- AÇIK: (1) EUMETView görüntülerinin ticari uygulamada atıfla kullanımı EUMETSAT veri politikasına göre "Essential" kabul ediliyor; H SAF ürününün koşulu ayrıca teyit edilmeli. (2) h40b'nin yağışsız alanları saydam mı çizdiği TestFlight'ta görülmeli; haritayı örtüyorsa stil/saydamlık ayarlanacak.
- Anasayfa hero: rüzgâr "Poyraz 12 km/s" biçiminde (windNameShort: Yıldız, Poyraz, Gündoğusu, Keşişleme, Kıble, Lodos, Günbatısı, Karayel; İngilizcede N/NE…). Detaylı tahmin ↻ düğmesi de "↻ Yenile" oldu.

## r44 — Yağış/kar olasılığı (%) + canlı katman yakınlaştırma (30.11.2026)

- Kullanıcı: "gerçek zamanlı radar değildir" yazısı kalksın; yüzdeli yağış ve kar tahmini olsun. Canlı yağış uzaklaştırınca görünmüyor.
- "Yağış tahmini" katmanı → "Yağış/kar %": OpenWeather `/data/2.5/forecast` (ücretsiz, 5 gün / 3 saat) uygulamadan doğrudan, Erdek sabit koordinatıyla. Her dilim: olasılık `pop` (%), `rain.3h`, `snow.3h`. Liste (gün başlıklı, 16 dilim ≈ 48 saat). lib/features/weather/data/owm_forecast.dart (owmForecastProvider, parseOwmForecast, owmSlotAt).
- Detaylı tahmin tablosuna "Yağış ihtimali, %" ve "Kar, mm" (3 saatlik toplamın saatlik payı) satırları.
- Notlardan "radar değildir" kaldırıldı. Yine de hiçbir yerde "radar" denmiyor; canlı yağış uydu tahminidir (dürüst kalmak için).
- Canlı katmanlar: uzaklaştırma Marmara çevresiyle sınırlandı (maxSpanDeg 5; iOS cameraZoomRange, Android minZoomLevel). WMS'e `exceptions=application/vnd.ogc.se_blank` (hata dönen kare boş çizilsin).
- AÇIK: Windy'deki "radar" kalitesi için gerçek radar verisi gerekir. Seçenekler: (1) MGM radar ürünü için izin/protokol (belediye üzerinden yazı), (2) ücretli sağlayıcı (radar/nowcast karo servisi), (3) EUMETNET OPERA açık radar kompoziti (CC BY 4.0, 5 dk) — Türkiye'nin kapsamda olup olmadığı ve karo üretimi için sunucu gerekip gerekmediği araştırılacak.

## r45 — Panelde reklam kaydı: reklam engelleyici (30.11.2026)

- Hata: panelde reklam düzenleyip kaydedince konsolda `…/rest/v1/ads?id=eq.… net::ERR_BLOCKED_BY_CLIENT`. Sebep Supabase değil, tarayıcıdaki reklam engelleyici: adresinde "/ads?" geçen isteği kesiyor.
- Çözüm: panelin reklam işlemleri SQL fonksiyonlarına taşındı (supabase/migrations/0014_admin_promo_rpc.sql): admin_promo_slots, admin_promo_list, admin_promo_stats, admin_promo_save (ekle/güncelle + yerleşimler tek işlemde), admin_promo_delete. Hepsi security definer + is_admin() kontrolü; adresleri /rest/v1/rpc/admin_promo_… olduğu için engellenmez. Yerel Postgres'te denendi (ekle, güncelle, listele, sil, yetkisiz kullanıcı reddi).
- admin/lib/api.dart bu fonksiyonları çağırıyor. Uygulama tarafı değişmedi (zaten get_active_ads / record_ad_event RPC).
- Görsel yükleme yolu hâlâ /storage/v1/object/ad-images/…; engelleyici bunu da keserse panel sitesini engelleyicide istisnaya eklemek gerekir.

## r46 — Gönderim öncesi kontrol (30.11.2026 akşam)

- Panel içerikleri get_content ile kontrol edildi: ÖRNEK veri / +900000000000 yok (temizlik SQL'i çalışmış). Ulaşımda yalnız iki tahmini hat notu var (bilinçli).
- Kalan engeller: Telefonlar'da kişisel test kaydı ("sercan çeken", cep numarası, Kamu Kurumları); İşletmeler (0 kayıt) ve Etkinlikler (belge yok) boş; ekran görüntüleri; App Privacy formu; inceleme notları güncellendi (OpenWeather, EUMETSAT, Siri kısayolları, solunar).
- Gizlilik politikasının yeni hâli (EUMETSAT, OpenWeather olasılık) GitHub Pages'e GitHub dakikası sıfırlanınca çıkar; gönderim ondan sonra yapılmalı.

## r47 — Canlı yağmur radarı (Rainbow) + hissedilen sıcaklık (30.11.2026)

- Kullanıcı: "anlık yağmur bulutu takibi hala yok, kesin istiyorum" + "hissedilen ısı".
- Araştırma: RainViewer ücretsiz API yalnız kişisel/eğitim, 2026'dan beri zoom ≤7, tahmin yok → kullanılamaz. OpenWeather radar tabanlı Global Precipitation Map yalnız Professional/Enterprise planlarda. Seçilen: **Rainbow Weather Tiles API** (developer.rainbow.ai): katman `precip-global` (radar + uydu, küresel), 10 dk'da bir, geçmiş 2 saat, tahmin 4 saat (600 sn adım), zoom 0–7, 256 px. Anahtar `token` sorgu parametresi. Ücretsiz plan ayda 10.000 çağrı (Tiles+Nowcast+Weather ortak); sonrası kullandıkça öde (~0,20 $/1000 karo).
- Uygulama: "Yağmur (canlı)" varsayılan katman. Snapshot: GET /tiles/v1/snapshot?layer=precip-global. Kareler −60…+120 dk (−60,−40,−20,0,+20,+40,+60,+90,+120); kaydırıcı + ▶ oynat (1,2 sn/kare). Harita ilk açılış 2,4°, en fazla 6°. Karo maxZ 7 (native `maxZ`/`tileMaxZ`; MapKit/osmdroid daha yakında büyütür — TestFlight'ta doğrulanacak).
- Anahtar `RAINBOW_API_KEY`: Codemagic erdek_ios grubuna (Secure). make_env.sh / env.example / Env.rainbowApiKey. Yoksa "Yağmur (canlı)" EUMETSAT uydu yağış tahminine düşer.
- Maliyet riski: anahtar uygulamada (dart-define). Kötüye kullanım/aşım görülürse Supabase Edge Function vekili (anahtar sunucuda) yapılacak. Rainbow panelinden aylık kullanım takip edilmeli.
- Hissedilen sıcaklık: cihazda, Steadman/BOM "apparent temperature" (T + 0,33e − 0,70v − 4). Hava kartında, anasayfa hero'da (nem yerine), detaylı tabloda "Hissedilen" satırı.

## r48 — Anasayfa hava satırı kesilmesin (02.12.2026)

- "Hissedilen 8° | Poyraz 12 km/s | 6°/12°" dar ekranda tek satıra sığmıyor, "Hissedile…" diye kesiliyordu. Hero'daki hava satırı artık Wrap: öğeler kısaltılmaz, sığmayan alt satıra iner (konum/güncelleme satırı eskisi gibi tek satır). Hero'daki Spacer ek satırı karşılar.
- r48b: Golden testleri iPhone SE'de hero Column'un 1 px taştığını gösterdi (Wrap ikinci satır). AppSpacing.heroHeight 295 → 315 (+20 px, bir satır). Golden görüntüleri CI'da yeniden üretilir.

## r50 — 1.1 güncellemesi: menü, otobüs kısayolu, bildirim kutusu, rozet (03.12.2026)

- ☰ menü: Görünüm (tema) ve Dil logonun hemen altına alındı; Keşfet'te Hava Durumu Favoriler'in hemen altında (key drawer_weather).
- Ana sayfa: "Erdek'te bugün" kartı kaldırıldı (today_card.dart duruyor, kullanılmıyor). "Otobüs Saatleri" kısayolu artık Ulaşım › Otobüs (Erdek ⇄ Bandırma) açar; şehir içi hatlar Ulaşım › Şehir İçi'nde.
- Bildirimler Duyurular'a kaydedilir (lib/features/push/push_inbox.dart, Hive 'settings' › push_inbox, en fazla 50, 14 gün görünür):
  - Kaynaklar: uygulama açıkken gelen (FirebaseMessaging.onMessage), dokunularak açılan (onMessageOpenedApp / getInitialMessage), uygulama kapalıyken gelip bildirim merkezinde duran (yerel kanal erdek/system › deliveredNotifications; iOS UNUserNotificationCenter, Android activeNotifications — yalnız FCM etiketli olanlar).
  - Panelden gelen: send-push artık data {source:"panel", topic} + Android etiketi "erdek_<konu>_<zaman>" gönderir → konu kategorisi (kesintiler→Kesinti, etkinlikler→Etkinlik, ulasim→Ulaşım [YENİ kategori 'ulasim'], duyurular→Genel). Dokununca Duyurular o kategoriyle açılır.
  - Firebase konsolundan gelen: kategori yok → kart "Genel", dokununca Duyurular "Tümü" ile açılır.
  - Aynı bildirim iki yoldan gelirse (kimlik ya da aynı başlık+metin, 10 dk içinde) bir kez kaydedilir.
- Rozet: unreadAnnouncementsProvider (panel duyuruları + bildirimler, son görülmeden yeni olanlar) → zildeki sayı ve uygulama simgesi rozeti (iOS setBadgeCount; Android'de başlatıcı kendi gösterir). Duyurular açılınca 0. Panel bildirimlerinde aps.badge = 1 (uygulama kapalıyken simgede işaret; açılınca gerçek sayıya düzeltilir). Firebase konsolunda iOS rozeti elle ayarlanabilir.
- send-push değişti → Supabase › Edge Functions › send-push koduna yeni hali yapıştırılmalı (docs/BILDIRIM_GONDER.md). Panel duyuru türlerine "Ulaşım" eklendi; şema announcements.category enum'a "ulasim".

## r51 — İlk kurulumda bildirim izni (03.12.2026)

- Tanıtım bitince ("Başla" ya da "Geç") iOS/Android bildirim izni penceresi çıkar; izin verilirse tüm bildirim konuları (Önemli duyurular, Kesintiler, Ulaşım, Etkinlikler) açılır ve FCM konularına abone olunur. PushTopicsNotifier.enableAllOnFirstRun(): kullanıcı hiçbir konuda seçim yapmamışsa çalışır; tanıtımdaki duyuru anahtarını kendisi kapattıysa dokunulmaz. İzin verilmezse konular kapalı kaydedilir (bir daha sorulmaz, Ayarlar › Bildirim konuları'ndan açılır).
- Tanıtımı önceki sürümde geçmiş ama seçim yapmamış kullanıcıya uygulama açılışında bir kez aynı pencere (AppShell).
- Yerel bildirim izinleri (vakit, sefer hatırlatma) artık rozet izniyle birlikte isteniyor (badge: true) — uygulama simgesi rozeti için gerekli.
- r51b: Codemagic TestFlight yüklemesi "Invalid Pre-Release Train. The train version '1.0.0' is closed" (90186) ile durdu → 1.0 sürümü onaylanınca/incelemeye girince o sürüme yeni derleme eklenemez. pubspec.yaml version 1.0.0+1 → 1.1.0+1 (derleme numarasını fastlane TestFlight'taki en sondan +1 verir). Her yeni App Store sürümünde sürüm adı artırılmalı.

## r52 — Bildirim güvenilirliği, Android/iOS istatistikleri, siyah-beyaz panel (06.12.2026)

- Kullanıcı: "bildirimler bazen gidiyor bazen gitmiyor; kaç Android, kaç iOS cihaza ulaştığını görmeliyiz; paneli düzelt, dashboard, siyah-beyaz modern".
- Bulunan nedenler:
  1. ANDROID: `firebase_config.dart` `_androidAppId/_androidApiKey` boş → Android'de Firebase hiç başlamıyor, panel bildirimi Android'e hiç gitmiyor. Değerler Firebase konsolundan girilmeli (kullanıcı yapar; gizli değil).
  2. iOS ilk açılış: `setTopic` APNs anahtarını yalnız 5 sn bekliyor, gelmezse abonelik hatası "izin yok" sayılıyor ve `enableAllOnFirstRun` TÜM konuları kalıcı olarak kapalı kaydediyordu → izin vermiş kullanıcı hiç bildirim almıyordu.
  3. FCM konu gönderimi kaç cihaza gittiğini söylemiyor; panel "gönderildi" deyip gerçekte kimseye ulaşmayabiliyordu.
- Çözüm:
  - supabase/migrations/0015_push_devices.sql: push_devices (token, platform, konular, sürüm, dil, enabled), push_receipts (push_id, md5(token), platform, received/opened), push_log'a sayı sütunları. Uygulama yalnız `register_push_device` ve `push_receipt` (anon) çağırır; panel `admin_push_overview/list/audience` (is_admin).
  - send-push: kayıtlı cihazlara tek tek (25 eşzamanlı, geçici hatada 1 tekrar), Android/iOS gönderildi/başarısız sayısı; UNREGISTERED/SENDER_ID_MISMATCH → cihaz devre dışı. Eski sürümler için konuya bir kez ("legacy", panelden kapatılabilir). Ortak anahtar `erdek_<konu>_<push_id>` (Android tag + apns-collapse-id) → iki yoldan gelse de tek bildirim. data.push_id, android.priority HIGH, aps content-available.
  - Uygulama: `setTopic` artık yalnız izin ister (abonelik hatası konuyu kapatmaz). `PushDeviceSync.sync` (FirebasePushService): APNs için ~20 sn bekler, cihazı kaydeder, sonra FCM konularından çıkar; kayıt olmazsa eski yöntem (konu aboneliği). Her açılışta ve konu değişince; onTokenRefresh'te tekrar. Ulaştı: onMessage, arka plan işleyici (`firebaseMessagingBackgroundHandler`, Android + iOS askıda), açılışta bildirim merkezindekiler; açıldı: onMessageOpenedApp/getInitialMessage. Info.plist UIBackgroundModes remote-notification.
  - Onarım (bir kez, Hive `push_repair_r52`): bildirim izni VERİLMİŞ ve dört konunun dördü de kapalıysa hepsi açılır (2. hatadan etkilenenler). Bilinçli olarak hepsini kapatan kullanıcı da bir kez etkilenir — kabul edildi.
  - Panel: siyah-beyaz tema (AdminColors eski adlar korunarak siyah), yeni "Genel Bakış" (kayıtlı cihaz, 7 gün aktif, 30 gün bildirim, reklam gösterimi; platform dağılımı, son 14 gün ulaştı/açıldı grafiği, konulara göre aboneler, sürüm dağılımı, son bildirimler). Bildirim Gönder: konu başına kayıtlı cihaz sayısı, gönderim sonrası Android/iOS sonuç penceresi, her bildirimde gönderildi/ulaştı/açıldı/hata. admin-ci.yml: PR'da admin analyze + build.
- Yapılacak (kullanıcı): 0015'i çalıştır, send-push'u güncelle, Android Firebase değerlerini gir, uygulamanın yeni sürümünü yayınla.

## r53 — Zorunlu güncelleme ekranı (08.12.2026)

- Kullanıcı: "yeni sürüm gelince güncelle diye zorunlu bir şey göstermemiz lazım".
- data/app_config.json (+ şema, validate_data.py kontrolü: min ≤ güncel) → content_docs 'app_config' (ContentJsonFetcher), panel → Panel › "Uygulama Güncelleme" (AppUpdateEditor).
  `ios|android.minVersion`: bundan eski sürüm KİLİTLENİR (ForceUpdateScreen, kapatılamaz, "Şimdi güncelle" → App Store / Google Play). `latestVersion`: bundan eskiye açılışta (4 sn sonra) oturum başına bir kez "Yeni sürüm yayında" (Sonra / Şimdi güncelle). title/message boşsa l10n metni.
- Uygulama: lib/features/update/app_update.dart; app.dart home: UpdateGate(child: LaunchGate()). Sürüm appVersionProvider ("1.2.0 (N)") → sayısal karşılaştırma; sürüm ya da kural okunamazsa ASLA kilitlenmez. Çevrimdışıyken önbellekteki kural geçerli.
- Eski sürümler (≤1.1) bu ekranı tanımaz; ilk etkisi 1.2.0'dan sonraki güncellemede.
- pubspec 1.1.0+1 → 1.2.0+1 (1.1.0 incelemeye gönderildiği için o sürüme yeni derleme eklenemez).

## r54 — Panelden harita katmanı ekleme (11.12.2026)

- Kullanıcı: "harita katmanlarına adminden ATM gibi kategori ekleyebilmemiz gerek".
- data/services.json → `categories: [{id, title, titleEn?, icon, color}]`; noktanın `type`'ı hazır tür (taksi, atm, otopark, wc, sarj, akaryakit) ya da bir kategori kimliği. Şema: type artık desen; validate_data.py: tanımsız tür ve hazır türle çakışan kimlik hata.
- Uygulama: `MapLayer` enum → sınıf (hazırlar `MapLayer.atm` vb. sabit, eklenenler `MapLayer.custom(kategori)`, eşitlik ada göre). `ServicePoint.type` ya da `.category`. Süzgeçte hazırlardan sonra, noktası varsa görünür. Simge anahtarları `CustomLayerIcons` (Phosphor + iOS SF Symbol), renk #RRGGBB. Yerel iğne: kind "custom" + color + symbol (iOS markerTint/glyph, Android daire rengi). İngilizce arayüzde titleEn.
- Panel › Harita Katmanları: "Katman ekle" (ad, İngilizce ad, 33 simge, 11 renk, önizleme), düzenle (kimlik sabit), sil (noktalarıyla). Nokta ekle penceresinde eklenen katmanlar da seçilebilir.
- Eski sürümler (< bu sürüm) tanımadıkları türdeki noktaları gösterMEZ (ServicePoint.fromJson null) — çökme yok.
