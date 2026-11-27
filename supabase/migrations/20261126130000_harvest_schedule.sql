-- Runs the `harvest-events` edge function every minute with pg_cron + pg_net.
--
-- The function URL and its shared secret are read from Supabase Vault at run time
-- (names `harvest_url` and `harvest_secret`), so neither is in the repo. Where those secrets
-- don't exist (local stacks, CI) the job does nothing. Set them once on the hosted project
-- (docs/launch/events.md):
--   select vault.create_secret('https://<ref>.supabase.co/functions/v1/harvest-events', 'harvest_url');
--   select vault.create_secret('<same value as the HARVEST_SECRET function secret>', 'harvest_secret');
--
-- Skipped entirely on databases without pg_cron / pg_net (plain Postgres test runs).

do $do$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
     or not exists (select 1 from pg_available_extensions where name = 'pg_net') then
    raise notice 'harvest schedule: pg_cron / pg_net not available, skipping';
    return;
  end if;

  create extension if not exists pg_cron;
  create extension if not exists pg_net;

  -- Re-running the migration replaces the job instead of adding a second one.
  perform cron.unschedule(jobid) from cron.job where jobname = 'harvest-events';

  perform cron.schedule('harvest-events', '* * * * *', $job$
    select net.http_post(
      url := s.url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-harvest-secret', s.secret),
      body := '{}'::jsonb,
      timeout_milliseconds := 55000
    )
    from (
      select
        (select decrypted_secret from vault.decrypted_secrets where name = 'harvest_url') as url,
        (select decrypted_secret from vault.decrypted_secrets where name = 'harvest_secret') as secret
    ) s
    where s.url is not null and s.secret is not null;
  $job$);
end
$do$;
