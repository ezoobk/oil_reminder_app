-- عدّاد — رقم الهاتف إجباري، ولا يتكرر بين حسابين (بعد 0015).
-- الرقم يُوحَّد قبل المقارنة: 0912345678 و+218 91 234 5678 و00218912345678
-- رقم واحد (normalize_phone من 0015).
--
-- قبل التشغيل، تحقّق ألا يوجد رقم مكرّر (وإلا يتوقف هذا الترحيل ولا يغيّر شيئاً):
--   select public.normalize_phone(phone) as phone, count(*), string_agg(username, ', ')
--   from public.profiles where public.normalize_phone(phone) <> ''
--   group by 1 having count(*) > 1;
-- الحسابات الحالية بلا رقم تبقى كما هي، ويطلب منها التطبيق الرقم عند الدخول.
-- آمن لإعادة التشغيل.

do $$
declare
  v_dups text;
begin
  select string_agg(format('%s (%s)', p, names), '; ') into v_dups
  from (
    select public.normalize_phone(phone) as p, string_agg(username, ', ') as names
    from public.profiles
    where public.normalize_phone(phone) <> ''
    group by 1 having count(*) > 1
  ) d;
  if v_dups is not null then
    raise exception 'duplicate_phones: % — صحّح هذه الأرقام أولاً ثم أعد التشغيل', v_dups;
  end if;
end $$;

alter table public.profiles
  add column if not exists phone_normalized text
  generated always as (nullif(public.normalize_phone(phone), '')) stored;
create unique index if not exists profiles_phone_unique
  on public.profiles (phone_normalized);

-- إجباري عند إنشاء الحساب؛ وعند تغيير الرقم لا يُترك فارغاً. تعديل الاسم
-- أو المدينة لحساب قديم بلا رقم يبقى ممكناً.
create or replace function public.check_profile_phone()
returns trigger
language plpgsql
as $$
declare
  v text := public.normalize_phone(new.phone);
begin
  if tg_op = 'INSERT' or new.phone is distinct from old.phone then
    if v = '' then
      raise exception 'phone_required' using errcode = '23514';
    end if;
    if v !~ '^[0-9]{11,15}$' then
      raise exception 'invalid_phone' using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_check_phone on public.profiles;
create trigger profiles_check_phone before insert or update of phone on public.profiles
  for each row execute function public.check_profile_phone();
