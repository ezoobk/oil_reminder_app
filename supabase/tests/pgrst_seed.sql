-- بذرة اختبار PostgREST (test/integration). لا تشغّلها على مشروع Supabase حقيقي.
create role authenticator login password 'pw' noinherit;
grant anon, authenticated to authenticator;
insert into auth.users (id, email, raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1','c1@x','{"username":"cust_one","role":"customer","display_name":"أحمد محمد","phone":"0912345678"}'),
 ('00000000-0000-0000-0000-0000000000b1','w1@x','{"username":"shop_one","role":"workshop","shop_name":"ورشة أ","phone":"0920000116"}'),
 ('00000000-0000-0000-0000-0000000000b2','w2@x','{"username":"shop_two","role":"workshop","shop_name":"ورشة ب","phone":"0920000117"}'),
 ('00000000-0000-0000-0000-0000000000e1','ad@x','{"username":"boss","role":"customer","phone":"0920000118"}');
update workshops set status='active';
update profiles set role='admin' where username='boss';
update profiles set display_name='أحمد محمد', phone='0912345678' where username='cust_one';
insert into vehicles (id, owner_id, make, model, manufacture_year, plate_number, nickname) values
 ('30000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-0000000000a1','تويوتا','كورولا',2021,'4821 أ ب ج','');
