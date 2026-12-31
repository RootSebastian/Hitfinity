-- Hitfinity Arena & Auth Schema for Supabase (PostgreSQL)
-- Select ALL and run in Supabase Dashboard -> SQL Editor -> Run.

set search_path = public;

create table if not exists public.profiles (
  id text primary key,
  email text,
  name text not null default 'You',
  handle text not null unique,
  xp integer not null default 0,
  day_streak integer not null default 0,
  weekly_volume_kg double precision not null default 0,
  weekly_sessions integer not null default 0,
  total_sessions integer not null default 0,
  best_set_kg double precision not null default 0,
  pr_count integer not null default 0,
  last_workout_label text not null default 'No sessions yet',
  last_active_at timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.profiles add column if not exists email text;

create index if not exists idx_profiles_handle on public.profiles (lower(handle));
create index if not exists idx_profiles_weekly_vol on public.profiles (weekly_volume_kg desc);
create index if not exists idx_profiles_xp on public.profiles (xp desc);

create table if not exists public.friendships (
  user_id text not null references public.profiles(id) on delete cascade,
  friend_id text not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id)
);

create table if not exists public.duels (
  id text primary key,
  challenger_id text not null references public.profiles(id) on delete cascade,
  friend_id text not null references public.profiles(id) on delete cascade,
  friend_name text not null,
  friend_handle text not null,
  duel_type text not null,
  created_at timestamptz not null default now(),
  ends_at timestamptz not null
);

create index if not exists idx_duels_challenger on public.duels (challenger_id);

create table if not exists public.workout_posts (
  id text primary key,
  athlete_id text not null references public.profiles(id) on delete cascade,
  athlete_name text not null,
  athlete_handle text not null,
  title text not null,
  summary text not null,
  volume_kg double precision not null default 0,
  duration_minutes integer not null default 0,
  is_pr boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_posts_created on public.workout_posts (created_at desc);

create table if not exists public.post_hypes (
  post_id text not null references public.workout_posts(id) on delete cascade,
  user_id text not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

-- Automatically create a profile row whenever a user signs up via Email or Google.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  base_name text;
  gen_handle text;
begin
  base_name := coalesce(
    nullif(trim(new.raw_user_meta_data->>'full_name'), ''),
    nullif(trim(new.raw_user_meta_data->>'name'), ''),
    split_part(coalesce(new.email, 'lifter'), '@', 1)
  );
  gen_handle := '@' || lower(regexp_replace(base_name, '[^a-zA-Z0-9_]', '_', 'g'))
                || '_' || substr(replace(new.id::text, '-', ''), 1, 4);

  insert into public.profiles (id, email, name, handle)
  values (new.id::text, new.email, base_name, gen_handle)
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Server-side sanity constraints against API tampering
alter table public.profiles drop constraint if exists chk_profiles_len;
alter table public.profiles add constraint chk_profiles_len
  check (char_length(name) <= 40 and char_length(handle) <= 28);

alter table public.profiles drop constraint if exists chk_profiles_nonneg;
alter table public.profiles add constraint chk_profiles_nonneg
  check (xp >= 0 and day_streak >= 0 and weekly_volume_kg >= 0 and best_set_kg >= 0 and pr_count >= 0);

-- Row Level Security (strict ownership via auth.uid())
alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.duels enable row level security;
alter table public.workout_posts enable row level security;
alter table public.post_hypes enable row level security;

drop policy if exists "profiles_all" on public.profiles;
drop policy if exists "friendships_all" on public.friendships;
drop policy if exists "duels_all" on public.duels;
drop policy if exists "workout_posts_all" on public.workout_posts;
drop policy if exists "post_hypes_all" on public.post_hypes;

create policy "profiles_select_auth" on public.profiles
  for select to authenticated using (true);
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check (auth.uid()::text = id);
create policy "profiles_update_own" on public.profiles
  for update to authenticated using (auth.uid()::text = id) with check (auth.uid()::text = id);

create policy "friendships_select_own" on public.friendships
  for select to authenticated using (auth.uid()::text = user_id or auth.uid()::text = friend_id);
create policy "friendships_write_own" on public.friendships
  for insert to authenticated with check (auth.uid()::text = user_id);
create policy "friendships_delete_own" on public.friendships
  for delete to authenticated using (auth.uid()::text = user_id);

create policy "duels_select_own" on public.duels
  for select to authenticated using (auth.uid()::text = challenger_id or auth.uid()::text = friend_id);
create policy "duels_write_own" on public.duels
  for insert to authenticated with check (auth.uid()::text = challenger_id);
create policy "duels_delete_own" on public.duels
  for delete to authenticated using (auth.uid()::text = challenger_id);

create policy "posts_select_auth" on public.workout_posts
  for select to authenticated using (true);
create policy "posts_insert_own" on public.workout_posts
  for insert to authenticated with check (auth.uid()::text = athlete_id);
create policy "posts_delete_own" on public.workout_posts
  for delete to authenticated using (auth.uid()::text = athlete_id);

create policy "hypes_select_auth" on public.post_hypes
  for select to authenticated using (true);
create policy "hypes_write_own" on public.post_hypes
  for insert to authenticated with check (auth.uid()::text = user_id);
create policy "hypes_delete_own" on public.post_hypes
  for delete to authenticated using (auth.uid()::text = user_id);
