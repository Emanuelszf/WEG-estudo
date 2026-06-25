# Bootstrap da comparacao de modelos - MVP WEG/WEGE3

## Objetivo

Medir a incerteza das metricas fora da amostra por reamostragem das previsoes do comparador.

## Configuracao

- Input: `C:/Users/emanu/OneDrive/Documentos/itau/weg/tests/comparacao_regras_modelos`
- Iteracoes bootstrap: 5000
- Seed: 123

## Melhor metodo por excesso observado

- Metodo: `ridge`
- Regra: `threshold_zero`
- Excesso observado: 9.9%
- IC 95% do excesso: [2.6%, 18.5%]
- Probabilidade bootstrap de excesso positivo: 99.9%
- Acuracia observada: 69.2%

## Top 15

| Rank | Metodo | Regra | Excesso obs. | IC 95% excesso | Prob. excesso > 0 | Acc. obs. | IC 95% acc. |
|---:|---|---|---:|---:|---:|---:|---:|
| 1 | `ridge` | `threshold_zero` | 9.9% | [2.6%, 18.5%] | 99.9% | 69.2% | [50.0%, 84.6%] |
| 2 | `elastic_net` | `threshold_otimizado_treino` | 8.5% | [1.6%, 17.2%] | 99.7% | 65.4% | [46.2%, 84.6%] |
| 3 | `lasso` | `threshold_zero` | 8.4% | [1.5%, 17.1%] | 99.5% | 65.4% | [46.2%, 84.6%] |
| 4 | `lasso` | `zona_neutra` | 8.4% | [1.5%, 17.4%] | 99.4% | 65.4% | [46.2%, 84.6%] |
| 5 | `lasso` | `threshold_otimizado_treino` | 8.4% | [1.1%, 17.7%] | 99.2% | 65.4% | [46.2%, 84.6%] |
| 6 | `ensemble_voto_occam` | `threshold_zero` | 8.4% | [1.6%, 17.4%] | 99.7% | 61.5% | [42.3%, 76.9%] |
| 7 | `ensemble_voto_occam` | `threshold_otimizado_treino` | 8.4% | [1.6%, 16.8%] | 99.6% | 61.5% | [42.3%, 80.8%] |
| 8 | `ensemble_voto_occam` | `zona_neutra` | 8.4% | [1.7%, 17.5%] | 99.7% | 61.5% | [42.3%, 80.8%] |
| 9 | `ensemble_lasso_elastic_mean` | `zona_neutra` | 8.3% | [1.3%, 17.3%] | 99.2% | 61.5% | [42.3%, 80.8%] |
| 10 | `ensemble_lasso_elastic_mean` | `threshold_zero` | 8.1% | [1.0%, 16.8%] | 99.2% | 57.7% | [38.5%, 76.9%] |
| 11 | `ensemble_lasso_elastic_mean` | `threshold_otimizado_treino` | 8.1% | [0.9%, 17.0%] | 99.0% | 57.7% | [38.5%, 76.9%] |
| 12 | `elastic_net` | `threshold_zero` | 7.3% | [-0.1%, 16.3%] | 97.1% | 57.7% | [38.5%, 76.9%] |
| 13 | `elastic_net` | `zona_neutra` | 7.3% | [0.1%, 16.6%] | 97.7% | 57.7% | [38.5%, 76.9%] |
| 14 | `ridge` | `threshold_otimizado_treino` | 7.2% | [-1.0%, 16.7%] | 95.3% | 61.5% | [42.3%, 80.8%] |
| 15 | `ridge` | `zona_neutra` | 7.2% | [-1.1%, 16.9%] | 95.0% | 61.5% | [42.3%, 80.8%] |

## Leitura

- Se o intervalo de 95% do excesso cruza zero, o resultado ainda e fragil.
- `prob_excesso_positivo` ajuda a comparar robustez economica entre estrategias.
- Este bootstrap nao reestima os modelos; ele mede incerteza das decisoes fora da amostra.
