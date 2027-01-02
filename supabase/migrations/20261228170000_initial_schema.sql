-- Schéma initial d'un nouveau projet Supabase FooTransfert.
-- Ne pas appliquer cette base par-dessus le script SQL d'origine ; rapprocher
-- d'abord les tables existantes, puis utiliser une migration de mise à niveau dédiée.

create extension if not exists "pgcrypto";

-- Les profils utilisateurs sont créés par le déclencheur auth.users ci-dessous.
-- Les clients ne peuvent modifier que display_name ; le backend contrôle les champs premium.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text
    check (
      display_name is null
      or (
        display_name = btrim(display_name)
        and char_length(display_name) between 1 and 80
      )
    ),
  is_premium boolean not null default false,
  premium_until timestamptz,
  created_at timestamptz not null default now()
);

create table public.competitions (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  name text not null,
  country text,
  season text,
  logo_url text,
  updated_at timestamptz not null default now()
);

create table public.teams (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  name text not null,
  short_name text,
  logo_url text,
  updated_at timestamptz not null default now()
);

create table public.players (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  full_name text not null,
  position text,
  nationality text,
  birth_date date,
  photo_url text,
  updated_at timestamptz not null default now()
);

create table public.assignments (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  start_date date not null,
  end_date date,
  status text not null default 'active',
  created_at timestamptz not null default now(),
  constraint chk_assignment_dates
    check (end_date is null or end_date >= start_date),
  constraint chk_assignment_status
    check (
      status in ('active', 'loan', 'ended')
      and (status <> 'ended' or end_date is not null)
    )
);

create table public.matches (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  competition_id uuid not null references public.competitions(id) on delete restrict,
  home_team_id uuid not null references public.teams(id) on delete restrict,
  away_team_id uuid not null references public.teams(id) on delete restrict,
  kickoff_at timestamptz not null,
  status text not null default 'scheduled',
  home_score smallint,
  away_score smallint,
  updated_at timestamptz not null default now(),
  constraint chk_different_teams check (home_team_id <> away_team_id),
  constraint chk_match_status
    check (status in ('scheduled', 'live', 'finished', 'postponed', 'cancelled')),
  constraint chk_match_scores
    check (
      (home_score is null and away_score is null)
      or (
        home_score is not null
        and away_score is not null
        and home_score >= 0
        and away_score >= 0
      )
    )
);

create table public.transfers (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  player_id uuid not null references public.players(id) on delete cascade,
  from_team_id uuid not null references public.teams(id) on delete restrict,
  to_team_id uuid not null references public.teams(id) on delete restrict,
  transfer_date date,
  status text not null default 'rumor',
  fee_amount numeric(14,2),
  created_at timestamptz not null default now(),
  constraint chk_different_transfer_teams check (from_team_id <> to_team_id),
  constraint chk_transfer_status check (status in ('rumor', 'official', 'loan')),
  constraint chk_transfer_fee check (fee_amount is null or fee_amount >= 0)
);

create table public.team_match_stats (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  possession numeric(5,2),
  shots integer,
  shots_on_target integer,
  goals integer,
  goals_conceded integer,
  xg numeric(6,2),
  raw_stats jsonb,
  updated_at timestamptz not null default now(),
  constraint uq_team_match_stat unique (match_id, team_id),
  constraint chk_team_stats_possession
    check (possession is null or possession between 0 and 100),
  constraint chk_team_stats_nonnegative
    check (
      (shots is null or shots >= 0)
      and (shots_on_target is null or shots_on_target >= 0)
      and (goals is null or goals >= 0)
      and (goals_conceded is null or goals_conceded >= 0)
      and (xg is null or xg >= 0)
    ),
  constraint chk_team_stats_shots_on_target
    check (
      shots is null
      or shots_on_target is null
      or shots_on_target <= shots
    )
);

