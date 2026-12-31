-- عدّاد — 0017: حسابات الأساطيل ومكاتب التأجير، ومصاريف المركبات.
-- شغّله بعد 0016. آمن للتشغيل أكثر من مرة.
--
-- مدير الأسطول حساب بدور 'fleet' يملك مركباته مثل أي صاحب سيارة، فتعمل
-- المزامنة والعداد وسجل الصيانة والوثائق كما هي، ويرى هو وحده مركباته.
-- لا تطبيق للسائق: المدير يُدخل كل البيانات بنفسه.

-- ============================================================
-- 1) الدور الجديد
-- ============================================================
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('customer', 'workshop', 'fleet', 'admin'));

-- ============================================================
-- 2) الشركة أو المكتب (حساب واحد لكل أسطول في هذه المرحلة)
-- ============================================================
create table if not exists public.fleets (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null unique references public.profiles (id) on delete cascade,
  company_name  text not null,
  phone         text not null default '',
  city          text not null default '',
  -- active في التجربة؛ الإدارة توقف الحساب عند الحاجة.
  status        text not null default 'active'
                check (status in ('active', 'suspended')),
  created_at    timestamptz not null default now()
);

alter table public.fleets enable row level security;

drop policy if exists fleets_select on public.fleets;
create policy fleets_select on public.fleets
  for select using (owner_id = auth.uid() or public.is_admin());

drop policy if exists fleets_update_owner on public.fleets;
create policy fleets_update_owner on public.fleets
  for update using (owner_id = auth.uid())
  with check (owner_id = auth.uid());

drop policy if exists fleets_admin_update on public.fleets;
create policy fleets_admin_update on public.fleets
  for update using (public.is_admin()) with check (public.is_admin());

grant select on public.fleets to authenticated;
-- المدير يعدّل اسم الشركة وهاتفها ومدينتها، لا حالتها.
revoke update on public.fleets from authenticated;
grant update (company_name, phone, city) on public.fleets to authenticated;

-- ============================================================
-- 3) التسجيل: role = 'fleet' ينشئ الشركة مع الحساب
-- ============================================================
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  meta jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
  v_role text := case meta->>'role'
    when 'workshop' then 'workshop'
    when 'fleet' then 'fleet'
    else 'customer' end;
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
  elsif v_role = 'fleet' then
    insert into public.fleets (owner_id, company_name, phone, city)
    values (
      new.id,
      coalesce(nullif(trim(meta->>'company_name'), ''), 'أسطولي'),
      coalesce(meta->>'phone', ''),
      coalesce(meta->>'city', '')
    );
  end if;
  return new;
end;
$$;

-- ============================================================
-- 4) مصاريف المركبة (وقود، صيانة، إطارات، وثائق...)
-- ============================================================
-- تغيير الزيت يبقى في maintenance_logs كما هو؛ هنا كل مصروف آخر.
create table if not exists public.vehicle_expenses (
  id           uuid primary key default gen_random_uuid(),
  vehicle_id   uuid not null references public.vehicles (id) on delete cascade,
  category     text not null default 'other'
               check (category in ('oil', 'fuel', 'maintenance', 'tires', 'documents', 'other')),
  amount_lyd   numeric(12, 3) not null check (amount_lyd >= 0 and amount_lyd <= 10000000),
  spent_on     date not null default current_date,
  odometer_km  int check (odometer_km between 0 and 2000000),
  description  text not null default '' check (length(description) <= 300),
  vendor       text not null default '' check (length(vendor) <= 120),
  created_by   uuid references public.profiles (id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now()
);
create index if not exists vehicle_expenses_vehicle_idx
  on public.vehicle_expenses (vehicle_id, spent_on desc);

alter table public.vehicle_expenses enable row level security;

drop policy if exists vehicle_expenses_owner_all on public.vehicle_expenses;
create policy vehicle_expenses_owner_all on public.vehicle_expenses
  for all using (public.owns_vehicle(vehicle_id))
  with check (public.owns_vehicle(vehicle_id));

drop policy if exists vehicle_expenses_admin_select on public.vehicle_expenses;
create policy vehicle_expenses_admin_select on public.vehicle_expenses
  for select using (public.is_admin());

grant select, insert, update, delete on public.vehicle_expenses to authenticated;
