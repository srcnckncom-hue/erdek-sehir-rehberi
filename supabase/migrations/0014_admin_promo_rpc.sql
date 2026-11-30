-- Erdek Şehir Rehberi — panel reklam işlemleri fonksiyon (RPC) üzerinden.
--
-- Neden: tarayıcıdaki reklam engelleyiciler (uBlock, AdBlock, Brave…) adresinde
-- "/ads?" geçen istekleri engelliyor (konsolda ERR_BLOCKED_BY_CLIENT). Panel bu
-- yüzden reklamı kaydedemiyordu. Bu fonksiyonların adresi
-- /rest/v1/rpc/admin_promo_… olduğu için engellenmez.
--
-- Supabase panelinde: SQL Editor → New query → bu dosyanın tamamını yapıştır → Run.
-- Tekrar çalıştırılabilir. Tablolar ve yetkiler (0001_ads.sql) değişmez.

create or replace function public.admin_promo_require() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.is_admin() then
    raise exception 'Bu işlem için yönetici yetkisi gerekir.' using errcode = '42501';
  end if;
end $$;

-- Reklam alanları
create or replace function public.admin_promo_slots() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_promo_require();
  return coalesce(
    (select jsonb_agg(to_jsonb(s) order by s.id) from public.ad_slots s),
    '[]'::jsonb);
end $$;

-- Reklamlar (yerleşimleriyle; eski REST yanıtıyla aynı biçim)
create or replace function public.admin_promo_list() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_promo_require();
  return coalesce((
    select jsonb_agg(
      to_jsonb(a) || jsonb_build_object('ad_placements', coalesce(
        (select jsonb_agg(jsonb_build_object('slot_id', p.slot_id) order by p.slot_id)
           from public.ad_placements p where p.ad_id = a.id),
        '[]'::jsonb))
      order by a.created_at desc)
    from public.ads a), '[]'::jsonb);
end $$;

-- Günlük sayaçlar (p_from gününden bu yana; p_ad_id verilirse yalnız o reklam)
create or replace function public.admin_promo_stats(p_from date, p_ad_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.admin_promo_require();
  return coalesce((
    select jsonb_agg(to_jsonb(d) order by d.day desc)
    from public.ad_stats_daily d
    where d.day >= p_from and (p_ad_id is null or d.ad_id = p_ad_id)), '[]'::jsonb);
end $$;

-- Ekle / güncelle + yerleşimleri yaz. Reklam id'sini döndürür.
create or replace function public.admin_promo_save(p_id uuid, p_fields jsonb, p_slots text[]) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  perform public.admin_promo_require();
  if p_id is null then
    insert into public.ads (title, advertiser, image_path, link_url, starts_at, ends_at, is_active, priority)
    values (
      p_fields->>'title',
      nullif(p_fields->>'advertiser', ''),
      p_fields->>'image_path',
      nullif(p_fields->>'link_url', ''),
      coalesce((p_fields->>'starts_at')::timestamptz, now()),
      (p_fields->>'ends_at')::timestamptz,
      coalesce((p_fields->>'is_active')::boolean, true),
      coalesce((p_fields->>'priority')::int, 0))
    returning id into v_id;
  else
    update public.ads set
      title = p_fields->>'title',
      advertiser = nullif(p_fields->>'advertiser', ''),
      image_path = p_fields->>'image_path',
      link_url = nullif(p_fields->>'link_url', ''),
      starts_at = coalesce((p_fields->>'starts_at')::timestamptz, starts_at),
      ends_at = (p_fields->>'ends_at')::timestamptz,
      is_active = coalesce((p_fields->>'is_active')::boolean, is_active),
      priority = coalesce((p_fields->>'priority')::int, priority)
    where id = p_id
    returning id into v_id;
    if v_id is null then
      raise exception 'Reklam bulunamadı.' using errcode = 'P0002';
    end if;
  end if;

  delete from public.ad_placements where ad_id = v_id;
  insert into public.ad_placements (ad_id, slot_id)
    select v_id, s from unnest(coalesce(p_slots, '{}'::text[])) as s
    on conflict do nothing;
  return v_id;
end $$;

-- Sil (görseli panel ayrıca siler). Silinen görsel yolunu döndürür.
create or replace function public.admin_promo_delete(p_id uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_path text;
begin
  perform public.admin_promo_require();
  delete from public.ads where id = p_id returning image_path into v_path;
  return v_path;
end $$;

revoke all on function public.admin_promo_require() from public;
revoke all on function public.admin_promo_slots() from public;
revoke all on function public.admin_promo_list() from public;
revoke all on function public.admin_promo_stats(date, uuid) from public;
revoke all on function public.admin_promo_save(uuid, jsonb, text[]) from public;
revoke all on function public.admin_promo_delete(uuid) from public;
grant execute on function public.admin_promo_require() to authenticated;
grant execute on function public.admin_promo_slots() to authenticated;
grant execute on function public.admin_promo_list() to authenticated;
grant execute on function public.admin_promo_stats(date, uuid) to authenticated;
grant execute on function public.admin_promo_save(uuid, jsonb, text[]) to authenticated;
grant execute on function public.admin_promo_delete(uuid) to authenticated;
