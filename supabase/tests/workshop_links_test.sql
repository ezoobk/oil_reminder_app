-- اختبار الربط بالورشة والولاء والتقييمات. يُشغَّل على قاعدة فارغة بعد كل الهجرات.
-- يتوقف عند أول خطأ.
\set ON_ERROR_STOP on

insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1','c1@x','{"username":"cust_one","role":"customer","phone":"0920000123"}'),
 ('00000000-0000-0000-0000-0000000000a2','c2@x','{"username":"cust_two","role":"customer","phone":"0920000124"}'),
 ('00000000-0000-0000-0000-0000000000b1','w1@x','{"username":"shop_one","role":"workshop","shop_name":"ورشة أ","phone":"0920000125"}'),
 ('00000000-0000-0000-0000-0000000000b2','w2@x','{"username":"shop_two","role":"workshop","shop_name":"ورشة ب","phone":"0920000126"}'),
 ('00000000-0000-0000-0000-0000000000b3','w3@x','{"username":"shop_new","role":"workshop","shop_name":"ورشة جديدة","phone":"0920000127"}');

-- الإدارة تفعّل الورشتين الأوليين؛ الثالثة تبقى بانتظار الموافقة.
update workshops set status = 'active' where shop_name in ('ورشة أ', 'ورشة ب');

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;
create function pg_temp.ws(name text) returns uuid language sql as
$$ select id from workshops where shop_name = name $$;

-- ===== الزبونان يضيفان سيارتيهما =====
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
insert into vehicles (id, owner_id, make) values ('30000000-0000-0000-0000-000000000001', auth.uid(), 'تويوتا');
insert into odometer_readings (vehicle_id, reading_km) values ('30000000-0000-0000-0000-000000000001', 100000);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a2';
insert into vehicles (id, owner_id, make) values ('30000000-0000-0000-0000-000000000002', auth.uid(), 'كيا');

-- ===== الورشة أ: أول ورشة تصبح ورشة السيارة =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.check_that((select count(*) from vehicles) = 0, 'قبل الربط الورشة لا ترى السيارة');
insert into loyalty_rules (workshop_id, title, required_visits, is_recurring, reward_type, gift_title)
values (pg_temp.ws('ورشة أ'), 'هدية', 2, false, 'free_gift', 'فلتر زيت مجاني');
insert into loyalty_rules (workshop_id, title, required_visits, is_recurring, reward_type, discount_value)
values (pg_temp.ws('ورشة أ'), 'خصم', 3, true, 'percentage_discount', 10);
select pg_temp.fails($$insert into loyalty_rules (workshop_id, required_visits, reward_type) values ((select id from workshops where shop_name='ورشة ب'), 1, 'free_gift')$$,
  'لا تضع ورشة قواعد ورشة أخرى');

select pg_temp.check_that(
  (select record_oil_change('40000000-0000-0000-0000-000000000001', '30000000-0000-0000-0000-000000000001', 101000, current_date - 200)
   ->> 'link_status') = 'active', 'أول ورشة تُربط مباشرة');
select pg_temp.check_that((select count(*) from vehicles) = 1, 'بعد الربط الورشة ترى سيارة زبونها');
select pg_temp.check_that((select count(*) from profiles where username = 'cust_one') = 1, 'الورشة ترى اسم زبونها وهاتفه');
select pg_temp.check_that((select count(*) from profiles where username = 'cust_two') = 0, 'ولا ترى زبوناً ليس لها');

