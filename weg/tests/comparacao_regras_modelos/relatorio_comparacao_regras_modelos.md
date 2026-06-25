# Comparacao de regras simples vs modelos regularizados

## Objetivo

Comparar regras simples, ridge, lasso, elastic net e ensembles simples usando a mesma amostra walk-forward.
A avaliacao separa poder preditivo, retorno medio e exposicao em WEGE3.

## Configuracao

- Dataset: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- Ibovespa: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/Dados Históricos - Ibovespa.csv`
- Target: `retorno_excesso_futuro_63p_vs_ibov`
- Retorno WEGE3: `retorno_futuro_63p_preco_bruto`
- Retorno Ibovespa: `ibov_retorno_futuro_63p_aprox`
- Horizonte: 1 trimestre(s) evento-a-evento
- Minimo inicial de treino: 28
- Amostra de modelagem apos filtros: 54 linhas
- Previsoes fora da amostra: 26 linhas
- Quantil da zona neutra: 60%

## Melhor resultado por retorno medio

- Metodo: `ridge`
- Regra de decisao: `threshold_zero`
- Retorno medio estrategia: 13.1%
- Acuracia direcional: 69.2%
- Exposicao em WEGE3: 57.7%

## Melhor resultado por acuracia direcional

- Metodo: `ridge`
- Regra de decisao: `threshold_zero`
- Acuracia direcional: 69.2%
- Retorno medio estrategia: 13.1%
- Exposicao em WEGE3: 57.7%

## Top 15 por retorno medio

| Rank | Metodo | Tipo | Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 | Hit compra | Hit IBOV |
|---:|---|---|---|---:|---:|---:|---:|---:|---:|
| 1 | `ridge` | modelo_regularizado | `threshold_zero` | 13.1% | 69.2% | 9.9% | 57.7% | 66.7% | 72.7% |
| 2 | `elastic_net` | modelo_regularizado | `threshold_otimizado_treino` | 11.7% | 65.4% | 8.5% | 30.8% | 75.0% | 61.1% |
| 3 | `lasso` | modelo_regularizado | `threshold_zero` | 11.7% | 65.4% | 8.4% | 46.2% | 66.7% | 64.3% |
| 4 | `lasso` | modelo_regularizado | `zona_neutra` | 11.7% | 65.4% | 8.4% | 46.2% | 66.7% | 64.3% |
| 5 | `lasso` | modelo_regularizado | `threshold_otimizado_treino` | 11.6% | 65.4% | 8.4% | 53.8% | 64.3% | 66.7% |
| 6 | `ensemble_voto_occam` | ensemble_simples | `threshold_zero` | 11.6% | 61.5% | 8.4% | 34.6% | 66.7% | 58.8% |
| 7 | `ensemble_voto_occam` | ensemble_simples | `threshold_otimizado_treino` | 11.6% | 61.5% | 8.4% | 34.6% | 66.7% | 58.8% |
| 8 | `ensemble_voto_occam` | ensemble_simples | `zona_neutra` | 11.6% | 61.5% | 8.4% | 34.6% | 66.7% | 58.8% |
| 9 | `ensemble_lasso_elastic_mean` | ensemble_simples | `zona_neutra` | 11.5% | 61.5% | 8.3% | 42.3% | 63.6% | 60.0% |
| 10 | `ensemble_lasso_elastic_mean` | ensemble_simples | `threshold_zero` | 11.3% | 57.7% | 8.1% | 38.5% | 60.0% | 56.2% |
| 11 | `ensemble_lasso_elastic_mean` | ensemble_simples | `threshold_otimizado_treino` | 11.3% | 57.7% | 8.1% | 38.5% | 60.0% | 56.2% |
| 12 | `elastic_net` | modelo_regularizado | `threshold_zero` | 10.6% | 57.7% | 7.3% | 46.2% | 58.3% | 57.1% |
| 13 | `elastic_net` | modelo_regularizado | `zona_neutra` | 10.6% | 57.7% | 7.3% | 46.2% | 58.3% | 57.1% |
| 14 | `ridge` | modelo_regularizado | `threshold_otimizado_treino` | 10.4% | 61.5% | 7.2% | 73.1% | 57.9% | 71.4% |
| 15 | `ridge` | modelo_regularizado | `zona_neutra` | 10.4% | 61.5% | 7.2% | 73.1% | 57.9% | 71.4% |

## Top 15 por acuracia direcional

| Rank | Metodo | Tipo | Regra | Acc. | Retorno | Excesso vs IBOV | Exposicao WEGE3 |
|---:|---|---|---|---:|---:|---:|---:|
| 1 | `ridge` | modelo_regularizado | `threshold_zero` | 69.2% | 13.1% | 9.9% | 57.7% |
| 2 | `elastic_net` | modelo_regularizado | `threshold_otimizado_treino` | 65.4% | 11.7% | 8.5% | 30.8% |
| 3 | `lasso` | modelo_regularizado | `threshold_zero` | 65.4% | 11.7% | 8.4% | 46.2% |
| 4 | `lasso` | modelo_regularizado | `zona_neutra` | 65.4% | 11.7% | 8.4% | 46.2% |
| 5 | `lasso` | modelo_regularizado | `threshold_otimizado_treino` | 65.4% | 11.6% | 8.4% | 53.8% |
| 6 | `ensemble_voto_occam` | ensemble_simples | `threshold_zero` | 61.5% | 11.6% | 8.4% | 34.6% |
| 7 | `ensemble_voto_occam` | ensemble_simples | `threshold_otimizado_treino` | 61.5% | 11.6% | 8.4% | 34.6% |
| 8 | `ensemble_voto_occam` | ensemble_simples | `zona_neutra` | 61.5% | 11.6% | 8.4% | 34.6% |
| 9 | `ensemble_lasso_elastic_mean` | ensemble_simples | `zona_neutra` | 61.5% | 11.5% | 8.3% | 42.3% |
| 10 | `ridge` | modelo_regularizado | `threshold_otimizado_treino` | 61.5% | 10.4% | 7.2% | 73.1% |
| 11 | `ridge` | modelo_regularizado | `zona_neutra` | 61.5% | 10.4% | 7.2% | 73.1% |
| 12 | `ensemble_lasso_elastic_mean` | ensemble_simples | `threshold_zero` | 57.7% | 11.3% | 8.1% | 38.5% |
| 13 | `ensemble_lasso_elastic_mean` | ensemble_simples | `threshold_otimizado_treino` | 57.7% | 11.3% | 8.1% | 38.5% |
| 14 | `elastic_net` | modelo_regularizado | `threshold_zero` | 57.7% | 10.6% | 7.3% | 46.2% |
| 15 | `elastic_net` | modelo_regularizado | `zona_neutra` | 57.7% | 10.6% | 7.3% | 46.2% |

## Leitura metodologica

- `threshold_zero` testa a leitura direta do sinal.
- `threshold_otimizado_treino` calibra o limiar usando apenas o treino inicial.
- `zona_neutra` compra WEGE3 apenas quando o score fica acima do quantil escolhido no treino.
- O threshold e uma nao linearidade da decisao, nao uma prova de relacao nao linear entre variaveis e retorno.
- Ensembles incluidos sao simples e compativeis com MVP: media de lasso/elastic net, voto simples e score combinado.

## Arquivos gerados

- `metricas_comparacao_regras_modelos.csv`
- `ranking_por_retorno.csv`
- `ranking_por_acuracia.csv`
- `previsoes_scores_comparacao.csv`
