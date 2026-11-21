-- delete_my_account: B20 Delete account (F10-05). Deletes the caller's auth.users row;
-- every user-owned table cascades from profiles (FK audit in the F10-05 spec, enforced by
-- the catalog guard in supabase/tests/rls_guard.sql).
-- No parameters: the only deletable user is auth.uid(). SECURITY DEFINER because
-- authenticated has no privileges on auth.users. Idempotent (0 rows on a repeat call).
-- If storage buckets are added later, delete the user's objects here too.
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'delete_my_account: not signed in' using errcode = '42501';
  end if;
  delete from auth.users where id = v_uid;
end;
$$;

-- Supabase default privileges grant EXECUTE to anon/authenticated by name, so revoking from
-- public is not enough: revoke anon explicitly, then grant authenticated only.
revoke all on function public.delete_my_account() from public;
revoke execute on function public.delete_my_account() from anon;
grant execute on function public.delete_my_account() to authenticated;
