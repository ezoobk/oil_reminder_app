-- اختبار إدارة الأساطيل وصورة الفاتورة (0018). على قاعدة فارغة بعد كل الهجرات.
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
 ('00000000-0000-0000-0000-0000000000e1','e1@x','{"username":"fa_fleet","role":"fleet","company_name":"مكتب الهلال","display_name":"سالم","phone":"0915000001","city":"بنغازي"}'),
 ('00000000-0000-0000-0000-0000000000e2','e2@x','{"username":"fa_boss","role":"customer","phone":"0915000002"}');
update profiles set role = 'admin' where username = 'fa_boss';
insert into vehicles (id, owner_id, make, model) values
 ('00000000-0000-0000-0000-00000000e0a1','00000000-0000-0000-0000-0000000000e1','تويوتا','كورولا'),
 ('00000000-0000-0000-0000-00000000e0a2','00000000-0000-0000-0000-0000000000e1','كيا','ريو');
update vehicles set deleted_at = now() where id = '00000000-0000-0000-0000-00000000e0a2';
insert into vehicle_expenses (vehicle_id, amount_lyd, category, spent_on) values
 ('00000000-0000-0000-0000-00000000e0a1', 120, 'fuel', current_date),
 ('00000000-0000-0000-0000-00000000e0a1', 900, 'tires', (date_trunc('month', current_date) - interval '1 day')::date);

set role authenticated;
-- الأسطول نفسه لا يرى القائمة ولا يغيّر حالته.
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select pg_temp.fails($$select * from admin_fleets()$$, 'غير المسؤول لا يرى قائمة الأساطيل');
select pg_temp.fails($$select admin_set_fleet_status((select id from fleets limit 1), 'active')$$,
  'ولا يغيّر الحالة');
insert into vehicle_expenses (vehicle_id, amount_lyd, receipt_path)
  values ('00000000-0000-0000-0000-00000000e0a1', 5, '00000000-0000-0000-0000-0000000000e1/r.jpg');
select pg_temp.check_that((select receipt_path from vehicle_expenses where amount_lyd = 5) like '%/r.jpg',
  'المصروف يحفظ مسار صورة الفاتورة');

-- المسؤول
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select pg_temp.check_that((select count(*) from admin_fleets()) = 1, 'المسؤول يرى الأسطول');
select pg_temp.check_that((select company_name || '|' || username || '|' || manager_name from admin_fleets())
  = 'مكتب الهلال|fa_fleet|سالم', 'باسمه ومديره');
select pg_temp.check_that((select vehicle_count from admin_fleets()) = 1, 'وعدد مركباته بلا المحذوفة');
select pg_temp.check_that((select spent_this_month from admin_fleets()) = 125, 'ومصاريف هذا الشهر فقط');
select pg_temp.fails($$select admin_set_fleet_status((select id from fleets limit 1), 'deleted')$$,
  'لا حالة غير معروفة');
select admin_set_fleet_status((select id from fleets limit 1), 'suspended');
select pg_temp.check_that((select status from admin_fleets()) = 'suspended', 'المسؤول يوقف الأسطول');

-- الأسطول الموقوف
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
select pg_temp.fails($$insert into vehicles (owner_id, make) values (auth.uid(), 'نيسان')$$,
  'الموقوف لا يضيف مركبة');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd)
  values ('00000000-0000-0000-0000-00000000e0a1', 1)$$, 'ولا مصروفاً');
-- المزامنة ترسل المركبة بـ upsert: التعديل يمرّ، والإضافة لا.
insert into vehicles (id, owner_id, make, nickname)
  values ('00000000-0000-0000-0000-00000000e0a1', auth.uid(), 'تويوتا', 'مركبة 1')
  on conflict (id) do update set nickname = excluded.nickname;
select pg_temp.check_that((select nickname from vehicles where id = '00000000-0000-0000-0000-00000000e0a1') = 'مركبة 1',
  'ويبقى يحدّث بيانات مركباته من المزامنة');
select pg_temp.check_that((select count(*) from vehicle_expenses) = 3, 'ويرى مصاريفه');
insert into vehicle_expenses (id, vehicle_id, amount_lyd)
  select id, vehicle_id, 6 from vehicle_expenses where amount_lyd = 5
  on conflict (id) do update set amount_lyd = excluded.amount_lyd;
select pg_temp.check_that(exists (select 1 from vehicle_expenses where amount_lyd = 6),
  'ويعدّل مصروفاً موجوداً');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e2';
select admin_set_fleet_status((select id from fleets limit 1), 'active');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e1';
insert into vehicle_expenses (vehicle_id, amount_lyd) values ('00000000-0000-0000-0000-00000000e0a1', 1);
select pg_temp.check_that((select count(*) from vehicle_expenses) = 4, 'بعد التفعيل يضيف من جديد');
reset role;

-- زبون عادي لا يتأثر بقيد الإيقاف.
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000e3','e3@x','{"username":"fa_cust","role":"customer","phone":"0915000003"}');
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000e3';
insert into vehicles (owner_id, make) values (auth.uid(), 'هوندا');
select pg_temp.check_that((select count(*) from vehicles) = 1, 'الزبون يضيف سيارته كالمعتاد');
reset role;
