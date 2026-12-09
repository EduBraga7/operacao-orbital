# Relatório — agente audio

## O que foi feito
- `tools/audio/generate_audio.py` (+ `dsp.py`, `sfx_defs.py`, `music_defs.py`): síntese procedural determinística (numpy, sementes por nome)
  de **43 SFX** (todos os nomes do contrato em `Sfx.gd`) e **3 músicas em loop**.
  - SFX: WAV 44,1 kHz/16-bit mono, pico normalizado ~-1 dBFS, fade-in 0,6 ms / fade-out 12 ms (sem cliques), caudas curtas.
    O balanço de volume entre sons fica na tabela `CFG` de `Sfx.gd` (dB por nome), não nos arquivos.
  - Famílias de armas distintas: estalo de fuzil, zap de laser descendente, whoosh/pop de plasma (FM), chiado de foguete, estrondo de canhão,
    baque grave de artilharia, rugido de chamas com estalos, corte de golpe corpo a corpo. Explosões pequena/grande com sub-grave.
  - Música (estéreo, reverb por convolução circular → loop sem emenda): `menu` 64 s (lá menor, pads, sinos, trompa, tímpanos, 60 bpm),
    `battle` 61,9 s (ré menor, 124 bpm, bateria, baixo em colcheias, ostinato em semicolcheias, seções A/B/C/D),
    `tension` 80 s (drones, clusters, pulso cardíaco, impactos metálicos, 72 bpm). Nível RMS ≈ -16 dBFS.
- `scripts/autoload/Sfx.gd`: barramentos Master/Music/SFX criados em código (+ limitador no Master); pools de 28 players 3D e 12 2D;
  `AudioListener3D` próprio que segue `Game.current.camera_rig.get_focus()` com a rotação da câmera; atenuação por distância do foco
  (inverse distance, unit 24 m + queda extra) e descarte acima de 120 m; limite por nome, intervalo mínimo, teto global (`MAX_VOICES`=40),
  sons prioritários roubam a voz mais antiga; variação de pitch por nome (sons tonais/UI = 0); cache com carga preguiçosa (arquivo ausente = silêncio);
  música com crossfade de 2 players e loop forçado em `AudioStreamWAV` (loop_end = nº de frames) / `AudioStreamOggVorbis`.
  API extra: `preload_all()`, `stop_all()`, `current_music()`, `get_active_voices()`, `get_active_count(nome)`, constantes `CFG`, `MUSIC_TRACKS`.
- `scripts/autoload/Settings.gd`: `ConfigFile` em `user://settings.cfg` (seções audio/game/video), `apply()` (tela cheia fora do headless + `Sfx.apply_volumes()`),
  volume 0 muta o barramento. `config_path` pode ser trocado (testes).
- `tests/audio_basic.tscn`: arquivos existem/carregam, todos os nomes tocam (2D, 3D, UI), descarte de distância, limite por nome, teto global,
  loop das músicas, crossfade, Settings ida-e-volta. 201 verificações, 0 falhas.

## Como regenerar
`python tools/audio/generate_audio.py [--only=nome1,nome2] [--no-music] [--no-sfx] [--report]`  (~15 s SFX, ~35 s música; requer numpy; `--report` precisa de matplotlib e
grava espectrogramas em `tools/audio/_report/`). Depois `bash tools/check.sh` para importar.

## Verificação (sem escuta)
Duração/pico/RMS impressos por `--report`; espectrogramas inspecionados (explosão, fuzil, batalha). Emenda do loop: salto entre última e primeira
amostra ≈ passo típico entre amostras (menu 0,009 vs 0,009; battle 0,019 vs 0,012; tension 0,001 vs 0,003).

## Convenções
- Chamadas do jogo: `Sfx.play(nome, pos_mundo)` para sons do mundo, `Sfx.play_ui(nome)` para UI/alertas (2D), `Sfx.play_music("battle")`.
- Para soar mais alto/baixo um som, ajustar a tabela `CFG` em `Sfx.gd`.

## Problemas conhecidos
- Sem teste de escuta real; mixagem ajustada por análise. Pode ser necessário afinar `CFG` após jogar.
- O decaimento por distância assume câmera típica (foco no chão); se o zoom máximo mostrar mais de ~120 m, aumentar `MAX_HEAR_DISTANCE`.

## Pedidos para outros módulos
- Nenhum bloqueante. (Fora do meu escopo: `hud_topbar.gd` e `ai_builder.gd` falhavam ao compilar no momento dos testes.)
