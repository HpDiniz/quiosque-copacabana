# Checklist de escuta manual — áudio P0

Para QA e SOUND-DESIGNER, no build desktop (não no headless, cujo driver de áudio é dummy).

## Ambiente e música
- [ ] Ao abrir o jogo, a trilha `mus_gameplay_shop_theme_loop.ogg` entra em fade e faz loop sem estalo (ouvir 2 ciclos).
- [ ] Vento/praia (`amb_beach_wind_loop.mp3`) fica audível e baixo, sem dominar a música.
- [ ] Fritura da cozinha (`amb_kitchen_fry_sizzle_loop.mp3`) fica bem discreta e em loop.
- [ ] Music, Ambient, SFX e UI soam em volumes distintos; nada estoura com tudo junto.

## UI
- [ ] Cada botão do menu (Loja/Perfil/Amigos/Ranking/Visitar) toca um clique curto na barra UI.
- [ ] Abrir/fechar diálogos não deixa som preso.

## Gameplay
- [ ] Enfileirar produção toca o corte de preparo.
- [ ] Ao concluir: coco/mate tocam abrir lata; açaí/pastel tocam corte.
- [ ] Servir cliente toca moeda + reação feliz.
- [ ] Cliente impaciente toca o aviso uma única vez.
- [ ] Compra na loja toca compra/cascata de moedas e a música abaixa (ducking) e volta.
- [ ] Subir de nível toca o jingle e a música abaixa e volta.

## Repetição
- [ ] Cliques e moedas têm variação de pitch; não soam como metralhadora.
- [ ] Vozes simultâneas ficam limitadas (12) sem cortes audíveis em uso normal.

## Volumes
- [ ] Alterar volume de uma barra, fechar e reabrir o jogo mantém o valor (`user://audio_settings.cfg`).

## Licenças
- [ ] `assets/audio/licenses/` contém Kenney, Freesound, OpenGameArt e `CREDITS.md`.
- [ ] Nenhum arquivo NC/ND/Mixkit no projeto.
