-- اختبار رموز الأجهزة. على قاعدة فارغة بعد كل الهجرات.
\set ON_ERROR_STOP on
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000f1','p1@x','{"username":"push_one","role":"customer","phone":"0920000131"}'),
 ('00000000-0000-0000-0000-0000000000f2','p2@x','{"username":"push_two","role":"customer","phone":"0920000132"}');
create function pg_temp.check_that(ok boolean, label text) returns void language plpgsql as
$$ begin if ok is not true then raise exception 'FAILED: %', label; end if; raise notice 'ok: %', label; end $$;
create function pg_temp.fails(stmt text, label text) returns void language plpgsql as
$$ begin begin execute stmt; exception when others then raise notice 'ok: %', label; return; end; raise exception 'FAILED (allowed): %', label; end $$;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f1';
insert into device_tokens (token, user_id) values ('tok-1', auth.uid())
  on conflict (token) do update set user_id = excluded.user_id, updated_at = now();
select pg_temp.fails($$insert into device_tokens (token, user_id) values ('tok-x', '00000000-0000-0000-0000-0000000000f2')$$, 'لا يسجّل رمزاً لغيره');
set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000f2';
select pg_temp.check_that((select count(*) from device_tokens) = 0, 'لا يرى رموز غيره');
reset role;
select pg_temp.check_that((select count(*) from device_tokens) = 1, 'الرمز محفوظ');
