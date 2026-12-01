# PROCESSING — reprodutibilidade

Fonte read-only: clone `github.com/HpDiniz/quiosque-copacabana` @ `44bbc79f6872cdba4fb023f8c5cf19dee778dd68`, `assets/audio`. Nenhuma alteração no repo/PR/código.

Cadeia (sem ffmpeg; venv local `/tmp/opencode/venv`; python3.14 + numpy + soundfile 0.14.0 / libsndfile 1.2.2; sem instalação global; sem rede salvo evidência Springy):

1. **Decode** soundfile (ogg/mp3/wav) → float32.
2. **Resample** → **44,1 kHz** (interp. linear; converte 22,05/24 kHz; não recupera conteúdo).
3. **Trim silêncio** (limiar −50/−55 dB, pad ~3 ms; P1 remove 81 ms iniciais; P6 remove 894 ms finais; Springy remove 1,7 s finais).
4. **P2**: `sfx_economy_coin_cascade` → exatamente **1,8 s** + fade-out; WAV PCM16 extra.
5. **P3 cliques**: pad cauda + mín. **60 ms** (alvo 80 ms) + fade-out + fim silencioso.
6. **One-shots**: fade-in 3 ms/out 8 ms; **RMS → −20 dBFS**; **pico ≤ −1 dBTP** via limitador `tanh`, iterado (10x); clipagem removida (P4/P5).
7. **P6 ambiência**: loops `amb_*` → **RMS −18 dBFS**, pico ≤ −1.
8. **P1/P7 loops**: trim + **crossfade 50 ms** (estilo Audacity, saída N−X; fim→início); nível preservado/equilibrado (música/ambiência); pico ≤ −1 dBTP; costura re-medida.
9. **Re-encode** (OGG Vorbis / MP3 / WAV PCM16 conforme original); **verificação pós-encode**: releitura; redução se pico > −1,1; sem amostras em full scale.
10. **Medição** final na saída gravada → `manifest.json`/`manifest.csv`. TP aprox. 4x (sem ffmpeg/ebur128); **não é parecer jurídico** nem escuta humana. Peak = TP aprox **e** amostra máxima, ambos ≤ −1 dBTP.

Artefatos de licença: originais `licenses/`, `CREDITS.md`, `LISTENING_CHECKLIST.md`, `audio_bus_layout.tres`; +`licenses/springy_bossa_shop_theme_hd_page.*`, `CREDITS.md` (+Springy). Nada NC/ND, música Mixkit, conta FMA, compra, asset gerado por IA.
