-- À exécuter une fois dans l'éditeur SQL Supabase après le déploiement de highlightly-sync.
-- Actualise les statuts et scores du jour toutes les 15 minutes, de 12 h 00 à 23 h 45 UTC
-- (48 exécutions par jour, au moins 48 requêtes Highlightly, davantage si la journée est paginée).
-- Supprimez cette tâche avec : select cron.unschedule('highlightly-live-refresh');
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