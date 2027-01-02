-- À exécuter une fois dans l'éditeur SQL Supabase après le déploiement de highlightly-sync
-- et l'application de la migration player_match_stats.team_id.
-- Récupère au plus cinq matchs terminés par jour (jusqu'à dix appels Highlightly).
select cron.schedule(
  'highlightly-player-stats-backfill',
  '40 5 * * *',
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
      body := '{"mode":"player_stats_backfill","limit":5}'::jsonb,
      timeout_milliseconds := 120000
    );
  $job$
);
