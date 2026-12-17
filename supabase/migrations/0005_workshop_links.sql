-- عدّاد (Addad) — الهجرة الخامسة: ربط السيارة بالورشة، الولاء، التقييمات الخاصة
-- شغّلها بعد 0004_vehicle_columns.sql. تشغيلها مرة ثانية آمن.
--
-- حساب الولاء ونقل الورشة يجريان هنا على الخادم، لا على جهاز الورشة،
-- لأن الورشة طرف مستفيد (انظر خطة البدء: «المنطق الحساس يُحسب على الخادم»).
-- التطبيق يستدعي دالتين فقط:
--   record_oil_change(...)          تسجّل الورشة تغييرة بعد مسح رمز السيارة
--   respond_workshop_change(...)    يوافق الزبون على ورشة جديدة أو يرفضها

-- ============================================================
-- 1) الجداول
-- ============================================================
create table if not exists public.workshop_links (
  id            uuid primary key default gen_random_uuid(),
  vehicle_id    uuid not null references public.vehicles (id) on delete cascade,
  workshop_id   uuid not null references public.workshops (id) on delete cascade,
  status        text not null default 'pending'
                check (status in ('active', 'pending', 'ended')),
  change_reason text not null default '',
  created_at    timestamptz not null default now(),
  decided_at    timestamptz
);
-- سيارة واحدة لها ورشة نشطة واحدة على الأكثر، وطلب معلّق واحد لكل ورشة.
create unique index if not exists workshop_links_one_active
  on public.workshop_links (vehicle_id) where status = 'active';
create unique index if not exists workshop_links_one_pending
  on public.workshop_links (vehicle_id, workshop_id) where status = 'pending';
create index if not exists workshop_links_workshop_idx
  on public.workshop_links (workshop_id, status);

create table if not exists public.loyalty_rules (
  id              uuid primary key default gen_random_uuid(),
  workshop_id     uuid not null references public.workshops (id) on delete cascade,
  title           text not null default '',
  required_visits int not null check (required_visits between 1 and 100),
  is_recurring    boolean not null default true,
  reward_type     text not null
                  check (reward_type in ('percentage_discount', 'fixed_discount', 'free_gift')),
  discount_value  numeric(10, 2) check (discount_value is null or discount_value >= 0),
  gift_title      text not null default '',
  is_active       boolean not null default true,
  created_at      timestamptz not null default now()
);
create index if not exists loyalty_rules_workshop_idx
  on public.loyalty_rules (workshop_id);

-- زيارة لكل تغييرة سجّلتها ورشة. counted = false حتى يوافق الزبون على الورشة.
create table if not exists public.loyalty_visits (
  id                 uuid primary key default gen_random_uuid(),
  workshop_id        uuid not null references public.workshops (id) on delete cascade,
  vehicle_id         uuid not null references public.vehicles (id) on delete cascade,
  link_id            uuid not null references public.workshop_links (id) on delete cascade,
  maintenance_log_id uuid not null unique references public.maintenance_logs (id) on delete cascade,
  counted            boolean not null default false,
  visit_number       int,
  created_at         timestamptz not null default now()
);
create index if not exists loyalty_visits_vehicle_idx
  on public.loyalty_visits (vehicle_id, workshop_id);

create table if not exists public.reward_redemptions (
  id           uuid primary key default gen_random_uuid(),
  workshop_id  uuid not null references public.workshops (id) on delete cascade,
  vehicle_id   uuid not null references public.vehicles (id) on delete cascade,
  visit_id     uuid not null references public.loyalty_visits (id) on delete cascade,
  rule_id      uuid references public.loyalty_rules (id) on delete set null,
  reward_label text not null,
  created_at   timestamptz not null default now(),
  unique (visit_id, rule_id)
);

