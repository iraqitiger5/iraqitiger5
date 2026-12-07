-- =====================================================================
-- تحديث v4: دخول الزبون برقم الهاتف + الرمز السري (بدل الاسم)
-- شغّله مرة واحدة: SQL Editor > New query > الصق > Run (آمن للتكرار)
-- الرمز السري يُحفظ في بطاقة الزبون (جدول customers) ولا يظهر إلا للأدمن.
-- =====================================================================
drop function if exists public.track_customer(text, text);
drop function if exists public.track_images(text, text);

create or replace function public.norm_code(p text) returns text
language sql immutable as $$
  select lower(btrim(translate(coalesce(p,''), '٠١٢٣٤٥٦٧٨٩', '0123456789')));
$$;

-- يتحقق من (الهاتف + الرمز) ويرجع آخر 10 أرقام من الهاتف، أو null عند الفشل (مع حد للمحاولات)
create or replace function public._login_key(p_phone text, p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare
  k text := public.digits(p_phone);
  cd text := public.norm_code(p_code);
  f int; g int;
begin
  if char_length(cd) < 4 or char_length(cd) > 40 or char_length(k) < 9 then return null; end if;
  select count(*) into f from public.track_fail where phone_key = k and at > now() - interval '10 minutes';
  select count(*) into g from public.track_fail where at > now() - interval '10 minutes';
  if f >= 10 or g >= 200 then raise exception 'too_many'; end if;
  if exists (select 1 from public.customers c
              where right(c.phone_key, 10) = right(k, 10)
                and char_length(public.norm_code(c.data ->> 'code')) >= 4
                and public.norm_code(c.data ->> 'code') = cd) then
    return right(k, 10);
  end if;
  insert into public.track_fail (phone_key) values (k);
  delete from public.track_fail where at < now() - interval '1 day';
  return null;
end $$;

create or replace function public.track_login(p_phone text, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare kk text; nm text; res jsonb;
begin
  kk := public._login_key(p_phone, p_code);
  if kk is null then return null; end if;
  select c.data ->> 'name' into nm from public.customers c where right(c.phone_key, 10) = kk limit 1;
  select coalesce(jsonb_agg(x order by x_id desc), '[]'::jsonb) into res from (
    select o.id as x_id, jsonb_build_object(
      'code', o.code, 'status', o.status, 'date', o.data ->> 'date',
      'ship_only', coalesce((o.data ->> 'shipOnly')::boolean, false),
      'ship', o.data -> 'ship', 'total', o.total, 'paid', o.paid, 'rest', o.total - o.paid,
      'items', (select coalesce(jsonb_agg(jsonb_build_object(
                  'name', coalesce(nullif(i ->> 'name', ''), 'منتج'),
                  'color', i ->> 'color', 'size', i ->> 'size',
                  'qty', i -> 'qty', 'price', i -> 'iqd', 'ship', i -> 'ship',
                  'cancelled', coalesce((i ->> 'cancelled')::boolean, false),
                  'received', coalesce((i ->> 'received')::boolean, false))), '[]'::jsonb)
                from jsonb_array_elements(coalesce(o.data -> 'items', '[]'::jsonb)) i)) as x
    from public.orders o
    where right(o.phone_key, 10) = kk
    order by o.id desc limit 50
  ) t;
  return jsonb_build_object('name', coalesce(nm, ''), 'orders', res);
end $$;

create or replace function public.track_login_images(p_phone text, p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare kk text; res jsonb;
begin
  kk := public._login_key(p_phone, p_code);
  if kk is null then return '{}'::jsonb; end if;
  select coalesce(jsonb_object_agg(code, imgs), '{}'::jsonb) into res from (
    select o.code,
           (select coalesce(jsonb_agg(case when v #>> '{}' ~ '^(data:image/|https://)' then v else '""'::jsonb end order by ord), '[]'::jsonb)
              from jsonb_array_elements(coalesce(o.images, '[]'::jsonb)) with ordinality as t(v, ord)) as imgs
    from public.orders o
    where right(o.phone_key, 10) = kk
    order by o.id desc limit 50
  ) t;
  return res;
end $$;

revoke all on function public._login_key(text, text) from public;
revoke all on function public.track_login(text, text) from public;
revoke all on function public.track_login_images(text, text) from public;
grant execute on function public.track_login(text, text) to anon, authenticated;
grant execute on function public.track_login_images(text, text) to anon, authenticated;
grant execute on function public.norm_code(text) to anon, authenticated;
