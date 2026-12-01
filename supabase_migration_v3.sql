-- Supabase migration v3: server-authoritative validation for sales, production,
-- upgrades, ranking, visits and help.
--
-- Apply in a real Supabase project (not done in this environment):
--   supabase db push
-- Requires migrations v1 (saves) and v2 (social tables) already applied.
--
-- Security model:
-- * The client sends only ids and claimed values.
-- * Prices, XP, durations, costs and ceilings are recomputed from server tables.
-- * Every mutating operation uses a client op id for idempotency.
-- * server_operations / server_rejections have RLS with no client write policy;
--   only the SECURITY DEFINER functions below write them.
-- * Rejections store a short op hash plus reason, never tokens or player data.

create table if not exists public.server_products (
  id text primary key,
  sell_price int not null check (sell_price >= 0),
  input_cost int not null check (input_cost >= 0),
  xp_reward int not null check (xp_reward >= 0),
  unlock_level int not null check (unlock_level >= 1)
);

insert into public.server_products (id, sell_price, input_cost, xp_reward, unlock_level) values
  ('agua_coco', 8, 2, 2, 1),
  ('acai', 12, 4, 3, 2),
  ('pastel', 15, 5, 4, 3),
  ('mate', 6, 1, 1, 1)
on conflict (id) do update set
  sell_price = excluded.sell_price,
  input_cost = excluded.input_cost,
  xp_reward = excluded.xp_reward,
  unlock_level = excluded.unlock_level;

create table if not exists public.server_recipes (
  id text primary key references public.server_products(id) on delete cascade,
  base_time numeric not null check (base_time > 0)
);

insert into public.server_recipes (id, base_time) values
  ('agua_coco', 4.0),
  ('acai', 6.0),
  ('pastel', 8.0),
  ('mate', 3.0)
on conflict (id) do update set base_time = excluded.base_time;

create table if not exists public.server_stations (
  id text primary key,
  base_cost int not null check (base_cost >= 0),
  unlock_level int not null check (unlock_level >= 1)
);

insert into public.server_stations (id, base_cost, unlock_level) values
  ('balcao', 0, 1),
  ('cozinha1', 200, 1),
  ('cozinha2', 500, 3),
  ('cozinha3', 1200, 5),
  ('cozinha4', 1500, 3)
on conflict (id) do update set
  base_cost = excluded.base_cost,
  unlock_level = excluded.unlock_level;

create table if not exists public.server_expansions (
  id text primary key,
  cost int not null check (cost >= 0),
  requires text[] not null default '{}',
  min_level int not null default 1,
  capacity int not null default 0,
  adds_station text not null default ''
);

insert into public.server_expansions (id, cost, requires, min_level, capacity, adds_station) values
  ('salao', 300, '{}', 1, 2, ''),
  ('cozinha_extra', 800, '{salao}', 3, 1, 'cozinha4'),
  ('varanda', 600, '{salao}', 2, 2, '')
on conflict (id) do update set
  cost = excluded.cost,
  requires = excluded.requires,
  min_level = excluded.min_level,
  capacity = excluded.capacity,
  adds_station = excluded.adds_station;

create table if not exists public.server_player_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  started_at timestamptz not null default now()
);

alter table public.server_player_state enable row level security;
drop policy if exists "users read own player state" on public.server_player_state;
create policy "users read own player state" on public.server_player_state
  for select using (auth.uid() = user_id);

create table if not exists public.server_operations (
  op_id text primary key,
  user_id uuid not null default auth.uid(),
  kind text not null,
  result jsonb,
  started_at timestamptz default now(),
  created_at timestamptz default now()
);

create table if not exists public.server_rejections (
  id bigint generated always as identity primary key,
  user_id uuid default auth.uid(),
  kind text not null,
  reason text not null,
  op_hash text,
  created_at timestamptz default now()
);

alter table public.server_operations enable row level security;
alter table public.server_rejections enable row level security;

