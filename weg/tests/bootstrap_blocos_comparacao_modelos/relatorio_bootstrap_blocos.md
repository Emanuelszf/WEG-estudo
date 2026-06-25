.
# Bootstrap em blocos da comparacao de modelos - MVP WEG/WEGE3

## Objetivo

Testar se as decisoes fora da amostra continuam beneficas quando a reamostragem preserva blocos temporais contiguos.

## Configuracao

- Fontes: `comparacao_regras_modelos`, `xgboost_comparacao`
- Input principal: `C:/Users/emanu/OneDrive/Documentos/itau/weg/tests/comparacao_regras_modelos`
- Iteracoes bootstrap: 5000
- Tamanhos de bloco testados: 2, 4, 6
- Bloco principal do relatorio: 4
- Seed: 123

## Conclusao

O melhor metodo segue forte no bootstrap em blocos: melhora contra Ibovespa e tambem contra buy-and-hold em WEGE3 com limite inferior positivo.

## Melhor metodo por excesso observado

- Metodo: `ridge`
- Regra: `threshold_zero`
- Excesso observado vs Ibovespa: 9.9%
- IC 95% em blocos do excesso: [2.9%, 18.2%]
- Probabilidade em blocos de excesso positivo: 99.9%
- Delta observado vs buy-and-hold WEGE3: 6.7%
- IC 95% em blocos do delta vs WEGE3: [2.0%, 12.2%]
- Probabilidade em blocos de bater buy-and-hold WEGE3: 99.9%
- Acuracia observada: 69.2%
- Comparacao iid anterior para o melhor metodo: IC 95% excesso [2.6%, 18.5%], prob. excesso > 0 = 99.9%.

## Top 15 - bloco principal

| Rank | Metodo | Regra | Excesso obs. | IC 95% excesso | Prob. excesso > 0 | Delta vs WEGE3 | IC 95% delta | Prob. delta > 0 | Acc. |
|---:|---|---|---:|---:|---:|---:|---:|---:|---:|
| 1 | `ridge` | `threshold_zero` | 9.9% | [2.9%, 18.2%] | 99.9% | 6.7% | [2.0%, 12.2%] | 99.9% | 69.2% |
| 2 | `xgboost` | `zona_neutra` | 9.4% | [2.1%, 17.6%] | 99.7% | 6.2% | [1.7%, 11.5%] | 99.8% | 73.1% |
| 3 | `xgboost` | `threshold_zero` | 9.4% | [2.4%, 18.0%] | 99.6% | 6.2% | [1.6%, 11.1%] | 99.6% | 73.1% |
| 4 | `elastic_net` | `threshold_otimizado_treino` | 8.5% | [1.7%, 16.8%] | 99.6% | 5.3% | [-0.5%, 11.7%] | 96.3% | 65.4% |
| 5 | `lasso` | `zona_neutra` | 8.4% | [1.3%, 17.5%] | 99.6% | 5.2% | [-0.3%, 11.6%] | 96.6% | 65.4% |
| 6 | `lasso` | `threshold_zero` | 8.4% | [1.4%, 17.7%] | 99.2% | 5.2% | [-0.4%, 11.4%] | 96.6% | 65.4% |
| 7 | `lasso` | `threshold_otimizado_treino` | 8.4% | [1.2%, 17.7%] | 99.1% | 5.2% | [0.4%, 10.4%] | 98.3% | 65.4% |
| 8 | `ensemble_voto_occam` | `threshold_zero` | 8.4% | [1.8%, 17.3%] | 99.7% | 5.2% | [-0.6%, 11.9%] | 95.8% | 61.5% |
| 9 | `ensemble_voto_occam` | `threshold_otimizado_treino` | 8.4% | [1.7%, 16.7%] | 99.7% | 5.2% | [-0.6%, 11.6%] | 96.1% | 61.5% |
| 10 | `ensemble_voto_occam` | `zona_neutra` | 8.4% | [1.8%, 17.1%] | 99.7% | 5.2% | [-0.7%, 11.7%] | 95.7% | 61.5% |
| 11 | `ensemble_lasso_elastic_mean` | `zona_neutra` | 8.3% | [1.4%, 17.1%] | 99.3% | 5.1% | [-0.6%, 11.4%] | 96.2% | 61.5% |
| 12 | `ensemble_lasso_elastic_mean` | `threshold_zero` | 8.1% | [1.3%, 16.8%] | 99.3% | 4.9% | [-1.0%, 11.5%] | 94.4% | 57.7% |
| 13 | `ensemble_lasso_elastic_mean` | `threshold_otimizado_treino` | 8.1% | [1.2%, 16.8%] | 99.3% | 4.9% | [-1.0%, 11.3%] | 93.7% | 57.7% |
| 14 | `elastic_net` | `threshold_zero` | 7.3% | [-0.4%, 16.4%] | 96.6% | 4.1% | [-1.0%, 10.6%] | 93.3% | 57.7% |
| 15 | `elastic_net` | `zona_neutra` | 7.3% | [-0.5%, 16.7%] | 96.3% | 4.1% | [-1.0%, 10.3%] | 93.1% | 57.7% |

