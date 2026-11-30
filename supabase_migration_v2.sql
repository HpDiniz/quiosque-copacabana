-- Supabase migration v2: social tables
create table if not exists public.friends (
  user_id uuid not null references auth.users(id) on delete cascade,
  friend_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'accepted' check (status in ('accepted','blocked')),
  created_at timestamptz default now(),
  primary key (user_id, friend_id)
);
create policy "users read own friends" on public.friends for select using (auth.uid() = user_id);
create policy "users manage own friends" on public.friends for all using (auth.uid() = user_id);

create table if not exists public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected')),
  created_at timestamptz default now()
);
create index if not exists friend_requests_to_idx on public.friend_requests (to_user_id, status);
create policy "receiver reads" on public.friend_requests for select using (auth.uid() = to_user_id);
create policy "sender reads" on public.friend_requests for select using (auth.uid() = from_user_id);
create policy "receiver updates" on public.friend_requests for update using (auth.uid() = to_user_id);
create policy "sender inserts" on public.friend_requests for insert with check (auth.uid() = from_user_id);

create table if not exists public.visits (
  id uuid primary key default gen_random_uuid(),
  visitor_id uuid not null references auth.users(id) on delete cascade,
  host_id uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz default now(),
  ended_at timestamptz
);
create policy "participants read" on public.visits for select using (auth.uid() in (visitor_id, host_id));
create policy "visitor inserts" on public.visits for insert with check (auth.uid() = visitor_id);
create policy "host/visitor updates" on public.visits for update using (auth.uid() in (visitor_id, host_id));

create table if not exists public.help_actions (
  id uuid primary key default gen_random_uuid(),
  helper_id uuid not null references auth.users(id) on delete cascade,
  host_id uuid not null references auth.users(id) on delete cascade,
  action_type text not null check (action_type in ('prep','accelerate','serve','bonus')),
  created_at timestamptz default now()
);
create index if not exists help_actions_idx on public.help_actions (helper_id, host_id, action_type, created_at);
create policy "participants read" on public.help_actions for select using (auth.uid() in (helper_id, host_id));
create policy "helper inserts" on public.help_actions for insert with check (auth.uid() = helper_id);

create table if not exists public.rankings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  score bigint not null,
  rank int not null,
  updated_at timestamptz default now()
);
create policy "public read" on public.rankings for select using (true);
