-- محاكاة الحد الأدنى من Supabase لاختبار الهجرات على Postgres محلي فارغ.
-- لا تشغّل هذا الملف على مشروع Supabase الحقيقي.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
create schema auth;
grant usage on schema auth to anon, authenticated, service_role;
create table auth.users (
  id uuid primary key default gen_random_uuid(),
  email text unique,
  raw_user_meta_data jsonb,
  encrypted_password text,
  updated_at timestamptz
);
create table auth.sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete cascade
);
-- Supabase keeps pgcrypto in the extensions schema.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
-- يقرأ المعرّف كما يرسله Supabase/PostgREST (request.jwt.claims) أو كما
-- تضبطه الاختبارات يدوياً (request.jwt.claim.sub).
create function auth.uid() returns uuid language sql stable as
$$ select coalesce(
     nullif(current_setting('request.jwt.claim.sub', true), ''),
     nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'
   )::uuid $$;
