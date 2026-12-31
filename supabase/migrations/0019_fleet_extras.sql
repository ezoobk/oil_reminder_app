-- عدّاد — 0019: قسم المركبة، ومشاركة المركبة مع مستخدمين، وتسعير باقة الأسطول.
-- شغّله بعد 0018. آمن للتشغيل أكثر من مرة.

-- ============================================================
-- 1) القسم أو الفرع لكل مركبة (اختياري)
-- ============================================================
alter table public.vehicles
  add column if not exists group_label text not null default ''
  check (length(group_label) <= 60);
grant insert (group_label), update (group_label) on public.vehicles to authenticated;

-- ============================================================
-- 2) مستخدمون يعدّلون المركبة: يقرؤونها ويسجّلون العداد وتغيير الزيت
--    والمصاريف، ولا يغيّرون بياناتها ولا يحذفونها. يضيفهم صاحبها.
-- ============================================================
create table if not exists public.vehicle_editors (
  vehicle_id  uuid not null references public.vehicles (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  added_by    uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  primary key (vehicle_id, user_id)
);
alter table public.vehicle_editors enable row level security;

create or replace function public.can_edit_vehicle(v_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.owns_vehicle(v_id)
      or exists (select 1 from public.vehicle_editors e
                  join public.vehicles v on v.id = e.vehicle_id
                 where e.vehicle_id = v_id and e.user_id = auth.uid()
                   and v.deleted_at is null);
$$;
revoke execute on function public.can_edit_vehicle(uuid) from public, anon;
grant execute on function public.can_edit_vehicle(uuid) to authenticated;

-- صاحب المركبة يرى من شاركها معه، والمشارَك يرى صفّه.
drop policy if exists vehicle_editors_select on public.vehicle_editors;
create policy vehicle_editors_select on public.vehicle_editors
  for select using (public.owns_vehicle(vehicle_id) or user_id = auth.uid()
                    or public.is_admin());
grant select on public.vehicle_editors to authenticated;
-- الإضافة والحذف عبر الدالتين أدناه فقط.

drop policy if exists vehicles_editor_select on public.vehicles;
create policy vehicles_editor_select on public.vehicles
  for select using (exists (select 1 from public.vehicle_editors e
                             where e.vehicle_id = id and e.user_id = auth.uid()));

drop policy if exists odometer_editor_select on public.odometer_readings;
create policy odometer_editor_select on public.odometer_readings
  for select using (public.can_edit_vehicle(vehicle_id));
drop policy if exists odometer_editor_insert on public.odometer_readings;
-- نفس شروط قراءة الصاحب (0003): يدوية، وباسم من سجّلها.
create policy odometer_editor_insert on public.odometer_readings
  for insert with check (
    public.can_edit_vehicle(vehicle_id)
    and source = 'manual'
    and (recorded_by is null or recorded_by = auth.uid())
  );

drop policy if exists maintenance_editor_select on public.maintenance_logs;
create policy maintenance_editor_select on public.maintenance_logs
  for select using (public.can_edit_vehicle(vehicle_id));
drop policy if exists maintenance_editor_insert on public.maintenance_logs;
-- سجل يدوي فقط: الورشة تسجّل عبر دالتها.
create policy maintenance_editor_insert on public.maintenance_logs
  for insert with check (
    public.can_edit_vehicle(vehicle_id)
    and workshop_id is null
    and (created_by is null or created_by = auth.uid())
  );

drop policy if exists vehicle_expenses_editor_select on public.vehicle_expenses;
create policy vehicle_expenses_editor_select on public.vehicle_expenses
  for select using (public.can_edit_vehicle(vehicle_id));
drop policy if exists vehicle_expenses_editor_insert on public.vehicle_expenses;
create policy vehicle_expenses_editor_insert on public.vehicle_expenses
  for insert with check (
    public.can_edit_vehicle(vehicle_id)
    and (created_by is null or created_by = auth.uid())
  );

create or replace function public.add_vehicle_editor(p_vehicle uuid, p_username text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_user public.profiles;
begin
  if not (public.owns_vehicle(p_vehicle) or public.is_admin()) then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  select * into v_user from public.profiles
   where username = lower(trim(p_username)) and role <> 'admin';
  if v_user.id is null then
    raise exception 'user_not_found' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.vehicles where id = p_vehicle and owner_id = v_user.id) then
    raise exception 'is_owner' using errcode = '22023';
  end if;
  if (select count(*) from public.vehicle_editors where vehicle_id = p_vehicle) >= 10 then
    raise exception 'too_many_editors' using errcode = '22023';
  end if;
  insert into public.vehicle_editors (vehicle_id, user_id, added_by)
  values (p_vehicle, v_user.id, auth.uid())
  on conflict do nothing;
  return jsonb_build_object('user_id', v_user.id, 'username', v_user.username,
                            'display_name', v_user.display_name);
end;
$$;

create or replace function public.remove_vehicle_editor(p_vehicle uuid, p_user uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  -- صاحب المركبة، أو المشارَك نفسه يترك المركبة.
  if not (public.owns_vehicle(p_vehicle) or p_user = auth.uid() or public.is_admin()) then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  delete from public.vehicle_editors where vehicle_id = p_vehicle and user_id = p_user;
end;
$$;

-- من يعدّل المركبة، بأسمائهم (للصاحب فقط).
create or replace function public.vehicle_editors_of(p_vehicle uuid)
returns table (user_id uuid, username text, display_name text, created_at timestamptz)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not (public.owns_vehicle(p_vehicle) or public.is_admin()) then
    raise exception 'not_owner' using errcode = '42501';
  end if;
  return query
  select p.id, p.username, p.display_name, e.created_at
    from public.vehicle_editors e join public.profiles p on p.id = e.user_id
   where e.vehicle_id = p_vehicle
   order by e.created_at;
end;
$$;

-- المركبات المشتركة معي، مع اسم صاحبها.
create or replace function public.vehicles_shared_with_me()
returns table (id uuid, nickname text, make text, model text, manufacture_year int,
               plate_number text, current_odometer_km int, owner_name text)
language sql stable security definer set search_path = public
as $$
  select v.id, v.nickname, v.make, v.model, v.manufacture_year, v.plate_number,
         v.current_odometer_km,
         coalesce(nullif(f.company_name, ''), nullif(p.display_name, ''), p.username)
    from public.vehicle_editors e
    join public.vehicles v on v.id = e.vehicle_id and v.deleted_at is null
    join public.profiles p on p.id = v.owner_id
    left join public.fleets f on f.owner_id = v.owner_id
   where e.user_id = auth.uid()
   order by v.nickname;
$$;

revoke execute on function public.add_vehicle_editor(uuid, text) from public, anon;
revoke execute on function public.remove_vehicle_editor(uuid, uuid) from public, anon;
revoke execute on function public.vehicle_editors_of(uuid) from public, anon;
revoke execute on function public.vehicles_shared_with_me() from public, anon;
grant execute on function public.add_vehicle_editor(uuid, text) to authenticated;
grant execute on function public.remove_vehicle_editor(uuid, uuid) to authenticated;
grant execute on function public.vehicle_editors_of(uuid) to authenticated;
grant execute on function public.vehicles_shared_with_me() to authenticated;

-- ============================================================
-- 3) تسعير باقة الأسطول: صف واحد تضبطه الإدارة. فارغ حتى تُحدَّد الأسعار.
-- ============================================================
create table if not exists public.fleet_pricing (
  id                     int primary key default 1 check (id = 1),
  price_per_vehicle_lyd  numeric(10, 3) check (price_per_vehicle_lyd >= 0),
  monthly_minimum_lyd    numeric(10, 3) check (monthly_minimum_lyd >= 0),
  note                   text not null default '' check (length(note) <= 300),
  updated_at             timestamptz not null default now()
);
insert into public.fleet_pricing (id) values (1) on conflict do nothing;
alter table public.fleet_pricing enable row level security;

drop policy if exists fleet_pricing_read on public.fleet_pricing;
create policy fleet_pricing_read on public.fleet_pricing
  for select to authenticated using (true);
drop policy if exists fleet_pricing_admin on public.fleet_pricing;
create policy fleet_pricing_admin on public.fleet_pricing
  for update using (public.is_admin()) with check (public.is_admin());
grant select on public.fleet_pricing to authenticated;
grant update (price_per_vehicle_lyd, monthly_minimum_lyd, note, updated_at)
  on public.fleet_pricing to authenticated;