-- التقييم خاص: يراه كاتبه والورشة والإدارة فقط. تقييم واحد لكل زبون وورشة.
create table if not exists public.reviews (
  id          uuid primary key default gen_random_uuid(),
  workshop_id uuid not null references public.workshops (id) on delete cascade,
  author_id   uuid not null references public.profiles (id) on delete cascade,
  rating      int not null check (rating between 1 and 5),
  comment     text not null default '' check (length(comment) <= 300),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (workshop_id, author_id)
);

-- ============================================================
-- 2) دوال مساعدة
-- ============================================================
-- ورشة المستخدم الحالي إن كانت مفعّلة، وإلا null.
create or replace function public.my_active_workshop_id()
returns uuid
language sql stable security definer set search_path = public
as $$
  select id from public.workshops
  where owner_id = auth.uid() and status = 'active';
$$;

create or replace function public.my_workshop_id()
returns uuid
language sql stable security definer set search_path = public
as $$
  select id from public.workshops where owner_id = auth.uid();
$$;

-- سيارة مربوطة الآن بورشة المستخدم الحالي.
create or replace function public.linked_to_my_workshop(v_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.workshop_links
    where vehicle_id = v_id and status = 'active'
      and workshop_id = public.my_workshop_id()
  );
$$;

-- صاحب حساب يملك سيارة مربوطة الآن بورشة المستخدم الحالي.
create or replace function public.is_my_workshop_customer(p_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.workshop_links l
    join public.vehicles v on v.id = l.vehicle_id
    where v.owner_id = p_id and l.status = 'active'
      and l.workshop_id = public.my_workshop_id()
  );
$$;

-- ورشة مرتبطة (أو كانت، أو تطلب الربط) بإحدى سيارات المستخدم الحالي.
create or replace function public.is_workshop_of_my_vehicle(ws_id uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.workshop_links l
    join public.vehicles v on v.id = l.vehicle_id
    where l.workshop_id = ws_id and v.owner_id = auth.uid()
  );
$$;

-- نص المكافأة كما يعرضه التطبيق (LoyaltyRule.rewardSummary).
create or replace function public.reward_label(r public.loyalty_rules)
returns text
language sql immutable
as $$
  select case r.reward_type
    when 'percentage_discount' then 'خصم ' || trim_scale(coalesce(r.discount_value, 0))::text || '%'
    when 'fixed_discount' then 'خصم ' || trim_scale(coalesce(r.discount_value, 0))::text || ' د.ل'
    else coalesce(nullif(trim(r.gift_title), ''), 'هدية مجانية')
  end;
$$;

-- يرقّم الزيارات المحتسبة لسيارة عند ورشة، ويصرف المكافآت المستحقة.
-- يُستدعى بعد إضافة زيارة محتسبة، أو بعد موافقة الزبون على الورشة.
create or replace function public.count_visit(p_visit_id uuid)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v public.loyalty_visits;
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

  select count(*) + 1 into v_number
  from public.loyalty_visits
  where vehicle_id = v.vehicle_id and workshop_id = v.workshop_id
    and counted and visit_number is not null;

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
-- 3) تسجيل تغييرة من الورشة
-- ============================================================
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
  p_next_interval_months  int default null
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
begin
  if v_ws is null then
    raise exception 'workshop_not_active' using errcode = '42501';
  end if;
  if p_odometer_km is null or p_odometer_km < 0 then
    raise exception 'invalid_odometer' using errcode = '22023';
  end if;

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
    (p_log_id, p_vehicle_id, v_ws, v_ws_name, 'oil_change', p_performed_on,
     p_odometer_km, coalesce(p_oil_brand, ''), coalesce(p_oil_viscosity, ''),
     coalesce(p_oil_filter, false), coalesce(p_air_filter, false),
     coalesce(p_notes, ''), p_cost_lyd, auth.uid());

  insert into public.odometer_readings (vehicle_id, reading_km, source, recorded_by)
  values (p_vehicle_id, p_odometer_km, 'workshop', auth.uid());

  -- التغييرة الأحدث فقط تحرّك موعد التغييرة القادمة.
  update public.vehicles set
    last_change_date = p_performed_on,
    last_change_odometer_km = p_odometer_km,
    oil_brand = coalesce(nullif(p_oil_brand, ''), oil_brand),
    oil_viscosity = coalesce(nullif(p_oil_viscosity, ''), oil_viscosity),
    interval_km = coalesce(p_next_interval_km, interval_km),
    interval_months = coalesce(p_next_interval_months, interval_months)
  where id = p_vehicle_id
    and (last_change_date is null or last_change_date <= p_performed_on);

  insert into public.loyalty_visits (workshop_id, vehicle_id, link_id, maintenance_log_id)
  values (v_ws, p_vehicle_id, v_link.id, p_log_id)
  returning id into v_visit_id;

  if v_link.status = 'active' then
    v_counted := public.count_visit(v_visit_id);
  end if;

  return jsonb_build_object(
    'log_id', p_log_id, 'link_status', v_link.status,
    'visit_number', v_counted -> 'visit_number',
    'rewards', coalesce(v_counted -> 'rewards', '[]'::jsonb));