create table public.player_match_stats (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  minutes_played smallint,
  goals smallint not null default 0,
  assists smallint not null default 0,
  rating numeric(4,2),
  raw_stats jsonb,
  updated_at timestamptz not null default now(),
  constraint uq_player_match_stat unique (match_id, player_id),
  constraint chk_player_stats_minutes
    check (minutes_played is null or minutes_played between 0 and 120),
  constraint chk_player_stats_nonnegative check (goals >= 0 and assists >= 0),
  constraint chk_player_stats_rating
    check (rating is null or rating between 0 and 10)
);

create table public.predictions (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  market text not null,
  pick text not null,
  confidence numeric(5,2),
  model_version text not null default 'v1',
  is_premium boolean not null default false,
  computed_at timestamptz not null default now(),
  constraint chk_prediction_market
    check (market in ('1X2', 'BTTS', 'OVER_2_5', 'UNDER_2_5', 'EXACT_SCORE')),
  constraint chk_prediction_pick
    check (
      (market = '1X2' and pick in ('HOME', 'DRAW', 'AWAY'))
      or (market = 'BTTS' and pick in ('YES', 'NO'))
      or (market = 'OVER_2_5' and pick = 'OVER')
      or (market = 'UNDER_2_5' and pick = 'UNDER')
      or (market = 'EXACT_SCORE' and pick ~ '^[0-9]{1,2}-[0-9]{1,2}$')
    ),
  constraint chk_prediction_confidence
    check (confidence is null or confidence between 0 and 100),
  constraint uq_prediction_run unique (match_id, market, model_version, computed_at)
);

create table public.transfer_impact_analyses (
  id uuid primary key default gen_random_uuid(),
  transfer_id uuid not null references public.transfers(id) on delete cascade,
  analysis_type text not null default 'initial',
  summary text,
  expected_delta jsonb,
  model_version text not null default 'v1',
  is_premium boolean not null default true,
  computed_at timestamptz not null default now(),
  constraint chk_transfer_analysis_type
    check (analysis_type in ('initial', 'reassessment', 'simulation')),
  constraint chk_transfer_analysis_delta
    check (expected_delta is null or jsonb_typeof(expected_delta) = 'object')
);

create table public.favorite_teams (
  user_id uuid not null references public.profiles(id) on delete cascade,
  team_id uuid not null references public.teams(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, team_id)
);

create table public.favorite_players (
  user_id uuid not null references public.profiles(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, player_id)
);

create table public.favorite_matches (
  user_id uuid not null references public.profiles(id) on delete cascade,
  match_id uuid not null references public.matches(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, match_id)
);

-- Les experts sont des comptes éditoriaux de confiance liés à un profil Auth.
-- Le backend écrit les experts et leurs pronostics, jamais les clients de l'application.
create table public.experts (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null unique references public.profiles(id) on delete restrict,
  display_name text not null
    check (
      display_name = btrim(display_name)
      and char_length(display_name) between 1 and 80
    ),
  bio text check (bio is null or char_length(bio) <= 1000),
  avatar_url text,
  is_active boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.expert_picks (
  id uuid primary key default gen_random_uuid(),
  expert_id uuid not null references public.experts(id) on delete restrict,
  match_id uuid not null references public.matches(id) on delete cascade,
  market text not null,
  pick text not null,
  confidence numeric(5,2),
  published_at timestamptz not null default now(),
  is_published boolean not null default false,
  result text not null default 'pending',
  settled_at timestamptz,
  created_at timestamptz not null default now(),
  constraint chk_expert_pick_market
    check (market in ('1X2', 'BTTS', 'OVER_2_5', 'UNDER_2_5', 'EXACT_SCORE')),
  constraint chk_expert_pick_value
    check (
      (market = '1X2' and pick in ('HOME', 'DRAW', 'AWAY'))
      or (market = 'BTTS' and pick in ('YES', 'NO'))
      or (market = 'OVER_2_5' and pick = 'OVER')
      or (market = 'UNDER_2_5' and pick = 'UNDER')
      or (market = 'EXACT_SCORE' and pick ~ '^[0-9]{1,2}-[0-9]{1,2}$')
    ),
  constraint chk_expert_pick_confidence
    check (confidence is null or confidence between 0 and 100),
  constraint chk_expert_pick_result
    check (
      (result = 'pending' and settled_at is null)
      or (result in ('won', 'lost', 'void') and settled_at is not null)
    ),
  constraint uq_expert_pick_per_market unique (expert_id, match_id, market)
);

create index idx_matches_kickoff on public.matches(kickoff_at);
create index idx_matches_competition on public.matches(competition_id);
create index idx_assignments_player_date
  on public.assignments(player_id, start_date desc);
create index idx_predictions_match on public.predictions(match_id);
create index idx_transfers_player_date
  on public.transfers(player_id, transfer_date desc);
create index idx_transfer_analyses_transfer
  on public.transfer_impact_analyses(transfer_id);
create index idx_player_match_stats_player
  on public.player_match_stats(player_id, match_id);
create index idx_expert_picks_match
  on public.expert_picks(match_id, published_at desc);
create index idx_expert_picks_expert
  on public.expert_picks(expert_id, published_at desc);

-- Une équipe ne peut avoir de statistiques de match que si elle en est l'un des participants.
create function public.validate_team_match_stats_side()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1
    from public.matches m
    where m.id = new.match_id
      and new.team_id in (m.home_team_id, m.away_team_id)
  ) then
    raise exception 'team_id must be the home or away team for match_id'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

