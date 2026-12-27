-- اختبار لوحة الإدارة. يُشغَّل على قاعدة فارغة بعد كل الهجرات. يتوقف عند أول خطأ.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000d1','a@x','{"username":"boss","role":"customer","phone":"0920000128"}'),
 ('00000000-0000-0000-0000-0000000000d2','w@x','{"username":"shop_x","role":"workshop","shop_name":"ورشة س","phone":"0920000129"}'),
 ('00000000-0000-0000-0000-0000000000d3','c@x','{"username":"cust_x","role":"customer","phone":"0920000130"}');
update profiles set role = 'admin' where username = 'boss';

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

set role authenticated;
-- ===== الورشة =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select pg_temp.check_that((select status from workshops) = 'pending', 'الورشة تبدأ بانتظار التفعيل');
select pg_temp.fails($$insert into subscription_plans (name, price_lyd, duration_days) values ('مجانية', 0, 9999)$$, 'الورشة لا تنشئ باقة');
select pg_temp.fails($$select pilot_metrics()$$, 'الورشة لا ترى المؤشرات');

-- ===== المسؤول =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
insert into subscription_plans (id, name, price_lyd, duration_days)
values ('70000000-0000-0000-0000-000000000001', 'ثلاثة أشهر', 150, 90),
       ('70000000-0000-0000-0000-000000000002', 'سنة', 500, 365);
update subscription_plans set price_lyd = 140 where name = 'ثلاثة أشهر';
select pg_temp.check_that((select price_lyd from subscription_plans where name='ثلاثة أشهر') = 140, 'المسؤول يعدّل الباقة');

select pg_temp.check_that(
  (select expires_on - starts_on from record_subscription_payment(
     (select id from workshops), '70000000-0000-0000-0000-000000000001', 140, 'cash', current_date)) = 89,
  'الدفعة تفعّل اشتراك 90 يوماً');
select pg_temp.check_that((select status from workshops) = 'active', 'الدفعة تفعّل الورشة');
-- تجديد مبكر يبدأ بعد نهاية الحالي، فلا تضيع أيام مدفوعة.
select pg_temp.check_that(
  (select starts_on from record_subscription_payment(
     (select id from workshops), '70000000-0000-0000-0000-000000000001', 140, 'transfer', current_date))
  = current_date + 90, 'التجديد المبكر يبدأ بعد نهاية الحالي');
select pg_temp.check_that((select count(*) from payments) = 2, 'كل دفعة مسجّلة');
select pg_temp.fails($$select record_subscription_payment((select id from workshops), '70000000-0000-0000-0000-000000000001', 10, 'card')$$, 'طريقة دفع غير معروفة مرفوضة');
select pg_temp.check_that((pilot_metrics() ->> 'paying_workshops')::int = 1, 'المؤشرات تعدّ الورش الدافعة');
select pg_temp.check_that((pilot_metrics() ->> 'active_subscriptions')::int = 1, 'المؤشرات تعدّ الاشتراكات النشطة');
select pg_temp.check_that((pilot_metrics() ->> 'customers')::int = 1, 'المؤشرات تعدّ الزبائن');
update workshops set status = 'suspended';
select pg_temp.check_that((select status from workshops) = 'suspended', 'المسؤول يوقف الورشة');

-- ===== الورشة ترى اشتراكها فقط =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select pg_temp.check_that((select count(*) from subscriptions) = 2, 'الورشة ترى اشتراكاتها');
select pg_temp.check_that((select count(*) from payments) = 2, 'الورشة ترى دفعاتها');
select pg_temp.fails($$select record_subscription_payment((select id from workshops), '70000000-0000-0000-0000-000000000001', 0, 'cash')$$, 'الورشة لا تسجّل دفعة لنفسها');

-- ===== زبون =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d3';
select pg_temp.check_that((select count(*) from payments) = 0, 'الزبون لا يرى الدفعات');
select pg_temp.check_that((select count(*) from subscription_plans) = 2, 'الباقات النشطة مرئية');