end;
$$;

-- ============================================================
-- 4) موافقة الزبون على ورشة جديدة أو رفضها
-- ============================================================
create or replace function public.respond_workshop_change(
  p_link_id uuid,
  p_approve boolean,
  p_reason  text default ''
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_link  public.workshop_links;
  v_visit uuid;
  v_counted jsonb := '[]'::jsonb;
begin
  select * into v_link from public.workshop_links
  where id = p_link_id for update;
  if not found or not public.owns_vehicle(v_link.vehicle_id) then
    raise exception 'link_not_found' using errcode = 'P0002';
  end if;
  if v_link.status <> 'pending' then
    return jsonb_build_object('link_status', v_link.status);
  end if;

  if not p_approve then
    update public.workshop_links
    set status = 'ended', decided_at = now(), change_reason = coalesce(p_reason, '')
    where id = p_link_id;
    -- زيارات الورشة المرفوضة تبقى في سجل الصيانة دون ولاء.
    return jsonb_build_object('link_status', 'ended');
  end if;

  update public.workshop_links
  set status = 'ended', decided_at = now(), change_reason = coalesce(p_reason, '')
  where vehicle_id = v_link.vehicle_id and status = 'active';

  update public.workshop_links
  set status = 'active', decided_at = now(), change_reason = coalesce(p_reason, '')
  where id = p_link_id;

  -- الزيارات المؤجلة تُحتسب الآن، بالترتيب.
  for v_visit in
    select lv.id from public.loyalty_visits lv
    join public.maintenance_logs m on m.id = lv.maintenance_log_id
    where lv.link_id = p_link_id and not lv.counted
    order by m.performed_on, lv.created_at
  loop
    v_counted := v_counted || jsonb_build_array(public.count_visit(v_visit));
  end loop;

  insert into public.app_events (event_name, user_id, properties)
  values ('workshop_change_approved', auth.uid(),
          jsonb_build_object('car_id', v_link.vehicle_id,
                             'workshop_id', v_link.workshop_id,
                             'reason', coalesce(p_reason, '')));

  return jsonb_build_object('link_status', 'active', 'visits', v_counted);
end;
$$;

-- ============================================================
-- 5) RLS
-- ============================================================
alter table public.workshop_links     enable row level security;
alter table public.loyalty_rules      enable row level security;
alter table public.loyalty_visits     enable row level security;
alter table public.reward_redemptions enable row level security;
alter table public.reviews            enable row level security;

drop policy if exists links_select on public.workshop_links;
create policy links_select on public.workshop_links for select using (
  public.owns_vehicle(vehicle_id) or workshop_id = public.my_workshop_id() or public.is_admin()
);

-- القواعد يراها الزبائن (لبطاقة الولاء)، وتديرها الورشة نفسها.
drop policy if exists rules_select on public.loyalty_rules;
create policy rules_select on public.loyalty_rules for select using (true);
drop policy if exists rules_owner_write on public.loyalty_rules;
create policy rules_owner_write on public.loyalty_rules for all
  using (workshop_id = public.my_workshop_id())
  with check (workshop_id = public.my_workshop_id());

