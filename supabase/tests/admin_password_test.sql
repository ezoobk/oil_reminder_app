-- اختبار كلمة المرور المؤقتة (0013). على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a5','pa@x','{"username":"pw_admin","role":"customer","phone":"0920000107"}'),
 ('00000000-0000-0000-0000-0000000000a6','pc@x','{"username":"pw_cust","role":"customer","phone":"0920000108"}'),
 ('00000000-0000-0000-0000-0000000000a7','pb@x','{"username":"pw_admin2","role":"customer","phone":"0920000109"}');
update profiles set role = 'admin' where username in ('pw_admin', 'pw_admin2');
insert into auth.sessions (user_id) values ('00000000-0000-0000-0000-0000000000a6');

create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin
  begin execute stmt;
  exception when others then raise notice 'ok: %', label; return; end;
  raise exception 'FAILED (allowed): %', label;
end $$;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a6';
select pg_temp.fails($$select admin_set_password('00000000-0000-0000-0000-0000000000a6', 'Temp-1234')$$,
  'المستخدم العادي لا يضع كلمات مرور');

set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000a5';
select pg_temp.fails($$select admin_set_password('00000000-0000-0000-0000-0000000000a6', 'short')$$,
  'الكلمة القصيرة مرفوضة');
select pg_temp.fails($$select admin_set_password('00000000-0000-0000-0000-0000000000a7', 'Temp-1234')$$,
  'لا تُغيَّر كلمة مدير آخر');
select pg_temp.check_that(
  (select admin_set_password('00000000-0000-0000-0000-0000000000a6', 'Temp-1234') ->> 'username') = 'pw_cust',
  'المدير يضع كلمة مؤقتة لزبون');
reset role;
select pg_temp.check_that(
  (select encrypted_password = extensions.crypt('Temp-1234', encrypted_password)
   from auth.users where id = '00000000-0000-0000-0000-0000000000a6'),
  'الكلمة محفوظة مشفّرة بـ bcrypt وتطابق');
select pg_temp.check_that(
  (select encrypted_password like '$2a$%' from auth.users where id = '00000000-0000-0000-0000-0000000000a6'),
  'بصيغة يقبلها Supabase Auth');
select pg_temp.check_that((select count(*) from auth.sessions where user_id = '00000000-0000-0000-0000-0000000000a6') = 0,
  'جلسات المستخدم المفتوحة أُغلقت');
select pg_temp.check_that(
  (select count(*) from app_events where event_name = 'admin_password_reset'
     and user_id = '00000000-0000-0000-0000-0000000000a5') = 1,
  'العملية مسجّلة باسم المدير');
