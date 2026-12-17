-- عدّاد — إعدادات بطاقة الولاء على الخادم (بعد 0008).
-- لكل ورشة: نحتسب الزيارات لكل سيارة أو لكل زبون، وما الذي يُعدّ زيارة
-- (تغيير زيت فقط أو أي خدمة)، ومتى تسقط الزيارات (6 أو 12 شهراً أو لا تسقط).
-- والورشة تستطيع الآن تسجيل خدمة غير تغيير الزيت.
-- آمن لإعادة التشغيل.

-- ============================================================
-- 1) الإعدادات
-- ============================================================
alter table public.workshops
  add column if not exists loyalty_scope text not null default 'per_car',
  add column if not exists loyalty_counts text not null default 'oil_change',
  add column if not exists loyalty_expiry_months int;

do $$ begin
  alter table public.workshops add constraint workshops_loyalty_scope_check
    check (loyalty_scope in ('per_car', 'per_customer'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.workshops add constraint workshops_loyalty_counts_check
    check (loyalty_counts in ('oil_change', 'any_service'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.workshops add constraint workshops_loyalty_expiry_check
    check (loyalty_expiry_months is null or loyalty_expiry_months between 1 and 60);
exception when duplicate_object then null; end $$;

-- صاحب الورشة فقط يغيّرها.
create or replace function public.set_loyalty_settings(
  p_scope         text,
  p_counts        text,
  p_expiry_months int default null
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_ws uuid := public.my_workshop_id();
begin
  if v_ws is null then
    raise exception 'workshop_not_found' using errcode = '42501';
  end if;
  update public.workshops set
    loyalty_scope = p_scope,
    loyalty_counts = p_counts,
    loyalty_expiry_months = p_expiry_months
  where id = v_ws;
  return jsonb_build_object('loyalty_scope', p_scope, 'loyalty_counts', p_counts,
                            'loyalty_expiry_months', p_expiry_months);
end;
$$;

-- ============================================================
-- 2) عدد الزيارات على البطاقة
-- ============================================================
-- الزيارات المحتسبة عند ورشة لسيارة (أو لكل سيارات صاحبها حسب الإعداد)،
-- حتى تاريخ p_at، دون التي سقطت. p_except تستثني زيارة بعينها.
create or replace function public.loyalty_count(
  p_workshop uuid,
  p_vehicle  uuid,
  p_at       date,
  p_except   uuid default null
)
returns int
language sql stable security definer set search_path = public
as $$
  with ws as (
    select loyalty_scope, loyalty_expiry_months from public.workshops where id = p_workshop
  ),
  cars as (
    select v.id from public.vehicles v, ws
    where v.id = p_vehicle
       or (ws.loyalty_scope = 'per_customer'
           and v.owner_id = (select owner_id from public.vehicles where id = p_vehicle))
  )
  select count(*)::int
  from public.loyalty_visits lv
  join public.maintenance_logs m on m.id = lv.maintenance_log_id
  cross join ws
  where lv.workshop_id = p_workshop
    and lv.vehicle_id in (select id from cars)
    and lv.counted and lv.visit_number is not null
    and lv.id is distinct from p_except
    and m.deleted_at is null
    and m.performed_on <= p_at
    and (ws.loyalty_expiry_months is null
         or m.performed_on > p_at - make_interval(months => ws.loyalty_expiry_months));
$$;

-- يرقّم الزيارة حسب إعدادات الورشة ويصرف المكافآت المستحقة.
-- زيارة لا تُعدّ (خدمة غير الزيت والورشة تحتسب الزيت فقط) تبقى دون رقم.
create or replace function public.count_visit(p_visit_id uuid)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v public.loyalty_visits;
  v_kind text;
  v_date date;
  v_counts text;
  v_number int;
  v_rewards jsonb := '[]'::jsonb;
  r public.loyalty_rules;
begin
  select * into v from public.loyalty_visits where id = p_visit_id for update;
  if v.counted and v.visit_number is not null then
    select coalesce(jsonb_agg(reward_label), '[]'::jsonb) into v_rewards
    from public.reward_redemptions where visit_id = v.id;
    return jsonb_build_object('visit_number', v.visit_number, 'rewards', v_rewards);
  end if;

  select m.kind, m.performed_on into v_kind, v_date
  from public.maintenance_logs m where m.id = v.maintenance_log_id;
  select loyalty_counts into v_counts from public.workshops where id = v.workshop_id;
  if v_counts = 'oil_change' and v_kind <> 'oil_change' then
    -- لا تُعدّ، ولا تبقى معلّقة: الموافقة على الورشة لا تعيد احتسابها.
    update public.loyalty_visits set counted = true, visit_number = null where id = v.id;
    return jsonb_build_object('visit_number', null, 'rewards', '[]'::jsonb);
  end if;

  v_number := public.loyalty_count(v.workshop_id, v.vehicle_id, v_date, v.id) + 1;

  update public.loyalty_visits
  set counted = true, visit_number = v_number
  where id = v.id;

  for r in
    select * from public.loyalty_rules
    where workshop_id = v.workshop_id and is_active
      and ((is_recurring and v_number % required_visits = 0)
           or (not is_recurring and v_number = required_visits))
    order by required_visits
  loop
    insert into public.reward_redemptions
      (workshop_id, vehicle_id, visit_id, rule_id, reward_label)
    values (v.workshop_id, v.vehicle_id, v.id, r.id, public.reward_label(r))
    on conflict (visit_id, rule_id) do nothing;
    v_rewards := v_rewards || to_jsonb(public.reward_label(r));
  end loop;

  return jsonb_build_object('visit_number', v_number, 'rewards', v_rewards);
end;
$$;

-- ============================================================
-- 3) تسجيل خدمة من الورشة (تغيير زيت أو غيره)
-- ============================================================
-- p_kind جديد؛ نحذف التوقيع القديم حتى لا تتعارض الدالتان.
drop function if exists public.record_oil_change(uuid, uuid, int, date, text, text,
  boolean, boolean, text, numeric, int, int);

create or replace function public.record_oil_change(
  p_log_id                uuid,
  p_vehicle_id            uuid,
  p_odometer_km           int,
  p_performed_on          date default current_date,
  p_oil_brand             text default '',
  p_oil_viscosity         text default '',
  p_oil_filter            boolean default false,
  p_air_filter            boolean default false,
  p_notes                 text default '',
  p_cost_lyd              numeric default null,
  p_next_interval_km      int default null,
  p_next_interval_months  int default null,
  p_kind                  text default 'oil_change'
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_ws        uuid := public.my_active_workshop_id();
  v_ws_name   text;
  v_vehicle   public.vehicles;
  v_link      public.workshop_links;
  v_visit_id  uuid;
  v_counted   jsonb;
  v_status    text;
  v_kind      text := coalesce(nullif(p_kind, ''), 'oil_change');
  v_oil       boolean;
begin
  if v_ws is null then
    raise exception 'workshop_not_active' using errcode = '42501';
  end if;
  if p_odometer_km is null or p_odometer_km < 0 then
    raise exception 'invalid_odometer' using errcode = '22023';
  end if;
  if v_kind not in ('oil_change', 'maintenance', 'tires', 'other') then
    raise exception 'invalid_kind' using errcode = '22023';
  end if;
  v_oil := v_kind = 'oil_change';

  select * into v_vehicle from public.vehicles
  where id = p_vehicle_id and deleted_at is null
  for update;
  if not found then
    raise exception 'vehicle_not_found' using errcode = 'P0002';
  end if;
  select shop_name into v_ws_name from public.workshops where id = v_ws;

  -- إعادة إرسال الطلب نفسه (انقطاع الاتصال) تعيد النتيجة دون تكرار.
  if exists (select 1 from public.maintenance_logs where id = p_log_id) then
    select l.status, lv.id into v_status, v_visit_id
    from public.loyalty_visits lv
    join public.workshop_links l on l.id = lv.link_id
    where lv.maintenance_log_id = p_log_id and lv.workshop_id = v_ws;
    if v_visit_id is null then
      raise exception 'log_id_taken' using errcode = '23505';
    end if;
    if v_status = 'active' then
      v_counted := public.count_visit(v_visit_id);
    end if;
    return jsonb_build_object(
      'log_id', p_log_id, 'link_status', v_status,
      'visit_number', v_counted -> 'visit_number',
      'rewards', coalesce(v_counted -> 'rewards', '[]'::jsonb));
  end if;

  -- الربط: أول ورشة تصبح ورشة السيارة؛ ورشة أخرى تنتظر موافقة الزبون.
  select * into v_link from public.workshop_links
  where vehicle_id = p_vehicle_id and status = 'active';
  if not found then
    insert into public.workshop_links (vehicle_id, workshop_id, status, decided_at)
    values (p_vehicle_id, v_ws, 'active', now())
    returning * into v_link;
    insert into public.app_events (event_name, user_id, properties)
    values ('workshop_joined', v_vehicle.owner_id,
            jsonb_build_object('car_id', p_vehicle_id, 'workshop_id', v_ws));
  elsif v_link.workshop_id <> v_ws then
    select * into v_link from public.workshop_links
    where vehicle_id = p_vehicle_id and workshop_id = v_ws and status = 'pending';
    if not found then
      insert into public.workshop_links (vehicle_id, workshop_id, status)
      values (p_vehicle_id, v_ws, 'pending')
      returning * into v_link;
      insert into public.app_events (event_name, user_id, properties)
      values ('workshop_change_requested', v_vehicle.owner_id,
              jsonb_build_object('car_id', p_vehicle_id, 'workshop_id', v_ws));
    end if;
  end if;

  insert into public.maintenance_logs
    (id, vehicle_id, workshop_id, workshop_name, kind, performed_on, odometer_km,
     oil_brand, oil_viscosity, oil_filter, air_filter, notes, cost_lyd, created_by)
  values
    (p_log_id, p_vehicle_id, v_ws, v_ws_name, v_kind, p_performed_on,
     p_odometer_km,
     case when v_oil then coalesce(p_oil_brand, '') else '' end,
     case when v_oil then coalesce(p_oil_viscosity, '') else '' end,
     v_oil and coalesce(p_oil_filter, false),
     coalesce(p_air_filter, false),
     coalesce(p_notes, ''), p_cost_lyd, auth.uid());

  insert into public.odometer_readings (vehicle_id, reading_km, source, recorded_by)
  values (p_vehicle_id, p_odometer_km, 'workshop', auth.uid());

  -- تغيير الزيت الأحدث فقط يحرّك موعد التغييرة القادمة.
  if v_oil then
    update public.vehicles set
      last_change_date = p_performed_on,
      last_change_odometer_km = p_odometer_km,
      oil_brand = coalesce(nullif(p_oil_brand, ''), oil_brand),
      oil_viscosity = coalesce(nullif(p_oil_viscosity, ''), oil_viscosity),
      interval_km = coalesce(p_next_interval_km, interval_km),
      interval_months = coalesce(p_next_interval_months, interval_months)
    where id = p_vehicle_id
      and (last_change_date is null or last_change_date <= p_performed_on);
  end if;

  insert into public.loyalty_visits (workshop_id, vehicle_id, link_id, maintenance_log_id)
  values (v_ws, p_vehicle_id, v_link.id, p_log_id)
  returning id into v_visit_id;

  if v_link.status = 'active' then
    v_counted := public.count_visit(v_visit_id);
  end if;

  return jsonb_build_object(
    'log_id', p_log_id, 'link_status', v_link.status, 'kind', v_kind,
    'visit_number', v_counted -> 'visit_number',
    'rewards', coalesce(v_counted -> 'rewards', '[]'::jsonb));
end;
$$;

-- ============================================================
-- 4) بطاقة الزبون كما هي اليوم
-- ============================================================
-- لكل سيارة يملكها المستخدم وورشتها الحالية: عدد الزيارات على البطاقة الآن.
create or replace function public.my_loyalty_cards()
returns table (vehicle_id uuid, workshop_id uuid, visits int,
               loyalty_scope text, loyalty_counts text, loyalty_expiry_months int)
language sql stable security definer set search_path = public
as $$
  select l.vehicle_id, l.workshop_id,
         public.loyalty_count(l.workshop_id, l.vehicle_id, current_date),
         w.loyalty_scope, w.loyalty_counts, w.loyalty_expiry_months
  from public.workshop_links l
  join public.vehicles v on v.id = l.vehicle_id
  join public.workshops w on w.id = l.workshop_id
  where l.status = 'active' and v.owner_id = auth.uid() and v.deleted_at is null;
$$;

-- ============================================================
-- 5) الصلاحيات
-- ============================================================
revoke execute on function public.count_visit(uuid) from public, anon, authenticated;
revoke execute on function public.loyalty_count(uuid, uuid, date, uuid)
  from public, anon, authenticated;
revoke execute on function public.record_oil_change(uuid, uuid, int, date, text, text,
  boolean, boolean, text, numeric, int, int, text) from public, anon;
grant execute on function public.record_oil_change(uuid, uuid, int, date, text, text,
  boolean, boolean, text, numeric, int, int, text) to authenticated;
revoke execute on function public.set_loyalty_settings(text, text, int) from public, anon;
grant execute on function public.set_loyalty_settings(text, text, int) to authenticated;
revoke execute on function public.my_loyalty_cards() from public, anon;
grant execute on function public.my_loyalty_cards() to authenticated;
