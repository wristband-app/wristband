-- Migration: 20261115120600_events_anon_read
-- Grants anonymous SELECT on public.events so a signed-out device can read the seed list.
-- RLS remains enabled on the table (applied in 20261115120200_events.sql).

create policy "events select anon"
    on public.events
    for select
    to anon
    using (true);
