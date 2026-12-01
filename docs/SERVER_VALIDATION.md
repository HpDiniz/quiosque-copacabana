# Server validation (P4b)

Server-authoritative rules for sales, production, station upgrades, ranking and
social actions. The client sends only ids and claimed values; the server
recomputes prices, XP, durations, costs and score ceilings.

## Two clearly separated modes

| Mode | What runs | Authoritative? | Used when |
|------|-----------|----------------|-----------|
| `LOCAL_MOCK` | `scripts/autoload/ServerValidation.gd` + `scripts/server/ServerRules.gd` | No (`authoritative: false`) | Editor/debug builds and the GUT suite |
| `REMOTE` | Supabase RPC functions in `supabase_migration_v3.sql` | Yes (`authoritative: true`) | A configured project with a signed-in session |

`ServerValidation.is_real_server_validated()` is true only in `REMOTE`.
`SupabaseClient` keeps placeholder URL/key until a real project is configured;
no secrets belong in the repository. The repository never contains a
`service_role` key.

A release build without a configured server cannot grant offline sale,
production, upgrade or score rewards: `local_mock_allowed()` is false outside
editor/debug builds and the operation is rejected with
`server_validation_required`.

## Rules

- **Sale**: price = `floor(server sell_price * customer multiplier)`; the
  multiplier must be one of `1.0`/`1.2`; XP comes from the server catalog; the
  product must be unlocked and in stock.
- **Production**: the client first calls `server_start_production`; the server
  records the station level and start timestamp, then `server_claim_production`
  uses that recorded level, not the current one. Duration =
  `base_time / (1 + 0.2*(level-1))`, with `velocidade` dividing by `1.2`.
  The product must be unlocked and at the right level; a claim before the
  expected time is rejected. Nothing is produced locally until the claim is ok.
- **Upgrade**: cost = `max(base_cost, 100) * current_level`; the claimed cost,
  the station unlock level and the balance are checked server-side. The client
  applies the returned absolute `coins` and `level`, never adds a delta twice.
- **Ranking**: score must be non-negative and below
  `level*120 + server_elapsed*2`. Play time comes from
  `server_player_state.started_at`, never from a client value, and is capped at
  7 days. Ranking reads use `server_fetch_ranking` / `server_my_rank`.
- **Visits/help**: no self visit/help, one active visit per player, 60 s help
  cooldown, allowed actions only, required `op_id`. `SocialManager` awaits the
  remote RPC and updates its active state only on success.
- **Idempotency**: every mutation carries a client `op_id`; `server_operations`
  stores the first result and replays return it without another reward.
- **Rejection log**: `kind`, `reason`, short `op_hash`, timestamp only. No
  tokens, names, emails or raw operation ids.

## Offline production

Offline queues and the in-flight operation are persisted in the station save;
elapsed time uses the monotonic clock while the app is open and the wall clock
after a restart, capped at 2 h. `server_claim_offline` revalidates each `op_id`
against server start timestamps and returns absolute state. A release build
without a configured server grants no offline reward. See
`docs/OFFLINE_PRODUCTION.md`.

## Applying the migration

`supabase_migration_v3.sql` assumes migrations v1 (saves) and v2 (social
tables) are applied. In a real project:

```bash
supabase db push
```

The functions are `security definer`, use `auth.uid()`, and write
`server_operations` / `server_rejections` that have RLS with no client write
policy.

## Verification status

- Local rules, remote order start→claim, remote rejection without reward,
  social success/failure, upgrade reconciliation, ranking RPC reads, server
  time and static SQL guards: covered by `tests/test_server_validation.gd` and
  the full GUT suite.
- Real Supabase project: **not applied or validated in this environment** —
  there are no credentials and no project URL. Do not claim otherwise until a
  clean project runs the migration and the integration tests.
