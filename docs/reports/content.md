# Relatório — content (design + balanceamento)

> Status: completo. `bash tools/check.sh`: CompileAll 0 falhas, DataCheck 0 erros; `content_data` 0 erros/0 avisos;
> `content_maps` 0 erros (5 mapas); partidas headless carregam todos os mapas com as 3 facções.

## O que foi construído

- **`scripts/data/factions/faction_{cet,cx,vs}.gd`** — dicionários completos (§6 da arquitetura): base (3 níveis, 4/5/6 slots,
  expansão, 2 slots de torreta), 6 prédios (economia, produção com tier 2, Arsenal com 8 pesquisas), unidades (CET 8, CX 8,
  VS 8 + `vs_drone` e `vs_ghost_tower` temporárias), torreta com melhoria, 8 melhorias (4 T1 + 4 T2, variadas: hp, dano, velocidade,
  alcance, cadência, escudo, armadura, renda, custo, velocidade de construção), 2 comandantes com passivas e 8 poderes
  (tier 1/2/3/supremo, `lp_cost` 1/1/2/3, supremo exige base nível 3), textos/lore em pt-BR.
- **`scripts/data/balance.gd`** — valores ajustados; chaves originais intactas. Chaves adicionadas: `REGEN_DELAY`,
  `AI_INCOME_MULT`, `BUILDING_KILL_VALUE_MULT`, `SURVIVAL_HP_GROWTH` (informativas; ninguém é obrigado a usar).
- **`scripts/data/maps/*.gd`** — 5 mapas simétricos: `cratera_kepler` (240², 2j, deserto), `plato_ferrugem` (240², 2j, vulcânico),
  `vale_thule` (320², 4j, gelo), `selva_kaeli` (320², 4j, selva), `campo_treino` (200², tutorial, lunar; jogador a oeste,
  posto inimigo a leste, 6 nós de recurso, 2 expansões, 6 caixas, 4 pontos de invasão).
- **`docs/GDD.md` v2** — gerado por `tools/content_gdd.py` (modelo em `tools/content_gdd_template.md` + tabelas dos dados reais).

## Números-chave (design)

- Renda da base nv1/2/3: 4/5,5/7 S/s e 1,5/2,5/3,5 E/s (igual nas 3 facções); prédios econômicos 2,5 → 4 S/s (T2) e 1,5 → 2,8 E/s.
  Nó de suprimento +3 S/s, energia +2 E/s. Base nv2: 400 S + 200 E (45 s); nv3: 700 S + 350 E (60 s).
- Ritmo estimado: ~15 S/s por volta de 3 min (2 depósitos + 2 nós + base) -> nv2 aos 5–7 min; LP: 1 inicial, +1 a cada 90 s,
  +1 por nível de base (tier 3 = 2 LP + nv2; supremo = 3 LP + nv3).
- Contra-jogo: infantaria anti-blindado com `bonus_vs` vehicle 4,0 (aircraft 1,6); artilharia mín. 14 m/alcance 42; CX melee 2,6 m.
- Facções: CET vida alta e reparo (veículos +5% de vida efetiva no cálculo); CX escudos (plasma/`ignore_shield` e PEM os contornam),
  caro e elite; VS ~10% mais barata e frágil (sinergia +15% médio no cálculo, reciclagem -10% de custo).

## Ferramentas e testes

| Ferramenta | Uso |
|---|---|
| `tests/content_balance.tscn` | Tabela de poder (DPS × vida efetiva ÷ custo²) por classe alvo; `-- --matrix` = matriz de confronto 24×24 com orçamento igual; `-- --solve` sugere dano para atingir poder-alvo (`tools/content_apply_solve.py` aplica). Outliers já corrigidos: unidades de mesma função ficam dentro de ±15% entre facções. |
| `tests/content_data.tscn` | Lint de conteúdo: referências cruzadas, faixas legíveis (custos múltiplos de 5, tempos 5–40 s, alcance, visão, raio, `fly_height` 7–11, `squad_size` 2–5), textos obrigatórios, `counters` em toda unidade, escalonamento de poderes/LP, cobertura de anti-ar/anti-blindado. |
| `tests/content_maps.tscn` + `tools/content_maps.sh` | Folgas (start 28 m, expansão 22 m), limites, simetria (ponto/D2), alcançabilidade por flood fill (rotas entre starts, corredor mínimo) nas duas convenções de rotação; gera `tools/content_out/maps.json` e os PNGs em `tools/content_out/maps/*.png` (`tools/content_render_maps.py`, PIL). Os 5 layouts foram inspecionados visualmente. |
| `tests/content_dump.tscn` | Despeja tabelas Markdown dos dados (alimenta o GDD). |

Mudanças desta sessão: `campo_treino` criado (era stub); `cx_devastator` e `vs_ark` com velocidade 9,0 (faixa de aeronaves);
lint `content_data` novo; GDD v2 e este relatório.

## Pedidos para outros módulos

- **ai**: `AIDirector` ainda é stub; os números de ritmo (hub nv2 em 5–7 min, partidas 12–20 min) precisam ser validados com
  `bash tools/automatch.sh --players=cet,cx --diff=normal --map=cratera_kepler` quando a IA existir. Ajustes de renda/custos
  ficam em `balance.gd`/facções.
- **modes (tutorial)**: o posto avançado inimigo deve usar `start_sites[1]` de `campo_treino` ((68, 0)); nós de recurso para o
  passo "capturar" ficam em (−38, ±32) (um de suprimento, um de energia) e (0, 38).
- **units/powers**: parâmetros usados exatamente como documentados (§6.6/§6.10). Extras com campo opcional: habilidades
  `single_shot` trazem `projectile` ("rocket"/"shell"/...); `salvo` traz `projectile`; poderes supremos têm `"supreme": true`.
- `tests/input_probe.gd` (dono: input/arquiteto) falhava ao compilar (`Input.get_mouse_position`); não é meu arquivo.

## Problemas conhecidos

- Balanceamento validado só analiticamente (Lanchester + matriz); falta teste de partidas IA×IA (depende de `AIDirector`).
- Aeronaves pesadas (Devastador, Arca, Condor) têm velocidade 9, no limite inferior da faixa pedida.
- `selva_kaeli` tem corredor mínimo ~16 m (vegetação densa de propósito); unidades grandes (raio 3,5) passam, mas a coluna fica apertada.
