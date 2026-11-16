-- handle_new_user: AFTER INSERT ON auth.users trigger that seeds
-- public.profiles with a null username. SECURITY DEFINER with a pinned
-- search_path so it runs with its owner's privileges without opening a
-- search_path injection vector (Supabase security lint rule 0011).

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles (id)
  values (new.id)
  on conflict (id) do nothing;
  return new;
end;
$$;

-- Revoke default public execute; the trigger invokes the function as
-- its definer, not by caller. Keeps the attack surface tiny.
revoke all on function public.handle_new_user() from public;

create or replace trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();
