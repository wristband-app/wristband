-- assign_wristband_serial: BEFORE INSERT trigger function that sets new.serial to
-- (max(serial) for this user) + 1, starting at 1. Advisory transaction lock
-- serialises concurrent inserts for the same user so two simultaneous inserts
-- cannot read the same max and produce duplicate serials.
--
-- Security: security invoker (the default). The inserting user's RLS lets them
-- SELECT their own wristbands, so max(serial) resolves correctly without elevation.
-- If the SELECT policy is later tightened, revisit this function.
--
-- search_path = '' forces every name to be schema-qualified so the function is
-- immune to search_path injection regardless of the invoking context.
create or replace function public.assign_wristband_serial()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if new.user_id is null then
    raise exception 'wristbands.user_id must not be null';
  end if;

  -- Serialise concurrent inserts for the same user within this transaction.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(new.user_id::text)::bigint
  );

  select coalesce(pg_catalog.max(serial), 0) + 1
    into new.serial
  from public.wristbands
  where user_id = new.user_id;

  return new;
end;
$$;

-- wristbands: one row per (user, event) pair. Visibility controls who can read it.
-- event_id uses ON DELETE RESTRICT so that deleting an event does not silently
-- remove a user's wristband; the admin must remove dependent wristbands first.
create table public.wristbands (
  id         uuid     primary key default gen_random_uuid(),
  user_id    uuid     not null references public.profiles(id) on delete cascade,
  event_id   uuid     not null references public.events(id)   on delete restrict,
  score      smallint not null check (score between 0 and 10),
  note       text,
  visibility text     not null default 'friends'
    check (visibility in ('friends', 'everyone')),
  serial     int      not null,
  created_at timestamptz not null default now(),
  constraint wristbands_user_event_key  unique (user_id, event_id),
  constraint wristbands_user_serial_key unique (user_id, serial)
);

create index wristbands_event_idx   on public.wristbands (event_id);

create trigger wristbands_assign_serial
  before insert on public.wristbands
  for each row
  execute function public.assign_wristband_serial();

-- Column-level UPDATE grants: prevent clients from changing user_id, event_id,
-- serial, or created_at via UPDATE. The table-level grant is revoked first, then
-- only the mutable user-facing columns are granted back.
revoke update on public.wristbands from authenticated, anon;
grant  update (score, note, visibility) on public.wristbands to authenticated;

alter table public.wristbands enable row level security;

-- Read: owner always; 'everyone' rows to any authenticated user; 'friends' rows
-- to any authenticated user who follows the owner (one-directional: viewer → owner).
-- Dependency: relies on follows SELECT policy remaining readable to authenticated.
create policy "wristbands select visible"
  on public.wristbands for select
  to authenticated
  using (
    user_id = (select auth.uid())
    or visibility = 'everyone'
    or (
      visibility = 'friends'
      and exists (
        select 1 from public.follows f
        where f.follower_id = (select auth.uid())
          and f.followee_id = wristbands.user_id
      )
    )
  );

create policy "wristbands insert self"
  on public.wristbands for insert
  to authenticated
  with check (user_id = (select auth.uid()));

create policy "wristbands update self"
  on public.wristbands for update
  to authenticated
  using  (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "wristbands delete self"
  on public.wristbands for delete
  to authenticated
  using (user_id = (select auth.uid()));
