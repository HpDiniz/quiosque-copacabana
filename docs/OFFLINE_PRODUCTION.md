# Produção offline e sincronização (P4c)

A produção em segundo plano usa o relógio monotônico enquanto o app está
aberto e o relógio de parede depois de fechar/reabrir, sempre limitada e
reconciliada pelo servidor.

## Estado persistido

`GameState.stations[station_id]` guarda a fila e a operação em curso:

```json
{
  "level": 1,
  "queue": ["agua_coco"],
  "current": {
    "product_id": "agua_coco",
    "op_id": "prod_local_3_...",
    "started_unix": 1764600000,
    "started_mono": 123456,
    "session": 987654321,
    "level": 1
  }
}
```

O save JSON já serializa essa estrutura. `session` identifica o processo: se
mudou, o app foi reaberto e o tempo é calculado pelo relógio de parede; se é o
mesmo, vale o relógio monotônico.

## Regras (`scripts/server/OfflineRules.gd`)

| Situação | Resultado |
|----------|-----------|
| App aberto | tempo monotônico; relógio de parede atrasado só gera aviso `clock_backward` |
| Reaberto, relógio normal | tempo de parede desde `started_unix` |
| Relógio para trás | `elapsed = 0`, `clock_backward`, sem recompensa |
| Relógio muito para frente | `elapsed` limitado a `MAX_OFFLINE_SECONDS` (2 h), `clock_forward_capped` |
| Fila longa | só a operação em curso avança offline; a fila permanece |
| Lote de reconexão | no máximo 8 operações por reconexão |

`op_id` é único, validado (`[A-Za-z0-9_-]`, 8–128) e reutilizado no replay para
que o servidor devolva o mesmo resultado sem creditar duas vezes. No lote de
reconexão, `applied` inclui replays para limpar a pendência, mas `granted` só
conta recompensas novas (`duplicate = false`); `replayed` lista os replays.

## Dois caminhos separados

- **REMOTE** (`ProductionSync.claim_offline_all` → RPC `server_claim_offline`):
  o servidor confere o `op_id`, calcula o tempo pelos próprios `started_at`,
  recusa operação desconhecida/expirada e devolve `coins`, `xp` e `inventory`
  absolutos, que substituem o estado local.
- **LOCAL_MOCK** (editor/debug apenas): usa `ServerValidation.claim_production`
  com o tempo limitado, marcado `authoritative: false`.

Em build de release sem servidor configurado a recompensa é recusada com
`server_validation_required`; o app não paga produção offline sem validação
remota. Remoto indisponível mantém a operação pendente e não credita nada.

## Reconexão

`SaveManager.load_from_server_then_local()` chama
`ProductionSync.reconcile_after_reconnect()` (envia o lote pendente) e depois
aplica o save autoritativo do servidor. Em conflito local/remoto, o servidor
vence.

## Verificação

`tests/test_offline_production.gd` cobre reinício, relógio para frente/trás,
replay, dupla sincronização, conflito local/remoto, limite de 8 operações,
falha remota sem recompensa e o caminho real de `Station` após reabrir.

**Não validado em Supabase real**: não há projeto/credenciais neste ambiente e
a migração `supabase_migration_v3.sql` não foi aplicada. Testes remotos usam um
transporte fake; nenhuma alegação de servidor real validado.
