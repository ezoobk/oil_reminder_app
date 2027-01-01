-- عدّاد — حذف المستخدم حسابه بنفسه (متطلب Google Play). بعد 0011.
-- التطبيق يحذف صور المستخدم من Storage أولاً، ثم يستدعي delete_my_account.
-- حذف الحساب يحذف بالتتابع: الملف الشخصي، والسيارات وقراءاتها وسجلاتها،
-- وورشة صاحب الورشة مع قواعدها وزياراتها وروابطها واشتراكاتها.
-- آمن لإعادة التشغيل.

-- سجلات كتبها هذا المستخدم على بيانات غيره (ورشة سجّلت تغييرة لسيارة زبون،
-- مدير سجّل دفعة) تبقى، ويُمحى اسم كاتبها فقط. بدون هذا يُرفض حذف الحساب.
alter table public.odometer_readings
  drop constraint if exists odometer_readings_recorded_by_fkey,
  add constraint odometer_readings_recorded_by_fkey
    foreign key (recorded_by) references public.profiles (id) on delete set null;
alter table public.maintenance_logs
  drop constraint if exists maintenance_logs_created_by_fkey,
  add constraint maintenance_logs_created_by_fkey
    foreign key (created_by) references public.profiles (id) on delete set null;
alter table public.subscriptions
  drop constraint if exists subscriptions_created_by_fkey,
  add constraint subscriptions_created_by_fkey
    foreign key (created_by) references public.profiles (id) on delete set null;
alter table public.payments
  drop constraint if exists payments_recorded_by_fkey,
  add constraint payments_recorded_by_fkey
    foreign key (recorded_by) references public.profiles (id) on delete set null;

create or replace function public.delete_my_account()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_uid  uuid := auth.uid();
  v_role text;
begin
  if v_uid is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  select role into v_role from public.profiles where id = v_uid;
  -- للقياس فقط، بلا هوية المستخدم.
  insert into public.app_events (event_name, user_id, properties)
  values ('account_deleted', null, jsonb_build_object('role', coalesce(v_role, '')));
  delete from auth.users where id = v_uid;
  return jsonb_build_object('deleted', true);
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
