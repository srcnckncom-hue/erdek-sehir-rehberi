# Panelden bildirim gönderme — kurulum (bir kez)

Panel → **Bildirim Gönder** (ve Duyurular'daki ✈ düğmesi), seçilen **konuyu**
uygulamada açan herkese anlık bildirim gönderir. Konular: Önemli duyurular
(`duyurular`), Su ve elektrik kesintileri (`kesintiler`), Ulaşım (`ulasim`),
Etkinlikler (`etkinlikler`). Kullanıcı bunları Ayarlar › **Bildirim konuları**'ndan seçer.
Duyurular'daki ✈ düğmesi konuyu duyurunun türünden seçer (Kesinti → kesintiler,
Etkinlik/Pazar → etkinlikler, Genel → duyurular). Gönderimi
Supabase'teki `send-push` fonksiyonu yapar; Firebase anahtarı yalnızca
Supabase'in gizli ayarlarında (Secrets) durur.

> ⚠️ Firebase anahtar dosyasını (.json) ve içeriğini **hiçbir yere yapıştırmayın**
> (sohbet, e-posta, GitHub). Yalnızca 3. adımdaki Supabase alanına.

## 1. Kayıt tablosu
Supabase → **SQL Editor** → **New query** → `supabase/migrations/0006_push_log.sql`
dosyasının tamamını yapıştır → **Run**.

## 2. Firebase servis hesabı anahtarı
Firebase konsolu → proje **erdek-sehir-rehberi** → sol üst ⚙ → **Project settings**
→ **Service accounts** sekmesi → **Generate new private key** → **Generate key**.
Bilgisayara bir `.json` dosyası iner.

## 3. Anahtarı Supabase'e gizli ayar olarak ekle
Supabase → sol menü **Edge Functions** → **Secrets** →
- Name: `FIREBASE_SERVICE_ACCOUNT`
- Value: indirilen `.json` dosyasını Not Defteri ile aç → **Ctrl+A**, **Ctrl+C** → buraya **Ctrl+V**
→ **Save**. Sonra `.json` dosyasını güvenli bir yere taşı ya da sil.

## 4. Fonksiyonu yükle
Supabase → **Edge Functions** → **Deploy a new function** → **Via Editor**
- Function name: `send-push`
- Editördeki örnek kodu sil, `supabase/functions/send-push/index.ts` dosyasının
  tamamını yapıştır → **Deploy function**.
- "Verify JWT" (JWT doğrulama) **açık** kalmalı.

## 5. Dene
Panel → **Bildirim Gönder** → konu seç → başlık + metin → **Gönder** → onay.
Telefonda Ayarlar → **Bildirim konuları** → o konu açık olmalı.

## 6. Android/iOS istatistikleri (r52, bir kez)
Panel artık her bildirimin kaç Android ve kaç iOS cihaza **gönderildiğini**,
**ulaştığını** ve **açıldığını** gösterir (Bildirim Gönder ve Genel Bakış).
1. Supabase → **SQL Editor** → **New query** → `supabase/migrations/0015_push_devices.sql`
   dosyasının tamamını yapıştır → **Run**. (Tekrar çalıştırılabilir.)
2. **send-push** fonksiyonunu güncelle (aşağıdaki "Fonksiyon güncellendiğinde").
3. Uygulamanın bu değişikliği içeren yeni sürümünü mağazalara gönder. Cihazlar ancak yeni sürümle
   kendini kaydeder; o zamana kadar sayılar 0 görünür ve bildirimler eski yolla
   ("Eski uygulama sürümlerine de gönder" açıkken) herkese gider.

Nasıl çalışır:
- Yeni sürüm her açılışta bildirim anahtarını (FCM token), platformunu ve açık
  konuları `register_push_device` ile kaydeder, sonra FCM konularından çıkar.
- send-push önce kayıtlı cihazlara **tek tek** gönderir (Android/iOS sayıları
  kesin), sonra (isteğe bağlı) eski sürümler için konuya bir kez gönderir. Aynı
  bildirim iki yoldan gelirse telefonda tek görünür (aynı etiket/collapse-id).
- FCM "bu cihaz yok" (UNREGISTERED) derse cihaz listeden düşer.
- Uygulama bildirimi alınca "ulaştı", dokununca "açıldı" yazar (`push_receipt`).
  iOS'ta uygulama tamamen kapatılmışsa "ulaştı" ancak uygulama açılınca yazılır;
  bu yüzden iOS ulaştı sayısı gerçekte olandan biraz düşük görünebilir.

## Android'de bildirim gelmiyorsa
`lib/app/firebase_config.dart` içindeki `_androidAppId` ve `_androidApiKey` BOŞSA
Android'de Firebase hiç başlamaz ve panel bildirimleri Android'e **hiç gitmez**.
Firebase konsolu → Proje ayarları → Android uygulaması
(`com.erdek.sehirrehberi.erdekrehberi`) → `google-services.json` içindeki
`mobilesdk_app_id` ve `current_key` değerlerini oraya yazın (gizli değildir).

## Fonksiyon güncellendiğinde
`supabase/functions/send-push/index.ts` değiştiyse: Supabase → **Edge Functions** →
**send-push** → **Code** sekmesi → içeriği sil, dosyanın yenisini yapıştır →
**Deploy**. (Konu seçimi bu güncellemeyle geldi; yüklenmezse panel "Bilinmeyen konu"
demez ama her şeyi `duyurular`a gönderir.)

### Sorun çıkarsa
- "send-push fonksiyonu kurulmamış" → 4. adım.
- "FIREBASE_SERVICE_ACCOUNT tanımlı değil" → 3. adım (ad birebir aynı olmalı).
- "Firebase reddetti: ... API has not been used" → Firebase'de Cloud Messaging API (V1)
  kapalı: Project settings → Cloud Messaging → "Firebase Cloud Messaging API (V1)" → Enable.
- Günlük sınır: 24 saatte en fazla 10 bildirim (kullanıcılar bildirimleri kapatmasın diye).
- "Son gönderilenler"de bir bildirimin altında hata sayısı varsa satırın sonundaki
  açıklamada FCM hata kodu yazar (ör. `UNREGISTERED`: uygulama silinmiş — normal;
  `THIRD_PARTY_AUTH_ERROR`: iOS APNs anahtarı Firebase'de eksik/yanlış).
