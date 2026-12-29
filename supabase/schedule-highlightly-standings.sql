-- Run once in the Supabase SQL Editor after deploying highlightly-sync.
-- Refreshes standings once daily at 05:20 Europe/Paris during winter.
select cron.schedule(
  'highlightly-standings-europe',
  '20 4 * * *',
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
      body := '{"mode":"standings"}'::jsonb,
      timeout_milliseconds := 120000
    );
  $job$
);
