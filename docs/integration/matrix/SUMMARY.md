# Matriz IA×IA — resumo

| partida | rc | real (s) | resultado | vencedora | jogo (s) | física pico (ms) | entidades | erros |
|---|---|---|---|---|---|---|---|---|
| k_cet_cet | 0 | 92 | win | 0 | 535 | 159.1 | 79 | 34 |
| k_cet_cx | 0 | 36 | win | 0 | 515 | 188.3 | 72 | 32 |
| k_cet_vs | 0 | 45 | win | 0 | 629 | 811.9 | 84 | 48 |
| k_cx_cet | 0 | 39 | win | 1 | 644 | 249.5 | 66 | 36 |
| k_cx_vs | 0 | 25 | win | 0 | 359 | 196.5 | 62 | 24 |
| k_dif_cet_nor_cx | 0 | 33 | win | 0 | 341 | 71.6 | 65 | 26 |
| k_dom_vs_cx | 0 | 33 | win | 1 | 324 | 77.6 | 51 | 14 |
| k_vs_cet | 0 | 33 | win | 1 | 423 | 238.6 | 82 | 32 |
| k_vs_cx | 0 | 31 | win | 0 | 467 | 912.6 | 74 | 28 |
| p_bru_vs_dif_cet | 0 | 50 | win | 0 | 536 | 182.0 | 84 | 46 |
| p_cet_cx | 0 | 34 | win | 0 | 456 | 191.9 | 74 | 28 |
| p_cet_vs | 0 | 39 | win | 0 | 440 | 353.9 | 88 | 32 |
| p_cx_cx | 0 | 72 | win | 0 | 474 | 317.8 | 78 | 20 |
| p_cx_vs | 0 | 41 | win | 1 | 532 | 159.8 | 82 | 24 |
| p_dom_cet_cx | 0 | 56 | win | 1 | 356 | 29.2 | 80 | 0 |
| s_2v2 | 0 | 138 | win | 0 | 847 | 290.4 | 111 | 106 |
| s_cx_cet | 0 | 70 | win | 0 | 608 | 323.7 | 91 | 32 |
| s_dom_2v2 | 0 | 30 | win | 0 | 219 | 36.4 | 100 | 4 |
| s_fac_cx_fac_vs | 0 | 134 | win | 1 | 867 | 401.1 | 105 | 46 |
| s_surv_cx_vs | 0 | 121 | win | 0 | 827 | 326.7 | 133 | 170 |
| s_vs_cx | 0 | 119 | win | 0 | 765 | 1835.7 | 92 | 58 |
| v_2v2_mix | 0 | 157 | win | 0 | 764 | 509.7 | 118 | 170 |
| v_cx_vs | 0 | 88 | win | 1 | 470 | 297.9 | 81 | 48 |
| v_ffa4 | 0 | 106 | win | 2 | 502 | 471.2 | 124 | 80 |
| v_surv_cet | 0 | 78 | win | 0 | 841 | 247.1 | 98 | 28 |
| v_vs_cet | 0 | 77 | win | 0 | 451 | 191.2 | 80 | 40 |
| v_vs_vs | 0 | 136 | win | 0 | 943 | 386.7 | 105 | 116 |

## Erros distintos (todas as partidas)

- **661x** em 26 partidas (k_cet_cet, k_cet_cx, k_cet_vs, k_cx_cet, k_cx_vs, k_dif_cet_nor_cx…): `Attempted to use 'has' an object into a TypedArray, that does not inherit from 'GDScript'. @ _internal_validate_object (./core/variant/container_type_validate.h:137)`
- **661x** em 26 partidas (k_cet_cet, k_cet_cx, k_cet_vs, k_cx_cet, k_cx_vs, k_dif_cet_nor_cx…): `Condition "!_p->typed.validate(value, "use 'has'")" is true. Returning: false @ has (core/variant/array.cpp:499)`

## Sem RESULT (travou, caiu ou tempo real esgotado)

Nenhuma.
