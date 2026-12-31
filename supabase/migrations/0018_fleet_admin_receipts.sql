-- عدّاد — 0018: إدارة الأساطيل من لوحة الإدارة، وصورة فاتورة المصروف.
-- شغّله بعد 0017. آمن للتشغيل أكثر من مرة.

-- ============================================================
-- 1) صورة الفاتورة: مسار في المخزن الخاص car-photos (من 0011)،
--    في مجلد المستخدم نفسه، فيُحذف مع الحساب.
-- ============================================================
alter table public.vehicle_expenses
  add column if not exists receipt_path text
  check (receipt_path is null or length(receipt_path) <= 300);

-- ============================================================
-- 2) الأسطول الموقوف لا يضيف مركبات ولا مصاريف جديدة،
--    ويبقى يرى بياناته ويعدّلها.
-- ============================================================
create or replace function public.fleet_is_suspended(p_owner uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.fleets where owner_id = p_owner and status = 'suspended'
  );
$$;
revoke execute on function public.fleet_is_suspended(uuid) from public, anon;
grant execute on function public.fleet_is_suspended(uuid) to authenticated;

-- AFTER INSERT يرى الصفوف المضافة فعلاً فقط: المزامنة ترسل المركبة بـ upsert،
-- وتعديل مركبة موجودة يبقى يمرّ. (قاعدة RLS للإضافة كانت ستمنع التعديل أيضاً.)
drop policy if exists vehicles_fleet_not_suspended on public.vehicles;
drop policy if exists vehicle_expenses_fleet_not_suspended on public.vehicle_expenses;

create or replace function public.block_suspended_fleet_insert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_owner uuid;
begin
  if tg_table_name = 'vehicles' then
    v_owner := new.owner_id;
  else
    select owner_id into v_owner from public.vehicles where id = new.vehicle_id;
  end if;
  if public.fleet_is_suspended(v_owner) then
    raise exception 'fleet_suspended' using errcode = '42501',
      hint = 'حساب الأسطول موقوف: لا مركبات ولا مصاريف جديدة حتى تفعّله الإدارة';
  end if;
  return null;
end;
$$;

drop trigger if exists vehicles_fleet_not_suspended on public.vehicles;
create trigger vehicles_fleet_not_suspended after insert on public.vehicles
  for each row execute function public.block_suspended_fleet_insert();

drop trigger if exists vehicle_expenses_fleet_not_suspended on public.vehicle_expenses;
create trigger vehicle_expenses_fleet_not_suspended after insert on public.vehicle_expenses
  for each row execute function public.block_suspended_fleet_insert();

-- ============================================================
-- 3) لوحة الإدارة: قائمة الأساطيل، والإيقاف والتفعيل
-- ============================================================
create or replace function public.admin_fleets()
returns table (
  id              uuid,
  company_name    text,
  username        text,
  manager_name    text,
  phone           text,
  city            text,
  status          text,
  created_at      timestamptz,
  vehicle_count   bigint,
  spent_this_month numeric
)
language plpgsql stable security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
  return query
  select f.id, f.company_name, p.username, p.display_name, f.phone, f.city,
         f.status, f.created_at,
         (select count(*) from public.vehicles v
           where v.owner_id = f.owner_id and v.deleted_at is null),
         coalesce((select sum(e.amount_lyd)
           from public.vehicle_expenses e
           join public.vehicles v on v.id = e.vehicle_id
          where v.owner_id = f.owner_id
            and e.spent_on >= date_trunc('month', current_date)::date), 0)
    from public.fleets f
    join public.profiles p on p.id = f.owner_id
   order by f.created_at desc;
end;
$$;
revoke execute on function public.admin_fleets() from public, anon;
grant execute on function public.admin_fleets() to authenticated;

create or replace function public.admin_set_fleet_status(p_fleet uuid, p_status text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
  if p_status not in ('active', 'suspended') then
    raise exception 'bad_status' using errcode = '22023';
  end if;
  update public.fleets set status = p_status where id = p_fleet;
  if not found then
    raise exception 'fleet_not_found' using errcode = 'P0002';
  end if;
  insert into public.app_events (event_name, user_id, properties)
  values ('admin_fleet_status', auth.uid(),
          jsonb_build_object('fleet_id', p_fleet, 'status', p_status));
end;
$$;
revoke execute on function public.admin_set_fleet_status(uuid, text) from public, anon;
grant execute on function public.admin_set_fleet_status(uuid, text) to authenticated;
