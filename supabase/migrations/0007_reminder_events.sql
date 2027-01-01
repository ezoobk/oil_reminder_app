-- عدّاد (Addad) — الهجرة السابعة: قياس «التذكير يعيد الزبون»
-- شغّلها بعد 0006_admin.sql. تشغيلها مرة ثانية آمن.
--
-- reminder_sent يرسله التطبيق حين تدخل سيارة فترة التنبيه (مرة لكل موعد).
-- reminder_returned يكتبه الخادم حين تسجّل ورشة تغييرة لسيارة وصلها تذكير
-- خلال آخر 14 يوماً. الخطة: «20% على الأقل من المستحقين يعودون».

create or replace function public.log_reminder_returned()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_sent timestamptz;
begin
  if new.workshop_id is null or new.kind <> 'oil_change' then
    return null;
  end if;
  select max(created_at) into v_sent
  from public.app_events
  where event_name = 'reminder_sent'
    and properties ->> 'car_id' = new.vehicle_id::text
    and created_at >= now() - interval '14 days';
  if v_sent is null then
    return null;
  end if;
  -- مرة واحدة لكل تذكير.
  if exists (
    select 1 from public.app_events
    where event_name = 'reminder_returned'
      and properties ->> 'car_id' = new.vehicle_id::text
      and created_at >= v_sent
  ) then
    return null;
  end if;
  insert into public.app_events (event_name, user_id, properties)
  select 'reminder_returned', v.owner_id, jsonb_build_object(
    'car_id', new.vehicle_id,
    'workshop_id', new.workshop_id,
    'days_after_reminder', extract(day from now() - v_sent)::int)
  from public.vehicles v where v.id = new.vehicle_id;
  return null;
end;
$$;

drop trigger if exists maintenance_reminder_returned on public.maintenance_logs;
create trigger maintenance_reminder_returned after insert on public.maintenance_logs
  for each row execute function public.log_reminder_returned();

-- مؤشرات التجربة، مع نسبة العودة بعد التذكير.
create or replace function public.pilot_metrics()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  v jsonb;
  v_sent int;
  v_returned int;
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
  -- السيارات التي وصلها تذكير قبل 14 يوماً على الأقل (اكتملت نافذتها).
  select count(distinct properties ->> 'car_id') into v_sent
  from app_events
  where event_name = 'reminder_sent'
    and created_at between now() - interval '90 days' and now() - interval '14 days';
  select count(distinct r.properties ->> 'car_id') into v_returned
  from app_events r
  where r.event_name = 'reminder_returned'
    and exists (
      select 1 from app_events s
      where s.event_name = 'reminder_sent'
        and s.properties ->> 'car_id' = r.properties ->> 'car_id'
        and s.created_at between now() - interval '90 days' and now() - interval '14 days');

  select jsonb_build_object(
    'customers', (select count(*) from profiles where role = 'customer'),
    'workshops_total', (select count(*) from workshops),
    'workshops_pending', (select count(*) from workshops where status = 'pending'),
    'workshops_active', (select count(*) from workshops where status = 'active'),
    'cars', (select count(*) from vehicles where deleted_at is null),
    'oil_changes', (select count(*) from maintenance_logs
                    where kind = 'oil_change' and deleted_at is null),
    'workshop_visits', (select count(*) from loyalty_visits where counted),
    'rewards', (select count(*) from reward_redemptions),
    'reviews', (select count(*) from reviews),
    'average_rating', (select coalesce(round(avg(rating)::numeric, 2), 0) from reviews),
    'active_subscriptions', (select count(distinct workshop_id) from subscriptions
                             where not is_suspended and current_date between starts_on and expires_on),
    'expiring_14_days', (select count(distinct workshop_id) from subscriptions
                         where not is_suspended
                           and expires_on between current_date and current_date + 14),
    'paying_workshops', (select count(distinct workshop_id) from payments where amount_lyd > 0),
    'customers_updated_odometer_30d', (
      select count(distinct v.owner_id)
      from odometer_readings r join vehicles v on v.id = r.vehicle_id
      where r.source = 'manual' and r.recorded_at > now() - interval '30 days'),
    'reminded_cars', v_sent,
    'reminded_cars_returned', v_returned,
    'customers_per_workshop', coalesce((
      select jsonb_agg(jsonb_build_object('workshop', w.shop_name, 'customers', c.n)
                       order by c.n desc)
      from workshops w
      join (select workshop_id, count(*) n from workshop_links
            where status = 'active' group by workshop_id) c on c.workshop_id = w.id
    ), '[]'::jsonb)
  ) into v;
  return v;
end;
$$;

grant execute on function public.pilot_metrics() to authenticated;