select pg_temp.check_that(
  (select record_oil_change('40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 106000, current_date - 100)
   -> 'rewards') = '["فلتر زيت مجاني"]'::jsonb, 'الزيارة الثانية تصرف الهدية');
-- إعادة الإرسال نفسها لا تكرر الزيارة ولا المكافأة.
select pg_temp.check_that(
  (select record_oil_change('40000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 106000, current_date - 100)
   ->> 'visit_number')::int = 2, 'إعادة الإرسال تعيد الزيارة نفسها');
select pg_temp.check_that((select count(*) from loyalty_visits) = 2, 'إعادة الإرسال لا تكرر الزيارة');
select pg_temp.check_that((select count(*) from reward_redemptions) = 1, 'إعادة الإرسال لا تكرر المكافأة');
select pg_temp.check_that((select current_odometer_km from vehicles) = 106000, 'قراءة الورشة تحدّث العداد');
select pg_temp.check_that((select last_change_odometer_km from vehicles) = 106000, 'آخر تغييرة تُحدَّث');
select pg_temp.fails($$insert into workshop_links (vehicle_id, workshop_id, status) values ('30000000-0000-0000-0000-000000000002', (select id from workshops where shop_name='ورشة أ'), 'active')$$,
  'الورشة لا تربط سيارة بنفسها مباشرة');
select pg_temp.fails($$select record_oil_change(gen_random_uuid(), '30000000-0000-0000-0000-000000000001', -1)$$,
  'قراءة سالبة مرفوضة');

-- ===== ورشة غير مفعّلة =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b3';
select pg_temp.fails($$select record_oil_change(gen_random_uuid(), '30000000-0000-0000-0000-000000000001', 107000)$$,
  'ورشة بانتظار التفعيل لا تسجّل');

-- ===== الورشة ب تمسح سيارة مربوطة بالورشة أ =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b2';
select pg_temp.check_that(
  (select record_oil_change('40000000-0000-0000-0000-000000000003', '30000000-0000-0000-0000-000000000001', 111000, current_date - 10)
   ->> 'link_status') = 'pending', 'ورشة ثانية تنتظر موافقة الزبون');
select pg_temp.check_that((select count(*) from vehicles) = 0, 'قبل الموافقة الورشة ب لا ترى السيارة');
select pg_temp.check_that((select count(*) from loyalty_visits where counted) = 0, 'زيارة الورشة ب لا تُحتسب قبل الموافقة');
select pg_temp.check_that((select count(*) from reward_redemptions) = 0, 'الورشة ب لا ترى مكافآت الورشة أ');

-- ===== الورشة أ لا ترى ما يخص الورشة ب =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.check_that((select count(*) from maintenance_logs) = 2, 'الورشة أ ترى تغييراتها فقط');
select pg_temp.check_that((select count(*) from workshop_links) = 1, 'الورشة أ لا ترى طلب الورشة ب');

-- ===== الزبون يوافق على الورشة ب =====
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a2';
select pg_temp.fails($$select respond_workshop_change((select id from workshop_links limit 1), true)$$,
  'زبون آخر لا يقرر عن سيارة غيره');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a1';
select pg_temp.check_that((select count(*) from workshop_links where status = 'pending') = 1, 'الزبون يرى الطلب المعلّق');
select pg_temp.check_that(
  (select respond_workshop_change((select id from workshop_links where status = 'pending'), true, 'السعر')
   ->> 'link_status') = 'active', 'الموافقة تنقل السيارة');
select pg_temp.check_that((select count(*) from workshop_links where status = 'active') = 1, 'ورشة نشطة واحدة فقط');
select pg_temp.check_that(
  (select visit_number from loyalty_visits where maintenance_log_id = '40000000-0000-0000-0000-000000000003') = 1,
  'الزيارة المؤجلة تُحتسب أولى عند الورشة ب');
select pg_temp.check_that((select count(*) from maintenance_logs) = 3, 'سجل الصيانة كامل لدى الزبون');
select pg_temp.check_that((select count(*) from workshops) = 2, 'الزبون يرى ورشتيه فقط، لا دليل الورش');

-- ===== التقييم الخاص =====
insert into reviews (workshop_id, author_id, rating, comment)
values (pg_temp.ws('ورشة أ'), auth.uid(), 4, 'خدمة سريعة');
select pg_temp.fails($$insert into reviews (workshop_id, author_id, rating) values ((select id from workshops where shop_name='ورشة جديدة'), auth.uid(), 1)$$,
  'لا يقيّم ورشة لم يزرها');
select pg_temp.fails($$insert into reviews (workshop_id, author_id, rating) values ((select id from workshops where shop_name='ورشة ب'), '00000000-0000-0000-0000-0000000000a2', 5)$$,
  'لا يكتب تقييماً باسم غيره');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b1';
select pg_temp.check_that((select count(*) from reviews) = 1, 'الورشة ترى تقييمها');
select pg_temp.check_that((select count(*) from vehicles) = 0, 'بعد النقل الورشة أ لا ترى السيارة');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b2';
select pg_temp.check_that((select count(*) from reviews) = 0, 'التقييم لا يصل لورشة أخرى');
select pg_temp.check_that((select count(*) from vehicles) = 1, 'بعد الموافقة الورشة ب ترى السيارة');

-- ===== الأحداث =====
reset role;
select pg_temp.check_that((select count(*) from app_events where event_name = 'workshop_joined') = 1, 'حدث workshop_joined');
select pg_temp.check_that((select count(*) from app_events where event_name = 'workshop_change_requested') = 1, 'حدث workshop_change_requested');
select pg_temp.check_that((select count(*) from app_events where event_name = 'workshop_change_approved') = 1, 'حدث workshop_change_approved');

-- ===== التذكير يعيد الزبون (0007) =====
-- الزبون وصله تذكير قبل 3 أيام، ثم سجّلت ورشته تغييرة.
insert into app_events (event_name, user_id, properties, created_at)
values ('reminder_sent', '00000000-0000-0000-0000-0000000000a1',
        '{"car_id":"30000000-0000-0000-0000-000000000001"}', now() - interval '3 days');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000b2';
select record_oil_change(gen_random_uuid(), '30000000-0000-0000-0000-000000000001', 116000);
select record_oil_change(gen_random_uuid(), '30000000-0000-0000-0000-000000000001', 117000);
reset role;
select pg_temp.check_that((select count(*) from app_events where event_name = 'reminder_returned') = 1,
  'العودة بعد التذكير تُسجّل مرة واحدة');
select pg_temp.check_that((select (properties ->> 'days_after_reminder')::int from app_events where event_name = 'reminder_returned') = 3,
  'العودة تسجّل عدد الأيام بعد التذكير');
