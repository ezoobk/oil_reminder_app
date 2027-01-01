-- عدّاد — ملف الورشة على الخادم (بعد 0009).
-- ما تعدّله الورشة في «الورشة» (الهاتف، العنوان، الموقع، ساعات العمل، الوصف،
-- الشعار) يُحفظ في صفها، فيراه زبائنها في «ورشتي».
-- صاحب الورشة يعدّل صفها مباشرة (السياسة workshops_update_owner في 0001
-- تمنعه من تغيير حالتها). آمن لإعادة التشغيل.

alter table public.workshops
  add column if not exists working_hours text not null default '',
  add column if not exists description   text not null default '',
  add column if not exists logo_url      text not null default '';

do $$ begin
  alter table public.workshops add constraint workshops_profile_length_check
    check (char_length(shop_name) between 1 and 80
           and char_length(working_hours) <= 120
           and char_length(description) <= 500
           and char_length(logo_url) <= 500);
exception when duplicate_object then null; end $$;

-- الشعار في Supabase Storage: مجلد لكل ورشة باسم معرّفها، قراءة عامة،
-- والكتابة لصاحب الورشة في مجلدها فقط. يُتخطّى على Postgres بلا Storage
-- (الاختبارات المحلية).
do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then
    raise notice 'storage schema missing: logo bucket skipped';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('workshop-logos', 'workshop-logos', true, 1048576,
          array['image/jpeg', 'image/png', 'image/webp'])
  on conflict (id) do update set
    public = true,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

  -- رفع يستبدل الشعار القديم (upsert) يحتاج القراءة والإضافة والتعديل.
  execute 'drop policy if exists workshop_logos_select on storage.objects';
  execute 'drop policy if exists workshop_logos_insert on storage.objects';
  execute 'drop policy if exists workshop_logos_update on storage.objects';
  execute 'drop policy if exists workshop_logos_delete on storage.objects';
  execute $p$
    create policy workshop_logos_select on storage.objects for select to authenticated
    using (bucket_id = 'workshop-logos'
           and (storage.foldername(name))[1] = public.my_workshop_id()::text)
  $p$;
  execute $p$
    create policy workshop_logos_insert on storage.objects for insert to authenticated
    with check (bucket_id = 'workshop-logos'
                and (storage.foldername(name))[1] = public.my_workshop_id()::text)
  $p$;
  execute $p$
    create policy workshop_logos_update on storage.objects for update to authenticated
    using (bucket_id = 'workshop-logos'
           and (storage.foldername(name))[1] = public.my_workshop_id()::text)
  $p$;
  execute $p$
    create policy workshop_logos_delete on storage.objects for delete to authenticated
    using (bucket_id = 'workshop-logos'
           and (storage.foldername(name))[1] = public.my_workshop_id()::text)
  $p$;
end $$;
