-- عدّاد (Addad) — الهجرة الثالثة: مزامنة السيارات والعداد والصيانة
-- شغّلها بعد 0002_grants.sql. تشغيلها مرة ثانية آمن.

-- ============================================================
-- 1) أعمدة يحتاجها التطبيق ولم تكن في الهجرة الأولى
-- ============================================================
alter table public.vehicles
  add column if not exists early_warning_days  int not null default 7
    check (early_warning_days between 0 and 60),
  add column if not exists early_warning_km    int not null default 500
    check (early_warning_km between 0 and 5000),
  add column if not exists reminder_hour       int not null default 9
    check (reminder_hour between 0 and 23),
  add column if not exists reminder_minute     int not null default 0
    check (reminder_minute between 0 and 59),
  add column if not exists weekly_check_in     boolean not null default true,
  add column if not exists odometer_updated_at timestamptz,
  add column if not exists deleted_at          timestamptz;

alter table public.maintenance_logs
  add column if not exists workshop_name text not null default '',
  add column if not exists deleted_at    timestamptz;

-- true حين يصحّح الزبون رقماً خاطئاً إلى رقم أقل.
alter table public.odometer_readings
  add column if not exists is_correction boolean not null default false;

-- ============================================================
-- 2) العداد الحالي يُحسب من القراءات: «القراءة الأعلى تفوز»
--    والتصحيح يُلغي ما قبله. النتيجة واحدة مهما كان ترتيب وصول القراءات.
-- ============================================================
create or replace function public.clamp_reading_time()
returns trigger language plpgsql as $$
begin
  -- ساعة هاتف متقدمة يجب ألا تجعل قراءة قديمة تبدو الأحدث.
  new.recorded_at := least(new.recorded_at, now());
  return new;
end;
$$;

drop trigger if exists odometer_clamp_time on public.odometer_readings;
create trigger odometer_clamp_time before insert on public.odometer_readings
  for each row execute function public.clamp_reading_time();

create or replace function public.apply_odometer_reading()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_since timestamptz;
  v_km    int;
  v_at    timestamptz;
begin
  -- قفل السيارة حتى لا تحسب قراءتان متزامنتان نتيجة ناقصة.
  perform 1 from public.vehicles where id = new.vehicle_id for update;

  select coalesce(max(recorded_at), '-infinity') into v_since
  from public.odometer_readings
  where vehicle_id = new.vehicle_id and is_correction;

  select max(reading_km), max(recorded_at) into v_km, v_at
  from public.odometer_readings
  where vehicle_id = new.vehicle_id and recorded_at >= v_since;

  update public.vehicles
  set current_odometer_km = v_km, odometer_updated_at = v_at
  where id = new.vehicle_id;
  return null;
end;
$$;

drop trigger if exists odometer_apply on public.odometer_readings;
create trigger odometer_apply after insert on public.odometer_readings
  for each row execute function public.apply_odometer_reading();

-- ============================================================
-- 3) أحداث القياس من الخادم: لا تضيع دون اتصال ولا تتكرر عند إعادة الإرسال
-- ============================================================
create or replace function public.log_car_event()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if tg_table_name = 'vehicles' then
    insert into public.app_events (event_name, user_id, properties)
    values ('car_added', new.owner_id, jsonb_build_object(
      'car_id', new.id, 'make', new.make, 'model', new.model,
      'manufacture_year', new.manufacture_year));

  elsif tg_table_name = 'odometer_readings' then
    -- القراءة الأولى جزء من إضافة السيارة، وليست تحديثاً للعداد.
    if exists (select 1 from public.odometer_readings
               where vehicle_id = new.vehicle_id and id <> new.id) then
      insert into public.app_events (event_name, user_id, properties)
      select 'odometer_updated', v.owner_id, jsonb_build_object(
        'car_id', v.id, 'odometer_km', new.reading_km, 'source', new.source)
      from public.vehicles v where v.id = new.vehicle_id;
    end if;

  elsif tg_table_name = 'maintenance_logs' and new.kind = 'oil_change' then
    insert into public.app_events (event_name, user_id, properties)
    select 'oil_change_logged', v.owner_id, jsonb_build_object(
      'car_id', v.id, 'odometer_km', new.odometer_km,
      'performed_on', new.performed_on, 'workshop_id', new.workshop_id)
    from public.vehicles v where v.id = new.vehicle_id;
  end if;
  return null;
end;
$$;

drop trigger if exists vehicles_event on public.vehicles;
create trigger vehicles_event after insert on public.vehicles
  for each row execute function public.log_car_event();
drop trigger if exists odometer_event on public.odometer_readings;
create trigger odometer_event after insert on public.odometer_readings
  for each row execute function public.log_car_event();
drop trigger if exists maintenance_event on public.maintenance_logs;
create trigger maintenance_event after insert on public.maintenance_logs
  for each row execute function public.log_car_event();

-- ============================================================
-- 4) صلاحيات أدق
-- ============================================================
-- الحذف ناعم (deleted_at) حتى لا يعيد هاتف آخر غير متصل سيارة محذوفة.
revoke delete on public.vehicles, public.maintenance_logs from authenticated;

-- القراءات سجل لا يُعدّل.
revoke update, delete on public.odometer_readings from authenticated;

-- الزبون يكتب قراءات يدوية فقط؛ قراءات الورشة تأتي عبر دالة الخادم لاحقاً.
drop policy if exists odometer_owner_all on public.odometer_readings;
drop policy if exists odometer_owner_select on public.odometer_readings;
create policy odometer_owner_select on public.odometer_readings
  for select using (public.owns_vehicle(vehicle_id));
drop policy if exists odometer_owner_insert on public.odometer_readings;
create policy odometer_owner_insert on public.odometer_readings
  for insert with check (
    public.owns_vehicle(vehicle_id)
    and source = 'manual'
    and (recorded_by is null or recorded_by = auth.uid())
  );

-- workshop_id ليس ضمن الأعمدة المسموحة: الزبون لا ينسب صيانة إلى ورشة بنفسه.
revoke insert, update on public.maintenance_logs from authenticated;
grant insert (id, vehicle_id, kind, performed_on, odometer_km, oil_brand,
              oil_viscosity, oil_filter, air_filter, cost_lyd, receipt_url,
              notes, workshop_name, deleted_at),
      update (id, vehicle_id, kind, performed_on, odometer_km, oil_brand,
              oil_viscosity, oil_filter, air_filter, cost_lyd, receipt_url,
              notes, workshop_name, deleted_at)
  on public.maintenance_logs to authenticated;
