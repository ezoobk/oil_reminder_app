-- عدّاد (Addad) — الهجرة الأولى: الحسابات والورش والسيارات والعداد والصيانة والأحداث
-- شغّل هذا الملف مرة واحدة في Supabase: SQL Editor ← New query ← الصق ← Run

-- ============================================================
-- 1) الحسابات
-- ============================================================
create table if not exists public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  username      text not null unique check (username ~ '^[a-z0-9_.]{3,30}$'),
  display_name  text not null default '',
  phone         text not null default '',
  city          text not null default '',
  role          text not null default 'customer'
                check (role in ('customer', 'workshop', 'admin')),
  created_at    timestamptz not null default now()
);

-- ============================================================
-- 2) الورش (حساب واحد لكل ورشة في هذه المرحلة)
-- ============================================================
create table if not exists public.workshops (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null unique references public.profiles (id) on delete cascade,
  shop_name   text not null,
  phone       text not null default '',
  city        text not null default '',
  address     text not null default '',
  maps_url    text not null default '',
  latitude    double precision,
  longitude   double precision,
  status      text not null default 'pending'
              check (status in ('pending', 'active', 'suspended', 'rejected')),
  created_at  timestamptz not null default now()
);

-- ============================================================
-- 3) السيارات
-- ============================================================
create table if not exists public.vehicles (
  id                      uuid primary key default gen_random_uuid(),
  owner_id                uuid not null references public.profiles (id) on delete cascade,
  make                    text not null default '',
  model                   text not null default '',
  manufacture_year        int,
  nickname                text not null default '',
  plate_number            text not null default '',
  vin                     text not null default '',
  oil_brand               text not null default '',
  oil_viscosity           text not null default '',
  current_odometer_km     int not null default 0 check (current_odometer_km >= 0),
  last_change_odometer_km int not null default 0 check (last_change_odometer_km >= 0),
  last_change_date        date,
  interval_km             int not null default 5000 check (interval_km between 500 and 50000),
  interval_months         int not null default 6 check (interval_months between 1 and 36),
  insurance_expiry        date,
  inspection_expiry       date,
  road_tax_expiry         date,          -- دمغة الجول
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now()
);
create index if not exists vehicles_owner_idx on public.vehicles (owner_id);

-- ============================================================
-- 4) قراءات العداد (سجل مستقل؛ source مهيأ لـ gps/obd لاحقاً)
-- ============================================================
create table if not exists public.odometer_readings (
  id           uuid primary key default gen_random_uuid(),
  vehicle_id   uuid not null references public.vehicles (id) on delete cascade,
  reading_km   int not null check (reading_km >= 0),
  source       text not null default 'manual'
               check (source in ('manual', 'workshop', 'gps', 'obd')),
  photo_url    text,
  recorded_by  uuid references public.profiles (id),
  recorded_at  timestamptz not null default now()
);
create index if not exists odometer_vehicle_idx
  on public.odometer_readings (vehicle_id, recorded_at desc);

-- ============================================================
-- 5) سجل الصيانة وتغيير الزيت
-- ============================================================
create table if not exists public.maintenance_logs (
  id                uuid primary key default gen_random_uuid(),
  vehicle_id        uuid not null references public.vehicles (id) on delete cascade,
  workshop_id       uuid references public.workshops (id) on delete set null,
  kind              text not null default 'oil_change'
                    check (kind in ('oil_change', 'maintenance', 'tires', 'other')),
  performed_on      date not null default current_date,
  odometer_km       int check (odometer_km >= 0),
  oil_brand         text not null default '',
  oil_viscosity     text not null default '',
  oil_filter        boolean not null default false,
  air_filter        boolean not null default false,
  cost_lyd          numeric(12, 3) check (cost_lyd >= 0),
  receipt_url       text,
  notes             text not null default '',
  created_by        uuid references public.profiles (id),
  created_at        timestamptz not null default now()
);
create index if not exists maintenance_vehicle_idx
  on public.maintenance_logs (vehicle_id, performed_on desc);

-- ============================================================
-- 6) أحداث القياس (يستخدمها AnalyticsService)
-- ============================================================
create table if not exists public.app_events (
  id          bigint generated always as identity primary key,
  event_name  text not null,
  user_id     uuid references public.profiles (id) on delete set null,
  properties  jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);
