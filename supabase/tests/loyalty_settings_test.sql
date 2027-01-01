-- اختبار إعدادات بطاقة الولاء (0009). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000e1','e1@x','{"username":"card_cust","role":"customer","phone":"0920000104"}'),
 ('00000000-0000-0000-0000-0000000000e2','e2@x','{"username":"card_other","role":"customer","phone":"0920000105"}'),
 ('00000000-0000-0000-0000-0000000000e9','e9@x','{"username":"card_shop","role":"workshop","shop_name":"ورشة البطاقة","phone":"0920000106"}');
update workshops set status = 'active' where shop_name = 'ورشة البطاقة';

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;
create function pg_temp.rec(log text, car text, km int, days int, kind text default 'oil_change')
returns jsonb language sql as
$$ select record_oil_change(log::uuid, car::uuid, km, current_date - days,
     'Total', '5W-30', true, false, '', null, 5000, 6, kind) $$;
create function pg_temp.num(j jsonb) returns int language sql as $$ select (j ->> 'visit_number')::int $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
insert into vehicles (id, owner_id, make) values
 ('31000000-0000-0000-0000-000000000001', auth.uid(), 'تويوتا'),
 ('31000000-0000-0000-0000-000000000002', auth.uid(), 'هيونداي');
select pg_temp.fails($$select set_loyalty_settings('per_car', 'any_service', null)$$,
  'الزبون لا يغيّر إعدادات ورشة');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e9';
select pg_temp.check_that(
  (select loyalty_scope || loyalty_counts from workshops) = 'per_caroil_change'
  and (select loyalty_expiry_months from workshops) is null,
  'الافتراضي: لكل سيارة، تغيير الزيت فقط، لا تسقط');
select pg_temp.fails($$select set_loyalty_settings('per_family', 'oil_change', null)$$, 'نطاق غير معروف مرفوض');
select pg_temp.fails($$select set_loyalty_settings('per_car', 'oil_change', 0)$$, 'مدة سقوط غير صالحة مرفوضة');

-- ===== تغيير الزيت فقط =====
select pg_temp.check_that(pg_temp.num(pg_temp.rec('41000000-0000-0000-0000-000000000001', '31000000-0000-0000-0000-000000000001', 50000, 400)) = 1,
  'تغيير زيت = الزيارة 1');
select pg_temp.check_that(pg_temp.rec('41000000-0000-0000-0000-000000000002', '31000000-0000-0000-0000-000000000001', 51000, 390, 'tires') ->> 'visit_number' is null,
  'خدمة إطارات لا تُعدّ زيارة حين تحتسب الورشة الزيت فقط');
select pg_temp.check_that((select kind from maintenance_logs where id = '41000000-0000-0000-0000-000000000002') = 'tires',
  'الخدمة محفوظة بنوعها');
select pg_temp.check_that((select oil_brand from maintenance_logs where id = '41000000-0000-0000-0000-000000000002') = '',
  'لا بيانات زيت لخدمة غير الزيت');
select pg_temp.check_that((select last_change_date from vehicles where id = '31000000-0000-0000-0000-000000000001') = current_date - 400,
  'خدمة غير الزيت لا تحرّك موعد التغييرة');
select pg_temp.check_that(pg_temp.rec('41000000-0000-0000-0000-000000000002', '31000000-0000-0000-0000-000000000001', 51000, 390, 'tires') ->> 'visit_number' is null,
  'إعادة إرسال خدمة غير محتسبة تبقى غير محتسبة');
select pg_temp.fails($$select pg_temp.rec('41000000-0000-0000-0000-0000000000ff', '31000000-0000-0000-0000-000000000001', 51000, 1, 'wash')$$,
  'نوع خدمة غير معروف مرفوض');

-- ===== أي خدمة =====
select set_loyalty_settings('per_car', 'any_service', null);
select pg_temp.check_that(pg_temp.num(pg_temp.rec('41000000-0000-0000-0000-000000000003', '31000000-0000-0000-0000-000000000001', 52000, 380, 'maintenance')) = 2,
  'مع «أي خدمة» الصيانة تُعدّ زيارة');

-- ===== لكل زبون =====
select set_loyalty_settings('per_customer', 'any_service', null);
select pg_temp.check_that(pg_temp.num(pg_temp.rec('41000000-0000-0000-0000-000000000004', '31000000-0000-0000-0000-000000000002', 9000, 370)) = 3,
  'لكل زبون: زيارة السيارة الثانية تكمل بطاقة الأولى');

-- ===== تسقط بعد 6 أشهر =====
select set_loyalty_settings('per_car', 'any_service', 6);
select pg_temp.check_that(pg_temp.num(pg_temp.rec('41000000-0000-0000-0000-000000000005', '31000000-0000-0000-0000-000000000001', 60000, 10)) = 1,
  'بعد سقوط الزيارات القديمة تبدأ البطاقة من 1');
select pg_temp.check_that(pg_temp.num(pg_temp.rec('41000000-0000-0000-0000-000000000006', '31000000-0000-0000-0000-000000000001', 61000, 5)) = 2,
  'والزيارات الحديثة تُحتسب');

-- ===== بطاقة الزبون =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select pg_temp.check_that(
  (select visits from my_loyalty_cards() where vehicle_id = '31000000-0000-0000-0000-000000000001') = 2,
  'الزبون يرى زيارتين على البطاقة الآن');
select pg_temp.check_that(
  (select loyalty_expiry_months from my_loyalty_cards() where vehicle_id = '31000000-0000-0000-0000-000000000001') = 6,
  'ويرى مدة السقوط');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e9';
select set_loyalty_settings('per_car', 'any_service', null);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select pg_temp.check_that(
  (select visits from my_loyalty_cards() where vehicle_id = '31000000-0000-0000-0000-000000000001') = 4,
  'بلا سقوط تعود كل الزيارات المحتسبة للسيارة');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select pg_temp.check_that((select count(*) from my_loyalty_cards()) = 0, 'زبون آخر لا يرى بطاقة غيره');
select pg_temp.fails($$select loyalty_count('00000000-0000-0000-0000-000000000000', '31000000-0000-0000-0000-000000000001', current_date)$$,
  'دالة العدّ الداخلية غير متاحة للمستخدمين');
reset role;
