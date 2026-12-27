-- عدّاد — رمز QR معتم للسيارة (بعد 0013).
-- كان الرمز يحمل اسم المستخدم ومعرّف السيارة والشاصي واللوحة نصاً مكشوفاً،
-- فيقرؤه أي هاتف. صار يحمل رمزاً عشوائياً قصيراً فقط (مثل ADD-7KQ4-M2XP)،
-- لا يعني شيئاً وحده. الورشة المفعّلة وحدها تحوّله عبر الخادم إلى ما تحتاجه
-- للتسجيل: اسم السيارة ولوحتها، بلا شاصي ولا اسم حساب. وصاحب السيارة يجدّده
-- متى شاء فيبطل القديم. آمن لإعادة التشغيل.

create extension if not exists pgcrypto with schema extensions;

-- 8 أحرف من 32 (بلا 0/O ولا 1/I): نحو 10^12 احتمالاً.
create or replace function public.new_car_qr_token()
returns text
language plpgsql volatile security definer set search_path = public, extensions
as $$
declare
  v_alpha constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_out   text;
begin
  loop
    v_bytes := extensions.gen_random_bytes(8);
    v_out := '';
    for i in 0..7 loop
      v_out := v_out || substr(v_alpha, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    v_out := 'ADD-' || substr(v_out, 1, 4) || '-' || substr(v_out, 5, 4);
    exit when not exists (select 1 from public.vehicles where qr_token = v_out);
  end loop;
  return v_out;
end;
$$;

alter table public.vehicles add column if not exists qr_token text;
alter table public.vehicles alter column qr_token set default public.new_car_qr_token();
update public.vehicles set qr_token = public.new_car_qr_token() where qr_token is null;
create unique index if not exists vehicles_qr_token_idx on public.vehicles (qr_token);

-- صاحب السيارة يجدّد رمزها.
create or replace function public.rotate_car_qr(p_vehicle_id uuid)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_token text;
begin
  if not public.owns_vehicle(p_vehicle_id) then
    raise exception 'vehicle_not_found' using errcode = 'P0002';
  end if;
  v_token := public.new_car_qr_token();
  update public.vehicles set qr_token = v_token where id = p_vehicle_id;
  return v_token;
end;
$$;

-- الورشة المفعّلة تحوّل الرمز إلى بيانات التسجيل فقط.
create or replace function public.resolve_car_qr(p_token text)
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  v_ws    uuid := public.my_active_workshop_id();
  v_token text := upper(regexp_replace(coalesce(p_token, ''), '\s', '', 'g'));
  v       public.vehicles;
begin
  if v_ws is null then
    if public.my_workshop_id() is not null then
      raise exception 'workshop_not_active' using errcode = '42501';
    end if;
    raise exception 'workshop_only' using errcode = '42501';
  end if;
  if v_token !~ '^ADD-[A-Z0-9]{4}-[A-Z0-9]{4}$' then
    raise exception 'qr_not_found' using errcode = 'P0002';
  end if;
  select * into v from public.vehicles where qr_token = v_token and deleted_at is null;
  if not found then
    raise exception 'qr_not_found' using errcode = 'P0002';
  end if;
  return jsonb_build_object(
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
    'linked_here', exists (select 1 from public.workshop_links
                           where vehicle_id = v.id and workshop_id = v_ws and status = 'active'));
end;
$$;

-- The column default runs as the inserting user, so they may call it; it
-- only makes a random code.
revoke execute on function public.new_car_qr_token() from public, anon;
grant execute on function public.new_car_qr_token() to authenticated;
revoke execute on function public.rotate_car_qr(uuid) from public, anon;
grant execute on function public.rotate_car_qr(uuid) to authenticated;
revoke execute on function public.resolve_car_qr(text) from public, anon;
grant execute on function public.resolve_car_qr(text) to authenticated;
