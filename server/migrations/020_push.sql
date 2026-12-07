-- Turn notifications: device tokens, a once-per-move log, and a trigger on each game table that
-- tells the push function when the turn passes to a player who couldn't move before.

create table if not exists public.push_tokens (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  sandbox boolean,                 -- null until Apple tells us which server the token belongs to
  updated_at timestamptz not null default now()
);
create index if not exists push_tokens_user_idx on public.push_tokens (user_id);
alter table public.push_tokens enable row level security;

-- One notification per game move, however often the hook is called.
create table if not exists public.push_sent (
  move_key text primary key,
  sent_at timestamptz not null default now()
);
alter table public.push_sent enable row level security;

create or replace function public.notify_turn() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'active' and new.current_seat is distinct from old.current_seat then
    perform net.http_post(
      url := 'https://ktomoljsvbpftptwqcqy.supabase.co/functions/v1/push',
      headers := '{"Content-Type":"application/json"}'::jsonb,
      body := jsonb_build_object('action', 'turn', 'table', tg_table_name, 'game_id', new.id,
                                 'old_seat', old.current_seat, 'move_count', new.move_count)
    );
  end if;
  return new;
end $$;
revoke execute on function public.notify_turn() from public, anon, authenticated;

drop trigger if exists notify_turn on public.games;
create trigger notify_turn after update of current_seat on public.games for each row execute function public.notify_turn();
drop trigger if exists notify_turn on public.wp_games;
create trigger notify_turn after update of current_seat on public.wp_games for each row execute function public.notify_turn();
drop trigger if exists notify_turn on public.ds_games;
create trigger notify_turn after update of current_seat on public.ds_games for each row execute function public.notify_turn();
drop trigger if exists notify_turn on public.yq_games;
create trigger notify_turn after update of current_seat on public.yq_games for each row execute function public.notify_turn();

-- Invites: tell the host someone entered their code, and tell them they've been let in.
create or replace function public.notify_invite() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (new.status = 'pending' and old.status is distinct from 'pending') or (new.status = 'accepted' and old.status is distinct from 'accepted') then
    perform net.http_post(
      url := 'https://ktomoljsvbpftptwqcqy.supabase.co/functions/v1/push',
      headers := '{"Content-Type":"application/json"}'::jsonb,
      body := jsonb_build_object('action', 'invite', 'table', tg_table_name, 'code', new.code)
    );
  end if;
  return new;
end $$;
revoke execute on function public.notify_invite() from public, anon, authenticated;

drop trigger if exists notify_invite on public.invites;
create trigger notify_invite after update of status on public.invites for each row execute function public.notify_invite();
drop trigger if exists notify_invite on public.wp_invites;
create trigger notify_invite after update of status on public.wp_invites for each row execute function public.notify_invite();
drop trigger if exists notify_invite on public.ds_invites;
create trigger notify_invite after update of status on public.ds_invites for each row execute function public.notify_invite();
drop trigger if exists notify_invite on public.yq_invites;
create trigger notify_invite after update of status on public.yq_invites for each row execute function public.notify_invite();
