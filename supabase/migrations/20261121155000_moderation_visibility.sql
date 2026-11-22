-- Moderation by visibility, not rejection. A wristband note with a blocked term is saved and
-- flagged (note_hidden); the app hides it from everyone but its owner. Usernames and display
-- names are still rejected (objectionable_content, 23514).
-- Also trims mild profanity and the real surname "heil" from the term list.

delete from moderation.blocked_terms
where term in ('fuck', 'fucker', 'fucking', 'motherfucker', 'shit', 'bitch', 'heil');

alter table public.wristbands add column note_hidden boolean not null default false;

-- Profiles only now. note_hidden has no client UPDATE grant (the grant in 20261115120400 lists
-- columns), and the trigger below recomputes it on every write as a second guard.
create or replace function public.reject_objectionable()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if public.contains_blocked_term(new.username::text) or public.contains_blocked_term(new.display_name) then
    raise exception 'objectionable_content' using errcode = '23514';
  end if;
  return new;
end;
$$;

create or replace function public.flag_hidden_note()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.note_hidden := public.contains_blocked_term(new.note);
  return new;
end;
$$;

revoke all on function public.flag_hidden_note() from public;
revoke execute on function public.flag_hidden_note() from anon, authenticated;

drop trigger wristbands_reject_objectionable on public.wristbands;

create trigger wristbands_flag_hidden_note
  before insert or update of note, note_hidden on public.wristbands
  for each row execute function public.flag_hidden_note();

-- Flag notes already stored.
update public.wristbands set note_hidden = public.contains_blocked_term(note) where note is not null;
