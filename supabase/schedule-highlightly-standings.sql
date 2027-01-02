-- À exécuter une fois dans l'éditeur SQL Supabase après le déploiement de highlightly-sync.
-- Actualise le classement chaque jour à 5 h 20, heure de Paris en hiver.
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
