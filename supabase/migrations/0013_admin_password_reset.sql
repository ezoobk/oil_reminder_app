-- عدّاد — كلمة مرور مؤقتة يضعها المدير لمن نسي كلمته (بعد 0012).
-- الحسابات تعمل ببريد وهمي لا يستقبل رسائل، فلا استعادة بالبريد. يتصل
-- المستخدم بالإدارة، فيضع المدير كلمة مؤقتة من لوحة الإدارة، ثم يغيّرها
-- المستخدم من «تغيير كلمة المرور». الجلسات المفتوحة للمستخدم تُغلق.
-- آمن لإعادة التشغيل.

create extension if not exists pgcrypto with schema extensions;

create or replace function public.admin_set_password(
  p_user_id  uuid,
  p_password text
)
returns jsonb
language plpgsql security definer set search_path = public, extensions
as $$
declare
  v_username text;
begin
  if not public.is_admin() then
    raise exception 'admin_only' using errcode = '42501';
  end if;
  if p_password is null or char_length(p_password) < 8 then
    raise exception 'weak_password' using errcode = '22023';
  end if;
  select username into v_username from public.profiles
  where id = p_user_id and role <> 'admin';
  if not found then
    -- لا يُستعمل مع حسابات المديرين: يغيّر المدير كلمته بنفسه.
    raise exception 'user_not_found' using errcode = 'P0002';
  end if;

  update auth.users
  set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')),
      updated_at = now()
  where id = p_user_id;

  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1' using p_user_id;
  end if;

  insert into public.app_events (event_name, user_id, properties)
  values ('admin_password_reset', auth.uid(),
          jsonb_build_object('target_user_id', p_user_id, 'target_username', v_username));
  return jsonb_build_object('username', v_username);
end;
$$;

revoke execute on function public.admin_set_password(uuid, text) from public, anon;
grant execute on function public.admin_set_password(uuid, text) to authenticated;
