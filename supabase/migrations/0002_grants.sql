-- عدّاد (Addad) — الهجرة الثانية: صلاحيات الوصول للجداول من التطبيق (Data API)
-- شغّلها بعد 0001_init.sql. تشغيلها مرة ثانية آمن.
--
-- منذ 30 مايو 2026 لا تفتح مشاريع Supabase الجديدة جداول public للتطبيق تلقائياً.
-- بدون هذه الصلاحيات يفشل الدخول بخطأ: permission denied for table profiles (42501).
-- الصلاحيات تحدد «أي عملية»، وسياسات RLS في 0001 تحدد «أي صفوف».

grant usage on schema public to authenticated, service_role;

-- نبدأ من الصفر: الزائر غير المسجّل (anon) لا يصل إلى أي جدول.
revoke all on
  public.profiles,
  public.workshops,
  public.vehicles,
  public.odometer_readings,
  public.maintenance_logs,
  public.app_events
from anon, authenticated;

-- الحساب: قراءة، وتعديل بيانات العرض فقط (لا الدور ولا اسم المستخدم).
grant select on public.profiles to authenticated;
grant update (display_name, phone, city) on public.profiles to authenticated;

-- الورشة: تُنشأ عند التسجيل فقط؛ تغيير الحالة تمنعه RLS إلا على المسؤول.
grant select, update on public.workshops to authenticated;

grant select, insert, update, delete on
  public.vehicles,
  public.odometer_readings,
  public.maintenance_logs
to authenticated;

-- الأحداث: إضافة، والقراءة للمسؤول فقط عبر RLS.
grant select, insert on public.app_events to authenticated;

grant all on
  public.profiles,
  public.workshops,
  public.vehicles,
  public.odometer_readings,
  public.maintenance_logs,
  public.app_events
to service_role;

-- دوال تستدعيها سياسات RLS.
grant execute on function public.is_admin() to authenticated, service_role;
grant execute on function public.owns_vehicle(uuid) to authenticated, service_role;
