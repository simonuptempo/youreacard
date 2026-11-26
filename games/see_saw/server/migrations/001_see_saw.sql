-- See Saw online challenges, on the shared "youreacard" Supabase project.
-- A challenge is a code and a seed: the host and one friend each play the same run
-- (same cards, places and questions) whenever they like, then see who did better.
-- The see-saw function replays every run's moves to check the score.

create table public.ss_challenges (
  code text primary key,
  seed bigint not null,
  host uuid not null references auth.users(id) on delete cascade,
  host_name text not null,
  guest uuid references auth.users(id) on delete cascade,
  guest_name text,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '14 days'
);
create index ss_challenges_host_idx on public.ss_challenges (host);
create index ss_challenges_guest_idx on public.ss_challenges (guest);

create table public.ss_runs (
  code text not null references public.ss_challenges(code) on delete cascade,
  player uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  moves jsonb,
  points int,
  cleared int,
  primary key (code, player)
);
create index ss_runs_player_idx on public.ss_runs (player);

-- Server only: the see-saw function uses the service role; no client policies.
alter table public.ss_challenges enable row level security;
alter table public.ss_runs enable row level security;
