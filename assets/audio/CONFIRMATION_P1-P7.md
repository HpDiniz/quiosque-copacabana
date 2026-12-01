# Confirmação P1–P7 — pós-processamento de áudio (Quiosque Manager)

Fonte: `github.com/HpDiniz/quiosque-copacabana` commit `44bbc79f6872cdba4fb023f8c5cf19dee778dd68`, `assets/audio`.
Checklist de origem: `entregas/audio_p0/escuta-pr5-audio-p0.md`. **Nenhum código/PR foi alterado.** Nada baixado de fora além da página Springy (evidência); nada comprado; nada NC/ND/Mixkit/FMA.

Ferramentas: `python3 + numpy + soundfile 0.14.0` (libsndfile 1.2.2) em venv local; **ffmpeg não está no PATH** e não foi usado; sem instalação global.
Medidas abaixo re-medidas **na saída gravada** (releitura). RMS = energia média dBFS; TP = pico aprox. dBTP (oversampling 4x; sem ffmpeg); "pico" = amostra máxima.

## P1 — Loop da música com furo de 81 ms → CORRIGIDO
`music/gameplay/mus_gameplay_shop_theme_loop.ogg`
- Removido o silêncio inicial (furo de 81 ms); costura de loop por **crossfade** (50 ms); fades nas pontas.
- Costura (final→início): salto `|x0-x[-1]|` 0,044 → **0,0073**; envelope 10 ms antes/depois **−28,4/−16,3 dB → −28,0/−26,9 dB**; `step_db` −27,1 → **−42,7 dB**.
- Pico ≤ −1 dBTP (`tp` ≈ −1,18); nível preservado (RMS ≈ −17,5 dBFS). Verificar 2 ciclos por ouvido no QA.
- Mesma técnica aplicada à nova faixa `music/gameplay/springyspringo_-_bossa_hd.mp3` (P0/CC0; silêncio final 1,7 s removido; `step_db` −51 → **−81 dB**; pico −1,11).

## P2 — "Cascata de moedas" de 20 s → CORRIGIDO (1,8 s)
`sfx/gameplay/economy/sfx_economy_coin_cascade.mp3` (+ `.wav` exato)
- Fonte 20,014 s → recortada em **1,8 s** (`coin_cascade 1,8 s`), silêncio inicial removido, fade-in 2 ms + fade-out 45 ms, RMS ≈ −20, pico ≤ −1 dBTP.
- Saída MP3 **1,8 s** (44,1 kHz, estéreo) + versão **WAV PCM16 exata 1,8 s** `sfx_economy_coin_cascade.wav`. Uma cascata curta devolve a voz; deixa de segurar voz por 20 s.
- Original de 20 s permanece na fonte; na árvore processada sai apenas a versão 1,8 s (recomenda-se não carregar o longo em `sfx/`).

## P3 — Repetição → parte sonora CORRIGIDA; partes de código NOTADAS (sem alterar código)
- **Cliques** `sfx/ui/clicks/ui_click_primary_0{1..4}.ogg`: padronizados **60–100 ms** (alvo 80 ms), cauda + fade-out 12 ms, **fim em silêncio** (sem corte abrupto em −31 dB), RMS ≈ −20, pico ≤ −1. (Antes: 3 de 4 com 10 ms truncados.)
- `sfx/gameplay/kitchen/sfx_kitchen_prep_chop_01.ogg`: limpo (clipagem removida, trim/fades, RMS −20). Asset sonoro consistente.
  - *Código (não alterado, nota p/ Dev):* `prep_chop` disparado 2×/ciclo (`Station.enqueue` + conclusão `play_prepare`); 1 variante + pitch ±0,05-0,08. Sugestão: disparar só na conclusão e/ou 2–3 variações. (Relatório cita `sfxgameplay/`; caminho real `sfx/gameplay/kitchen/`.)
- *Código (não alterado, nota p/ Dev):* saudação do cliente usa `ui_notify_confirm_01`. `ui_notify_confirm_01.ogg` foi limpo; sons próprios de cliente (`sfx_customers_*`) processados. Sugestão: som próprio de "chegada" separado de "confirmação". 

## P4 — Níveis de origem (~21 dB de espalhamento) → CORRIGIDO
- Todos os **one-shots** normalizados **RMS ≈ −20 dBFS** + **pico ≤ −1 dBTP** (limitador suave `tanh`, iterado), re-medidos na saída. Ver `manifest.*`. (Sons de crista muito alta ficam pico-headroom maior; RMS ~±1,5.)
- Ambientes/música tratados à parte (não são one-shots): ambiência RMS ≈ −18; música nível preservado/equilibrado + pico ≤ −1.
- `sfx/ui/feedback/ui_feedback_fail_01.ogg` (era −10,1 RMS), `ui_notify_*` (−11,x), `sfx_customers_happy_01`, `ui_click_primary_02..04`, `sfx_economy_coin_01` (era −26,3), `sfx_economy_coin_cascade` (era −31), `mus_gameplay_shop_theme_loop` (−17,4): agora equilibrados. `music/gameplay/springyspringo_-_bossa_hd.mp3` (fonte −25,5) pico-normalizado p/ −1,2 + pico ≤ −1.
- *Código (não alterado):* barras `audio_bus_layout.tres` e gains de jogador intactos; arquivo original `audio_bus_layout.tres` copiado.

