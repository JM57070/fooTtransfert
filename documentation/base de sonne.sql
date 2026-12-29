-- Extensions utiles
create extension if not exists "pgcrypto";

-- 1. Profils utilisateurs (lié à auth.users de Supabase)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  is_premium boolean not null default false,
  premium_until timestamptz,
  created_at timestamptz not null default now()
);

-- 2. Référentiel sportif (alimenté par API externe)
create table if not exists public.competitions (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  name text not null,
  country text,
  season text,
  logo_url text,
  updated_at timestamptz not null default now()
);

create table if not exists public.teams (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  name text not null,
  short_name text,
  logo_url text,
  updated_at timestamptz not null default now()
);

create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  full_name text not null,
  position text,
  nationality text,
  birth_date date,
  photo_url text,
  updated_at timestamptz not null default now()
);

-- 3. Historique d'affectation joueur <-> club
create table if not exists public.assignments (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  start_date date not null,
  end_date date,
  status text not null default 'active', -- active, loan, ended
  created_at timestamptz not null default now(),
  constraint chk_assignment_dates check (end_date is null or end_date >= start_date)
);

-- 4. Matchs (domicile != extérieur)
create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  competition_id uuid not null references public.competitions(id) on delete restrict,
  home_team_id uuid not null references public.teams(id) on delete restrict,
  away_team_id uuid not null references public.teams(id) on delete restrict,
  kickoff_at timestamptz not null,
  status text not null default 'scheduled', -- scheduled, live, finished, postponed
  home_score smallint,
  away_score smallint,
  updated_at timestamptz not null default now(),
  constraint chk_different_teams check (home_team_id <> away_team_id)
);

-- 5. Transferts (joueur, club départ, club arrivée)
create table if not exists public.transfers (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  player_id uuid not null references public.players(id) on delete cascade,
  from_team_id uuid not null references public.teams(id) on delete restrict,
  to_team_id uuid not null references public.teams(id) on delete restrict,
  transfer_date date,
  status text not null default 'rumor', -- rumor, official, loan
  fee_amount numeric(14,2),
  created_at timestamptz not null default now(),
  constraint chk_different_transfer_teams check (from_team_id <> to_team_id)
);

-- 6. Statistiques par match (1 enregistrement max par équipe/match et joueur/match)
create table if not exists public.team_match_stats (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  possession numeric(5,2),
  shots int,
  shots_on_target int,
  goals int,
  goals_conceded int,
  xg numeric(6,2),
  raw_stats jsonb,
  updated_at timestamptz not null default now(),
  constraint uq_team_match_stat unique (match_id, team_id)
);

create table if not exists public.player_match_stats (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  minutes_played smallint,
  goals smallint default 0,
  assists smallint default 0,
  rating numeric(4,2),
  raw_stats jsonb,
  updated_at timestamptz not null default now(),
  constraint uq_player_match_stat unique (match_id, player_id)
);

-- 7. Pronostics & Analyses d'impact (avec gestion freemium)
create table if not exists public.predictions (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  market text not null, -- 1X2, BTTS, OVER_2_5, EXACT_SCORE
  pick text not null,
  confidence numeric(5,2),
  model_version text not null default 'v1',
  is_premium boolean not null default false,
  computed_at timestamptz not null default now()
);

create table if not exists public.transfer_impact_analyses (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.transfers(id) on delete cascade,
  analysis_type text not null default 'initial', -- initial, reassessment, simulation
  summary text,
  expected_delta jsonb,
  model_version text not null default 'v1',
  is_premium boolean not null default true,
  computed_at timestamptz not null default now()
);

-- 8. Favoris utilisateurs (tables de liaison N-N)
create table if not exists public.favorite_teams (
  user_id uuid not null references public.profiles(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, team_id)
);

create table if not exists public.favorite_players (
  user_id uuid not null references public.profiles(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, player_id)
);

create table if not exists public.favorite_matches (
  user_id uuid not null references public.profiles(id) on delete cascade,
  match_id uuid not null references public.matches(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, match_id)
);

-- Index de performance
create index if not exists idx_matches_kickoff on public.matches(kickoff_at);
create index if not exists idx_matches_competition on public.matches(competition_id);
create index if not exists idx_assignments_player on public.assignments(player_id, start_date desc);
create index if not exists idx_predictions_match on public.predictions(match_id);
create index if not exists idx_transfers_player on public.transfers(player_id, transfer_date desc);

-- Sécurité (RLS) de base
alter table public.profiles enable row level security;
alter table public.favorite_teams enable row level security;
alter table public.favorite_players enable row level security;
alter table public.favorite_matches enable row level security;

create policy "profiles_own_read" on public.profiles
  for select using (auth.uid() = id);

create policy "profiles_own_update" on public.profiles
  for update using (auth.uid() = id);

create policy "fav_teams_own" on public.favorite_teams
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "fav_players_own" on public.favorite_players
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "fav_matches_own" on public.favorite_matches
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);