-- Dire Straights: online games (two players), on the shared "youreacard" Supabase project.
-- Its own tables (ds_*), so Gem Heist's games, invites and matchmaking are untouched.
-- Accounts and profiles (public.profiles) are shared with Gem Heist.

create table public.ds_games (
  id uuid primary key default gen_random_uuid(),
  status text not null default 'active' check (status in ('active', 'finished', 'abandoned')),
  seat0 uuid references auth.users(id) on delete set null,
  seat1 uuid references auth.users(id) on delete set null,
  state jsonb not null,
  current_seat int not null default 0,   -- 2: both players pick for the final pass
  winner int not null default -1,
  move_count int not null default 0,
  via text not null default 'invite' check (via in ('invite', 'match')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index ds_games_seat0_idx on public.ds_games (seat0);
create index ds_games_seat1_idx on public.ds_games (seat1);

create table public.ds_moves (
  game_id uuid not null references public.ds_games(id) on delete cascade,
  seq int not null,
  seat int not null,
  move jsonb not null,
  created_at timestamptz not null default now(),
  primary key (game_id, seq)
);

create table public.ds_invites (
  code text primary key,
  host uuid not null references auth.users(id) on delete cascade,
  guest uuid references auth.users(id) on delete cascade,
  guest_name text,
  status text not null default 'open' check (status in ('open', 'pending', 'accepted', 'declined', 'expired')),
  game_id uuid references public.ds_games(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days'
);
create index ds_invites_host_idx on public.ds_invites (host);
create index ds_invites_guest_idx on public.ds_invites (guest);
create index ds_invites_game_idx on public.ds_invites (game_id);

create table public.ds_match_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now()
);

-- Server only: the dire-straights function uses the service role; no client policies.
alter table public.ds_games enable row level security;
alter table public.ds_moves enable row level security;
alter table public.ds_invites enable row level security;
alter table public.ds_match_queue enable row level security;

create or replace function public.take_ds_match(me uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare other uuid;
begin
  select user_id into other from public.ds_match_queue
   where user_id <> me order by joined_at limit 1 for update skip locked;
  if other is null then
    insert into public.ds_match_queue (user_id) values (me) on conflict (user_id) do nothing;
    return null;
  end if;
  delete from public.ds_match_queue where user_id in (me, other);
  return other;
end $$;
revoke execute on function public.take_ds_match(uuid) from public, anon, authenticated;
