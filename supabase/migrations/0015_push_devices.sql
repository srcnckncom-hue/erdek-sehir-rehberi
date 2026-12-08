-- Erdek Şehir Rehberi — bildirim cihaz kaydı ve ulaşma istatistikleri
-- SQL Editor → New query → tamamını yapıştır → Run. Tekrar çalıştırılabilir.
-- Önce 0006_push_log.sql çalışmış olmalı.
--
-- Neden: FCM "konu" (topic) gönderimi kaç cihaza gittiğini söylemez. Bu dosya
-- ile uygulamanın yeni sürümü kendi bildirim anahtarını (FCM token), platformunu
-- (android/ios) ve açtığı konuları kaydeder. send-push her cihaza ayrı gönderir;
-- böylece Android/iOS için "gönderildi / başarısız" sayıları kesinleşir.
-- Uygulama, bildirim telefona gelince "ulaştı", dokunulunca "açıldı" kaydı yazar.
--
-- Gizlilik: kişiyle ilişkilendirilen hiçbir bilgi yok. Kayıt = bildirim anahtarı
-- + platform + konular + uygulama sürümü + dil. Uygulama bu tablolara doğrudan
-- erişemez; yalnızca aşağıdaki iki fonksiyonu çağırır.

-- ─── Cihazlar ──────────────────────────────────────────────────────────────
create table if not exists public.push_devices (
  id bigint generated always as identity primary key,
  token text not null unique check (char_length(token) between 20 and 4096),
  platform text not null check (platform in ('android', 'ios')),
  topics text[] not null default '{}',
  app_version text check (app_version is null or char_length(app_version) <= 40),
  locale text check (locale is null or char_length(locale) <= 10),
  enabled boolean not null default true,    -- FCM "kayıtlı değil" deyince false
  last_error text,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create index if not exists push_devices_topics_idx on public.push_devices using gin (topics);
create index if not exists push_devices_last_seen_idx on public.push_devices (last_seen_at);

-- ─── Ulaştı / açıldı kayıtları ─────────────────────────────────────────────
create table if not exists public.push_receipts (
  push_id bigint not null references public.push_log (id) on delete cascade,
  device_key text not null,                 -- md5(token): aynı cihaz iki kez sayılmaz
  platform text not null check (platform in ('android', 'ios')),
  kind text not null check (kind in ('received', 'opened')),
  at timestamptz not null default now(),
  primary key (push_id, device_key, kind)
);
create index if not exists push_receipts_push_idx on public.push_receipts (push_id);

-- ─── Gönderim sayıları (send-push doldurur) ────────────────────────────────
alter table public.push_log add column if not exists target_android int not null default 0;
alter table public.push_log add column if not exists target_ios int not null default 0;
alter table public.push_log add column if not exists sent_android int not null default 0;
alter table public.push_log add column if not exists sent_ios int not null default 0;
alter table public.push_log add column if not exists failed_android int not null default 0;
alter table public.push_log add column if not exists failed_ios int not null default 0;
alter table public.push_log add column if not exists removed_devices int not null default 0;
alter table public.push_log add column if not exists legacy_topic boolean not null default false;
alter table public.push_log add column if not exists legacy_ok boolean;
alter table public.push_log add column if not exists duration_ms int;

-- ─── Yetkiler ──────────────────────────────────────────────────────────────
alter table public.push_devices enable row level security;
alter table public.push_receipts enable row level security;
revoke all on public.push_devices, public.push_receipts from anon, authenticated;
-- Panel bu tablolara doğrudan değil, aşağıdaki admin_push_* fonksiyonlarıyla bakar.
-- send-push (service_role) yazar. Yeni Supabase projelerinde SQL ile açılan
-- tablolara service_role'a otomatik izin verilmiyor ("permission denied for table").
grant select, insert, update, delete on public.push_log, public.push_devices, public.push_receipts to service_role;
grant usage, select on all sequences in schema public to service_role;

-- ─── Uygulamanın çağırdığı fonksiyonlar (anon) ─────────────────────────────

-- Cihazı kaydeder / günceller. Her açılışta ve konu değişince çağrılır.
create or replace function public.register_push_device(
  p_token text,
  p_platform text,
  p_topics text[],
  p_app_version text default null,
  p_locale text default null
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_topics text[];
begin
  if p_token is null or char_length(p_token) not between 20 and 4096 then
    raise exception 'geçersiz anahtar';
  end if;
  if p_platform not in ('android', 'ios') then
    raise exception 'geçersiz platform: %', p_platform;
  end if;
  -- Yalnızca bilinen konular (send-push ve uygulamadaki PushTopic ile AYNI).
  select coalesce(array_agg(distinct t order by t), '{}')
    into v_topics
    from unnest(coalesce(p_topics, '{}')) t
   where t in ('duyurular', 'kesintiler', 'ulasim', 'etkinlikler');

  insert into public.push_devices as d (token, platform, topics, app_version, locale, enabled, last_error, last_seen_at)
  values (p_token, p_platform, v_topics, left(p_app_version, 40), left(p_locale, 10), true, null, now())
  on conflict (token) do update
    set platform = excluded.platform,
        topics = excluded.topics,
        app_version = coalesce(excluded.app_version, d.app_version),
        locale = coalesce(excluded.locale, d.locale),
        enabled = true,
        last_error = null,
        last_seen_at = now();
end $$;

-- Bildirim telefona geldi (received) ya da dokunuldu (opened).
create or replace function public.push_receipt(
  p_push_id bigint,
  p_token text,
  p_platform text,
  p_kind text
) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_platform text;
begin
  if p_kind not in ('received', 'opened') or p_token is null or char_length(p_token) < 20 then
    return;
  end if;
  -- Yalnızca son 30 günde gönderilmiş bildirimler sayılır.
  if not exists (select 1 from public.push_log where id = p_push_id and sent_at > now() - interval '30 days') then
    return;
  end if;
  select platform into v_platform from public.push_devices where token = p_token;
  v_platform := coalesce(v_platform, case when p_platform in ('android', 'ios') then p_platform end);
  if v_platform is null then
    return;
  end if;
  insert into public.push_receipts (push_id, device_key, platform, kind)
  values (p_push_id, md5(p_token), v_platform, p_kind)
  on conflict do nothing;
  -- Açıldıysa ulaşmış da sayılır (ulaştı kaydı kaçmış olabilir).
  if p_kind = 'opened' then
    insert into public.push_receipts (push_id, device_key, platform, kind)
    values (p_push_id, md5(p_token), v_platform, 'received')
    on conflict do nothing;
  end if;
end $$;

revoke all on function public.register_push_device(text, text, text[], text, text) from public;
revoke all on function public.push_receipt(bigint, text, text, text) from public;
grant execute on function public.register_push_device(text, text, text[], text, text) to anon, authenticated;
grant execute on function public.push_receipt(bigint, text, text, text) to anon, authenticated;

-- ─── Panel fonksiyonları (yalnızca admin) ──────────────────────────────────

create or replace function public.admin_push_require() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'Bu işlem için yönetici yetkisi gerekir.' using errcode = '42501';
  end if;
end $$;

-- Bir konuyu açık tutan kayıtlı cihaz sayısı (gönder ekranındaki tahmin).
create or replace function public.admin_push_audience(p_topic text) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_push_require();
  return (
    select jsonb_build_object(
      'android', count(*) filter (where platform = 'android'),
      'ios', count(*) filter (where platform = 'ios'))
    from public.push_devices
    where enabled and p_topic = any (topics)
  );
end $$;

-- Son bildirimler + Android/iOS sayıları.
create or replace function public.admin_push_list(p_limit int default 30) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_push_require();
  return coalesce((
    select jsonb_agg(
             to_jsonb(l) || (
               select jsonb_build_object(
                 'received_android', count(*) filter (where r.kind = 'received' and r.platform = 'android'),
                 'received_ios', count(*) filter (where r.kind = 'received' and r.platform = 'ios'),
                 'opened_android', count(*) filter (where r.kind = 'opened' and r.platform = 'android'),
                 'opened_ios', count(*) filter (where r.kind = 'opened' and r.platform = 'ios'))
               from public.push_receipts r
               where r.push_id = l.id)
             order by l.sent_at desc)
    from (select * from public.push_log order by sent_at desc limit greatest(1, least(p_limit, 200))) l
  ), '[]'::jsonb);
end $$;

-- Panel ana sayfası (Genel Bakış) için özet.
create or replace function public.admin_push_overview() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_tr_today date := (now() at time zone 'Europe/Istanbul')::date;
begin
  perform public.admin_push_require();
  return jsonb_build_object(
    'devices', (
      select jsonb_build_object(
        'android', count(*) filter (where platform = 'android'),
        'ios', count(*) filter (where platform = 'ios'),
        'active7_android', count(*) filter (where platform = 'android' and last_seen_at > now() - interval '7 days'),
        'active7_ios', count(*) filter (where platform = 'ios' and last_seen_at > now() - interval '7 days'),
        'new7', count(*) filter (where created_at > now() - interval '7 days'))
      from public.push_devices where enabled),
    'disabled', (select count(*) from public.push_devices where not enabled),
    'topics', coalesce((
      select jsonb_object_agg(t.topic, jsonb_build_object(
               'android', (select count(*) from public.push_devices d where d.enabled and d.platform = 'android' and t.topic = any (d.topics)),
               'ios', (select count(*) from public.push_devices d where d.enabled and d.platform = 'ios' and t.topic = any (d.topics))))
      from unnest(array['duyurular', 'kesintiler', 'ulasim', 'etkinlikler']) as t(topic)), '{}'::jsonb),
    'versions', coalesce((
      select jsonb_agg(jsonb_build_object('version', v, 'count', c) order by c desc)
      from (select coalesce(app_version, '?') v, count(*) c from public.push_devices where enabled group by 1 order by 2 desc limit 6) x), '[]'::jsonb),
    'pushes', (
      select jsonb_build_object(
        'last24h', count(*) filter (where ok and sent_at > now() - interval '24 hours'),
        'last30d', count(*) filter (where ok and sent_at > now() - interval '30 days'),
        'failed30d', count(*) filter (where not ok and sent_at > now() - interval '30 days'))
      from public.push_log),
    -- Son 14 gün: gönderilen bildirim, ulaşan ve açılan cihaz sayısı (TR günü)
    'daily', (
      select jsonb_agg(jsonb_build_object(
               'day', d,
               'pushes', (select count(*) from public.push_log l
                            where l.ok and (l.sent_at at time zone 'Europe/Istanbul')::date = d),
               'sent', (select coalesce(sum(l.sent_android + l.sent_ios), 0) from public.push_log l
                          where (l.sent_at at time zone 'Europe/Istanbul')::date = d),
               'received', (select count(*) from public.push_receipts r
                              where r.kind = 'received' and (r.at at time zone 'Europe/Istanbul')::date = d),
               'opened', (select count(*) from public.push_receipts r
                            where r.kind = 'opened' and (r.at at time zone 'Europe/Istanbul')::date = d),
               'new_devices', (select count(*) from public.push_devices x
                                 where (x.created_at at time zone 'Europe/Istanbul')::date = d))
             order by d)
      from (select v_tr_today - i as d from generate_series(0, 13) as g(i)) days)
  );
end $$;

revoke all on function public.admin_push_audience(text) from public, anon;
revoke all on function public.admin_push_list(int) from public, anon;
revoke all on function public.admin_push_overview() from public, anon;
grant execute on function public.admin_push_audience(text) to authenticated;
grant execute on function public.admin_push_list(int) to authenticated;
grant execute on function public.admin_push_overview() to authenticated;

-- Eski kayıtları temizlemek isterseniz (isteğe bağlı, elle):
--   delete from public.push_devices where not enabled and last_seen_at < now() - interval '90 days';
