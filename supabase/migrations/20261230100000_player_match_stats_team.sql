alter table public.player_match_stats
  add column if not exists team_id uuid references public.teams(id) on delete set null;

create index if not exists idx_player_match_stats_team_match
  on public.player_match_stats (team_id, match_id);
