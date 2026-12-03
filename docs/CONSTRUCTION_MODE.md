# Modo Construção — P2

Compra, posicionamento, edição e inventário de móveis sobre a grade isométrica
da P1. A grade continua sendo a única fonte de verdade: `GameState.grid`
guarda posição, footprint e rotação de cada instância, e `GameState` persiste
tudo em `save_state()`.

![Loja do modo construção](screenshots/p2_construction_invalid.png)

## Fluxo

1. **Entrar** pelo botão 🔨 no menu inferior ou por *Gerenciar Quiosque →
   Construir*. HUD, menu e controles de estação são ocultados; a grade passa a
   receber os toques e o zoom/pan de dois dedos continua ativo.
2. **Comprar** na loja dedicada (`FurnitureShop`, aberta em *Gerenciar
   Quiosque → 🛋️ Loja*): o primeiro toque arma a compra e o segundo confirma.
   A compra apenas entra no inventário; não posiciona e não cobra duas vezes.
3. **Escolher um móvel guardado** na aba *Inventário* do modo construção
   (filtro por categoria).
4. **Primeiro toque** na grade cria a pré-visualização semitransparente do
   sprite e pinta o footprint: verde quando válido, vermelho quando há
   sobreposição, tile reservado ou saída da grade.
5. **Girar** alterna o footprint em 90° (`2x1` ↔ `1x2`) e revalida na hora.
6. **Segundo toque** no mesmo tile confirma o posicionamento: consome uma
   unidade do inventário, instancia o sprite e força o save. Itens do
   inventário não são cobrados.
7. **Editar** um objeto colocado: toque para selecionar; arraste para mover,
   *Girar* para rotacionar, *Remover* para devolver ao inventário ou *Vender*
   por 60% do preço (com segundo toque de confirmação). Movimentos e rotações
   inválidos mantêm a última posição válida.

## Catálogo

`resources/data/furniture.json` cobre as 12 categorias pedidas: cozinha,
mesas, cadeiras, balcões, decoração, iluminação, paredes, portas, janelas,
pisos, fachadas e externos, com **36 itens (3 por categoria)**. Cada item
declara `id`, `name`, `category`, `price`, `footprint`, `level`, `sprite`,
`description` e `functional` (papel + campo numérico quando aplicável).

Os 23 sprites novos são autorais/CC0, gerados por
`tools/generate_furniture.py` na mesma paleta Copacabana. A loja dedicada está
documentada em [FURNITURE_SHOP.md](FURNITURE_SHOP.md).

O catálogo é carregado por `Content.furniture` / `Content.find_furniture()` e
aparece também como categoria **Móveis** dentro do `AssetManager` existente,
com preview, descrição e atalho para posicionar itens já possuídos.

## Inventário como posse

- `GameState.furniture_inventory` guarda apenas as unidades **guardadas**
  (id → quantidade).
- `GameState.furniture_in_use(id)` conta as instâncias posicionadas na grade;
  `furniture_owned_total(id)` soma guardado + em uso.
- Posicionar consome uma unidade guardada. Remover devolve ao inventário;
  vender descarta a instância. Itens posicionados nunca aparecem como
  vendáveis na aba Inventário.
- A venda de um móvel posicionado exige um segundo toque de confirmação no
  modo construção.

## Persistência e migração

- `GameState.get_state_dict()` grava `placements` (P1) e
  `furniture_inventory` (id → quantidade).
- `GameState.apply_state()` restaura os dois. Saves antigos sem
  `furniture_inventory` migram para inventário vazio; saves sem `placements`
  continuam migrando para grade vazia (P1).
- `ConstructionMode.setup()` reinstancia os móveis salvos; kiosk e estações
  padrão são ignorados para não duplicar os nós da cena.
- `GameState.apply_expansion("cozinha_extra")` continua criando `cozinha4` e
  atualizando a capacidade de clientes.

## Validação

`ServerValidation.purchase_furniture()` segue o contrato de `op_id`
idempotente usado pelas expansões:

| rejeição | motivo |
| --- | --- |
| `missing_op_id` | operação sem id |
| `server_validation_required` | build de release sem backend |
| `unknown_furniture` | id fora do catálogo |
| `price_mismatch` | custo declarado ≠ preço do catálogo |
| `level_too_low` | nível do jogador abaixo do exigido |
| `insufficient_balance` | saldo insuficiente |

O mesmo `op_id` devolve `duplicate = true` sem cobrar de novo. A compra é
`local_mock` (`authoritative = false`) enquanto o backend não tiver schema de
móveis; expansões seguem usando `purchase_expansion_remote`.

## Assets

Sprites novos em `assets/sprites/furniture/` são trabalho original CC0 gerado
por `tools/generate_furniture.py` (Pillow): cadeira, mesa, parede, porta,
janela, piso e fachada. Itens já existentes reutilizam
`assets/sprites/station/custom/`, `props/` e `tiles/`.

## Testes

`tests/test_construction.gd` cobre catálogo e sprites, entrada/saída do modo,
compra e débito, preview inválido (fora da grade, sobreposição, tile
reservado), rotação de footprint, saldo e nível, mover/girar/remover/vender,
inventário guarda/restaura, round-trip de save, migração e integração com o
`AssetManager`.

```bash
godot --headless --import
godot --headless -s addons/gut/gut_cmdln.gd -gdir=res://tests -ginclude_subdirs -gexit
```

![Edição de um móvel colocado](screenshots/p2_construction_edit.png)
![Inventário de móveis](screenshots/p2_construction_inventory.png)
