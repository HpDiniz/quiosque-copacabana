# Loja e Inventário de Móveis — P3

Loja dedicada (`scripts/ui/FurnitureShop.gd`) e inventário de posse do Café
Mania, sobre a grade isométrica e o modo construção da P2. O catálogo tem 36
móveis (3 por categoria) em `resources/data/furniture.json`.

![Loja de móveis](screenshots/p3_shop_all_1080x1920.png)

## Abrir

Pelo botão **🛋️ Móveis** no menu inferior, por *Gerenciar Quiosque → 🛋️ Loja*,
ou pelo atalho de móveis do `AssetManager`. A loja cobre a tela, esconde
HUD/menu/estação e mantém a grade escurecida ao fundo para contexto. O botão
**🔨 Construir** abre o modo construção.

## Fluxo de compra

1. Escolha a aba **Loja** e filtre por uma das 12 categorias.
2. Toque em um card: o painel inferior mostra sprite, descrição, footprint,
   nível, preço, quantidade guardada e quantidade em uso.
3. O primeiro toque em **Comprar** arma a tentativa e cria um `op_id`; o botão
   vira **Confirmar compra**.
4. O segundo toque chama `ServerValidation.purchase_furniture`. Só há débito e
   `GameState.add_furniture_item()` quando `ok == true`.
5. Se a resposta vier com `duplicate == true`, a compra é reconhecida e **não**
   soma item nem cobra de novo.
6. Recusas (`level_too_low`, `insufficient_balance`, `unknown_furniture`)
   mantêm saldo e inventário intactos e mostram a mensagem no painel.

Comprar **não posiciona**. O item fica na aba **Inventário**, onde pode ser
enviado ao modo construção pelo botão **Colocar na grade**.

## Inventário e posse

* `GameState.furniture_inventory` = unidades guardadas.
* `GameState.furniture_in_use(id)` = instâncias posicionadas na grade.
* `GameState.furniture_owned_total(id)` = guardado + em uso.
* A aba **Inventário** mostra `x{n} guardado · {m} em uso`.
* Vender na loja atua apenas sobre unidades guardadas e exige segundo toque.
  Itens posicionados só podem ser vendidos/removidos pelo modo construção,
  evitando descarte acidental.
* Estado vazio: “Sua mochila está vazia nesta categoria. Visite a Loja.”

![Inventário com itens em uso](screenshots/p3_inventory_1080x1920.png)

## Catálogo e assets

* 12 categorias × 3 itens = 36 móveis, todos com `id` único, nome, categoria,
  preço, footprint, nível, sprite real, descrição e `functional`.
* Os 23 sprites novos são originais/CC0, gerados por
  `python3 tools/generate_furniture.py` em `assets/sprites/furniture/`.
* Nenhum asset pago, externo ou placeholder vazio.

## Persistência e migração

`GameState.get_state_dict()` grava `placements` e `furniture_inventory`.
`apply_state()` restaura ambos; saves anteriores sem `furniture_inventory`
migram para inventário vazio sem perder posições. Itens posicionados em saves
antigos continuam contando como “em uso” por `furniture_in_use()`.

## Testes

`tests/test_furniture_shop.gd` cobre catálogo/categorias, compra válida,
idempotência, sem saldo, nível insuficiente, posse/quantidade, “em uso”,
bloqueio de venda de item posicionado, persistência/migração e passagem para o
modo construção. `tests/test_construction.gd` mantém os testes da P2 adaptados
ao novo fluxo (compra entra no inventário; posicionar é separado).

## Capturas

1080×1920: `p3_shop_all`, `p3_shop_mesas`, `p3_shop_detail`,
`p3_shop_locked`, `p3_shop_no_balance`, `p3_inventory`.
720×1280: mesmos estados, layout de 1 coluna.
Geradas por `tools/capture_furniture_shop.gd` com `xvfb-run` (sem dispositivo
físico).

## Limitações

* `ServerValidation.purchase_furniture` roda em `LOCAL_MOCK`; não há Supabase
  real nem schema novo nesta etapa.
* Os móveis ainda não têm comportamento funcional (P6) nem clientes (P7).
* Capturas usam renderização OpenGL por software em `xvfb-run`; não houve
  teste em dispositivo físico.
