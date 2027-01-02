-- Événements de match Highlightly. Les statistiques des matchs, des équipes et
-- des joueurs existent déjà dans le schéma initial ; cette table conserve les
-- événements bruts du fournisseur ainsi que les champs d'affichage et de jointure.
create table public.match_events (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  external_fingerprint text not null,
  team_id uuid references public.teams(id) on delete set null,
  player_id uuid references public.players(id) on delete set null,
  assisting_player_id uuid references public.players(id) on delete set null,
  event_time text not null,
  event_type text not null,
  player_name text,
  assisting_player_name text,
  substituted_player_name text,
  raw_payload jsonb not null,
  updated_at timestamptz not null default now(),
  constraint uq_match_event_fingerprint
    unique (match_id, external_fingerprint)
);

create index idx_match_events_match_time
  on public.match_events(match_id, event_time);

alter table public.match_events enable row level security;
revoke all privileges on table public.match_events
  from public, anon, authenticated;
grant select on table public.match_events to anon, authenticated;
grant all privileges on table public.match_events to service_role;

create policy match_events_public_read on public.match_events
  for select to anon, authenticated using (true);
