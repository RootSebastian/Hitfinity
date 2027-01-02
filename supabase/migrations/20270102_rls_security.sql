-- Hitfinity Supabase Row Level Security Migration
-- Run in Supabase Dashboard -> SQL Editor -> Run (do not run blindly without reviewing).

set search_path = public;

-- 1. Schema updates for friend consent & safe public profile view
alter table public.friendships
  add column if not exists status text not null default 'pending';

alter table public.friendships
  drop constraint if exists chk_friendships_status;
alter table public.friendships
  add constraint chk_friendships_status
  check (status in ('pending', 'accepted'));

alter table public.friendships
  drop constraint if exists chk_friendships_no_self;
alter table public.friendships
  add constraint chk_friendships_no_self
  check (user_id <> friend_id);

-- Backfill existing friendships so current squads stay connected.
update public.friendships set status = 'accepted' where status is null or status = 'pending';

-- Safe profile view: excludes private fields such as email.
-- Owned by the migration role so authenticated users can read friends/search
-- by handle without opening SELECT on public.profiles to other users.
create or replace view public.public_profiles as
select
  id,
  name,
  handle,
  xp,
  day_streak,
  weekly_volume_kg,
  weekly_sessions,
  total_sessions,
  best_set_kg,
  pr_count,
  last_workout_label,
  last_active_at,
  updated_at
from public.profiles;

-- 2. Triggers to prevent spoofing copied names/handles or mutating friendship participants
create or replace function public.lock_friendship_participants()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.user_id <> old.user_id or new.friend_id <> old.friend_id then
    raise exception 'Friendship participants cannot be changed';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_friendships_lock_participants on public.friendships;
create trigger trg_friendships_lock_participants
  before update on public.friendships
  for each row execute procedure public.lock_friendship_participants();

create or replace function public.fill_duel_friend_snapshot()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p_name text;
  p_handle text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select name, handle into p_name, p_handle
  from public.profiles
  where id = new.friend_id;

  if p_handle is null then
    raise exception 'Opponent profile not found';
  end if;

  new.friend_name := p_name;
  new.friend_handle := p_handle;
  return new;
end;
$$;

drop trigger if exists trg_duels_fill_friend_snapshot on public.duels;
create trigger trg_duels_fill_friend_snapshot
  before insert or update on public.duels
  for each row execute procedure public.fill_duel_friend_snapshot();

create or replace function public.fill_post_athlete_snapshot()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  p_name text;
  p_handle text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select name, handle into p_name, p_handle
  from public.profiles
  where id = new.athlete_id;

  if p_handle is null then
    raise exception 'Athlete profile not found';
  end if;

  new.athlete_name := p_name;
  new.athlete_handle := p_handle;
  return new;
end;
$$;

drop trigger if exists trg_posts_fill_athlete_snapshot on public.workout_posts;
create trigger trg_posts_fill_athlete_snapshot
  before insert or update on public.workout_posts
  for each row execute procedure public.fill_post_athlete_snapshot();

-- Helper: checks whether two users share an accepted friendship.
create or replace function public.are_accepted_friends(a text, b text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.friendships f
    where f.status = 'accepted'
      and ((f.user_id = a and f.friend_id = b)
        or (f.user_id = b and f.friend_id = a))
  );
$$;

revoke all on function public.are_accepted_friends(text, text) from public, anon;
grant execute on function public.are_accepted_friends(text, text) to authenticated;

revoke all on function public.fill_duel_friend_snapshot() from public, anon;
revoke all on function public.fill_post_athlete_snapshot() from public, anon;

-- 3. Lock down table & view privileges (anon gets nothing)
revoke all on public.profiles, public.friendships, public.duels, public.workout_posts, public.post_hypes from anon;
revoke all on public.public_profiles from anon;

grant select, insert, update, delete on public.profiles to authenticated;
grant select on public.public_profiles to authenticated;
grant select, insert, update, delete on public.friendships to authenticated;
grant select, insert, delete on public.duels to authenticated;
grant select, insert, update, delete on public.workout_posts to authenticated;
grant select, insert, delete on public.post_hypes to authenticated;

-- 4. Enable RLS & replace policies
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.duels enable row level security;
alter table public.workout_posts enable row level security;
alter table public.post_hypes enable row level security;

drop policy if exists "profiles_all" on public.profiles;
drop policy if exists "profiles_select_auth" on public.profiles;
drop policy if exists "profiles_select_own" on public.profiles;
drop policy if exists "profiles_insert_own" on public.profiles;
drop policy if exists "profiles_update_own" on public.profiles;
drop policy if exists "profiles_delete_own" on public.profiles;