create index if not exists app_events_name_idx on public.app_events (event_name, created_at);

-- ============================================================
-- دوال مساعدة
-- ============================================================
create or replace function public.is_admin()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

create or replace function public.owns_vehicle(v_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.vehicles where id = v_id and owner_id = auth.uid());
$$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists vehicles_touch on public.vehicles;
create trigger vehicles_touch before update on public.vehicles
  for each row execute function public.touch_updated_at();

-- إنشاء الحساب (والورشة) تلقائياً عند التسجيل.
-- لا يُسمح بإنشاء مسؤول من التطبيق: الدور admin يُضبط يدوياً من لوحة Supabase.
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_role text := case when meta->>'role' = 'workshop' then 'workshop' else 'customer' end;
begin
  insert into public.profiles (id, username, display_name, phone, city, role)
  values (
    new.id,
    lower(trim(meta->>'username')),
    coalesce(meta->>'display_name', ''),
    coalesce(meta->>'phone', ''),
    coalesce(meta->>'city', ''),
    v_role
  );

  if v_role = 'workshop' then
    insert into public.workshops (owner_id, shop_name, phone, city, address, maps_url)
    values (
      new.id,
      coalesce(nullif(trim(meta->>'shop_name'), ''), 'ورشة'),
      coalesce(meta->>'phone', ''),
      coalesce(meta->>'city', ''),
      coalesce(meta->>'address', ''),
      coalesce(meta->>'maps_url', '')
    );
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ============================================================
-- سياسات الحماية (RLS)
-- ============================================================
alter table public.profiles          enable row level security;
alter table public.workshops         enable row level security;
alter table public.vehicles          enable row level security;
alter table public.odometer_readings enable row level security;
alter table public.maintenance_logs  enable row level security;
alter table public.app_events        enable row level security;

-- profiles: كل مستخدم يرى ويعدّل حسابه فقط، ولا يغيّر دوره
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
  for select using (id = auth.uid() or public.is_admin());

drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles
  for update using (id = auth.uid())
  with check (id = auth.uid() and role = (select p.role from public.profiles p where p.id = auth.uid()));

-- workshops: صاحب الورشة يرى ورشته ويعدّل بياناتها، لا حالتها
drop policy if exists workshops_select on public.workshops;
create policy workshops_select on public.workshops
  for select using (owner_id = auth.uid() or public.is_admin());

drop policy if exists workshops_update_owner on public.workshops;
create policy workshops_update_owner on public.workshops
  for update using (owner_id = auth.uid())
  with check (owner_id = auth.uid() and status = (select w.status from public.workshops w where w.owner_id = auth.uid()));

drop policy if exists workshops_admin_update on public.workshops;
create policy workshops_admin_update on public.workshops
  for update using (public.is_admin());

-- vehicles: المالك فقط
drop policy if exists vehicles_owner_all on public.vehicles;
create policy vehicles_owner_all on public.vehicles
  for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists vehicles_admin_select on public.vehicles;
create policy vehicles_admin_select on public.vehicles
  for select using (public.is_admin());

-- odometer_readings: عبر ملكية السيارة
drop policy if exists odometer_owner_all on public.odometer_readings;
create policy odometer_owner_all on public.odometer_readings
  for all using (public.owns_vehicle(vehicle_id)) with check (public.owns_vehicle(vehicle_id));

-- maintenance_logs: عبر ملكية السيارة (وصول الورش يأتي لاحقاً عبر دوال الخادم)
drop policy if exists maintenance_owner_all on public.maintenance_logs;
create policy maintenance_owner_all on public.maintenance_logs
  for all using (public.owns_vehicle(vehicle_id)) with check (public.owns_vehicle(vehicle_id));

-- app_events: كتابة فقط، لا قراءة من التطبيق
drop policy if exists app_events_insert on public.app_events;
create policy app_events_insert on public.app_events
  for insert with check (user_id is null or user_id = auth.uid());

drop policy if exists app_events_admin_select on public.app_events;
create policy app_events_admin_select on public.app_events
  for select using (public.is_admin());
