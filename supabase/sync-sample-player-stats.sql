-- One-time refresh of Crystal Palace - Arsenal, including its player box score.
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
  body := '{"mode":"match_ids","matchIds":["1325457963"],"includeBoxScore":true}'::jsonb,
  timeout_milliseconds := 120000
) as request_id;
