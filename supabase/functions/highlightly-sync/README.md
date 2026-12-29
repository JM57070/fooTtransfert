# Highlightly Europe sync

This Edge Function writes upcoming football matches for European competitions
to the existing Supabase tables. It accepts all divisions and domestic cups
covered by Highlightly in UEFA association countries, plus the non-women's
UEFA club and national team competitions listed in the function.

The provider's `/matches?date=...` endpoint is queried once per date and paged
as needed. The function then keeps European association country codes and the
explicit UEFA international competition IDs. Competitions with women's names
are excluded, following the original pilot scope. This avoids one request per
country or league for the daily fixture sync.

## Server secrets

Configure `HIGHLIGHTLY_API_KEY` with Supabase Edge Function secrets. Do not put
it in Flutter, Git, or a request body. Supabase provides `SUPABASE_URL` and
`SUPABASE_SERVICE_ROLE_KEY` to the function runtime.

## Deploy

```powershell
supabase functions deploy highlightly-sync
```

The function disables gateway JWT verification and checks the Supabase
default secret API key in the `apikey` header itself. This lets Supabase Cron
call it safely without putting any server key in Flutter. Never use the
publishable key or an end-user access token for this function.

## Request modes

### Sync one date

```json
{
  "mode": "date",
  "date": "2026-12-30"
}
```

### Sync the next seven days

This is the recommended scheduled call. It defaults to today's date in
`Europe/Paris`; `days` can be set from 1 to 7. It makes at least one API call
per date, plus one for each additional Highlightly page when necessary.

```json
{
  "mode": "upcoming",
  "days": 7
}
```

### Sync details for specific matches

This makes one `/matches/{id}` request per match. Match events and team
statistics are read from that response. Set `includeBoxScore` to true only
when player statistics are needed; it adds one `/box-score/{id}` request per
match. Requests are limited to 20 IDs and each match is checked against the
European competition scope.

```json
{
  "mode": "match_ids",
  "matchIds": [1325457963, 1321479538, 1336491178, 1319254173],
  "includeBoxScore": true
}
```

Use the default Supabase secret API key in the `apikey` header. Never place
that key in Flutter or source control.

## Schedule the upcoming window

In Supabase Dashboard, open **Database → Vault** and add two secrets:

- `highlightly_project_url` = the project URL
- `highlightly_function_key` = the default Supabase secret API key

Then run this once in **SQL Editor** to schedule a daily refresh at 04:15 UTC.
The function syncs today and the next six days, which costs at least seven
Highlightly requests per run (plus any extra pages):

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

Monitor runs under **Integrations → Cron**. Store the key values in Vault,
not in the SQL text or a migration.

## Storage

- `competitions`, `teams`, `matches`: provider IDs are stored in `external_id`.
- `team_match_stats` and `player_match_stats`: current values are upserted.
- `raw_stats`: retains provider-specific stat fields, including optional xG/xA.
- `match_events`: stores normalized event fields and the original JSON payload.

Upserts make retries safe. Lineups are not fetched by the upcoming sync; add a
separate low-frequency call near kickoff when the lineup check is scheduled.
