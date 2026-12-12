-- Rematches: a request is an invite row pointing at the finished game it follows.
alter table public.invites add column if not exists rematch_of uuid;
alter table public.wp_invites add column if not exists rematch_of uuid;
alter table public.ds_invites add column if not exists rematch_of uuid;
alter table public.yq_invites add column if not exists rematch_of uuid;
create index if not exists invites_rematch_of on public.invites (rematch_of) where rematch_of is not null;
create index if not exists wp_invites_rematch_of on public.wp_invites (rematch_of) where rematch_of is not null;
create index if not exists ds_invites_rematch_of on public.ds_invites (rematch_of) where rematch_of is not null;
create index if not exists yq_invites_rematch_of on public.yq_invites (rematch_of) where rematch_of is not null;
