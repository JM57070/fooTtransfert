# Synchronisation européenne avec Highlightly

Cette fonction Edge enregistre les prochains matchs de football des
compétitions européennes dans les tables Supabase existantes. Elle couvre les
divisions et coupes nationales proposées par Highlightly dans les pays membres
de l'UEFA, ainsi que les compétitions internationales masculines listées dans
la fonction.

La fonction interroge `/matches?date=...` une fois par date et parcourt les
pages supplémentaires si nécessaire. Elle conserve les pays européens et les
identifiants des compétitions internationales de l'UEFA explicitement listés.
Les compétitions féminines sont exclues, conformément au périmètre initial.
Cette méthode évite d'envoyer une requête par pays ou par ligue.

## Secrets côté serveur

Dans Supabase, configurez le secret Edge Function `HIGHLIGHTLY_API_KEY`.
Ne mettez jamais cette clé dans Flutter, dans Git ou dans le corps d'une
requête. Supabase fournit aussi `SUPABASE_URL` et la clé secrète du projet à
l'environnement d'exécution de la fonction.

## Redéployer la fonction

```powershell
supabase login
supabase functions deploy highlightly-sync --project-ref emmvnqueajvdlbsjwrcg --no-verify-jwt
```

Exécutez ces commandes depuis la racine du dépôt. `supabase login` ouvre
l'authentification du CLI ; si vous êtes déjà connecté, seule la commande de
déploiement est nécessaire. L'option `--no-verify-jwt` conserve la
configuration attendue par cette fonction : elle vérifie elle-même la clé
secrète Supabase dans l'en-tête `apikey`. Vérifiez que `HIGHLIGHTLY_API_KEY`
existe dans **Supabase Dashboard → Edge Functions → Secrets** avant de
déployer.

La vérification JWT de la passerelle est désactivée pour cette fonction, mais
la fonction vérifie elle-même la clé secrète Supabase reçue dans l'en-tête
`apikey`. Cela permet à Supabase Cron de l'appeler sans exposer de clé serveur
dans Flutter. N'utilisez ni la clé publique (`publishable`), ni le jeton d'un
utilisateur.

### Lancer immédiatement le backfill des stats joueurs

Après avoir appliqué la migration `player_match_stats.team_id` et redéployé la
fonction :

1. Dans **Supabase Dashboard → Database → Vault**, ajoutez ces deux secrets si
   ce n'est pas déjà fait :
   - `highlightly_project_url` : l'URL du projet Supabase.
   - `highlightly_function_key` : la clé secrète Supabase du projet, et non la
     clé publique.
2. Dans **SQL Editor**, exécutez une fois la requête ci-dessous. Elle lance le
   backfill pour au plus cinq matchs terminés et consomme au plus dix requêtes
   Highlightly.

```sql
select net.http_post(
  url := (select decrypted_secret
          from vault.decrypted_secrets
          where name = 'highlightly_project_url')
    || '/functions/v1/highlightly-sync',
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'apikey', (select decrypted_secret
               from vault.decrypted_secrets
               where name = 'highlightly_function_key')
  ),
  body := '{"mode":"player_stats_backfill","limit":5}'::jsonb,
  timeout_milliseconds := 120000
);
```

La requête renvoie un identifiant. Pour consulter son résultat, remplacez
`<identifiant>` par la valeur retournée :

```sql
select id, status_code, content
from net._http_response
where id = <identifiant>;
```

Le résultat de la fonction indique les matchs traités et le nombre de requêtes
API. Si aucun match n'est traité, le backfill n'a trouvé aucune feuille de
match manquante dans la saison courante. Ne relancez pas la requête en boucle :
chaque lot de cinq matchs peut consommer dix requêtes API.

## Modes de requête

### Synchroniser une date

```json
{
  "mode": "date",
  "date": "2027-01-02"
}
```

### Actualiser les matchs du jour (direct et scores)

