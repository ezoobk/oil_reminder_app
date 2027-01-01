-- اختبار ملف الورشة (0010). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000c1','pc@x','{"username":"prof_cust","role":"customer","phone":"0920000101"}'),
 ('00000000-0000-0000-0000-0000000000c9','pw@x','{"username":"prof_shop","role":"workshop","shop_name":"ورشة الملف","phone":"0920000102"}'),
 ('00000000-0000-0000-0000-0000000000c8','po@x','{"username":"prof_other","role":"workshop","shop_name":"ورشة أخرى","phone":"0920000103"}');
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
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c9';
update workshops set phone = '0921111111', address = 'شارع عمر المختار',
  working_hours = 'يومياً 9 ص - 9 م', description = 'زيوت أصلية',
  logo_url = 'https://example.test/logo.jpg';
select pg_temp.check_that((select working_hours from workshops where shop_name = 'ورشة الملف') = 'يومياً 9 ص - 9 م',
  'الورشة تحفظ ساعات العمل');
update workshops set status = 'active';
select pg_temp.fails($$update workshops set status = 'pending'$$, 'لا تغيّر الورشة حالتها');
select pg_temp.fails($$update workshops set description = repeat('x', 501)$$, 'الوصف الطويل مرفوض');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c8';
update workshops set description = 'محاولة' where shop_name = 'ورشة الملف';
reset role;
select pg_temp.check_that((select description from workshops where shop_name = 'ورشة الملف') = 'زيوت أصلية',
  'ورشة لا تعدّل ملف ورشة أخرى');

-- الزبون يرى الملف بعد ربط سيارته بالورشة.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into vehicles (id, owner_id, make) values ('32000000-0000-0000-0000-000000000001', auth.uid(), 'كيا');
select pg_temp.check_that((select count(*) from workshops) = 0, 'قبل الربط لا يرى الزبون الورشة');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c9';
select record_oil_change('42000000-0000-0000-0000-000000000001', '32000000-0000-0000-0000-000000000001', 1000);
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select pg_temp.check_that(
  (select working_hours || ' / ' || logo_url from workshops) = 'يومياً 9 ص - 9 م / https://example.test/logo.jpg',
  'بعد الربط يرى الزبون ساعات العمل والشعار');
reset role;
