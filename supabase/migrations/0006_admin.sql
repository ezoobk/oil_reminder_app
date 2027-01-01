-- عدّاد (Addad) — الهجرة السادسة: لوحة الإدارة (الباقات، الاشتراكات، الدفعات، المؤشرات)
-- شغّلها بعد 0005_workshop_links.sql. تشغيلها مرة ثانية آمن.
--
-- لا بيع داخل التطبيق: الورشة تدفع يدوياً (نقداً، تحويلاً، محفظة)، والمسؤول
-- يسجّل الدفعة فيُفعَّل الاشتراك أو يُمدَّد وتُفعَّل الورشة. المسؤول حساب عادي
-- دوره admin في profiles (انظر README، الخطوة 5).

-- ============================================================
-- 1) الجداول
-- ============================================================
create table if not exists public.subscription_plans (
  id              uuid primary key default gen_random_uuid(),
  name            text not null check (length(trim(name)) > 0),
  description     text not null default '',
  price_lyd       numeric(12, 3) not null check (price_lyd >= 0),
  duration_days   int not null check (duration_days between 1 and 1095),
  loyalty_enabled boolean not null default true,
  is_active       boolean not null default true,
  created_at      timestamptz not null default now()
);

-- كل تفعيل أو تجديد صفّ جديد؛ الاشتراك الحالي للورشة هو الأحدث انتهاءً.
create table if not exists public.subscriptions (
  id           uuid primary key default gen_random_uuid(),
  workshop_id  uuid not null references public.workshops (id) on delete cascade,
  plan_id      uuid references public.subscription_plans (id) on delete set null,
  plan_name    text not null,
  price_lyd    numeric(12, 3) not null check (price_lyd >= 0),
  starts_on    date not null,
  expires_on   date not null check (expires_on >= starts_on),
  is_suspended boolean not null default false,
  notes        text not null default '',
  created_by   uuid references public.profiles (id),
  created_at   timestamptz not null default now()
);
create index if not exists subscriptions_workshop_idx
  on public.subscriptions (workshop_id, expires_on desc);

create table if not exists public.payments (
  id              uuid primary key default gen_random_uuid(),
  workshop_id     uuid not null references public.workshops (id) on delete cascade,
  subscription_id uuid references public.subscriptions (id) on delete set null,
  amount_lyd      numeric(12, 3) not null check (amount_lyd >= 0),
  method          text not null check (method in ('cash', 'transfer', 'wallet', 'other')),
  paid_on         date not null,
  notes           text not null default '',
  recorded_by     uuid references public.profiles (id),
  created_at      timestamptz not null default now()
);
create index if not exists payments_workshop_idx
  on public.payments (workshop_id, paid_on desc);

