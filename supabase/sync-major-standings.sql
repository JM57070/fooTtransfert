-- Run once in the Supabase SQL Editor after the migration and function deploy.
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
  body := '{"mode":"standings","leagueIds":[33973,52695,119924,115669]}'::jsonb,
  timeout_milliseconds := 120000
) as request_id;
