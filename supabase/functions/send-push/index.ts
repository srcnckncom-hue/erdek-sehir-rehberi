// Erdek Şehir Rehberi — panelden "Bildirim gönder" (Supabase Edge Function).
//
// Yalnızca public.admins tablosundaki kullanıcılar çağırabilir. Bildirim,
// uygulamada seçilen konuyu (Ayarlar › Bildirim konuları) açan herkese gider.
// Konu adları uygulamadaki PushTopic ve paneldeki pushTopics ile AYNI. Firebase servis hesabı anahtarı FIREBASE_SERVICE_ACCOUNT
// adlı Supabase secret'ında durur; koda ya da depoya ASLA yazılmaz.
//
// Nasıl gönderir (0015_push_devices.sql ile):
//  1. Kayıtlı cihazlar (push_devices; uygulamanın yeni sürümü kendini kaydeder):
//     her cihaza AYRI gönderilir → Android/iOS için gönderildi/başarısız sayısı
//     kesinleşir; FCM "bu cihaz artık yok" derse cihaz listeden düşer.
//  2. Eski sürümler (kendini kaydetmemiş cihazlar): FCM konusuna (topic) bir kez
//     gönderilir. Bu yolun kaç cihaza gittiğini FCM söylemez. Yeni sürüm konu
//     aboneliğinden çıktığı için aynı bildirim iki kez gelmez.
//  Her bildirim data.push_id taşır; uygulama "ulaştı" ve "açıldı" kaydı yazar.
//
// Kurulum: docs/BILDIRIM_GONDER.md

const TOPICS = ["duyurular", "kesintiler", "ulasim", "etkinlikler"];
const DAILY_LIMIT = 10;
/** Aynı anda kaç cihaza istek atılır (FCM kotası için makul). */
const CONCURRENCY = 25;
/** Tek gönderimde en fazla bu kadar kayıtlı cihaz (fonksiyon süresi sınırı). */
const MAX_DEVICES = 20000;

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });
}

const env = (name: string): string => {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`${name} tanımlı değil`);
  return value;
};

// ─── Google OAuth (servis hesabı → erişim anahtarı) ─────────────────────────

function base64url(data: Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  const out = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i);
  return out.buffer;
}

interface ServiceAccount {
  client_email: string;
  private_key: string;
  project_id: string;
}

