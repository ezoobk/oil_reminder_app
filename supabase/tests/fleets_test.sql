-- اختبار حسابات الأساطيل ومصاريف المركبات (0017). على قاعدة فارغة بعد كل الهجرات.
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
 ('00000000-0000-0000-0000-0000000000f1','f1@x','{"username":"fl_one","role":"fleet","company_name":"مكتب النجمة","display_name":"المدير","phone":"0914000001","city":"طرابلس"}'),
 ('00000000-0000-0000-0000-0000000000f2','f2@x','{"username":"fl_two","role":"fleet","phone":"0914000002"}'),
 ('00000000-0000-0000-0000-0000000000f3','f3@x','{"username":"fl_cust","role":"customer","phone":"0914000003"}'),
 ('00000000-0000-0000-0000-0000000000f4','f4@x','{"username":"fl_admin","role":"admin","phone":"0914000004"}');

select pg_temp.check_that((select role from profiles where username = 'fl_one') = 'fleet', 'حساب أسطول بدور fleet');
select pg_temp.check_that((select company_name from fleets f join profiles p on p.id = f.owner_id where p.username = 'fl_one') = 'مكتب النجمة',
  'والشركة أُنشئت باسمها');
select pg_temp.check_that((select company_name from fleets where owner_id = '00000000-0000-0000-0000-0000000000f2') = 'أسطولي',
  'واسم افتراضي إن لم يُكتب');
select pg_temp.check_that((select status from fleets where owner_id = '00000000-0000-0000-0000-0000000000f1') = 'active',
  'الأسطول نشط من البداية');
select pg_temp.check_that((select role from profiles where username = 'fl_admin') = 'customer', 'لا مسؤول من التسجيل');
select pg_temp.check_that(not exists (select 1 from fleets where owner_id = '00000000-0000-0000-0000-0000000000f3'),
  'الزبون بلا شركة');

insert into vehicles (id, owner_id, make, model, nickname) values
 ('00000000-0000-0000-0000-00000000f0a1','00000000-0000-0000-0000-0000000000f1','تويوتا','هايلكس','مركبة 1'),
 ('00000000-0000-0000-0000-00000000f0b1','00000000-0000-0000-0000-0000000000f2','كيا','ريو','مركبة أ');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
select pg_temp.check_that((select count(*) from fleets) = 1, 'المدير يرى شركته فقط');
select pg_temp.check_that((select count(*) from vehicles) = 1, 'ومركباته فقط');
insert into vehicle_expenses (vehicle_id, category, amount_lyd, odometer_km, description, vendor)
  values ('00000000-0000-0000-0000-00000000f0a1', 'tires', 850.5, 124772, 'إطارات أمامية', 'محل الإطارات');
select pg_temp.check_that((select created_by from vehicle_expenses) = '00000000-0000-0000-0000-0000000000f1',
  'المصروف محفوظ باسم من سجّله');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd)
  values ('00000000-0000-0000-0000-00000000f0b1', 10)$$, 'لا مصروف على مركبة أسطول آخر');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd)
  values ('00000000-0000-0000-0000-00000000f0a1', -1)$$, 'ولا مبلغ سالب');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd, category)
  values ('00000000-0000-0000-0000-00000000f0a1', 1, 'party')$$, 'ولا نوع غير معروف');
select pg_temp.fails($$insert into vehicle_expenses (vehicle_id, amount_lyd, odometer_km)
  values ('00000000-0000-0000-0000-00000000f0a1', 1, 117000100)$$, 'ولا عداد غير منطقي');
update fleets set company_name = 'مكتب النجمة للتأجير' where owner_id = auth.uid();
select pg_temp.check_that((select company_name from fleets) = 'مكتب النجمة للتأجير', 'المدير يعدّل اسم شركته');
select pg_temp.fails($$update fleets set status = 'suspended' where owner_id = auth.uid()$$, 'ولا يغيّر حالتها');
select pg_temp.fails($$update profiles set role = 'workshop' where id = auth.uid()$$, 'ولا دوره');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f2';
select pg_temp.check_that((select count(*) from vehicle_expenses) = 0, 'أسطول آخر لا يرى المصاريف');
select pg_temp.check_that(not exists (select 1 from fleets where company_name like 'مكتب النجمة%'), 'ولا الشركة');
reset role;

delete from vehicles where id = '00000000-0000-0000-0000-00000000f0a1';
select pg_temp.check_that((select count(*) from vehicle_expenses) = 0, 'حذف المركبة يحذف مصاريفها');
delete from auth.users where id = '00000000-0000-0000-0000-0000000000f2';
select pg_temp.check_that(not exists (select 1 from fleets where owner_id = '00000000-0000-0000-0000-0000000000f2'),
  'وحذف الحساب يحذف الشركة');
