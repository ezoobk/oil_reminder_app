-- عدّاد — صور الفاتورة والعداد (بعد 0010).
-- مخزن خاص car-photos: مجلد لكل مستخدم باسم معرّفه، لا يقرؤه ولا يكتب فيه
-- غيره. السجل يحفظ مسار الصورة في maintenance_logs.receipt_url أو
-- odometer_readings.photo_url، والتطبيق يطلب رابطاً مؤقتاً لعرضها.
-- يُتخطّى على Postgres بلا Storage (الاختبارات المحلية). آمن لإعادة التشغيل.

do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'storage') then
    raise notice 'storage schema missing: car-photos bucket skipped';
    return;
  end if;

  insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
  values ('car-photos', 'car-photos', false, 2097152,
          array['image/jpeg', 'image/png', 'image/webp'])
  on conflict (id) do update set
    public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

  execute 'drop policy if exists car_photos_select on storage.objects';
  execute 'drop policy if exists car_photos_insert on storage.objects';
  execute 'drop policy if exists car_photos_delete on storage.objects';
  execute $p$
    create policy car_photos_select on storage.objects for select to authenticated
    using (bucket_id = 'car-photos'
           and (storage.foldername(name))[1] = auth.uid()::text)
  $p$;
  execute $p$
    create policy car_photos_insert on storage.objects for insert to authenticated
    with check (bucket_id = 'car-photos'
                and (storage.foldername(name))[1] = auth.uid()::text)
  $p$;
  execute $p$
    create policy car_photos_delete on storage.objects for delete to authenticated
    using (bucket_id = 'car-photos'
           and (storage.foldername(name))[1] = auth.uid()::text)
  $p$;
end $$;
