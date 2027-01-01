-- اختبار رمز QR المعتم (0014). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000f5','qc@x','{"username":"qr_cust","role":"customer","phone":"0920000119"}'),
 ('00000000-0000-0000-0000-0000000000f6','qo@x','{"username":"qr_other","role":"customer","phone":"0920000120"}'),
 ('00000000-0000-0000-0000-0000000000f7','qw@x','{"username":"qr_shop","role":"workshop","shop_name":"ورشة الرمز","phone":"0920000121"}'),
 ('00000000-0000-0000-0000-0000000000f8','qp@x','{"username":"qr_pending","role":"workshop","shop_name":"ورشة بانتظار","phone":"0920000122"}');
update workshops set status = 'active' where shop_name = 'ورشة الرمز';

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f5';
insert into vehicles (id, owner_id, make, model, manufacture_year, plate_number, vin)
values ('34000000-0000-0000-0000-000000000001', auth.uid(), 'تويوتا', 'كورولا', 2021, '4821 أ', 'JTDBR32E720012345');
select pg_temp.check_that(
  (select qr_token ~ '^ADD-[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$' from vehicles),
  'السيارة الجديدة تأخذ رمزاً عشوائياً');
select pg_temp.fails($$update vehicles set qr_token = 'ADD-AAAA-AAAA'$$, 'لا يختار الزبون رمزه بنفسه');
create temp table t(token text);
grant all on t to authenticated;
insert into t select qr_token from vehicles;

-- ورشة مفعّلة تحوّل الرمز إلى اسم السيارة ولوحتها فقط.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f7';
select pg_temp.check_that(
  (select resolve_car_qr((select token from t)) ->> 'plate') = '4821 أ', 'الورشة تحصل على اللوحة');
select pg_temp.check_that(
  (select resolve_car_qr(lower((select token from t))) ->> 'vehicle_id') = '34000000-0000-0000-0000-000000000001',
  'والحروف الصغيرة تُقبل');
select pg_temp.check_that(
  not (select resolve_car_qr((select token from t)) ?| array['vin', 'owner_id', 'username', 'qr_token']),
  'بلا شاصي ولا صاحب الحساب');
select pg_temp.check_that(
  (select (resolve_car_qr((select token from t)) ->> 'linked_here')::boolean) = false, 'ويعرف أنها غير مربوطة به بعد');
select pg_temp.fails($$select resolve_car_qr('ADD-ZZZZ-ZZZZ')$$, 'رمز غير موجود مرفوض');
select pg_temp.fails($$select resolve_car_qr('{"carId":"x"}')$$, 'نص ليس رمزاً مرفوض');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f8';
select pg_temp.fails($$select resolve_car_qr((select token from t))$$, 'ورشة بانتظار التفعيل لا تحوّل الرموز');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f6';
select pg_temp.fails($$select resolve_car_qr((select token from t))$$, 'حساب زبون لا يرى شيئاً');
select pg_temp.fails($$select rotate_car_qr('34000000-0000-0000-0000-000000000001')$$, 'ولا يجدّد رمز سيارة غيره');
set role anon;
select pg_temp.fails($$select resolve_car_qr('ADD-AAAA-AAAA')$$, 'الزائر لا يحوّل الرموز');

-- التجديد يبطل القديم.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f5';
select pg_temp.check_that(
  (select rotate_car_qr('34000000-0000-0000-0000-000000000001')) <> (select token from t), 'التجديد يعطي رمزاً جديداً');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f7';
select pg_temp.fails($$select resolve_car_qr((select token from t))$$, 'والرمز القديم لم يعد يعمل');
reset role;
select pg_temp.check_that((select count(*) from vehicles where qr_token is null) = 0, 'كل السيارات لها رمز');
