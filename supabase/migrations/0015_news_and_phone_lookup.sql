-- عدّاد — الأخبار على الخادم، وبحث الورشة برقم هاتف الزبون (بعد 0014).
-- آمن لإعادة التشغيل.

-- ============================================================
-- 1) الأخبار: يكتبها المدير، ويقرأ كل مستخدم المنشور منها.
-- كانت الأخبار محفوظة على الجهاز فقط، فما يضيفه المدير لا يصل لأحد.
-- ============================================================
create table if not exists public.platform_news (
  id           uuid primary key default gen_random_uuid(),
  title        text not null check (char_length(title) between 1 and 140),
  summary      text not null default '' check (char_length(summary) <= 300),
  body         text not null default '' check (char_length(body) <= 5000),
  category     text not null default 'platformUpdate'
               check (category in ('platformUpdate', 'maintenanceTip', 'workshopOffer', 'alert')),
  is_published boolean not null default true,
  is_pinned    boolean not null default false,
  published_at timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  created_by   uuid references public.profiles (id) on delete set null
);
create index if not exists platform_news_published_idx
  on public.platform_news (is_published, published_at desc);

alter table public.platform_news enable row level security;
drop policy if exists news_read_published on public.platform_news;
create policy news_read_published on public.platform_news for select
  using (is_published and published_at <= now() or public.is_admin());
drop policy if exists news_admin_write on public.platform_news;
create policy news_admin_write on public.platform_news for all
  using (public.is_admin()) with check (public.is_admin());

revoke all on public.platform_news from anon, authenticated;
grant select, insert, update, delete on public.platform_news to authenticated;
grant all on public.platform_news to service_role;

-- ============================================================
-- 2) بحث الورشة برقم هاتف الزبون
-- تطابق كامل بعد توحيد الصيغة، للورش المفعّلة فقط، ويرجع ما يرجعه
-- رمز QR: اسم السيارة ولوحتها وإعدادات الزيت، بلا شاصي ولا اسم حساب.
-- ============================================================
-- 0912345678 و +218 91 234 5678 و 00218912345678 كلها 218912345678.
create or replace function public.normalize_phone(p text)
returns text
language sql immutable
as $$
  with d as (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as v),
       e as (select case when v like '00%' then substr(v, 3) else v end as v from d)
  select case
    when v like '218%' then v
    when v like '0%' and length(v) = 10 then '218' || substr(v, 2)
    when length(v) = 9 then '218' || v
    else v
  end
  from e;
$$;

create or replace function public.find_customer_cars_by_phone(p_phone text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_ws    uuid := public.my_active_workshop_id();
  v_phone text := public.normalize_phone(p_phone);
  v_cars  jsonb;
begin
  if v_ws is null then
    if public.my_workshop_id() is not null then
      raise exception 'workshop_not_active' using errcode = '42501';
    end if;
    raise exception 'workshop_only' using errcode = '42501';
  end if;
  -- رقم كامل فقط: لا بحث بجزء من الرقم.
  if v_phone !~ '^[0-9]{11,15}$' then
    raise exception 'invalid_phone' using errcode = '22023';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
      'vehicle_id', v.id,
      'make', v.make,
      'model', v.model,
      'year', v.manufacture_year,
      'nickname', v.nickname,
      'plate', v.plate_number,
      'oil_brand', v.oil_brand,
      'oil_viscosity', v.oil_viscosity,
      'interval_km', v.interval_km,
      'interval_months', v.interval_months,
      'linked_here', exists (select 1 from public.workshop_links l
                             where l.vehicle_id = v.id and l.workshop_id = v_ws
                               and l.status = 'active'))
      order by v.created_at), '[]'::jsonb)
  into v_cars
  from public.vehicles v
  join public.profiles p on p.id = v.owner_id
  where p.role = 'customer'
    and p.phone <> ''
    and public.normalize_phone(p.phone) = v_phone
    and v.deleted_at is null;

  insert into public.app_events (event_name, user_id, properties)
  values ('workshop_phone_lookup', auth.uid(),
          jsonb_build_object('workshop_id', v_ws, 'found', jsonb_array_length(v_cars)));
  return v_cars;
end;
$$;

revoke execute on function public.find_customer_cars_by_phone(text) from public, anon;
grant execute on function public.find_customer_cars_by_phone(text) to authenticated;
