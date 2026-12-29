# Highlightly pilot sync

This Edge Function writes Highlightly football data to the existing Supabase
tables. It is restricted to the four confirmed 2026 competitions:

| Competition | Highlightly ID |
| --- | ---: |
| Premier League | 33973 |
| Ligue 1 | 52695 |
| La Liga | 119924 |
| Serie A | 115669 |

## Server secrets

Configure `HIGHLIGHTLY_API_KEY` with Supabase Edge Function secrets. Do not put
it in Flutter, Git, or a request body. Supabase provides
`SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` to the function runtime.

## Deploy

```powershell
supabase functions deploy highlightly-sync
```

The function keeps JWT verification enabled and accepts only a verified
`service_role` bearer token. Do not call it with the Flutter publishable key or
an end-user access token.

## Request modes

### Sync the fixtures for one calendar day

This makes one Highlightly `/matches` request per pilot league and stores the
schedule and scores. The date uses the `Europe/Paris` timezone and is limited
to one page per league, so an unexpectedly larger result fails instead of
silently storing an incomplete day.

```json
{
  "mode": "date",
  "date": "2026-12-30"
}
```

### Sync details for specific matches

This makes one `/matches/{id}` request per match. Match events and team
statistics are read from that response. Set `includeBoxScore` to true only
when player statistics are needed; it adds one `/box-score/{id}` request per
match. Requests are limited to four IDs and the function verifies that every
match belongs to one of the pilot leagues.

```json
{
  "mode": "match_ids",
  "matchIds": [1325457963, 1321479538, 1336491178, 1319254173],
  "includeBoxScore": true
}
```

Use the Supabase project URL and a server-held service-role JWT in the request
authorization header. Never place that JWT in Flutter or source control.

## Storage

- `competitions`, `teams`, `matches`: provider IDs are stored in `external_id`.
- `team_match_stats` and `player_match_stats`: current values are upserted.
- `raw_stats`: retains provider-specific stat fields, including optional xG/xA.
- `match_events`: stores normalized event fields and the original JSON payload.

Upserts make retries safe. Lineups are intentionally not fetched by either
mode because Highlightly only exposes them near kickoff; add that call once a
nearby fixture is selected for the lineup pilot.
