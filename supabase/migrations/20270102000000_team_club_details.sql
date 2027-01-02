alter table public.teams
  add column if not exists stadium text,
  add column if not exists city text,
  add column if not exists coach text,
  add column if not exists president text;
