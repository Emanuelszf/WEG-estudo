# XGBoost para comparacao - MVP WEG/WEGE3

## Objetivo

Rodar um modelo XGBoost conservador como benchmark contra os modelos lineares regularizados.

## Variaveis usadas

- `retorno_252p_preco_bruto`
- `roe_trimestral_simples`
- `receita_liquida_yoy_delta_1t`
- `macro_expec_ipca_12meses_delta_yoy`
- `macro_ipca_12meses_delta_1t`
- `macro_cambio_comercial_media_delta_1t`

## Melhor resultado XGBoost

- Regra: `threshold_zero`
- Retorno medio: 12.6%
- Acuracia direcional: 73.1%
- Excesso vs Ibovespa: 9.4%
- Exposicao WEGE3: 46.2%

## Metricas por regra de decisao

| Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 | RMSE |
|---|---:|---:|---:|---:|---:|
| `threshold_zero` | 12.6% | 73.1% | 9.4% | 46.2% | 0.2595 |
| `zona_neutra` | 12.6% | 73.1% | 9.4% | 46.2% | 0.2595 |
| `threshold_otimizado_treino` | 8.3% | 61.5% | 5.1% | 34.6% | 0.2595 |

## Parametros medianos escolhidos no walk-forward

- `max_depth`: 1
- `eta`: 0.05
- `nrounds`: 50
- `min_child_weight`: 1

## Importancia de variaveis

| Variavel | Gain | Cover | Frequency |
|---|---:|---:|---:|
| `macro_cambio_comercial_media_delta_1t` | 0.3910 | 0.3917 | 0.4000 |
| `macro_ipca_12meses_delta_1t` | 0.3348 | 0.2615 | 0.2500 |
| `receita_liquida_yoy_delta_1t` | 0.1776 | 0.2469 | 0.2500 |
| `macro_expec_ipca_12meses_delta_yoy` | 0.0966 | 0.1000 | 0.1000 |

## Leitura

- O XGBoost e apenas comparativo neste MVP, pois a amostra e pequena.
- Se ele nao superar claramente ridge/lasso/elastic net, a escolha linear continua mais defensavel.
- Se superar muito, exigir bootstrap e teste sem macro antes de considerar uso principal.
- Comparador linear esperado em: `C:/Users/emanu/OneDrive/Documentos/itau/weg/tests/comparacao_regras_modelos/metricas_comparacao_regras_modelos.csv`