create trigger trg_validate_team_match_stats_side
before insert or update of match_id, team_id on public.team_match_stats
for each row execute function public.validate_team_match_stats_side();

revoke all on function public.validate_team_match_stats_side()
  from public, anon, authenticated;

-- Synchroniser la création des profils avec Supabase Auth, y compris pour les utilisateurs existants.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name)
  values (
    new.id,
    nullif(btrim(coalesce(new.raw_user_meta_data ->> 'display_name', '')), '')
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function public.handle_new_user() from public, anon, authenticated;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

insert into public.profiles (id, display_name)
select
  u.id,
  nullif(btrim(coalesce(u.raw_user_meta_data ->> 'display_name', '')), '')
from auth.users u
on conflict (id) do nothing;

-- Cette fonction sans argument, limitée à l'utilisateur courant, permet aux politiques
-- de vérifier l'accès sans donner aux clients un accès direct aux profils privés.
create function public.current_user_is_premium()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.is_premium
      and (p.premium_until is null or p.premium_until > now())
  );
$$;

revoke all on function public.current_user_is_premium()
  from public, anon, authenticated;
grant execute on function public.current_user_is_premium()
  to anon, authenticated, service_role;

-- La sécurité au niveau des lignes (RLS) est activée partout. Les clients Web et mobiles
-- peuvent lire les données sportives publiées ; toutes les écritures privilégiées passent par le backend.
alter table public.profiles enable row level security;
alter table public.competitions enable row level security;
alter table public.teams enable row level security;
alter table public.players enable row level security;
alter table public.assignments enable row level security;
alter table public.matches enable row level security;
alter table public.transfers enable row level security;
alter table public.team_match_stats enable row level security;
alter table public.player_match_stats enable row level security;
alter table public.predictions enable row level security;
alter table public.transfer_impact_analyses enable row level security;
alter table public.favorite_teams enable row level security;
alter table public.favorite_players enable row level security;
alter table public.favorite_matches enable row level security;
alter table public.experts enable row level security;
alter table public.expert_picks enable row level security;

-- Révoquer les autorisations générales héritées avant d'accorder précisément
-- les accès nécessaires à l'application.
revoke all privileges on table
  public.profiles,
  public.competitions,
  public.teams,
  public.players,
  public.assignments,
  public.matches,
  public.transfers,
  public.team_match_stats,
  public.player_match_stats,
  public.predictions,
  public.transfer_impact_analyses,
  public.favorite_teams,
  public.favorite_players,
  public.favorite_matches,
  public.experts,
  public.expert_picks
from public, anon, authenticated;

