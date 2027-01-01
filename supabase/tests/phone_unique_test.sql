-- اختبار الهاتف الإجباري وغير المكرّر (0016). على قاعدة فارغة بعد كل الهجرات.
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
 ('00000000-0000-0000-0000-0000000000b5','u1@x','{"username":"ph_one","role":"customer","phone":"0913000001"}');
select pg_temp.check_that((select phone_normalized from profiles where username = 'ph_one') = '218913000001',
  'الرقم محفوظ بصيغة موحّدة');
select pg_temp.fails($$insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b6','u2@x','{"username":"ph_none","role":"customer"}')$$,
  'لا حساب جديد بلا رقم');
select pg_temp.fails($$insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b7','u3@x','{"username":"ph_dup","role":"customer","phone":"+218 91 300 0001"}')$$,
  'ولا بنفس رقم حساب آخر بصيغة أخرى');
select pg_temp.fails($$insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b8','u4@x','{"username":"ph_shop","role":"workshop","shop_name":"ورشة","phone":"00218913000001"}')$$,
  'ولا لحساب ورشة بنفس الرقم');
select pg_temp.fails($$insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b9','u5@x','{"username":"ph_bad","role":"customer","phone":"123"}')$$,
  'ولا برقم ناقص');
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000ba','u6@x','{"username":"ph_two","role":"customer","phone":"0913000002"}');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000ba';
select pg_temp.fails($$update profiles set phone = '0913000001' where id = auth.uid()$$,
  'لا يغيّر رقمه إلى رقم حساب آخر');
select pg_temp.fails($$update profiles set phone = '' where id = auth.uid()$$, 'ولا يمسح رقمه');
update profiles set phone = '0913000003' where id = auth.uid();
select pg_temp.check_that((select phone_normalized from profiles where id = auth.uid()) = '218913000003',
  'ويغيّره إلى رقم جديد');
reset role;

-- حساب قديم بلا رقم (قبل هذا الترحيل) يعدّل اسمه، ثم يضيف رقمه.
alter table profiles disable trigger profiles_check_phone;
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000bb','u7@x','{"username":"ph_old","role":"customer"}');
alter table profiles enable trigger profiles_check_phone;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000bb';
update profiles set display_name = 'قديم' where id = auth.uid();
select pg_temp.check_that((select display_name from profiles where id = auth.uid()) = 'قديم',
  'الحساب القديم بلا رقم يعدّل اسمه');
update profiles set phone = '0913000004' where id = auth.uid();
select pg_temp.check_that((select phone from profiles where id = auth.uid()) = '0913000004', 'ثم يضيف رقمه');
reset role;
