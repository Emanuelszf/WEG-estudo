# Torneio de variaveis - MVP WEG/WEGE3

## Objetivo

Avaliar quais variaveis melhoram o poder preditivo dos modelos iniciais ridge, lasso e elastic net.
O teste principal compara `baseline_occam` contra `baseline_occam + variavel`, usando a mesma amostra para cada comparacao.

## Configuracao

- Dataset: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- Ibovespa: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/Dados Históricos - Ibovespa.csv`
- Target usado: `retorno_excesso_futuro_1q_vs_ibov`
- Retorno bruto WEGE3 usado no backtest: `retorno_futuro_1q_preco_bruto`
- Retorno Ibovespa usado no backtest: `ibov_retorno_futuro_1q_aprox`
- Horizonte aproximado: 1 trimestre(s) evento-a-evento
- Minimo inicial de treino: 28 observacoes
- Threshold do torneio: 0. Isso evita que a qualidade da variavel seja confundida com otimizacao de threshold em amostra pequena.

## Baseline Occam

- `retorno_252p_preco_bruto`
- `roe_trimestral_simples`
- `receita_liquida_yoy`
- `macro_juros_selic_over_media_mes`

## Ranking das variaveis

| Rank | Variavel | Delta acc. media | Delta retorno medio | Reducao RMSE | Delta R2 | Modelos com melhora de acc. |
|---:|---|---:|---:|---:|---:|---:|
| 1 | `macro_expec_ipca_12meses_delta_yoy` | 13.58p.p. | 1.59p.p. | 0.0092 | 0.0768 | 3 |
| 2 | `macro_expec_ipca_12meses` | 13.58p.p. | 1.11p.p. | 0.0078 | 0.0654 | 3 |
| 3 | `macro_ipca_12meses_delta_1t` | 12.35p.p. | 3.36p.p. | 0.0108 | 0.0902 | 3 |
| 4 | `macro_producao_industrial_geral_delta_1t` | 12.35p.p. | 2.23p.p. | 0.0054 | 0.0454 | 3 |
| 5 | `macro_ibcbr_delta_1t` | 12.35p.p. | -0.24p.p. | 0.0170 | 0.1391 | 2 |
| 6 | `receita_liquida_yoy_delta_1t` | 10.26p.p. | 0.99p.p. | 0.0015 | 0.0124 | 2 |
| 7 | `cfo_sobre_receita_delta_1t` | 9.88p.p. | 0.90p.p. | -0.0009 | -0.0060 | 2 |
| 8 | `cfo_sobre_receita_delta_yoy` | 8.64p.p. | 1.21p.p. | -0.0010 | -0.0074 | 3 |
| 9 | `macro_ipca_12meses_delta_yoy` | 8.64p.p. | 0.65p.p. | -0.0045 | -0.0366 | 3 |
| 10 | `receita_liquida_yoy_delta_yoy` | 7.25p.p. | 1.19p.p. | -0.0077 | -0.0713 | 3 |
| 11 | `macro_expec_ipca_12meses_delta_1t` | 6.17p.p. | 2.11p.p. | 0.0096 | 0.0799 | 3 |
| 12 | `macro_ipca_12meses` | 6.17p.p. | 0.33p.p. | 0.0015 | 0.0128 | 3 |
| 13 | `macro_juros_selic_over_media_mes_delta_1t` | 6.17p.p. | 0.25p.p. | 0.0057 | 0.0489 | 2 |
| 14 | `macro_cambio_comercial_media_delta_1t` | 3.70p.p. | 2.60p.p. | 0.0110 | 0.0896 | 2 |
| 15 | `macro_cambio_comercial_media_delta_yoy` | 3.70p.p. | 0.87p.p. | -0.0093 | -0.0797 | 3 |

## Leituras recomendadas

- Priorizar variaveis que melhoram acuracia, retorno medio e RMSE ao mesmo tempo.
- Desconfiar de variaveis que melhoram apenas um modelo ou apenas retorno, mas pioram erro e estabilidade.
- Usar o ranking como filtro inicial, nao como prova estatistica definitiva, porque a amostra e pequena.
- Depois do torneio, montar uma especificacao final com 4 a 6 variaveis economicamente defensaveis.

## Arquivos gerados

- `metricas_todos_cenarios.csv`: metricas de todos os testes.
- `deltas_variaveis_por_modelo.csv`: ganho/perda de cada variavel contra o baseline pareado.
- `ranking_variaveis.csv`: ranking agregado das variaveis.

## Metricas de referencia

| Featureset | Modelo | Acc. direcional | RMSE | Retorno medio estrategia |
|---|---|---:|---:|---:|
| `baseline_occam` | ridge | 33.3% | 0.2919 | 2.4% |
| `baseline_occam` | lasso | 29.6% | 0.3145 | 1.4% |
| `baseline_occam` | elastic_net | 29.6% | 0.3119 | 1.5% |
| `mvp_atual` | ridge | 22.2% | 0.2843 | 1.3% |
| `mvp_atual` | lasso | 18.5% | 0.2922 | 0.6% |
| `mvp_atual` | elastic_net | 18.5% | 0.2932 | 0.6% |
