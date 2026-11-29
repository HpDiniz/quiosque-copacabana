-- Supabase migration: user save table with RLS
create table if not exists public.saves (
  user_id uuid primary key references auth.users(id) on delete cascade,
  state jsonb not null,
  last_save_ts bigint not null,
  updated_at timestamptz default now()
);

alter table public.saves enable row level security;

create policy "users read own save" on public.saves
  for select using (auth.uid() = user_id);

create policy "users upsert own save" on public.saves
  for insert with check (auth.uid() = user_id);

create policy "users update own save" on public.saves
  for update using (auth.uid() = user_id);
