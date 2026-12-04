-- Runs the `artist-photos` edge function every 20 minutes with pg_cron + pg_net.
--
-- Reuses the Vault secrets of the harvest job (`harvest_url`, `harvest_secret`): the function
-- URL is the harvest URL with its function name swapped. Where those secrets don't exist
-- (local stacks, CI) the job does nothing. See docs/launch/events.md.
--
-- Skipped entirely on databases without pg_cron / pg_net (plain Postgres test runs).

do $do$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron')
     or not exists (select 1 from pg_available_extensions where name = 'pg_net') then
    raise notice 'artist-photos schedule: pg_cron / pg_net not available, skipping';
    return;
  end if;

  create extension if not exists pg_cron;
  create extension if not exists pg_net;

  -- Re-running the migration replaces the job instead of adding a second one.
  perform cron.unschedule(jobid) from cron.job where jobname = 'artist-photos';

  perform cron.schedule('artist-photos', '*/20 * * * *', $job$
    select net.http_post(
      url := s.url,
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-harvest-secret', s.secret),
      body := '{}'::jsonb,
      timeout_milliseconds := 55000
    )
    from (
      select
        replace((select decrypted_secret from vault.decrypted_secrets where name = 'harvest_url'),
                '/functions/v1/harvest-events', '/functions/v1/artist-photos') as url,
        (select decrypted_secret from vault.decrypted_secrets where name = 'harvest_secret') as secret
    ) s
    where s.url is not null and s.secret is not null;
  $job$);
end
$do$;