## Sensibilidade dos top 5 por tamanho de bloco

| Metodo | Regra | Bloco | Prob. excesso > 0 | IC 95% excesso | Prob. delta vs WEGE3 > 0 | IC 95% delta |
|---|---|---:|---:|---:|---:|---:|
| `elastic_net` | `threshold_otimizado_treino` | 2 | 99.5% | [1.6%, 16.5%] | 93.6% | [-1.3%, 12.9%] |
| `elastic_net` | `threshold_otimizado_treino` | 4 | 99.6% | [1.7%, 16.8%] | 96.3% | [-0.5%, 11.7%] |
| `elastic_net` | `threshold_otimizado_treino` | 6 | 99.9% | [2.4%, 15.9%] | 98.2% | [0.4%, 10.8%] |
| `lasso` | `zona_neutra` | 2 | 99.6% | [1.7%, 16.8%] | 93.8% | [-1.2%, 12.5%] |
| `lasso` | `zona_neutra` | 4 | 99.6% | [1.3%, 17.5%] | 96.6% | [-0.3%, 11.6%] |
| `lasso` | `zona_neutra` | 6 | 99.9% | [2.1%, 16.5%] | 98.4% | [0.5%, 10.6%] |
| `ridge` | `threshold_zero` | 2 | 99.9% | [2.9%, 17.9%] | 99.5% | [1.2%, 13.4%] |
| `ridge` | `threshold_zero` | 4 | 99.9% | [2.9%, 18.2%] | 99.9% | [2.0%, 12.2%] |
| `ridge` | `threshold_zero` | 6 | 100.0% | [3.6%, 18.1%] | 100.0% | [2.6%, 11.2%] |
| `xgboost` | `threshold_zero` | 2 | 99.6% | [2.3%, 17.4%] | 99.4% | [1.1%, 12.6%] |
| `xgboost` | `threshold_zero` | 4 | 99.6% | [2.4%, 18.0%] | 99.6% | [1.6%, 11.1%] |
| `xgboost` | `threshold_zero` | 6 | 99.9% | [3.3%, 17.0%] | 99.8% | [2.1%, 10.3%] |
| `xgboost` | `zona_neutra` | 2 | 99.6% | [2.2%, 17.4%] | 99.4% | [1.0%, 12.4%] |
| `xgboost` | `zona_neutra` | 4 | 99.7% | [2.1%, 17.6%] | 99.8% | [1.7%, 11.5%] |
| `xgboost` | `zona_neutra` | 6 | 99.9% | [3.2%, 16.8%] | 99.8% | [2.3%, 10.1%] |

## Leitura metodologica

- O bootstrap em blocos e mais conservador que reamostrar linhas isoladas em serie temporal.
- `excesso` mede a estrategia contra Ibovespa.
- `delta vs WEGE3` mede se a decisao tatica agrega valor contra comprar e manter WEGE3.
- Como a amostra fora da amostra tem poucas observacoes, probabilidade alta com intervalo cruzando zero deve ser lida como sinal, nao prova.