async function googleAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)),
  );
  const assertion = `${header}.${claims}.${base64url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  const data = await res.json();
  if (!res.ok || !data.access_token) {
    throw new Error(`Google erişim anahtarı alınamadı: ${data.error_description ?? data.error ?? res.status}`);
  }
  return data.access_token as string;
}

// ─── Supabase yardımcıları ───────────────────────────────────────────────

async function callerIsAdmin(authorization: string): Promise<boolean> {
  const res = await fetch(`${env("SUPABASE_URL")}/rest/v1/rpc/is_admin`, {
    method: "POST",
    headers: {
      apikey: env("SUPABASE_ANON_KEY"),
      Authorization: authorization,
      "Content-Type": "application/json",
    },
    body: "{}",
  });
  if (!res.ok) return false;
  return (await res.json()) === true;
}

async function callerEmail(authorization: string): Promise<{ id?: string; email?: string }> {
  const res = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY"), Authorization: authorization },
  });
  if (!res.ok) return {};
  const user = await res.json();
  return { id: user.id, email: user.email };
}

const serviceHeaders = () => ({
  apikey: env("SUPABASE_SERVICE_ROLE_KEY"),
  Authorization: `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`,
  "Content-Type": "application/json",
});

const rest = (path: string) => `${env("SUPABASE_URL")}/rest/v1/${path}`;

async function sentToday(): Promise<number> {
  const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
  const res = await fetch(
    rest(`push_log?select=id&ok=eq.true&sent_at=gte.${encodeURIComponent(since)}`),
    { headers: { ...serviceHeaders(), Prefer: "count=exact", Range: "0-0" } },
  );
  const range = res.headers.get("content-range") ?? "*/0";
  return Number(range.split("/")[1] ?? 0) || 0;
}

/** Kayıt satırı ekler, id'sini döndürür. */
async function insertLog(row: Record<string, unknown>): Promise<number> {
  const res = await fetch(rest("push_log"), {
    method: "POST",
    headers: { ...serviceHeaders(), Prefer: "return=representation" },
    body: JSON.stringify(row),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok || !Array.isArray(data) || !data[0]?.id) {
    throw new Error(`Kayıt yazılamadı: ${data?.message ?? res.status}`);
  }
  return Number(data[0].id);
}

async function updateLog(id: number, patch: Record<string, unknown>): Promise<void> {
  await fetch(rest(`push_log?id=eq.${id}`), {
    method: "PATCH",
    headers: serviceHeaders(),
    body: JSON.stringify(patch),
  });
}

interface Device {
  id: number;
  token: string;
  platform: "android" | "ios";
}

/**
 * Konuyu açık tutan kayıtlı cihazlar. Tablo yoksa (0015 çalıştırılmamış) null:
 * o zaman yalnızca eski yöntemle (konuya) gönderilir.
 */
async function audience(topic: string): Promise<Device[] | null> {
  const out: Device[] = [];
  const page = 1000;
  for (let from = 0; from < MAX_DEVICES; from += page) {
    const res = await fetch(
      rest(`push_devices?select=id,token,platform&enabled=is.true&topics=cs.%7B${topic}%7D&order=id`),
      { headers: { ...serviceHeaders(), Range: `${from}-${from + page - 1}` } },
    );
    if (res.status === 404 || (res.status >= 400 && from === 0)) return null;
    const rows = (await res.json().catch(() => [])) as Device[];
    out.push(...rows);
    if (rows.length < page) break;
  }
  return out;
}

/** FCM "kayıtlı değil" dediği cihazları listeden düşürür. */
async function disableDevices(items: { id: number; reason: string }[]): Promise<void> {
  // Aynı hataya sahip olanlar tek istekte.
  const byReason = new Map<string, number[]>();
  for (const it of items) byReason.set(it.reason, [...(byReason.get(it.reason) ?? []), it.id]);
  for (const [reason, ids] of byReason) {
    for (let i = 0; i < ids.length; i += 200) {
      await fetch(rest(`push_devices?id=in.(${ids.slice(i, i + 200).join(",")})`), {
        method: "PATCH",
        headers: serviceHeaders(),
        body: JSON.stringify({ enabled: false, last_error: reason }),
      });
    }
  }
}

// ─── FCM ─────────────────────────────────────────────────────────────────

interface Content {
  title: string;
  body: string;
  topic: string;
  /** push_log kimliği; kayıt yazılamadıysa 0. */
  pushId: number;
  /** Android etiketi / apns-collapse-id: aynı gönderimin iki yolu için ortak. */
  key: string;
}

/** Hedef: { token } (tek cihaz) ya da { topic } (eski sürümler). */
function fcmMessage(target: { token: string } | { topic: string }, c: Content) {
  // Aynı bildirim iki yoldan gelirse telefonda tek görünsün (etiket / collapse-id aynı).
  const key = c.key;
  return {
    message: {
      ...target,
      notification: { title: c.title, body: c.body },
      // Uygulama bildirimi Duyurular'da bu konunun kategorisinde gösterir
      // (lib/features/push/push_inbox.dart) ve push_id ile "ulaştı/açıldı" yazar.
      // data değerleri metin olmalı.
      data: { source: "panel", topic: c.topic, ...(c.pushId > 0 ? { push_id: String(c.pushId) } : {}) },
      // Android: hemen göster (pil tasarrufunda gecikmesin); etiketten konu ve push_id okunur.
      android: { priority: "HIGH", notification: { tag: key } },
      apns: {
        headers: { "apns-priority": "10", "apns-push-type": "alert", "apns-collapse-id": key },
        // content-available: uygulama arka plandaysa iOS kısa süre uyandırır → "ulaştı" yazılır.
        // badge: kapalıyken simgede rozet; uygulama açılınca gerçek okunmamış sayısına düzeltilir.
        payload: { aps: { sound: "default", badge: 1, "content-available": 1 } },
      },
    },
  };
}

interface SendResult {
  ok: boolean;
  status: number;
  code?: string;
  message?: string;
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function fcmSend(accessToken: string, projectId: string, payload: unknown): Promise<SendResult> {
  for (let attempt = 0; attempt < 2; attempt++) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify(payload),
    });
    if (res.ok) {
      await res.body?.cancel();
      return { ok: true, status: res.status };
    }
    const j = await res.json().catch(() => ({}));
    const details = (j?.error?.details ?? []) as { "@type"?: string; errorCode?: string }[];
    const code = details.find((d) => d.errorCode)?.errorCode ?? j?.error?.status;
    // Geçici hatalar: bir kez daha dene.
    if ((res.status === 429 || res.status >= 500) && attempt === 0) {
      await sleep(800);
      continue;
    }
    return { ok: false, status: res.status, code, message: j?.error?.message };
  }
  return { ok: false, status: 0, code: "UNKNOWN" };
}

/** Bu hata cihazın artık bildirim alamayacağı anlamına mı geliyor? */
function isDeadToken(r: SendResult): boolean {
  if (r.code === "UNREGISTERED" || r.code === "SENDER_ID_MISMATCH") return true;
  return r.code === "INVALID_ARGUMENT" && /registration token/i.test(r.message ?? "");
}

async function pool<T>(items: T[], size: number, fn: (item: T) => Promise<void>): Promise<void> {
  let next = 0;
  const workers = Array.from({ length: Math.min(size, items.length) }, async () => {
    while (next < items.length) {
      const item = items[next++];
      await fn(item);
    }
  });
  await Promise.all(workers);
}

// ─── İstek ───────────────────────────────────────────────────────────────

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "Yalnızca POST" });

  try {
    const authorization = req.headers.get("Authorization") ?? "";
    if (!authorization.startsWith("Bearer ") || !(await callerIsAdmin(authorization))) {
      return json(403, { error: "Bu işlem için yönetici girişi gerekli." });
    }

    const input = await req.json().catch(() => ({}));
    const title = String(input.title ?? "").trim();
    const body = String(input.body ?? "").trim();
    if (title.length < 1 || title.length > 80) return json(400, { error: "Başlık 1–80 karakter olmalı." });
    if (body.length < 1 || body.length > 240) return json(400, { error: "Metin 1–240 karakter olmalı." });
    const topic = String(input.topic ?? "duyurular");
    if (!TOPICS.includes(topic)) return json(400, { error: `Bilinmeyen konu: ${topic}` });

    if ((await sentToday()) >= DAILY_LIMIT) {
      return json(429, { error: `Son 24 saatte en fazla ${DAILY_LIMIT} bildirim gönderilebilir.` });
    }

    const started = Date.now();
    const sa = JSON.parse(env("FIREBASE_SERVICE_ACCOUNT")) as ServiceAccount;
    const accessToken = await googleAccessToken(sa);
    const who = await callerEmail(authorization);

    const devices = await audience(topic);
    const registryReady = devices !== null;
    // Eski sürümler için konuya da gönder (panelden kapatılabilir; tablo yoksa hep açık).
    const legacy = !registryReady || input.legacy !== false;
    const list = devices ?? [];
    const target = {
      android: list.filter((d) => d.platform === "android").length,
      ios: list.filter((d) => d.platform === "ios").length,
    };

    // Kayıt yazılamazsa (ör. tabloya yetki yok) bildirim yine de gönderilir;
    // yalnızca panel sayıları ve "ulaştı/açıldı" takibi o gönderim için olmaz.
    let logError = "";
    const pushId = await insertLog(
      registryReady
        ? {
          title, body, topic, sent_by: who.id ?? null, sent_by_email: who.email ?? null,
          ok: false, result: "gönderiliyor", target_android: target.android, target_ios: target.ios,
          legacy_topic: legacy,
        }
        : { title, body, topic, sent_by: who.id ?? null, sent_by_email: who.email ?? null, ok: false, result: "gönderiliyor" },
    ).catch((e) => {
      logError = e instanceof Error ? e.message : String(e);
      return 0;
    });
    const content: Content = { title, body, topic, pushId, key: `erdek_${topic}_${pushId > 0 ? pushId : Date.now()}` };

    // 1) Kayıtlı cihazlar — tek tek
    const sent = { android: 0, ios: 0 };
    const failed = { android: 0, ios: 0 };
    const errorCounts = new Map<string, number>();
    const dead: { id: number; reason: string }[] = [];
    await pool(list, CONCURRENCY, async (d) => {
      const r = await fcmSend(accessToken, sa.project_id, fcmMessage({ token: d.token }, content));
      if (r.ok) {
        sent[d.platform]++;
        return;
      }
      failed[d.platform]++;
      const code = r.code ?? String(r.status);
      errorCounts.set(code, (errorCounts.get(code) ?? 0) + 1);
      if (isDeadToken(r)) dead.push({ id: d.id, reason: code });
    });
    if (dead.length) await disableDevices(dead);

    // 2) Eski sürümler — konuya bir kez
    let legacyOk: boolean | null = null;
    let legacyError = "";
    if (legacy) {
      const r = await fcmSend(accessToken, sa.project_id, fcmMessage({ topic }, content));
      legacyOk = r.ok;
      if (!r.ok) legacyError = r.message ?? r.code ?? String(r.status);
    }

    const sentTotal = sent.android + sent.ios;
    const ok = sentTotal > 0 || legacyOk === true;
    const errors = [...errorCounts.entries()].sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}: ${v}`).join(", ");
    const summary = [
      registryReady ? `kayıtlı cihaz: ${sentTotal}/${list.length}` : "cihaz kaydı tablosu yok (0015 çalıştırılmalı)",
      legacy ? `eski sürümler (konu): ${legacyOk ? "gönderildi" : `HATA ${legacyError}`}` : null,
      errors ? `hatalar: ${errors}` : null,
      dead.length ? `listeden düşen cihaz: ${dead.length}` : null,
    ].filter(Boolean).join(" · ");

    if (pushId > 0) await updateLog(
      pushId,
      registryReady
        ? {
          ok, result: summary.slice(0, 500),
          sent_android: sent.android, sent_ios: sent.ios,
          failed_android: failed.android, failed_ios: failed.ios,
          removed_devices: dead.length, legacy_ok: legacyOk, duration_ms: Date.now() - started,
        }
        : { ok, result: summary.slice(0, 500) },
    );

    if (!ok) {
      const reason = list.length === 0 && !legacy
        ? "Bu konuyu açık tutan kayıtlı cihaz yok."
        : `Firebase reddetti: ${legacyError || errors || "bilinmeyen hata"}`;
      return json(502, { error: reason, id: pushId });
    }
    return json(200, {
      ok: true,
      id: pushId || null,
      warning: logError ? `Gönderildi ama kayıt yazılamadı: ${logError}` : undefined,
      target,
      sent,
      failed,
      removed: dead.length,
      legacy: legacyOk,
    });
  } catch (e) {
    return json(500, { error: e instanceof Error ? e.message : String(e) });
  }
});
