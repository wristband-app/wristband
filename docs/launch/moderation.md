# Moderation

Apple Guideline 1.2 (user-generated content) needs: a way to report, a way to block, filtering,
and acting on reports **within 24 hours**. The Terms promise the same. All of this is done from
the Supabase SQL editor (it runs as the owner, so it can see the locked tables).

## Daily: open reports

```sql
select r.created_at, r.reason, r.details,
       reporter.username as reporter, target.username as reported,
       r.reported_user_id, r.wristband_id, w.note as reported_note,
       r.reply_id, rp.body as reported_reply, r.id
from reports r
join profiles reporter on reporter.id = r.reporter_id
join profiles target   on target.id   = r.reported_user_id
left join wristbands w on w.id = r.wristband_id
left join wristband_replies rp on rp.id = r.reply_id
where r.status = 'open'
order by r.created_at;
```

Look at the reported person's other content too:

```sql
select username, display_name, avatar_url from profiles where id = '<reported_user_id>';
select e.name, w.note, w.created_at from wristbands w join events e on e.id = w.event_id
where w.user_id = '<reported_user_id>' and w.note is not null order by w.created_at desc;
select id, body, hidden, created_at from wristband_replies where user_id = '<reported_user_id>' order by created_at desc;
```

## Actions

| Problem | Action |
|---------|--------|
| One bad note | `update wristbands set note = null where id = '<wristband_id>';` |
| Bad reply | `delete from wristband_replies where id = '<reply_id>';` |
| Bad wristband photo | `select path from wristband_photos where wristband_id = '<wristband_id>';`, then Storage → `wristband-photos` → delete that file, then `delete from wristband_photos where path = '<path>';` |
| Bad display name | `update profiles set display_name = null where id = '<user_id>';` |
| Bad username | `update profiles set username = null where id = '<user_id>';` (they pick a new one next launch) |
| Bad photo | Storage → `avatars` → delete `<user_id>/…`, then `update profiles set avatar_url = null where id = '<user_id>';` |
| Fake or offensive show someone added | `delete from wristbands where event_id = '<id>'; delete from events where id = '<id>' and source = 'user';` Who added it: `select r.user_id from event_requests r join events e on e.source_id = r.id::text where e.id = '<id>';` |
| Repeated or serious abuse | Dashboard → Authentication → Users → the user → **Ban user**. For illegal content, delete the account (Authentication → delete user; everything cascades) and keep a note of why. |

Then close the report:

```sql
update reports set status = 'actioned', reviewed_at = now() where id = '<report id>';
-- or, nothing wrong:
update reports set status = 'dismissed', reviewed_at = now() where id = '<report id>';
```

## Filter words

Usernames, display names, wristband notes, replies and shows people add are checked against `moderation.blocked_terms`
(whole words; punctuation ignored, so `f.u.c.k` matches). Add words as they come up:

```sql
insert into moderation.blocked_terms (term) values ('newword') on conflict do nothing;
select term from moderation.blocked_terms order by term;
```

Terms must be lowercase letters and digits only. The filter only checks new edits; to find
existing matches:

```sql
select id, username, display_name from profiles
where public.contains_blocked_term(username::text) or public.contains_blocked_term(display_name);
```

## Limits

- Each person can file 20 reports a day, and post 30 replies in 10 minutes.
- Reporters stay anonymous to the reported person.
- Reports disappear if either account is deleted.
