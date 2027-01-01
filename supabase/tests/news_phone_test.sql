-- اختبار الأخبار وبحث الهاتف (0015). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000c5','na@x','{"username":"news_admin","role":"customer","phone":"0920000110"}'),
 ('00000000-0000-0000-0000-0000000000c6','nc@x','{"username":"phone_cust","role":"customer","phone":"+218 91 234 5678"}'),
 ('00000000-0000-0000-0000-0000000000c7','nw@x','{"username":"phone_shop","role":"workshop","shop_name":"ورشة الهاتف","phone":"0920000111"}'),
 ('00000000-0000-0000-0000-0000000000c8','np@x','{"username":"phone_pend","role":"workshop","shop_name":"ورشة تنتظر","phone":"0920000112"}');
update profiles set role = 'admin' where username = 'news_admin';
update profiles set phone = '+218 91 234 5678' where username = 'phone_cust';
update workshops set status = 'active' where shop_name = 'ورشة الهاتف';

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

-- ===== الأخبار =====
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c5';
insert into platform_news (title, summary) values ('خبر منشور', 'ملخص');
insert into platform_news (title, is_published) values ('مسودة', false);
insert into platform_news (title, published_at) values ('مجدول', now() + interval '2 days');
select pg_temp.check_that((select count(*) from platform_news) = 3, 'المدير يرى كل الأخبار');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c6';
select pg_temp.check_that((select count(*) from platform_news) = 1, 'الزبون يرى المنشور فقط');
select pg_temp.check_that((select title from platform_news) = 'خبر منشور', 'وهو الخبر المنشور');
select pg_temp.fails($$insert into platform_news (title) values ('خبر من زبون')$$, 'الزبون لا يضيف خبراً');
update platform_news set title = 'تعديل' where true;
reset role;
select pg_temp.check_that((select count(*) from platform_news where title = 'تعديل') = 0, 'ولا يعدّل خبراً');

-- ===== بحث الهاتف =====
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c6';
insert into vehicles (id, owner_id, make, model, plate_number, vin)
values ('35000000-0000-0000-0000-000000000001', auth.uid(), 'كيا', 'سيراتو', '777 ب', 'KNAFK4A60F5123456');

select pg_temp.check_that(normalize_phone('0912345678') = '218912345678', 'صيغة محلية تتوحّد');
select pg_temp.check_that(normalize_phone('00218 91-234-5678') = '218912345678', 'وصيغة دولية بصفرين');
select pg_temp.fails($$select find_customer_cars_by_phone('0912345678')$$, 'الزبون لا يبحث بالهاتف');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c7';
select pg_temp.check_that(jsonb_array_length(find_customer_cars_by_phone('0912345678')) = 1, 'الورشة تجد سيارة الزبون برقمه');
select pg_temp.check_that(
  (find_customer_cars_by_phone('091 234 5678') -> 0 ->> 'plate') = '777 ب', 'وتحصل على اللوحة');
select pg_temp.check_that(
  not ((find_customer_cars_by_phone('0912345678') -> 0) ?| array['vin', 'owner_id', 'username', 'phone', 'qr_token']),
  'بلا شاصي ولا حساب ولا رقم ولا رمز');
select pg_temp.check_that(jsonb_array_length(find_customer_cars_by_phone('0912345679')) = 0, 'رقم آخر لا يجد شيئاً');
select pg_temp.fails($$select find_customer_cars_by_phone('2345')$$, 'لا بحث بجزء من الرقم');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c8';
select pg_temp.fails($$select find_customer_cars_by_phone('0912345678')$$, 'ورشة تنتظر التفعيل لا تبحث');
reset role;
select pg_temp.check_that(
  (select count(*) from app_events where event_name = 'workshop_phone_lookup') >= 4, 'كل بحث مسجّل');
select pg_temp.check_that(
  (select count(*) from app_events where event_name = 'workshop_phone_lookup'
     and properties::text like '%912345678%') = 0, 'دون حفظ الرقم نفسه');
