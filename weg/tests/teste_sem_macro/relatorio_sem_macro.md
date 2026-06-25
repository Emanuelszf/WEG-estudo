# Teste sem variaveis macro - MVP WEG/WEGE3

## Objetivo

Testar a robustez dos modelos removendo variaveis macro. O conjunto regularizado passa a usar apenas momentum, ROE e aceleracao de receita.

## Variaveis usadas nos modelos regularizados

- `retorno_252p_preco_bruto`
- `roe_trimestral_simples`
- `receita_liquida_yoy_delta_1t`

## Melhor resultado

- Metodo: `ridge_sem_macro`
- Regra: `threshold_otimizado_treino`
- Retorno medio: 8.5%
- Acuracia direcional: 53.8%
- Exposicao WEGE3: 73.1%

## Top 15

| Rank | Metodo | Tipo | Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 |
|---:|---|---|---|---:|---:|---:|---:|
| 1 | `ridge_sem_macro` | modelo_regularizado_sem_macro | `threshold_otimizado_treino` | 8.5% | 53.8% | 5.3% | 73.1% |
| 2 | `ridge_sem_macro` | modelo_regularizado_sem_macro | `zona_neutra` | 8.5% | 53.8% | 5.3% | 73.1% |
| 3 | `elastic_net_sem_macro` | modelo_regularizado_sem_macro | `threshold_zero` | 7.5% | 53.8% | 4.2% | 57.7% |
| 4 | `always_wege3` | regra_fixa | `fixa` | 6.4% | 50.0% | 3.2% | 100.0% |
| 5 | `elastic_net_sem_macro` | modelo_regularizado_sem_macro | `threshold_otimizado_treino` | 4.4% | 42.3% | 1.1% | 69.2% |
| 6 | `elastic_net_sem_macro` | modelo_regularizado_sem_macro | `zona_neutra` | 4.4% | 42.3% | 1.1% | 69.2% |
| 7 | `regra_momentum_absoluto` | regra_simples_sem_macro | `zona_neutra` | 4.0% | 46.2% | 0.7% | 50.0% |
| 8 | `lasso_sem_macro` | modelo_regularizado_sem_macro | `threshold_otimizado_treino` | 3.5% | 42.3% | 0.3% | 76.9% |
| 9 | `lasso_sem_macro` | modelo_regularizado_sem_macro | `zona_neutra` | 3.4% | 38.5% | 0.2% | 73.1% |
| 10 | `score_occam_sem_macro` | regra_simples_sem_macro | `threshold_zero` | 3.4% | 38.5% | 0.1% | 80.8% |
| 11 | `ridge_sem_macro` | modelo_regularizado_sem_macro | `threshold_zero` | 3.3% | 38.5% | 0.1% | 57.7% |
| 12 | `always_ibov` | regra_fixa | `fixa` | 3.2% | 50.0% | 0.0% | 0.0% |
| 13 | `regra_momentum_relativo` | regra_simples_sem_macro | `threshold_zero` | 3.1% | 46.2% | -0.1% | 57.7% |
| 14 | `regra_momentum_relativo` | regra_simples_sem_macro | `zona_neutra` | 3.1% | 46.2% | -0.1% | 57.7% |
| 15 | `regra_momentum_absoluto` | regra_simples_sem_macro | `threshold_zero` | 2.8% | 42.3% | -0.4% | 53.8% |

## Leitura

- Se o desempenho cair muito contra o comparador completo, o MVP depende materialmente das variaveis macro.
- Se o desempenho permanecer competitivo, a tese fica mais robusta e mais parcimoniosa.
- Comparador completo esperado em: `C:/Users/emanu/OneDrive/Documentos/itau/weg/tests/comparacao_regras_modelos/metricas_comparacao_regras_modelos.csv`
