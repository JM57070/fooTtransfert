-- À exécuter une fois dans l'éditeur SQL Supabase pour actualiser les statuts et scores du jour.
-- Coûte au moins une requête Highlightly /matches (davantage si les résultats sont paginés).
-- Après l'exécution, vérifiez le résultat avec :
--   select id, kickoff_at, status, home_score, away_score
--   from public.matches
--   where kickoff_at >= date_trunc('day', now() at time zone 'Europe/Paris') at time zone 'Europe/Paris'
--     and kickoff_at < date_trunc('day', now() at time zone 'Europe/Paris') at time zone 'Europe/Paris' + interval '1 day'
--     and status = 'live';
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
) as request_id;