create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (auth.uid()::text = id);

create policy "profiles_insert_own" on public.profiles
  for insert to authenticated
  with check (auth.uid()::text = id);

create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using (auth.uid()::text = id)
  with check (auth.uid()::text = id);

create policy "profiles_delete_own" on public.profiles
  for delete to authenticated
  using (auth.uid()::text = id);

-- friendships
drop policy if exists "friendships_all" on public.friendships;
drop policy if exists "friendships_select_own" on public.friendships;
drop policy if exists "friendships_write_own" on public.friendships;
drop policy if exists "friendships_insert_request" on public.friendships;
drop policy if exists "friendships_accept_recipient" on public.friendships;
drop policy if exists "friendships_delete_own" on public.friendships;

create policy "friendships_select_own" on public.friendships
  for select to authenticated
  using (auth.uid()::text = user_id or auth.uid()::text = friend_id);

create policy "friendships_insert_request" on public.friendships
  for insert to authenticated
  with check (
    auth.uid()::text = user_id
    and user_id <> friend_id
    and status = 'pending'
  );

create policy "friendships_accept_recipient" on public.friendships
  for update to authenticated
  using (auth.uid()::text = friend_id and status = 'pending')
  with check (auth.uid()::text = friend_id and status = 'accepted');

create policy "friendships_delete_own" on public.friendships
  for delete to authenticated
  using (auth.uid()::text = user_id or auth.uid()::text = friend_id);

-- duels
drop policy if exists "duels_all" on public.duels;
drop policy if exists "duels_select_own" on public.duels;
drop policy if exists "duels_write_own" on public.duels;
drop policy if exists "duels_insert_friend_only" on public.duels;
drop policy if exists "duels_delete_own" on public.duels;

create policy "duels_select_own" on public.duels
  for select to authenticated
  using (auth.uid()::text = challenger_id or auth.uid()::text = friend_id);

create policy "duels_insert_friend_only" on public.duels
  for insert to authenticated
  with check (
    auth.uid()::text = challenger_id
    and challenger_id <> friend_id
    and public.are_accepted_friends(challenger_id, friend_id)
  );

create policy "duels_delete_own" on public.duels
  for delete to authenticated
  using (auth.uid()::text = challenger_id or auth.uid()::text = friend_id);

-- workout_posts
drop policy if exists "workout_posts_all" on public.workout_posts;
drop policy if exists "posts_select_auth" on public.workout_posts;
drop policy if exists "posts_select_friends" on public.workout_posts;
drop policy if exists "posts_insert_own" on public.workout_posts;
drop policy if exists "posts_update_own" on public.workout_posts;
drop policy if exists "posts_delete_own" on public.workout_posts;

create policy "posts_select_friends" on public.workout_posts
  for select to authenticated
  using (
    auth.uid()::text = athlete_id
    or public.are_accepted_friends(auth.uid()::text, athlete_id)
  );

create policy "posts_insert_own" on public.workout_posts
  for insert to authenticated
  with check (auth.uid()::text = athlete_id);

create policy "posts_update_own" on public.workout_posts
  for update to authenticated
  using (auth.uid()::text = athlete_id)
  with check (auth.uid()::text = athlete_id);

create policy "posts_delete_own" on public.workout_posts
  for delete to authenticated
  using (auth.uid()::text = athlete_id);

-- post_hypes
drop policy if exists "post_hypes_all" on public.post_hypes;
drop policy if exists "hypes_select_auth" on public.post_hypes;
drop policy if exists "hypes_select_friends" on public.post_hypes;
drop policy if exists "hypes_write_own" on public.post_hypes;
drop policy if exists "hypes_delete_own" on public.post_hypes;

create policy "hypes_select_friends" on public.post_hypes
  for select to authenticated
  using (
    exists (
      select 1
      from public.workout_posts wp
      where wp.id = post_id
        and (wp.athlete_id = auth.uid()::text
          or public.are_accepted_friends(auth.uid()::text, wp.athlete_id))
    )
  );

create policy "hypes_write_own" on public.post_hypes
  for insert to authenticated
  with check (
    auth.uid()::text = user_id
    and exists (
      select 1
      from public.workout_posts wp
      where wp.id = post_id
        and (wp.athlete_id = auth.uid()::text
          or public.are_accepted_friends(auth.uid()::text, wp.athlete_id))
    )
  );

create policy "hypes_delete_own" on public.post_hypes
  for delete to authenticated
  using (auth.uid()::text = user_id);