drop policy if exists visits_select on public.loyalty_visits;
create policy visits_select on public.loyalty_visits for select using (
  public.owns_vehicle(vehicle_id) or workshop_id = public.my_workshop_id() or public.is_admin()
);
drop policy if exists redemptions_select on public.reward_redemptions;
create policy redemptions_select on public.reward_redemptions for select using (
  public.owns_vehicle(vehicle_id) or workshop_id = public.my_workshop_id() or public.is_admin()
);

-- الزبون يقيّم ورشة زارها فقط.
drop policy if exists reviews_select on public.reviews;
create policy reviews_select on public.reviews for select using (
  author_id = auth.uid() or workshop_id = public.my_workshop_id() or public.is_admin()
);
drop policy if exists reviews_author_insert on public.reviews;
create policy reviews_author_insert on public.reviews for insert with check (
  author_id = auth.uid()
  and exists (
    select 1 from public.workshop_links l
    join public.vehicles v on v.id = l.vehicle_id
    where l.workshop_id = reviews.workshop_id and v.owner_id = auth.uid()
      and l.status in ('active', 'ended')
  )
);
drop policy if exists reviews_author_update on public.reviews;
create policy reviews_author_update on public.reviews for update
  using (author_id = auth.uid()) with check (author_id = auth.uid());

-- الزبون يرى الورش المرتبطة بسياراته فقط (لصفحة «ورشتي» وطلب النقل)،
-- لا دليلاً بكل الورش.
drop policy if exists workshops_customer_select on public.workshops;
create policy workshops_customer_select on public.workshops for select
  using (public.is_workshop_of_my_vehicle(id));

-- الورشة ترى زبائنها المرتبطين بها الآن فقط، لا زبائن غيرها.
drop policy if exists vehicles_workshop_select on public.vehicles;
create policy vehicles_workshop_select on public.vehicles for select
  using (public.linked_to_my_workshop(id));
drop policy if exists odometer_workshop_select on public.odometer_readings;
create policy odometer_workshop_select on public.odometer_readings for select
  using (public.linked_to_my_workshop(vehicle_id));
drop policy if exists maintenance_workshop_select on public.maintenance_logs;
create policy maintenance_workshop_select on public.maintenance_logs for select
  using (workshop_id = public.my_workshop_id());
drop policy if exists profiles_workshop_select on public.profiles;
create policy profiles_workshop_select on public.profiles for select
  using (public.is_my_workshop_customer(id));

-- ============================================================
-- 6) الصلاحيات
-- ============================================================
revoke all on public.workshop_links, public.loyalty_visits,
  public.reward_redemptions, public.loyalty_rules, public.reviews
from anon, authenticated;

-- الربط والزيارات والمكافآت تُكتب عبر الدوال فقط.
grant select on public.workshop_links, public.loyalty_visits,
  public.reward_redemptions to authenticated;
grant select, insert, update, delete on public.loyalty_rules to authenticated;
grant select on public.reviews to authenticated;
grant insert (id, workshop_id, author_id, rating, comment),
      update (rating, comment, updated_at)
  on public.reviews to authenticated;

grant all on public.workshop_links, public.loyalty_visits,
  public.reward_redemptions, public.loyalty_rules, public.reviews
to service_role;

revoke execute on function public.count_visit(uuid) from public, anon, authenticated;
grant execute on function public.record_oil_change(uuid, uuid, int, date, text, text,
  boolean, boolean, text, numeric, int, int) to authenticated;
grant execute on function public.respond_workshop_change(uuid, boolean, text)
  to authenticated;
grant execute on function public.my_workshop_id(), public.my_active_workshop_id(),
  public.linked_to_my_workshop(uuid), public.is_my_workshop_customer(uuid),
  public.is_workshop_of_my_vehicle(uuid)
  to authenticated, service_role;
