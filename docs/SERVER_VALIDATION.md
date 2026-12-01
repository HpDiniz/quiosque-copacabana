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
- **Production**: duration = `base_time / (1 + 0.2*(level-1))`, with the
  `velocidade` upgrade dividing by `1.2`; the claimed station level must match
  the server save; a claim before the expected time is rejected.
- **Upgrade**: cost = `max(base_cost, 100) * current_level`; the claimed cost and
  the balance are checked server-side.
- **Ranking**: score must be non-negative and below
  `level*120 + play_seconds*2`.
- **Visits/help**: no self visit/help, one active visit per player, 60 s help
  cooldown, allowed actions only.
- **Idempotency**: every mutation carries a client `op_id`; `server_operations`
  stores the first result and replays return it without another reward.
- **Rejection log**: `kind`, `reason`, short `op_hash`, timestamp only. No
  tokens, names, emails or raw operation ids.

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

- Local rules and client/server function-name alignment: covered by
  `tests/test_server_validation.gd` and the full GUT suite.
- Real Supabase project: **not applied or validated in this environment** —
  there are no credentials and no project URL. Do not claim otherwise until a
  clean project runs the migration and the integration tests.
