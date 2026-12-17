-- عدّاد (Addad) — الهجرة الثامنة: رموز الأجهزة لإشعارات الخادم (FCM)
-- شغّلها بعد 0007_reminder_events.sql. تشغيلها مرة ثانية آمن.
--
-- التطبيق يحفظ رمز جهازه هنا بعد الدخول. دالة supabase/functions/notify
-- تقرأ الرموز (بمفتاح الخدمة) وترسل الإشعار. انظر README الدالة.

create table if not exists public.device_tokens (
  token       text primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  platform    text not null default 'android'
              check (platform in ('android', 'ios', 'web')),
  updated_at  timestamptz not null default now()
);
create index if not exists device_tokens_user_idx on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;

-- كل مستخدم يدير رموز أجهزته فقط. إن انتقل هاتف إلى حساب آخر، يحذف التطبيق
-- الرمز عند الخروج ثم يسجّله للحساب الجديد.
drop policy if exists device_tokens_own on public.device_tokens;
create policy device_tokens_own on public.device_tokens for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

revoke all on public.device_tokens from anon, authenticated;
grant select, insert, update, delete on public.device_tokens to authenticated;
grant all on public.device_tokens to service_role;
