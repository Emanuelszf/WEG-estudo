# Torneio de variaveis novas - MVP WEG/WEGE3

## Objetivo

Avaliar quais variaveis melhoram o poder preditivo dos modelos iniciais ridge, lasso e elastic net.
O teste principal compara `baseline_occam` contra `baseline_occam + variavel`, usando a mesma amostra para cada comparacao.

## Configuracao

- Dataset: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- Ibovespa: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/Ibovespa_diario.csv`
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
| 1 | `macro_ipp_metalurgia_yoy` | 19.75p.p. | 4.19p.p. | -0.0088 | -0.0796 | 3 |
| 2 | `macro_expec_ipca_12meses_delta_yoy` | 12.35p.p. | 2.28p.p. | 0.0038 | 0.0344 | 3 |
| 3 | `macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy_delta_yoy` | 12.35p.p. | 1.50p.p. | 0.0064 | 0.0589 | 3 |
| 4 | `macro_ipp_produtos_metal_yoy_delta_yoy` | 11.11p.p. | 1.38p.p. | -0.0002 | -0.0021 | 3 |
| 5 | `macro_ipca_12meses_delta_1t` | 9.88p.p. | 2.31p.p. | -0.0039 | -0.0332 | 3 |
| 6 | `macro_juros_selic_over_media_mes_delta_1t` | 9.88p.p. | 2.40p.p. | 0.0083 | 0.0760 | 3 |
| 7 | `macro_juros_selic_over_ultimo_mes_delta_1t` | 9.88p.p. | 1.19p.p. | 0.0065 | 0.0594 | 3 |
| 8 | `macro_ipp_industria_geral_yoy_delta_yoy` | 8.64p.p. | 2.98p.p. | -0.0264 | -0.2504 | 2 |
| 9 | `macro_ipp_metalurgia_yoy_delta_yoy` | 8.64p.p. | 3.63p.p. | 0.0049 | 0.0451 | 3 |
| 10 | `receita_liquida_yoy_delta_1t` | 6.41p.p. | 3.90p.p. | -0.0111 | -0.0990 | 3 |
| 11 | `risco_volatilidade_weg_252d_anualizada_delta_yoy` | 6.17p.p. | 0.73p.p. | 0.0115 | 0.1038 | 2 |
| 12 | `macro_expec_ipca_12meses` | 6.17p.p. | 1.94p.p. | 0.0068 | 0.0612 | 3 |
| 13 | `receita_liquida_yoy_delta_yoy` | 5.80p.p. | 1.04p.p. | -0.0150 | -0.1713 | 2 |
| 14 | `macro_ipp_metalurgia_indice_delta_1t` | 4.94p.p. | 0.89p.p. | -0.0262 | -0.2475 | 2 |
| 15 | `macro_ipp_metalurgia_indice_delta_yoy` | 4.94p.p. | 1.58p.p. | -0.0298 | -0.2840 | 2 |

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
| `baseline_occam` | ridge | 48.1% | 0.2657 | 4.9% |
| `baseline_occam` | lasso | 48.1% | 0.2932 | 4.8% |
| `baseline_occam` | elastic_net | 40.7% | 0.2892 | 0.7% |
| `mvp_atual` | ridge | 44.4% | 0.2582 | 2.8% |
| `mvp_atual` | lasso | 44.4% | 0.2833 | 2.5% |
| `mvp_atual` | elastic_net | 44.4% | 0.2663 | 2.5% |
