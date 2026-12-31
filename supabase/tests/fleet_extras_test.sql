-- اختبار قسم المركبة والمشاركة والتسعير (0019). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000d1','d1@x','{"username":"ex_fleet","role":"fleet","company_name":"مكتب السلام","phone":"0916000001"}'),
 ('00000000-0000-0000-0000-0000000000d2','d2@x','{"username":"ex_driver","role":"customer","display_name":"علي","phone":"0916000002"}'),
 ('00000000-0000-0000-0000-0000000000d3','d3@x','{"username":"ex_other","role":"customer","phone":"0916000003"}'),
 ('00000000-0000-0000-0000-0000000000d4','d4@x','{"username":"ex_boss","role":"customer","phone":"0916000004"}');
update profiles set role = 'admin' where username = 'ex_boss';

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d1';
insert into vehicles (id, owner_id, make, model, nickname, group_label)
  values ('00000000-0000-0000-0000-00000000d0a1', auth.uid(), 'تويوتا', 'هايلكس', 'مركبة 1', 'فرع بنغازي');
select pg_temp.check_that((select group_label from vehicles) = 'فرع بنغازي', 'المركبة تحفظ قسمها');
select pg_temp.check_that((select (add_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', ' EX_Driver '))->>'username') = 'ex_driver',
  'الصاحب يشارك المركبة باسم المستخدم');
select pg_temp.fails($$select add_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', 'nobody')$$, 'لا مستخدم غير موجود');
select pg_temp.fails($$select add_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', 'ex_fleet')$$, 'ولا الصاحب نفسه');
select pg_temp.fails($$select add_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', 'ex_boss')$$, 'ولا حساب الإدارة');
select pg_temp.check_that((select username from vehicle_editors_of('00000000-0000-0000-0000-00000000d0a1')) = 'ex_driver',
  'ويرى من شاركها معه');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select pg_temp.check_that((select count(*) from vehicles) = 1, 'المشارَك يرى المركبة');
select pg_temp.check_that((select owner_name from vehicles_shared_with_me()) = 'مكتب السلام', 'باسم الشركة');
insert into odometer_readings (vehicle_id, reading_km) values ('00000000-0000-0000-0000-00000000d0a1', 125000);
select pg_temp.check_that((select current_odometer_km from vehicles) = 125000, 'ويسجّل العداد');
insert into vehicle_expenses (vehicle_id, amount_lyd, category) values ('00000000-0000-0000-0000-00000000d0a1', 60, 'fuel');
insert into maintenance_logs (vehicle_id, kind, odometer_km) values ('00000000-0000-0000-0000-00000000d0a1', 'oil_change', 125000);
select pg_temp.check_that((select count(*) from vehicle_expenses) = 1 and (select count(*) from maintenance_logs) = 1,
  'والمصاريف وتغيير الزيت');
update vehicles set nickname = 'غيّرتها' where id = '00000000-0000-0000-0000-00000000d0a1';
select pg_temp.check_that((select nickname from vehicles) = 'مركبة 1', 'ولا يغيّر بيانات المركبة');
delete from vehicle_expenses;
select pg_temp.check_that((select count(*) from vehicle_expenses) = 1, 'ولا يحذف المصاريف');
select pg_temp.fails($$select add_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', 'ex_other')$$,
  'ولا يشاركها مع غيره');
select pg_temp.fails($$insert into odometer_readings (vehicle_id, reading_km, source)
  values ('00000000-0000-0000-0000-00000000d0a1', 126000, 'workshop')$$, 'ولا ينتحل قراءة ورشة');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd, created_by)
  values ('00000000-0000-0000-0000-00000000d0a1', 1, '00000000-0000-0000-0000-0000000000d1')$$,
  'ولا يسجّل مصروفاً باسم غيره');
select pg_temp.fails($$select * from vehicle_editors_of('00000000-0000-0000-0000-00000000d0a1')$$,
  'ولا يرى قائمة المشاركين');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d3';
select pg_temp.check_that((select count(*) from vehicles) = 0, 'غير المشارَك لا يرى المركبة');
select pg_temp.fails($$insert into odometer_readings (vehicle_id, reading_km)
  values ('00000000-0000-0000-0000-00000000d0a1', 130000)$$, 'ولا يسجّل عليها');
select pg_temp.check_that((select count(*) from vehicles_shared_with_me()) = 0, 'ولا تظهر في المشتركة معه');

-- المشارَك يترك المركبة.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d2';
select remove_vehicle_editor('00000000-0000-0000-0000-00000000d0a1', auth.uid());
select pg_temp.check_that((select count(*) from vehicles) = 0, 'بعد تركها لا يراها');

-- التسعير: فارغ، يقرؤه الجميع، والإدارة وحدها تعدّله.
select pg_temp.check_that((select price_per_vehicle_lyd is null and monthly_minimum_lyd is null from fleet_pricing),
  'التسعير فارغ حتى تُحدَّد الأسعار');
update fleet_pricing set price_per_vehicle_lyd = 1;
select pg_temp.check_that((select price_per_vehicle_lyd from fleet_pricing) is null, 'غير الإدارة لا يغيّر السعر');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000d4';
update fleet_pricing set price_per_vehicle_lyd = 12.5, monthly_minimum_lyd = 50;
select pg_temp.check_that((select price_per_vehicle_lyd from fleet_pricing) = 12.5, 'الإدارة تضبط السعر');
select pg_temp.fails($$insert into fleet_pricing (id) values (2)$$, 'صف واحد فقط');
reset role;
