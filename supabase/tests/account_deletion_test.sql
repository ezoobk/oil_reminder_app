-- اختبار حذف الحساب (0012). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000d7','dc@x','{"username":"del_cust","role":"customer","phone":"0920000113"}'),
 ('00000000-0000-0000-0000-0000000000d8','do@x','{"username":"del_other","role":"customer","phone":"0920000114"}'),
 ('00000000-0000-0000-0000-0000000000d9','dw@x','{"username":"del_shop","role":"workshop","shop_name":"ورشة الحذف","phone":"0920000115"}');
update workshops set status = 'active';

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d7';
insert into vehicles (id, owner_id, make) values ('33000000-0000-0000-0000-000000000001', auth.uid(), 'نيسان');
insert into odometer_readings (vehicle_id, reading_km, recorded_by) values ('33000000-0000-0000-0000-000000000001', 1000, auth.uid());
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d8';
insert into vehicles (id, owner_id, make) values ('33000000-0000-0000-0000-000000000002', auth.uid(), 'كيا');

-- الورشة تخدم السيارتين، ثم تحذف حسابها.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d9';
select record_oil_change('43000000-0000-0000-0000-000000000001', '33000000-0000-0000-0000-000000000001', 2000);
select record_oil_change('43000000-0000-0000-0000-000000000002', '33000000-0000-0000-0000-000000000002', 3000);
select delete_my_account();
reset role;
select pg_temp.check_that((select count(*) from workshops where shop_name = 'ورشة الحذف') = 0, 'حذف الورشة يحذف ورشتها');
select pg_temp.check_that((select count(*) from workshop_links) = 0, 'وروابطها بالسيارات');
select pg_temp.check_that((select count(*) from maintenance_logs) = 2, 'تغييرات الزيت تبقى في سجل الزبائن');
select pg_temp.check_that((select count(*) from maintenance_logs where workshop_id is null and created_by is null) = 2,
  'دون اسم الورشة المحذوفة أو كاتبها');
select pg_temp.check_that((select workshop_name from maintenance_logs limit 1) = 'ورشة الحذف', 'ويبقى اسم المكان كنص');

-- الزبون يحذف حسابه: سياراته وقراءاته وسجلاته تُحذف، ولا يُمسّ غيره.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d7';
select delete_my_account();
reset role;
select pg_temp.check_that((select count(*) from auth.users where id = '00000000-0000-0000-0000-0000000000d7') = 0, 'المستخدم محذوف');
select pg_temp.check_that((select count(*) from vehicles where id = '33000000-0000-0000-0000-000000000001') = 0, 'وسيارته');
select pg_temp.check_that((select count(*) from odometer_readings where vehicle_id = '33000000-0000-0000-0000-000000000001') = 0, 'وقراءاتها');
select pg_temp.check_that((select count(*) from maintenance_logs where vehicle_id = '33000000-0000-0000-0000-000000000001') = 0, 'وسجلها');
select pg_temp.check_that((select count(*) from vehicles where id = '33000000-0000-0000-0000-000000000002') = 1, 'سيارة زبون آخر باقية');
select pg_temp.check_that((select count(*) from app_events where event_name = 'account_deleted' and user_id is null) = 2,
  'الحذف يُسجَّل للقياس بلا هوية');

set role anon;
select pg_temp.fails($$select delete_my_account()$$, 'الزائر لا يستدعي الحذف');
reset role;
