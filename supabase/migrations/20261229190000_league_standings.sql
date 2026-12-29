create table public.league_standings (
  id uuid primary key default gen_random_uuid(),
  competition_id uuid not null references public.competitions(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  season integer not null,
  group_name text not null default '',
  position integer not null check (position > 0),
  points integer not null default 0 check (points >= 0),
  games integer not null default 0 check (games >= 0),
  wins integer not null default 0 check (wins >= 0),
  draws integer not null default 0 check (draws >= 0),
  losses integer not null default 0 check (losses >= 0),
  goals_for integer not null default 0 check (goals_for >= 0),
  goals_against integer not null default 0 check (goals_against >= 0),
  home_stats jsonb not null default '{}'::jsonb,
  away_stats jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  constraint uq_league_standings unique (competition_id, team_id, season, group_name)
);

create index idx_league_standings_team_season
  on public.league_standings (team_id, season desc, position);

alter table public.league_standings enable row level security;
revoke all privileges on table public.league_standings from public, anon, authenticated;
grant select on table public.league_standings to anon, authenticated;
grant all privileges on table public.league_standings to service_role;

create policy league_standings_public_read on public.league_standings
  for select to anon, authenticated using (true);