Ce mode resynchronise tous les matchs du jour selon le fuseau
`Europe/Paris`, notamment leur statut et leur score. Il consomme au moins une
requête Highlightly `/matches` par exécution, plus une par page supplémentaire.
Vous pouvez le lancer manuellement avant de programmer Cron :

```sql
select net.http_post(
  url := (select decrypted_secret from vault.decrypted_secrets
          where name = 'highlightly_project_url')
    || '/functions/v1/highlightly-sync',
  headers := jsonb_build_object(
    'Content-Type', 'application/json',
    'apikey', (select decrypted_secret from vault.decrypted_secrets
               where name = 'highlightly_function_key')
  ),
  body := '{"mode":"live"}'::jsonb,
  timeout_milliseconds := 120000
);
```

Sur le forfait BASIC, une exécution de `*/15` entre `12` et `23` UTC coûte
48 exécutions par jour (au moins 48 requêtes). Le fichier
`supabase/schedule-highlightly-live.sql` programme exactement cette fréquence.
Pour supprimer ce Cron, exécutez
`select cron.unschedule('highlightly-live-refresh');`. Gardez une exécution
quotidienne pour `upcoming` (au moins 7 requêtes), `standings` et
`player_stats_backfill` (au plus 10 requêtes).

### Synchroniser les sept prochains jours

Il s'agit du mode recommandé pour la synchronisation programmée. La date de
départ est aujourd'hui à `Europe/Paris`; `days` accepte une valeur de 1 à 7.
Le mode envoie au moins une requête par date, plus les pages supplémentaires
renvoyées par Highlightly.

```json
{
  "mode": "upcoming",
  "days": 7
}
```

### Synchroniser les détails de matchs précis

Ce mode envoie une requête `/matches/{id}` par match. Les événements et les
statistiques d'équipe proviennent de cette réponse. Passez `includeBoxScore`
à `true` uniquement pour synchroniser les stats joueurs : cela ajoute une
requête `/box-score/{id}` par match. Une requête peut contenir au plus 20
identifiants, et chaque match est vérifié selon le périmètre européen.

```json
{
  "mode": "match_ids",
  "matchIds": [1325457963, 1321479538, 1336491178, 1319254173],
  "includeBoxScore": true
}
```

Utilisez la clé secrète Supabase dans l'en-tête `apikey`. Ne placez jamais
cette clé dans Flutter ni dans le contrôle de version.

### Backfill limité des stats joueurs

Après l'application de la migration qui ajoute `player_match_stats.team_id`,
ce mode parcourt les matchs terminés de la saison courante et sélectionne au
plus cinq matchs dont les stats joueurs sont absentes ou sans équipe associée.
Chaque match sélectionné coûte deux requêtes Highlightly : les détails du
match et sa feuille de match.

```json
{
  "mode": "player_stats_backfill",
  "limit": 5
}
```

Le fichier `supabase/schedule-highlightly-player-stats.sql` programme ce
backfill une fois par jour, pour au plus dix requêtes Highlightly par
exécution. Il s'agit d'un rattrapage progressif à budget limité, pas d'un
import complet et illimité de la saison.

## Informations du club affichées dans l'application

Dans le tableau de bord Supabase, ouvrez **SQL Editor → New query**, puis
exécutez séparément le contenu de ces migrations, dans cet ordre :

1. `supabase/migrations/20261230100000_player_match_stats_team.sql`
2. `supabase/migrations/20270102000000_team_club_details.sql`

La première migration ajoute l'association d'équipe nécessaire aux stats
joueurs. La seconde ajoute à `teams` les colonnes facultatives du stade, de la
ville, de l'entraîneur et du président. Déployez ensuite `highlightly-sync`,
puis lancez le backfill limité des stats joueurs décrit plus haut. Vérifiez le
schéma avec :

```sql
select table_name, column_name
from information_schema.columns
where table_schema = 'public'
  and (table_name, column_name) in (
    ('teams', 'stadium'),
    ('teams', 'city'),
    ('teams', 'coach'),
    ('teams', 'president'),
    ('player_match_stats', 'team_id')
  )
order by table_name, column_name;
```

