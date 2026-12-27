-- اختبار الصلاحيات والمزامنة. يتوقف عند أول خطأ.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a','a@x','{"username":"user_a","role":"customer","phone":"0920000133"}'),
 ('00000000-0000-0000-0000-00000000000b','b@x','{"username":"user_b","role":"admin","phone":"0920000134"}'),
 ('00000000-0000-0000-0000-00000000000c','c@x','{"username":"shop_c","role":"workshop","shop_name":"ورشة ج","phone":"0920000135"}');

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.denied(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when insufficient_privilege then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

select pg_temp.check_that((select role from profiles where username='user_b')='customer','لا يمكن طلب دور admin عند التسجيل');

-- ===== الزبون أ =====
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000a';

select pg_temp.check_that((select count(*) from profiles)=1,'يرى حسابه فقط');
update profiles set display_name='أ' where id=auth.uid();
select pg_temp.denied($$update profiles set role='admin' where id=auth.uid()$$,'لا يغيّر دوره');

insert into vehicles (id, owner_id, make) values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'تويوتا')
  on conflict (id) do update set id=excluded.id, owner_id=excluded.owner_id, make=excluded.make;
insert into odometer_readings (id, vehicle_id, reading_km, recorded_at) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001',50000, now()-interval '10 days');
-- وصول متأخر لقراءة أقل لا يُنقص العداد
insert into odometer_readings (id, vehicle_id, reading_km, recorded_at) values
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',51000, now()-interval '5 days'),
 ('20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000001',50500, now()-interval '7 days');
select pg_temp.check_that((select current_odometer_km from vehicles)=51000,'القراءة الأعلى تفوز');
-- إعادة الإرسال لا تكرر
insert into odometer_readings (id, vehicle_id, reading_km) values
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001',51000) on conflict (id) do nothing;
select pg_temp.check_that((select count(*) from odometer_readings)=3,'إعادة إرسال القراءة لا تكررها');
-- خطأ كتابة ثم تصحيح، ثم قراءة أقدم من التصحيح تصل متأخرة
insert into odometer_readings (vehicle_id, reading_km, recorded_at) values
 ('10000000-0000-0000-0000-000000000001',510000, now()-interval '4 days');
insert into odometer_readings (vehicle_id, reading_km, recorded_at, is_correction) values
 ('10000000-0000-0000-0000-000000000001',51200, now()-interval '3 days', true);
insert into odometer_readings (vehicle_id, reading_km, recorded_at) values
 ('10000000-0000-0000-0000-000000000001',400000, now()-interval '3 days 12 hours');
select pg_temp.check_that((select current_odometer_km from vehicles)=51200,'التصحيح يلغي ما قبله');
insert into odometer_readings (vehicle_id, reading_km, recorded_at) values
 ('10000000-0000-0000-0000-000000000001',51300, now()+interval '1 year');
select pg_temp.check_that((select odometer_updated_at from vehicles)<=now(),'ساعة الهاتف المتقدمة تُقيَّد');

select pg_temp.denied($$insert into odometer_readings (vehicle_id, reading_km, source) values ('10000000-0000-0000-0000-000000000001',1,'workshop')$$,'لا ينتحل قراءة ورشة');
select pg_temp.denied($$update odometer_readings set reading_km=1$$,'لا يعدّل القراءات');
select pg_temp.denied($$delete from vehicles$$,'لا حذف نهائي للسيارات');
select pg_temp.denied($$update vehicles set current_odometer_km=1$$,'لا يكتب العداد مباشرة');

insert into maintenance_logs (id, vehicle_id, kind, odometer_km, cost_lyd) values
 ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','oil_change',51200,120)
 on conflict (id) do update set id=excluded.id, vehicle_id=excluded.vehicle_id, kind=excluded.kind, cost_lyd=excluded.cost_lyd;
insert into maintenance_logs (id, vehicle_id, kind, odometer_km, cost_lyd) values
 ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','oil_change',51200,130)
 on conflict (id) do update set id=excluded.id, vehicle_id=excluded.vehicle_id, kind=excluded.kind, cost_lyd=excluded.cost_lyd;
select pg_temp.check_that((select cost_lyd from maintenance_logs)=130,'سجل الصيانة يُحدَّث دون تكرار');
select pg_temp.denied($$insert into maintenance_logs (vehicle_id, workshop_id) values ('10000000-0000-0000-0000-000000000001', gen_random_uuid())$$,'لا ينسب الصيانة إلى ورشة');

-- سيارة محذوفة لا يعيدها تعديل متأخر من هاتف آخر
update vehicles set deleted_at=now() where id='10000000-0000-0000-0000-000000000001';
insert into vehicles (id, owner_id, make) values ('10000000-0000-0000-0000-000000000001', auth.uid(), 'كيا')
  on conflict (id) do update set id=excluded.id, owner_id=excluded.owner_id, make=excluded.make;
select pg_temp.check_that((select deleted_at is not null from vehicles),'الحذف لا يُلغى بتعديل متأخر');

-- ===== الزبون ب =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000b';
select pg_temp.check_that((select count(*) from vehicles)=0,'زبون آخر لا يرى السيارة');
select pg_temp.check_that((select count(*) from odometer_readings)=0,'زبون آخر لا يرى القراءات');
select pg_temp.check_that((select count(*) from maintenance_logs)=0,'زبون آخر لا يرى الصيانة');
select pg_temp.denied($$insert into odometer_readings (vehicle_id, reading_km) values ('10000000-0000-0000-0000-000000000001',999999)$$,'زبون آخر لا يكتب قراءة');
select pg_temp.denied($$insert into vehicles (owner_id) values ('00000000-0000-0000-0000-00000000000a')$$,'لا يضيف سيارة لغيره');

-- ===== الورشة =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-00000000000c';
select pg_temp.check_that((select count(*) from workshops)=1,'الورشة ترى ورشتها');
select pg_temp.check_that((select count(*) from vehicles)=0,'الورشة لا ترى سيارات الزبائن');
select pg_temp.denied($$update workshops set status='active' where owner_id=auth.uid()$$,'الورشة لا تفعّل نفسها');

-- ===== الزائر =====
set role anon;
set request.jwt.claim.sub = '';
select pg_temp.denied($$select * from profiles$$,'الزائر لا يقرأ الحسابات');

-- ===== الأحداث =====
reset role;
select pg_temp.check_that((select count(*) from app_events where event_name='car_added')=1,'حدث car_added مرة واحدة');
select pg_temp.check_that((select count(*) from app_events where event_name='oil_change_logged')=1,'حدث oil_change_logged مرة واحدة');
select pg_temp.check_that((select count(*) from app_events where event_name='odometer_updated')=6,'القراءة الأولى لا تُحسب تحديثاً');