drop policy if exists "users read own operations" on public.server_operations;
create policy "users read own operations" on public.server_operations
  for select using (auth.uid() = user_id);

drop policy if exists "users read own rejections" on public.server_rejections;
create policy "users read own rejections" on public.server_rejections
  for select using (auth.uid() = user_id);

-- No insert/update/delete policies: writes happen only through SECURITY DEFINER functions.

create or replace function public.server_log_rejection(
  p_kind text,
  p_reason text,
  p_op_id text
) returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.server_rejections (user_id, kind, reason, op_hash)
  values (auth.uid(), p_kind, p_reason, substr(md5(coalesce(p_op_id, '')), 1, 12));
$$;

grant execute on function public.server_log_rejection(text, text, text) to authenticated;

-- ---------------------------------------------------------------- sales ---

create or replace function public.server_submit_sale(
  p_op_id text,
  p_product_id text,
  p_customer_mult numeric,
  p_claimed_price int,
  p_claimed_xp int
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_prod public.server_products%rowtype;
  v_state jsonb;
  v_expected_price int;
  v_expected_xp int;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
  v_result jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('sale', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;

  select * into v_prod from public.server_products where id = p_product_id;
  if not found then
    perform public.server_log_rejection('sale', 'unknown_product', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_product');
  end if;
  if p_customer_mult not in (1.0, 1.2) then
    perform public.server_log_rejection('sale', 'invalid_multiplier', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'invalid_multiplier');
  end if;

  v_expected_price := floor(v_prod.sell_price * p_customer_mult);
  v_expected_xp := v_prod.xp_reward;

  if p_claimed_price <> v_expected_price then
    perform public.server_log_rejection('sale', 'price_mismatch', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'price_mismatch');
  end if;
  if p_claimed_xp <> v_expected_xp then
    perform public.server_log_rejection('sale', 'xp_mismatch', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'xp_mismatch');
  end if;

  select state into v_state from public.saves where user_id = v_uid for update;
  if not found then
    perform public.server_log_rejection('sale', 'no_save', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;
  if not (v_state->'unlocked_products' ? p_product_id) then
    perform public.server_log_rejection('sale', 'product_locked', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'product_locked');
  end if;
  if coalesce((v_state->>'level')::int, 1) < v_prod.unlock_level then
    perform public.server_log_rejection('sale', 'level_too_low', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'level_too_low');
  end if;
  if coalesce((v_state->'inventory'->>p_product_id)::int, 0) < 1 then
    perform public.server_log_rejection('sale', 'no_inventory', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_inventory');
  end if;

  insert into public.server_operations (op_id, user_id, kind, result)
  values (p_op_id, v_uid, 'sale', null)
  on conflict (op_id) do nothing
  returning true into v_inserted;

  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('sale', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true));
  end if;

  v_result := jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'coins', coalesce((v_state->>'coins')::int, 0) + v_expected_price,
    'xp', coalesce((v_state->>'xp')::int, 0) + v_expected_xp,
    'coins_delta', v_expected_price,
    'xp_delta', v_expected_xp,
    'authoritative', true
  );

  update public.saves
  set state = jsonb_set(
        jsonb_set(
          jsonb_set(
            state,
            '{coins}',
            to_jsonb(coalesce((state->>'coins')::int, 0) + v_expected_price)
          ),
          '{xp}',
          to_jsonb(coalesce((state->>'xp')::int, 0) + v_expected_xp)
        ),
        '{inventory}',
        jsonb_set(
          coalesce(state->'inventory', '{}'::jsonb),
          array[p_product_id],
          to_jsonb(coalesce((state->'inventory'->>p_product_id)::int, 0) - 1)
        )
      ),
      last_save_ts = (extract(epoch from clock_timestamp()) * 1000)::bigint,
      updated_at = now()
  where user_id = v_uid;

  update public.server_operations set result = v_result where op_id = p_op_id;
  return v_result;
end;
$$;

grant execute on function public.server_submit_sale(text, text, numeric, int, int) to authenticated;

-- ----------------------------------------------------------- production ---

create or replace function public.server_start_production(
  p_op_id text,
  p_station_id text,
  p_product_id text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_state jsonb;
  v_station jsonb;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
  v_result jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('production', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;
  if not exists (select 1 from public.server_stations where id = p_station_id) then
    perform public.server_log_rejection('production', 'unknown_station', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_station');
  end if;
  if not exists (select 1 from public.server_recipes where id = p_product_id) then
    perform public.server_log_rejection('production', 'unknown_product', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_product');
  end if;

  select state into v_state from public.saves where user_id = v_uid for update;
  if not found then
    perform public.server_log_rejection('production', 'no_save', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;
  if not (v_state->'unlocked_stations' ? p_station_id) then
    perform public.server_log_rejection('production', 'station_locked', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'station_locked');
  end if;
  if not (v_state->'unlocked_products' ? p_product_id) then
    perform public.server_log_rejection('production', 'product_locked', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'product_locked');
  end if;
  if coalesce((v_state->>'level')::int, 1) <
      (select unlock_level from public.server_products where id = p_product_id) then
    perform public.server_log_rejection('production', 'product_level_too_low', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'product_level_too_low');
  end if;
  if coalesce((v_state->>'level')::int, 1) <
      (select unlock_level from public.server_stations where id = p_station_id) then
    perform public.server_log_rejection('production', 'station_level_too_low', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'station_level_too_low');
  end if;

  v_station := coalesce(v_state->'stations'->p_station_id, '{}'::jsonb);
  v_result := jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'product_id', p_product_id,
    'station_id', p_station_id,
    'station_level', coalesce((v_station->>'level')::int, 1),
    'authoritative', true
  );

  insert into public.server_operations (op_id, user_id, kind, result, started_at)
  values (p_op_id, v_uid, 'production', v_result, clock_timestamp())
  on conflict (op_id) do nothing
  returning true into v_inserted;

  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('production', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true));
  end if;
  return v_result;
end;
$$;

grant execute on function public.server_start_production(text, text, text) to authenticated;

create or replace function public.server_claim_production(p_op_id text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_op public.server_operations%rowtype;
  v_state jsonb;
  v_station jsonb;
  v_base numeric;
  v_level int;
  v_mult numeric;
  v_expected numeric;
  v_elapsed numeric;
  v_result jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;

  select * into v_op from public.server_operations
  where op_id = p_op_id and user_id = v_uid and kind = 'production'
  for update;
  if not found then
    perform public.server_log_rejection('production', 'unknown_op', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_op');
  end if;
  if coalesce((v_op.result->>'claimed')::boolean, false) then
    return v_op.result || jsonb_build_object('duplicate', true);
  end if;

  select state into v_state from public.saves where user_id = v_uid for update;
  if not found then
    perform public.server_log_rejection('production', 'no_save', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;

  select base_time into v_base from public.server_recipes where id = v_op.result->>'product_id';
  -- Use the level registered when the operation started, not the current level.
  v_level := greatest(coalesce((v_op.result->>'station_level')::int, 1), 1);
  v_mult := 1.0 + (v_level - 1) * 0.2;
  if (v_state->'purchased_upgrades') ? 'velocidade' then
    v_mult := v_mult * 1.2;
  end if;
  v_expected := v_base / v_mult;
  v_elapsed := extract(epoch from (clock_timestamp() - v_op.started_at));
  if v_elapsed + 0.05 < v_expected then
    perform public.server_log_rejection('production', 'too_fast', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'too_fast');
  end if;

  v_result := v_op.result || jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'claimed', true,
    'expected_time', v_expected,
    'authoritative', true
  );

  update public.saves
  set state = jsonb_set(
        state,
        '{inventory}',
        jsonb_set(
          coalesce(state->'inventory', '{}'::jsonb),
          array[v_op.result->>'product_id'],
          to_jsonb(coalesce((state->'inventory'->>(v_op.result->>'product_id'))::int, 0) + 1)
        )
      ),
      last_save_ts = (extract(epoch from clock_timestamp()) * 1000)::bigint,
      updated_at = now()
  where user_id = v_uid;

  update public.server_operations set result = v_result where op_id = p_op_id;
  return v_result;
end;
$$;

grant execute on function public.server_claim_production(text) to authenticated;

-- -------------------------------------------------------------- upgrade ---

create or replace function public.server_upgrade_station(
  p_op_id text,
  p_station_id text,
  p_claimed_cost int
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_state jsonb;
  v_station jsonb;
  v_base int;
  v_unlock int;
  v_level int;
  v_expected int;
  v_coins int;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
  v_result jsonb;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('upgrade', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;

  select base_cost, unlock_level into v_base, v_unlock from public.server_stations where id = p_station_id;
  if not found then
    perform public.server_log_rejection('upgrade', 'unknown_station', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_station');
  end if;

  select state into v_state from public.saves where user_id = v_uid for update;
  if not found then
    perform public.server_log_rejection('upgrade', 'no_save', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;

  if coalesce((v_state->>'level')::int, 1) < v_unlock then
    perform public.server_log_rejection('upgrade', 'station_level_too_low', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'station_level_too_low');
  end if;
  v_station := coalesce(v_state->'stations'->p_station_id, '{}'::jsonb);
  v_level := greatest(coalesce((v_station->>'level')::int, 1), 1);
  v_expected := greatest(v_base, 100) * v_level;
  v_coins := coalesce((v_state->>'coins')::int, 0);

  if p_claimed_cost <> v_expected then
    perform public.server_log_rejection('upgrade', 'cost_mismatch', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'cost_mismatch');
  end if;
  if v_coins < v_expected then
    perform public.server_log_rejection('upgrade', 'insufficient_balance', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'insufficient_balance');
  end if;

  insert into public.server_operations (op_id, user_id, kind, result)
  values (p_op_id, v_uid, 'upgrade', null)
  on conflict (op_id) do nothing
  returning true into v_inserted;

  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('upgrade', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true));
  end if;

  v_station := jsonb_set(v_station, '{level}', to_jsonb(v_level + 1));
  v_result := jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'level', v_level + 1,
    'coins', v_coins - v_expected,
    'coins_delta', -v_expected,
    'authoritative', true
  );

  update public.saves
  set state = jsonb_set(
        jsonb_set(
          jsonb_set(
            state,
            '{coins}',
            to_jsonb(v_coins - v_expected)
          ),
          '{stations}',
          jsonb_set(coalesce(state->'stations', '{}'::jsonb), array[p_station_id], v_station)
        ),
        '{unlocked_stations}',
        case
          when (state->'unlocked_stations') ? p_station_id then state->'unlocked_stations'
          else coalesce(state->'unlocked_stations', '[]'::jsonb) || to_jsonb(p_station_id)
        end
      ),
      last_save_ts = (extract(epoch from clock_timestamp()) * 1000)::bigint,
      updated_at = now()
  where user_id = v_uid;

  update public.server_operations set result = v_result where op_id = p_op_id;
  return v_result;
end;
$$;

grant execute on function public.server_upgrade_station(text, text, int) to authenticated;

-- -------------------------------------------------------------- ranking ---

create or replace function public.server_submit_score(
  p_score bigint,
  p_play_seconds numeric default 0
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_state jsonb;
  v_level int;
  v_ceiling bigint;
  v_started timestamptz;
  v_elapsed numeric;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  select state into v_state from public.saves where user_id = v_uid;
  if not found then
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;
  v_level := greatest(coalesce((v_state->>'level')::int, 1), 1);
  -- Derive play time from server timestamps; never trust p_play_seconds.
  insert into public.server_player_state (user_id) values (v_uid)
  on conflict (user_id) do nothing;
  select started_at into v_started from public.server_player_state where user_id = v_uid;
  v_elapsed := least(greatest(extract(epoch from (clock_timestamp() - v_started)), 0), 604800);
  v_ceiling := v_level * 120 + floor(v_elapsed * 2);

  if p_score < 0 then
    perform public.server_log_rejection('score', 'negative_score', '');
    return jsonb_build_object('ok', false, 'reason', 'negative_score');
  end if;
  if p_score > v_ceiling then
    perform public.server_log_rejection('score', 'score_above_ceiling', '');
    return jsonb_build_object('ok', false, 'reason', 'score_above_ceiling');
  end if;

  insert into public.rankings (user_id, score, rank)
  values (v_uid, p_score, 0)
  on conflict (user_id) do update
    set score = greatest(public.rankings.score, excluded.score),
        updated_at = now();

  with r as (
    select user_id, row_number() over (order by score desc, updated_at asc) as rn
    from public.rankings
  )
  update public.rankings set rank = r.rn from r where public.rankings.user_id = r.user_id;

  return jsonb_build_object('ok', true, 'score', p_score, 'authoritative', true);
end;
$$;

grant execute on function public.server_submit_score(bigint, numeric) to authenticated;

-- --------------------------------------------------------- visits / help ---

create or replace function public.server_start_visit(
  p_op_id text,
  p_host_id uuid
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_open public.visits%rowtype;
  v_visit_id uuid;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('visit', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;
  if p_host_id = v_uid then
    perform public.server_log_rejection('visit', 'self_visit', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'self_visit');
  end if;

  select * into v_open from public.visits
  where visitor_id = v_uid and ended_at is null
  order by started_at desc limit 1;
  if found then
    if v_open.host_id = p_host_id then
      return jsonb_build_object('ok', true, 'visit_id', v_open.id, 'duplicate', true, 'authoritative', true);
    end if;
    perform public.server_log_rejection('visit', 'visit_already_active', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'visit_already_active');
  end if;

  insert into public.server_operations (op_id, user_id, kind, result)
  values (p_op_id, v_uid, 'visit', null)
  on conflict (op_id) do nothing
  returning true into v_inserted;
  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('visit', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true));
  end if;

  insert into public.visits (visitor_id, host_id) values (v_uid, p_host_id)
  returning id into v_visit_id;

  v_existing.result := jsonb_build_object(
    'ok', true, 'visit_id', v_visit_id, 'host_id', p_host_id,
    'duplicate', false, 'authoritative', true);
  update public.server_operations set result = v_existing.result where op_id = p_op_id;
  return v_existing.result;
end;
$$;

grant execute on function public.server_start_visit(text, uuid) to authenticated;

create or replace function public.server_end_visit(p_op_id text, p_visit_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('visit', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;
  update public.visits
  set ended_at = now()
  where id = p_visit_id and visitor_id = v_uid and ended_at is null;
  if not found then
    return jsonb_build_object('ok', true, 'duplicate', true, 'authoritative', true);
  end if;
  return jsonb_build_object('ok', true, 'duplicate', false, 'authoritative', true);
end;
$$;

grant execute on function public.server_end_visit(text, uuid) to authenticated;

create or replace function public.server_record_help(
  p_op_id text,
  p_host_id uuid,
  p_action_type text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_last timestamptz;
  v_wait numeric;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if coalesce(p_op_id, '') = '' then
    perform public.server_log_rejection('help', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;
  if p_action_type not in ('prep', 'accelerate', 'serve', 'bonus') then
    perform public.server_log_rejection('help', 'unknown_action', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_action');
  end if;
  if p_host_id = v_uid then
    perform public.server_log_rejection('help', 'self_help', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'self_help');
  end if;

  select max(created_at) into v_last from public.help_actions
  where helper_id = v_uid and host_id = p_host_id and action_type = p_action_type;
  if v_last is not null then
    v_wait := 60 - extract(epoch from (clock_timestamp() - v_last));
    if v_wait > 0 then
      return jsonb_build_object(
        'ok', false, 'allowed', false, 'reason', 'cooldown',
        'cooldown_remaining_sec', ceil(v_wait), 'authoritative', true);
    end if;
  end if;

  insert into public.server_operations (op_id, user_id, kind, result)
  values (p_op_id, v_uid, 'help', null)
  on conflict (op_id) do nothing
  returning true into v_inserted;
  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('help', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true));
  end if;

  insert into public.help_actions (helper_id, host_id, action_type)
  values (v_uid, p_host_id, p_action_type);

  v_existing.result := jsonb_build_object(
    'ok', true, 'allowed', true, 'cooldown_remaining_sec', 0,
    'effect', jsonb_build_object('action', p_action_type),
    'duplicate', false, 'authoritative', true);
  update public.server_operations set result = v_existing.result where op_id = p_op_id;
  return v_existing.result;
end;
$$;

grant execute on function public.server_record_help(text, uuid, text) to authenticated;


-- --------------------------------------------------------- expansions ---

create or replace function public.server_purchase_expansion(
  p_op_id text,
  p_expansion_id text,
  p_claimed_cost int
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_state jsonb;
  v_exp public.server_expansions%rowtype;
  v_owned jsonb;
  v_coins int;
  v_level int;
  v_req text;
  v_station jsonb;
  v_result jsonb;
  v_existing public.server_operations%rowtype;
  v_inserted boolean := false;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if not public.server_op_id_valid(p_op_id) then
    perform public.server_log_rejection('expansion', 'missing_op_id', '');
    return jsonb_build_object('ok', false, 'reason', 'missing_op_id');
  end if;

  -- Replay by the same owner: return the stored outcome, never charge again.
  select * into v_existing from public.server_operations
  where op_id = p_op_id and user_id = v_uid and kind = 'expansion';
  if found then
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true))
      || jsonb_build_object('duplicate', true);
  end if;

  select * into v_exp from public.server_expansions where id = p_expansion_id;
  if not found then
    perform public.server_log_rejection('expansion', 'unknown_expansion', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'unknown_expansion');
  end if;

  select state into v_state from public.saves where user_id = v_uid for update;
  if not found then
    perform public.server_log_rejection('expansion', 'no_save', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;

  v_owned := coalesce(v_state->'expansions', '[]'::jsonb);
  if v_owned ? p_expansion_id then
    perform public.server_log_rejection('expansion', 'already_owned', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'already_owned',
      'coins', coalesce((v_state->>'coins')::int, 0),
      'capacity', 4 + coalesce((v_state->>'capacity_bonus')::int, 0),
      'authoritative', true);
  end if;

  v_level := greatest(coalesce((v_state->>'level')::int, 1), 1);
  if v_level < v_exp.min_level then
    perform public.server_log_rejection('expansion', 'level_too_low', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'level_too_low');
  end if;

  if v_exp.requires is not null then
    foreach v_req in array v_exp.requires loop
      if not (v_owned ? v_req) then
        perform public.server_log_rejection('expansion', 'prerequisite_missing', p_op_id);
        return jsonb_build_object('ok', false, 'reason', 'prerequisite_missing');
      end if;
    end loop;
  end if;

  if p_claimed_cost <> v_exp.cost then
    perform public.server_log_rejection('expansion', 'cost_mismatch', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'cost_mismatch');
  end if;

  v_coins := coalesce((v_state->>'coins')::int, 0);
  if v_coins < v_exp.cost then
    perform public.server_log_rejection('expansion', 'insufficient_balance', p_op_id);
    return jsonb_build_object('ok', false, 'reason', 'insufficient_balance');
  end if;

  -- Reserve the op id before mutating the save. The unique op_id closes the
  -- concurrent window and lets a foreign owner be rejected instead of silently
  -- skipping the insert.
  insert into public.server_operations (op_id, user_id, kind, result)
  values (p_op_id, v_uid, 'expansion', null)
  on conflict (op_id) do nothing
  returning true into v_inserted;

  if not coalesce(v_inserted, false) then
    select * into v_existing from public.server_operations where op_id = p_op_id;
    if v_existing.user_id <> v_uid then
      perform public.server_log_rejection('expansion', 'op_owner_mismatch', p_op_id);
      return jsonb_build_object('ok', false, 'reason', 'op_owner_mismatch');
    end if;
    return coalesce(v_existing.result, jsonb_build_object('ok', true, 'duplicate', true))
      || jsonb_build_object('duplicate', true);
  end if;

  v_state := jsonb_set(v_state, '{coins}', to_jsonb(v_coins - v_exp.cost));
  v_state := jsonb_set(v_state, '{expansions}', v_owned || jsonb_build_array(p_expansion_id));
  v_state := jsonb_set(v_state, '{expansion_bought}', 'true'::jsonb);
  v_state := jsonb_set(v_state, '{capacity_bonus}',
    to_jsonb(coalesce((v_state->>'capacity_bonus')::int, 0) + v_exp.capacity));

  if v_exp.adds_station <> '' then
    v_state := jsonb_set(v_state, '{unlocked_stations}',
      case when coalesce(v_state->'unlocked_stations', '[]'::jsonb) ? v_exp.adds_station
        then coalesce(v_state->'unlocked_stations', '[]'::jsonb)
        else coalesce(v_state->'unlocked_stations', '[]'::jsonb) || jsonb_build_array(v_exp.adds_station) end);
    v_station := coalesce(v_state->'stations'->v_exp.adds_station, '{"level":1,"queue":[]}'::jsonb);
    v_state := jsonb_set(v_state, array['stations', v_exp.adds_station], v_station);
  end if;

  update public.saves
  set state = v_state,
      last_save_ts = (extract(epoch from clock_timestamp()) * 1000)::bigint,
      updated_at = now()
  where user_id = v_uid;

  v_result := jsonb_build_object(
    'ok', true,
    'duplicate', false,
    'expansion_id', p_expansion_id,
    'coins', v_coins - v_exp.cost,
    'capacity', 4 + coalesce((v_state->>'capacity_bonus')::int, 0),
    'authoritative', true
  );

  update public.server_operations
  set result = v_result
  where op_id = p_op_id and user_id = v_uid and kind = 'expansion';

  return v_result;
end;
$$;

grant execute on function public.server_purchase_expansion(text, text, int) to authenticated;

-- ------------------------------------------------------- ranking reads ---

create or replace function public.server_fetch_ranking(
  p_limit int default 50,
  p_offset int default 0
) returns jsonb
language sql
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    jsonb_agg(to_jsonb(r) order by r.score desc),
    '[]'::jsonb
  )
  from (
    select user_id, score, rank
    from public.rankings
    order by score desc, updated_at asc
    limit greatest(coalesce(p_limit, 50), 0)
    offset greatest(coalesce(p_offset, 0), 0)
  ) r;
$$;

grant execute on function public.server_fetch_ranking(int, int) to authenticated;

create or replace function public.server_my_rank()
returns jsonb
language sql
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select jsonb_build_object('rank', rank, 'score', score)
     from public.rankings where user_id = auth.uid()),
    jsonb_build_object('rank', 0, 'score', 0)
  );
$$;

grant execute on function public.server_my_rank() to authenticated;


-- ------------------------------------------------ offline reconciliation ---

create or replace function public.server_op_id_valid(p_op_id text)
returns boolean
language sql
immutable
as $$
  select p_op_id is not null
    and length(p_op_id) between 8 and 128
    and p_op_id ~ '^[A-Za-z0-9_-]+$';
$$;

-- Claim a bounded batch of production operations that were started online and
-- finished while the app was closed. The server derives elapsed time from its
-- own start timestamps, so a device clock change cannot inflate the reward.
create or replace function public.server_claim_offline(p_ops jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_item jsonb;
  v_op_id text;
  v_op public.server_operations%rowtype;
  v_res jsonb;
  v_applied jsonb := '[]'::jsonb;
  v_replayed jsonb := '[]'::jsonb;
  v_rejected jsonb := '[]'::jsonb;
  v_granted int := 0;
  v_state jsonb;
  v_elapsed numeric;
  v_capped int := 0;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'reason', 'unauthenticated');
  end if;
  if jsonb_typeof(p_ops) <> 'array' then
    perform public.server_log_rejection('production', 'bad_offline_batch', '');
    return jsonb_build_object('ok', false, 'reason', 'bad_offline_batch');
  end if;
  if jsonb_array_length(p_ops) > 8 then
    perform public.server_log_rejection('production', 'offline_batch_too_large', '');
    return jsonb_build_object('ok', false, 'reason', 'offline_batch_too_large');
  end if;

  for v_item in select * from jsonb_array_elements(p_ops)
  loop
    v_op_id := coalesce(v_item->>'op_id', '');
    if not public.server_op_id_valid(v_op_id) then
      perform public.server_log_rejection('production', 'invalid_op_id', '');
      v_rejected := v_rejected || jsonb_build_array(jsonb_build_object(
        'op_id', left(v_op_id, 8), 'reason', 'invalid_op_id'));
      continue;
    end if;

    select * into v_op from public.server_operations
    where op_id = v_op_id and user_id = v_uid and kind = 'production';
    if not found then
      perform public.server_log_rejection('production', 'offline_unknown_op', v_op_id);
      v_rejected := v_rejected || jsonb_build_array(jsonb_build_object(
        'op_id', left(v_op_id, 8), 'reason', 'offline_unknown_op'));
      continue;
    end if;

    v_elapsed := extract(epoch from (clock_timestamp() - v_op.started_at));
    if v_elapsed > 172800 then
      perform public.server_log_rejection('production', 'offline_expired', v_op_id);
      v_rejected := v_rejected || jsonb_build_array(jsonb_build_object(
        'op_id', left(v_op_id, 8), 'reason', 'offline_expired'));
      continue;
    end if;
    if v_elapsed > 7200 and not coalesce((v_op.result->>'claimed')::boolean, false) then
      v_capped := v_capped + 1;
    end if;

    v_res := public.server_claim_production(v_op_id);
    if coalesce((v_res->>'ok')::boolean, false) then
      -- A replay must still clear the pending operation, but it is not a new
      -- reward: only count it in `granted` when the server did not duplicate.
      v_applied := v_applied || jsonb_build_array(v_op_id);
      if coalesce((v_res->>'duplicate')::boolean, false) then
        v_replayed := v_replayed || jsonb_build_array(v_op_id);
      else
        v_granted := v_granted + 1;
      end if;
    else
      v_rejected := v_rejected || jsonb_build_array(jsonb_build_object(
        'op_id', left(v_op_id, 8), 'reason', coalesce(v_res->>'reason', 'rejected')));
    end if;
  end loop;

  select state into v_state from public.saves where user_id = v_uid;
  if not found then
    return jsonb_build_object('ok', false, 'reason', 'no_save');
  end if;

  return jsonb_build_object(
    'ok', true,
    'applied', v_applied,
    'replayed', v_replayed,
    'rejected', v_rejected,
    'granted', v_granted,
    'capped', v_capped,
    'coins', coalesce((v_state->>'coins')::int, 0),
    'xp', coalesce((v_state->>'xp')::int, 0),
    'inventory', coalesce(v_state->'inventory', '{}'::jsonb),
    'authoritative', true
  );
end;
$$;

grant execute on function public.server_claim_offline(jsonb) to authenticated;