-- ============================================================
-- 2) تسجيل دفعة: يفعّل الاشتراك أو يمدّده ويفعّل الورشة
-- ============================================================
create or replace function public.record_subscription_payment(
  p_workshop_id uuid,
  p_plan_id     uuid,
  p_amount_lyd  numeric,
  p_method      text,
  p_paid_on     date default current_date,
  p_days        int default null,
  p_notes       text default ''
)
returns public.subscriptions
language plpgsql security definer set search_path = public
as $$
declare
  v_plan  public.subscription_plans;
  v_last  date;
  v_start date;
  v_days  int;
  v_sub   public.subscriptions;
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
  select * into v_plan from public.subscription_plans where id = p_plan_id;
  if not found then
    raise exception 'plan_not_found' using errcode = 'P0002';
  end if;
  perform 1 from public.workshops where id = p_workshop_id for update;
  if not found then
    raise exception 'workshop_not_found' using errcode = 'P0002';
  end if;

  -- التجديد قبل الانتهاء يبدأ من يوم الانتهاء، فلا تضيع أيام مدفوعة.
  select max(expires_on) into v_last
  from public.subscriptions
  where workshop_id = p_workshop_id and not is_suspended;
  v_start := greatest(coalesce(p_paid_on, current_date),
                      coalesce(v_last + 1, current_date));
  v_days := coalesce(p_days, v_plan.duration_days);
  if v_days < 1 then
    raise exception 'invalid_days' using errcode = '22023';
  end if;

  insert into public.subscriptions
    (workshop_id, plan_id, plan_name, price_lyd, starts_on, expires_on, notes, created_by)
  values
    (p_workshop_id, v_plan.id, v_plan.name, coalesce(p_amount_lyd, v_plan.price_lyd),
     v_start, v_start + v_days - 1, coalesce(p_notes, ''), auth.uid())
  returning * into v_sub;

  insert into public.payments
    (workshop_id, subscription_id, amount_lyd, method, paid_on, notes, recorded_by)
  values
    (p_workshop_id, v_sub.id, coalesce(p_amount_lyd, v_plan.price_lyd), p_method,
     coalesce(p_paid_on, current_date), coalesce(p_notes, ''), auth.uid());

  update public.workshops set status = 'active'
  where id = p_workshop_id and status in ('pending', 'suspended');

  insert into public.app_events (event_name, user_id, properties)
  values ('subscription_paid', auth.uid(), jsonb_build_object(
    'workshop_id', p_workshop_id, 'plan', v_plan.name,
    'amount_lyd', coalesce(p_amount_lyd, v_plan.price_lyd), 'method', p_method));

  return v_sub;
end;
$$;

-- ============================================================
-- 3) مؤشرات التجربة (لبوابات القرار في الخطة)
-- ============================================================
create or replace function public.pilot_metrics()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  v jsonb;
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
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
    -- «نصف الزبائن على الأقل يحدّثون مرة في الشهر»
    'customers_updated_odometer_30d', (
      select count(distinct v.owner_id)
      from odometer_readings r join vehicles v on v.id = r.vehicle_id
      where r.source = 'manual' and r.recorded_at > now() - interval '30 days'),
    -- «30 زبوناً على الأقل لكل ورشة»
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

-- ============================================================
-- 4) RLS والصلاحيات
-- ============================================================
alter table public.subscription_plans enable row level security;
alter table public.subscriptions      enable row level security;
alter table public.payments           enable row level security;

drop policy if exists plans_select on public.subscription_plans;
create policy plans_select on public.subscription_plans for select
  using (is_active or public.is_admin());
drop policy if exists plans_admin_write on public.subscription_plans;
create policy plans_admin_write on public.subscription_plans for all
  using (public.is_admin()) with check (public.is_admin());

-- الورشة ترى اشتراكها ودفعاتها؛ الإدارة ترى الكل وتعدّل الإيقاف والملاحظات.
drop policy if exists subscriptions_select on public.subscriptions;
create policy subscriptions_select on public.subscriptions for select
  using (workshop_id = public.my_workshop_id() or public.is_admin());
drop policy if exists subscriptions_admin_update on public.subscriptions;
create policy subscriptions_admin_update on public.subscriptions for update
  using (public.is_admin()) with check (public.is_admin());
drop policy if exists payments_select on public.payments;
create policy payments_select on public.payments for select
  using (workshop_id = public.my_workshop_id() or public.is_admin());

-- الإدارة ترى كل الربط والولاء والتقييمات (للمتابعة)، دون تعديلها.
drop policy if exists loyalty_visits_admin on public.loyalty_visits;
create policy loyalty_visits_admin on public.loyalty_visits for select
  using (public.is_admin());

revoke all on public.subscription_plans, public.subscriptions, public.payments
  from anon, authenticated;
grant select, insert, update, delete on public.subscription_plans to authenticated;
grant select on public.subscriptions, public.payments to authenticated;
grant update (is_suspended, notes) on public.subscriptions to authenticated;
grant all on public.subscription_plans, public.subscriptions, public.payments
  to service_role;

grant execute on function public.record_subscription_payment(uuid, uuid, numeric, text,
  date, int, text) to authenticated;
grant execute on function public.pilot_metrics() to authenticated;
