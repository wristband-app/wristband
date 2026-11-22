-- push_tokens: APNs device tokens for Activity push notifications.
-- One row per device token. A token belongs to whoever registered it last, so a phone that
-- switches accounts stops getting the previous account's pushes. Rows go with the account
-- (cascade) and on sign-out (unregister_push_token).
-- Pushes are sent by the `send-push` edge function, triggered by a Database Webhook on
-- notifications INSERT (docs/launch/push.md). The function reads tokens with the service role.
create table public.push_tokens (
  token       text        primary key check (token ~ '^[0-9a-f]{64,200}$'),
  user_id     uuid        not null references public.profiles(id) on delete cascade,
  environment text        not null check (environment in ('sandbox', 'production')),
  updated_at  timestamptz not null default now()
);

create index push_tokens_user_idx on public.push_tokens (user_id);

-- Writes go through the two functions below; clients can see and remove their own rows.
revoke insert, update on public.push_tokens from anon, authenticated;
alter table public.push_tokens enable row level security;

create policy "push_tokens select own"
  on public.push_tokens for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy "push_tokens delete own"
  on public.push_tokens for delete
  to authenticated
  using (user_id = (select auth.uid()));

-- Upsert the caller's token. DEFINER so a token last registered by another account on the same
-- phone can be moved to the caller (that row is invisible to them under RLS).
create or replace function public.register_push_token(p_token text, p_environment text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'register_push_token: not signed in' using errcode = '42501';
  end if;
  insert into public.push_tokens (token, user_id, environment, updated_at)
  values (lower(p_token), v_uid, p_environment, now())
  on conflict (token) do update
    set user_id = excluded.user_id, environment = excluded.environment, updated_at = now();
end;
$$;

revoke all on function public.register_push_token(text, text) from public;
revoke execute on function public.register_push_token(text, text) from anon;
grant execute on function public.register_push_token(text, text) to authenticated;

-- Sign-out: stop pushes to this phone. Only removes the caller's own row.
create or replace function public.unregister_push_token(p_token text)
returns void
language sql
security invoker
set search_path = ''
as $$
  delete from public.push_tokens where token = lower(p_token) and user_id = (select auth.uid());
$$;

revoke all on function public.unregister_push_token(text) from public;
revoke execute on function public.unregister_push_token(text) from anon;
grant execute on function public.unregister_push_token(text) to authenticated;
