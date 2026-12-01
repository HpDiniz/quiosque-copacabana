# CREDITS — Quiosque Manager (áudio)

Todos os arquivos em uso são CC0 ou CC BY 4.0 com uso comercial permitido.
Nenhum arquivo CC-BY-NC, CC-BY-ND ou música Mixkit está incluído.

## Pacotes Kenney (CC0)

| Pacote | Licença | Fonte | Arquivos usados |
|---|---|---|---|
| Interface Sounds | CC0 1.0 | https://kenney.nl/assets/interface-sounds | cliques, voltar, fechar, confirmação, erro, cliente feliz/impaciente |
| UI Audio | CC0 1.0 | https://kenney.nl/assets/ui-audio | switches/variações de UI |
| Digital Audio | CC0 1.0 | https://kenney.nl/assets/digital-audio | notificação de sucesso, falha |
| Casino Audio | CC0 1.0 | https://kenney.nl/assets/casino-audio | moeda e compra |
| RPG Audio | CC0 1.0 | https://kenney.nl/assets/rpg-audio | passos e corte de preparo |
| Impact Sounds | CC0 1.0 | https://kenney.nl/assets/impact-sounds | entrega/prato |
| Music Jingles | CC0 1.0 | https://kenney.nl/assets/music-jingles | jingle de conquista |

Texto original da licença: `assets/audio/licenses/kenney_*_License.txt`.

## Freesound (CC0 1.0)

| Som | Autor | ID / URL | Uso |
|---|---|---|---|
| Sand blown over by the beach | Sadiquecat | 796010 — https://freesound.org/s/796010/ | ambiente de praia/vento (loop) |
| Frying Sausages Sizzle | SignatureSoundsOrg | 873539 — https://freesound.org/s/873539/ | ambiente de cozinha (loop) |
| Can opening slow piston | Sadiquecat | 789030 — https://freesound.org/s/789030/ | abrir coco/mate |
| Coin sounds | Breviceps | 458399 — https://freesound.org/s/458399/ | cascata de moedas/recompensa |

Páginas de origem salvas em `assets/audio/licenses/freesound_<id>_page.html` (contêm o selo Creative Commons 0).

## Música (CC0)

| Faixa | Autor | Licença | Fonte | Arquivo | Uso |
|---|---|---|---|---|---|
| Bossa Shop Theme HD | SpringySpringo | CC0 1.0 (página também oferece CC-BY 3.0; usamos CC0) | https://opengameart.org/content/bossa-shop-theme-in-low-fi-and-hd | `springyspringo_-_bossa_hd.mp3` | **trilha principal** |
| Shop Theme ("Buy Something!") | CleytonKauffman | CC0 | https://opengameart.org/content/shop-theme | `mus_gameplay_shop_theme_loop.ogg` | alternativa |

Página de origem da Shop Theme salva em `assets/audio/licenses/opengameart_shop-theme_page.html`.
Página de origem da Bossa Shop Theme HD salva em `springy_bossa_shop_theme_hd_page.html` (e `.txt`).

## Aprovados que não entraram neste PR (substituição registrada)

- **Sonniss GDC 2026 RF v2.0**: pacote grande e com termos específicos (não revender cru, não usar em IA); não baixado nesta entrega para não inflar o repositório. Camada ambiente coberta por Freesound CC0 796010 + 873539.
- **800 Free Game Sound Effects (itch, CC0)**: download exige fluxo de página/compra gratuita; não automatizado. Coberto pelos pacotes Kenney + Freesound acima.
- **Ketsa — Brazilian Sunsets (CC BY 4.0)**: a página do FMA não expõe download direto por requisição automatizada (exige JavaScript/overlay). Sem arquivo, não há atribuição a declarar. Substituto CC0: Shop Theme (CleytonKauffman). Se o CTO quiser a faixa, é preciso baixar manualmente pelo navegador e registrar a atribuição obrigatória aqui.
- **Freesound 627653**: excluído por decisão do CTO.

## Regras mantidas

- Nenhum arquivo foi comprado ou gerado por IA.
- Nenhum WAV longo é carregado: música em OGG; ambientes em MP3/OGG com loop.
- Volumes persistidos em `user://audio_settings.cfg`.
