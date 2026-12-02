# Isometric Grid Foundation (P1)

Base funcional da grade isométrica 10×10 do Café Mania. A entrega cobre modelo,
render, seleção de tile, ordenação de profundidade e persistência. Compra,
arraste e rotação de móveis, loja nova, pathfinding, clientes e expansão
comprada continuam fora do escopo desta etapa.

## Modelo

`scripts/system/GridPlacement.gd` é um `RefCounted` puro, sem dependência da
view:

- `instance_id` estável e separado de `definition_id`;
- footprint multi-tile (`Vector2i`) com rotação real 0/90/180/270;
- colisão atômica: um objeto multi-tile só entra se todos os tiles estiverem
  livres; coordenadas negativas e fora da grade são sempre inválidas;
- projeção exata 96×48 (`to_screen`/`from_screen`) e ordem de render por `x+y`;
- `save_state`/`load_state` com chaves curtas `pos`, `rot`, `fp`, `def`.

`GameState` é a única fonte de verdade em runtime: cria o modelo, expõe
`GameState.grid` e serializa `placements` em `get_state_dict()`/`apply_state()`.
Saves antigos sem a chave migram para uma grade vazia. O `SaveManager` continua
serializando apenas o estado do `GameState`; não existe caminho paralelo.

## View

`scripts/system/GridView.gd` desenha cada tile isométrico com estado
`free`/`occupied`/`blocked` e destaca o tile selecionado por toque. A
caminhabilidade (`is_walkable`) considera limites, ocupação e tiles reservados.
O quiosque (2×2) e os três fogões (1×1) atuais são registrados na grade e
reposicionados pelo centro do footprint; a produção existente das estações é
preservada. A quarta estação da expansão entra em `(9,7)` quando comprada.

## Câmera

`CameraController` mantém o enquadramento mobile e agora aceita zoom
(pinça, roda do mouse e gesto de magnificação) com limites e pan de dois dedos
restrito ao mundo. Toque simples continua livre para selecionar tiles.

## Evidências

- `godot --headless --import` sem erros de parse.
- GUT completo: 165 testes, 1255 asserts, todos passando.
- Screenshots: [1080×1920](screenshots/p1_grid_1080x1920.png) e
  [720×1280](screenshots/p1_grid_720x1280.png).

Validação em dispositivo físico continua pendente; as imagens foram geradas
com renderer OpenGL em viewport 1080×1920 e 720×1280.
