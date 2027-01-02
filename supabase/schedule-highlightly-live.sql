-- Run once in the Supabase SQL Editor after deploying highlightly-sync.
-- Refreshes today's match states and scores every 15 minutes from 12:00 to 23:45 UTC
-- (48 runs/day, at least 48 Highlightly requests/day, more if the day is paginated).
-- Remove this job with: select cron.unschedule('highlightly-live-refresh');
select cron.schedule(
  'highlightly-live-refresh',
  '*/15 12-23 * * *',
  $job$
    select net.http_post(
      url := (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'highlightly_project_url'
      ) || '/functions/v1/highlightly-sync',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'highlightly_function_key'
        )
      ),
      body := '{"mode":"live"}'::jsonb,
      timeout_milliseconds := 120000
    );
  $job$
);