## P5 — Clipagem digital → CORRIGIDA
Antes (amostras ≥ full scale): `sfx_kitchen_prep_chop_01` 17 · `sfx_movement_footstep_02` 17 · `sfx_movement_footstep_01` 5 · `sfx_customers_impatient_01` 2 (P5); também `mus_*` pico −0,3 e `amb_*` pico ~−1.
- Re-ganho + limitador suave + verificação pós-encode: **0 amostras em full scale** e **TP ≤ −1 dBTP** em todos os 27 arquivos. Clipagem removida (não recupera o que já foi ceifado na origem, mas elimina estalos/distorção).
- `manifest.*` lista `src_full_scale_samples` vs `full_scale_samples=0` e `clipping_removed`.

## P6 — Ambiência → CORRIGIDA
- `sfx/ambient/kitchen/amb_kitchen_fry_sizzle_loop.mp3` (fritura): antes RMS −26,3 (≈ −50 dB efetivo); agora **RMS ≈ −18 dBFS**, audível, pico ≤ −1, sem degrau de 16 dB na costura (`step_db` −16,9 → **−39,5 dB**). (Sugestão `-10 dB` no player **não aplicada** — nível já resolvido no asset; ajuste de mix fica ao Dev.)
- `sfx/ambient/beach/amb_beach_wind_loop.mp3` (praia/vento): RMS −24 → **≈ −18**, pico ≤ −1, costura ok. (P7 dizia vento "ok"; melhorado mesmo assim.)
- **24 kHz → 44,1 kHz**: `amb_*`, `sfx_cooking_can_open_01`, `coin_cascade` convertidos; "brilho" não pode ser recuperado sem versão original de 44,1 kHz (nenhuma encontrada); 22,05 kHz `can_open`→44,1.
- `sfx/gameplay/cooking/sfx_cooking_can_open_01.mp3`: **894 ms de silêncio final removido** + cauda/fade + RMS −20 (não segura voz ~1 s).
- `sfx/gameplay/customers/sfx_customers_impatient_01.ogg`: 165 ms, limpo + clipagem removida + RMS −20; duração real curta preservada (não invento conteúdo). *Código notado (não alterado):* não repetir em ciclo curto.
- *Código notado (não alterado):* `_start_ambient` −10 dB sugerido; origem já equilibrada.

## P7 — Costuras de loop → VERIFICADO (crossfade + re-medida na saída)
Aplicado crossfade 50 ms + trim de silêncio + (re-normalização). Medido `salto`, `envelope 10ms antes/depois`, `step_db` antes→depois na saída gravada:
| Arquivo | antes `step_db` | depois `step_db` | antes salto | depois salto | env antes→depois (depois) |
|---|---|---|---|---|---|
| `mus_gameplay_shop_theme_loop.ogg` (P1) | −27,1 | **−42,7** | 0,044 | 0,0073 | −28,0 / −26,9 |
| `amb_beach_wind_loop.mp3` | −37,7 | **−49,6** | 0,013 | 0,0033 | −27,7 / −28,2 |
| `amb_kitchen_fry_sizzle_loop.mp3` (P7) | −16,9 | **−39,5** | 0,143 | 0,0107 | −23,6 / −25,0 |
| `springyspringo_-_bossa_hd.mp3` | −51,3 | **−81,1** | 0,0027 | 0,0003 | −62,0 / −42,4 |

QA: ouvir 2 ciclos contínuos (música + 2 ambiências); nenhum estalo/furo adicionado. `mus_*` shop-theme original P7 ver **P1**.

## Estrutura & integridade
- Árvore relativa preservada a partir de `assets/audio`; `audio_bus_layout.tres`, `licenses/`, `LISTENING_CHECKLIST.md`, `CREDITS.md` copiados; `audio_p0_processed/CREDITS.md` (+Springy), `licenses/springy_bossa_shop_theme_hd_page.*`.
- `music/gameplay/springyspringo_-_bossa_hd.mp3` (Springy, CC0) incluído. `music/jingles/jgl_achievement_small_01.ogg` tratado como **one-shot**.
- Formatos: one-shots OGG/MP3 originais mantidos; +WAV extra do `coin_cascade`; 44,1 kHz; `manifest.json`/`manifest.csv` com `duration_s`, `sample_rate`, `channels`, `rms_dbfs`, `peak_dbfs`, `peak_dbtp_approx`, `full_scale_samples`, `subtype`, `notes`, `seam`, origem. Total **27** arquivos de áudio + cópia da árvore + licenças + `CREDITS.md` + este arquivo + `PROCESSING.md`.
- Não verificado aqui: escuta humana, integração Godot/QA funcional, `P8` (código; fora de escopo), recuperação de conteúdo já ceifado na origem.
