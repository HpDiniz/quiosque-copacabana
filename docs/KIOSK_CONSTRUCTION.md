# Construção e ampliação do quiosque (P4d)

Ampliações mudam o espaço jogável de verdade: capacidade de clientes e, quando
indicado, uma nova estação de produção. O catálogo fica em
`resources/data/expansions.json` e é espelhado em `ServerRules.EXPANSIONS` e na
tabela `public.server_expansions` da migração.

## Catálogo

| id | custo | nível | pré-requisito | capacidade | estação |
| --- | --- | --- | --- | --- | --- |
| `salao` | 300 | 1 | — | +2 | — |
| `cozinha_extra` | 800 | 3 | `salao` | +1 | `cozinha4` |
| `varanda` | 600 | 2 | `salao` | +2 | — |

`GameState.max_customers()` = 4 (base) + soma de `capacity` das ampliações
construídas. `Main._spawn_customer()` respeita esse limite, e
`GameState.apply_expansion()` libera/cria a estação extra.

## Fluxo de compra

1. Primeiro toque em **Construir** abre a pré-visualização (descrição,
   capacidade atual e pré-requisitos). Nada é debitado.
2. Segundo toque confirma. O pedido leva `op_id`, `expansion_id` e o custo
   declarado.
3. Em `LOCAL_MOCK` (somente editor/debug) `ServerValidation.purchase_expansion`
   valida contra `ServerRules.expansion_allowed` e devolve
   `authoritative = false`.
4. Em `REMOTE`, a Loja e o Gerenciar usam `purchase_expansion_remote`, que chama
   `server_purchase_expansion`; o saldo aplicado vem do servidor
   (`reconcile_expansion`), nunca do cliente. Replay do mesmo `op_id` devolve
   `duplicate = true` sem cobrar de novo; comprar algo já possuído com outro
   `op_id` é rejeitado com `already_owned`.
5. Em release sem servidor a compra é recusada com
   `server_validation_required`.

Rejeições: `unknown_expansion`, `already_owned`, `level_too_low`,
`prerequisite_missing`, `cost_mismatch`, `insufficient_balance`,
`missing_op_id` e `op_owner_mismatch` (operação pertence a outro usuário).

No SQL, o `op_id` é reservado com `insert ... on conflict do nothing returning`
antes de mutar o save: replay do mesmo dono devolve o resultado com
`duplicate = true`, e um `op_id` de outro usuário é rejeitado com
`op_owner_mismatch`, sem cobrança.

## Persistência

`expansions` é gravado no estado do jogador. Saves antigos só com
`expansion_bought = true` migram para `["salao"]`. A flag legada continua
expondo `has_expansion("salao")`.

## Interface

- **Gerenciar → Ampliações**: lista com estado (disponível/bloqueado/construído),
  pré-visualização e confirmação em dois toques.
- **Loja**: mesma confirmação em dois toques, com pré-visualização textual.
- Alvos de toque ≥ 72 px e margens de 40/64/96 px para áreas seguras.

## Limitações

- A migração `supabase_migration_v3.sql` inclui `server_expansions` e
  `server_purchase_expansion`, mas **não foi aplicada nem validada em um projeto
  Supabase real** (sem credenciais). Os caminhos remotos são testados com
  transporte fake.
- Nenhum asset novo foi criado; as pré-visualizações reutilizam sprites
  existentes.