grant select on table
  public.competitions,
  public.teams,
  public.players,
  public.assignments,
  public.matches,
  public.transfers,
  public.team_match_stats,
  public.player_match_stats
to anon, authenticated;

grant select on table public.profiles to authenticated;
grant update (display_name) on table public.profiles to authenticated;

grant select, delete on table
  public.favorite_teams,
  public.favorite_players,
  public.favorite_matches
to authenticated;
grant insert (user_id, team_id) on table public.favorite_teams to authenticated;
grant insert (user_id, player_id) on table public.favorite_players to authenticated;
grant insert (user_id, match_id) on table public.favorite_matches to authenticated;

grant select on table public.predictions, public.transfer_impact_analyses
to anon, authenticated;

-- Ne pas exposer aux clients publics l'identifiant Auth interne de l'expert.
grant select (id, display_name, bio, avatar_url, is_active, created_at)
  on table public.experts to anon, authenticated;
grant select on table public.expert_picks to anon, authenticated;

grant all privileges on table
  public.profiles,
  public.competitions,
  public.teams,
  public.players,
  public.assignments,
  public.matches,
  public.transfers,
  public.team_match_stats,
  public.player_match_stats,
  public.predictions,
  public.transfer_impact_analyses,
  public.favorite_teams,
  public.favorite_players,
  public.favorite_matches,
  public.experts,
  public.expert_picks
to service_role;

create policy profiles_own_read on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

create policy profiles_own_display_name_update on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy competitions_public_read on public.competitions
  for select to anon, authenticated using (true);
create policy teams_public_read on public.teams
  for select to anon, authenticated using (true);
create policy players_public_read on public.players
  for select to anon, authenticated using (true);
create policy assignments_public_read on public.assignments
  for select to anon, authenticated using (true);
create policy matches_public_read on public.matches
  for select to anon, authenticated using (true);
create policy transfers_public_read on public.transfers
  for select to anon, authenticated using (true);
create policy team_match_stats_public_read on public.team_match_stats
  for select to anon, authenticated using (true);
create policy player_match_stats_public_read on public.player_match_stats
  for select to anon, authenticated using (true);

create policy predictions_free_or_premium_read on public.predictions
  for select to anon, authenticated
  using (
    not is_premium
    or (select public.current_user_is_premium())
  );

create policy transfer_impact_free_or_premium_read
  on public.transfer_impact_analyses
  for select to anon, authenticated
  using (
    not is_premium
    or (select public.current_user_is_premium())
  );

create policy favorite_teams_own on public.favorite_teams
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy favorite_players_own on public.favorite_players
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy favorite_matches_own on public.favorite_matches
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy active_experts_public_read on public.experts
  for select to anon, authenticated
  using (is_active);

create policy published_expert_picks_public_read on public.expert_picks
  for select to anon, authenticated
  using (
    is_published
    and published_at <= now()
    and exists (
      select 1
      from public.experts e
      where e.id = expert_id
        and e.is_active
    )
  );

-- Les performances sont calculées à partir des pronostics réglés : elles ne peuvent donc
-- pas être modifiées indépendamment de l'historique public. security_invoker conserve la RLS ci-dessus.
create view public.expert_performance
with (security_invoker = true)
as
select
  e.id as expert_id,
  e.display_name,
  e.avatar_url,
  count(ep.id) as total_picks,
  count(ep.id) filter (where ep.result = 'pending') as pending_picks,
  count(ep.id) filter (where ep.result = 'won') as wins,
  count(ep.id) filter (where ep.result = 'lost') as losses,
  count(ep.id) filter (where ep.result = 'void') as void_picks,
  round(
    100.0 * count(ep.id) filter (where ep.result = 'won')
    / nullif(count(ep.id) filter (where ep.result in ('won', 'lost')), 0),
    2
  ) as success_rate
from public.experts e
left join public.expert_picks ep on ep.expert_id = e.id
where e.is_active
group by e.id, e.display_name, e.avatar_url;

grant select on table public.expert_performance to anon, authenticated;
grant select on table public.expert_performance to service_role;