La synchronisation enregistre ces informations uniquement si Highlightly les
renvoie dans un objet équipe ; sinon, l'application indique qu'elles ne sont
pas disponibles.

La liste de joueurs de la fiche équipe est constituée à partir des feuilles de
match synchronisées ; elle ne provient pas d'un endpoint d'effectif complet.
Elle peut donc omettre les joueurs qui n'ont pas figuré dans une feuille de
match synchronisée.

Les pronostics de match classent jusqu'à trois buteurs et passeurs potentiels
à partir des stats joueurs récentes, pondérées selon la compétition visée.
Quand les événements de but synchronisés contiennent une minute, la fiche
affiche la moyenne historique ; sinon, la minute issue du modèle est indiquée
comme une estimation.

## Programmer la synchronisation des prochains matchs

Dans le tableau de bord Supabase, ouvrez **Database → Vault** et ajoutez ces
deux secrets :

- `highlightly_project_url` : l'URL du projet.
- `highlightly_function_key` : la clé secrète Supabase par défaut.

Exécutez ensuite une fois cette requête dans **SQL Editor** pour programmer
une synchronisation quotidienne à 04:15 UTC. La fonction synchronise aujourd'hui
et les six jours suivants, ce qui coûte au moins sept requêtes Highlightly par
exécution, plus les pages supplémentaires éventuelles :

```sql
select cron.schedule(
  'highlightly-upcoming-europe',
  '15 4 * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret
            from vault.decrypted_secrets
            where name = 'highlightly_project_url')
      || '/functions/v1/highlightly-sync',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'apikey', (select decrypted_secret
                 from vault.decrypted_secrets
                 where name = 'highlightly_function_key')
    ),
    body := '{"mode":"upcoming","days":7}'::jsonb,
    timeout_milliseconds := 120000
  );
  $$
);
```

Suivez les exécutions dans **Integrations → Cron**. Conservez les valeurs des
clés dans Vault, jamais dans le texte SQL ni dans une migration.

## Pronostics sur la fiche de match

La fiche Flutter calcule une matrice de scores de Poisson indicative à partir
des matchs Supabase terminés avant le coup d'envoi. Elle pondère la forme
récente (jusqu'à 20 matchs par équipe), la moyenne de la compétition (jusqu'à
40 matchs), jusqu'à dix confrontations directes, le terrain et le type de
compétition. Si ces échantillons manquent, elle utilise des moyennes de
compétition ou des taux de buts neutres, signalés comme tels. Le calcul des
pronostics n'écrit pas dans Supabase et ne nécessite pas de secret Edge Function.

Les indices joueurs utilisent les lignes synchronisées de
`player_match_stats` pour ces matchs récents. Appliquez la migration qui ajoute
`player_match_stats.team_id`, puis lancez le backfill limité
`player_stats_backfill` pour récupérer les feuilles de match. Les xG/xA et les
tirs individuels sont facultatifs selon les données du fournisseur ; s'ils
manquent, la fiche utilise les buts et passes observés et l'indique. Sans
feuille de match joueurs, les pronostics de buts des équipes restent
disponibles, mais les indices joueurs sont signalés comme indisponibles.

## Données enregistrées

- `competitions`, `teams`, `matches` : les identifiants du fournisseur sont
  conservés dans `external_id`.
- `team_match_stats` et `player_match_stats` : les valeurs sont insérées ou
  mises à jour.
- `raw_stats` : conserve les champs de stats propres au fournisseur, dont les
  xG/xA lorsqu'ils existent.
- `match_events` : conserve les événements normalisés et le contenu JSON
  d'origine.

Les insertions/mises à jour rendent les nouvelles tentatives sûres. La
synchronisation des prochains matchs ne récupère pas les compositions
d'équipe ; prévoyez un appel distinct, peu fréquent et proche du coup d'envoi,
si vous souhaitez vérifier les compositions.
