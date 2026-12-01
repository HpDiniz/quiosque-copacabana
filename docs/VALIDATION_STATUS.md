# Estado de validação (P4)

Escopo validado em código, testes automatizados e execução em desktop/headless:

- P4a avatar, P4b validação no servidor, P4c produção offline/sincronização e
  P4d construção/ampliação do quiosque.
- Import de recursos OK, suíte GUT completa passando com 0 orphans/leaks em duas
  execuções consecutivas em clone limpo.
- Caminhos remotos cobertos com transporte fake, incluindo idempotência por
  `op_id` e rejeições (`op_owner_mismatch`, `cost_mismatch`, entre outras).

## Não validado

- **Supabase real**: nenhum projeto/credenciais foram usados. A migração
  `supabase_migration_v3.sql` (incluindo `server_expansions` e
  `server_purchase_expansion`) **não foi aplicada nem testada em um projeto
  Supabase real**. Os caminhos remotos são exercitados apenas com transporte
  fake; `SupabaseClient.SUPABASE_URL`/`SUPABASE_ANON` seguem placeholders.
- **Dispositivo físico**: a UI touch foi verificada por screenshots em resolução
  de telefone (1080x1920), sem teste em aparelho real, notch/gestos reais ou
  build exportado assinado.
- Nenhuma migração de schema foi executada; aplicar exige autorização explícita
  do usuário e uma sessão de teste.
