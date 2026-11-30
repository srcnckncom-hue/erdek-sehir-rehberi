-- Erdek Şehir Rehberi — App Store öncesi içerik temizliği (30.11.2026)
-- Supabase → SQL Editor → New query → tamamını yapıştır → Run.
-- Ne yapar:
--   1) Telefonlar: "ÖRNEK VERİ" notlu ya da +900000000000 numaralı kayıtları siler,
--      boş kalan kategorileri kaldırır.
--   2) Tüm belgelerde "ÖRNEK VERİ" geçen kaynak notlarını temizler.
--   3) Feribot notlarından "Tarife geçerlilik tarihleri teyit edilecek." cümlesini siler.
--   4) Saati olmayan iki şehir içi hatta TAHMİNİ saat girer (docs/APPSTORE.md'de liste var;
--      yayından sonra panelden düzeltilecek). Bu hatlarda "Saatler tahminidir" notu görünür.
--   5) Sonunda hâlâ "ÖRNEK" geçen belge kaldıysa listeler (boş sonuç = temiz).
-- Önce yedek alır: content_docs_yedek_20261130 tablosu.

create table if not exists public.content_docs_yedek_20261130 as
  select * from public.content_docs;
alter table public.content_docs_yedek_20261130 enable row level security;

-- 1) Telefonlar
update public.content_docs d
set doc = jsonb_set(d.doc, '{data,categories}', coalesce((
  select jsonb_agg(cat order by ord)
  from (
    select ord, jsonb_set(c, '{contacts}', coalesce((
      select jsonb_agg(x order by xo)
      from jsonb_array_elements(c -> 'contacts') with ordinality as t(x, xo)
      where coalesce(x ->> 'note', '') not ilike '%ÖRNEK%'
        and coalesce(x ->> 'phone', '') <> '+900000000000'
    ), '[]'::jsonb)) as cat
    from jsonb_array_elements(d.doc -> 'data' -> 'categories') with ordinality as k(c, ord)
  ) s
  where jsonb_array_length(cat -> 'contacts') > 0
), '[]'::jsonb))
where d.id = 'contacts';

-- 2) Kaynak notları
update public.content_docs
set doc = doc - 'source'
where id <> 'transport' and coalesce(doc ->> 'source', '') ilike '%ÖRNEK%';

update public.content_docs
set doc = jsonb_set(doc, '{source}', to_jsonb(
  'Feribot: Gestaş Güney Marmara tarifesi. Erdek–Bandırma otobüsü ve şehir içi hatlar: Balıkesir Büyükşehir Belediyesi tarifeleri (iki şehir içi dönüş hattında saatler tahminidir).'::text))
where id = 'transport';

-- 3) + 4) Ulaşım
update public.content_docs d
set doc = jsonb_set(d.doc, '{data,routes}', (
  select jsonb_agg(
    case
      -- feribot notu
      when r ->> 'mode' = 'ferry' and r ? 'note' then
        jsonb_set(r, '{note}', to_jsonb(trim(replace(r ->> 'note', 'Tarife geçerlilik tarihleri teyit edilecek.', ''))))
      -- Havuzlu Meydan → Kurbağalıdere: Kurbağalıdere kalkışlarının 20 dk sonrası
      when r ->> 'id' = 'sehirici-havuzlu-kurbagalidere' then
        jsonb_set(jsonb_set(r, '{note}', to_jsonb('Saatler tahminidir; durakta teyit ediniz.'::text)),
          '{timetables,0,departures}', '[
            {"time":"08:50"},{"time":"09:50"},{"time":"10:50"},{"time":"11:50"},
            {"time":"12:30","days":[1,2,3,4,5]},{"time":"12:50","days":[6,7]},
            {"time":"13:00","days":[1,2,3,4,5]},{"time":"13:25","days":[1,2,3,4,5]},
            {"time":"13:50"},{"time":"14:50"},
            {"time":"15:50","days":[6,7]},{"time":"16:05","days":[1,2,3,4,5]},
            {"time":"16:50"},{"time":"17:50"},{"time":"18:50"},{"time":"19:50"},{"time":"20:50"},{"time":"21:50"}
          ]'::jsonb)
      -- Kızarandere → Havuzlu Meydan: Havuzlu kalkışlarının 25 dk sonrası
      when r ->> 'id' = 'sehirici-kizarandere-havuzlu' then
        jsonb_set(jsonb_set(r, '{note}', to_jsonb('Saatler tahminidir; durakta teyit ediniz.'::text)),
          '{timetables,0,departures}', '[
            {"time":"08:25"},{"time":"08:55","days":[1,2,3,4,5]},{"time":"09:25"},{"time":"10:25"},
            {"time":"11:25"},{"time":"11:55"},{"time":"12:25"},{"time":"12:55"},{"time":"13:25"},
            {"time":"13:55"},{"time":"14:25"},{"time":"14:55"},{"time":"15:25"},{"time":"15:55"},
            {"time":"16:25"},{"time":"16:55"},{"time":"17:25"},{"time":"17:55"},{"time":"18:25"},
            {"time":"18:55"},{"time":"19:25"},{"time":"20:25"},{"time":"21:25"},{"time":"22:25"}
          ]'::jsonb)
      else r
    end order by ord)
  from jsonb_array_elements(d.doc -> 'data' -> 'routes') with ordinality as t(r, ord)
))
where d.id = 'transport';

-- Güncelleme zamanı (uygulama yeni kopyayı alsın)
update public.content_docs
set doc = jsonb_set(doc, '{updatedAt}', to_jsonb(to_char(now() at time zone 'Europe/Istanbul', 'YYYY-MM-DD"T"HH24:MI:SS"+03:00"')))
where id in ('contacts', 'transport', 'places', 'announcements', 'history');

-- 5) Kontrol: boş sonuç = temiz
select id, 'hâlâ ÖRNEK geçiyor' as durum
from public.content_docs
where doc::text ilike '%ÖRNEK%' or doc::text like '%+900000000000%' or (doc ->> 'isSample')::boolean;
