# Torneio de variaveis novas - MVP WEG/WEGE3

## Objetivo

Avaliar quais variaveis melhoram o poder preditivo dos modelos iniciais ridge, lasso e elastic net.
O teste principal compara `baseline_occam` contra `baseline_occam + variavel`, usando a mesma amostra para cada comparacao.

## Configuracao

- Dataset: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- Ibovespa: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/Ibovespa_diario.csv`
- Target usado: `retorno_excesso_futuro_2q_vs_ibov`
- Retorno bruto WEGE3 usado no backtest: `retorno_futuro_2q_preco_bruto`
- Retorno Ibovespa usado no backtest: `ibov_retorno_futuro_2q_aprox`
- Horizonte aproximado: 2 trimestre(s) evento-a-evento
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
| 1 | `macro_ipp_metalurgia_yoy` | 30.77p.p. | 11.19p.p. | 0.0365 | 0.2085 | 3 |
| 2 | `macro_ipp_produtos_metal_indice_delta_1t` | 26.92p.p. | 7.24p.p. | 0.0081 | 0.0446 | 3 |
| 3 | `macro_ipp_metalurgia_indice_delta_yoy` | 23.08p.p. | 9.88p.p. | 0.0040 | 0.0278 | 3 |
| 4 | `macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy_delta_yoy` | 20.51p.p. | 6.80p.p. | 0.0689 | 0.3753 | 3 |
| 5 | `macro_ipp_metalurgia_indice_delta_1t` | 20.51p.p. | 5.93p.p. | 0.0131 | 0.0784 | 3 |
| 6 | `macro_ipp_industria_geral_yoy_delta_yoy` | 19.23p.p. | 9.91p.p. | 0.0663 | 0.3623 | 3 |
| 7 | `macro_ipp_produtos_metal_indice_delta_yoy` | 17.95p.p. | 6.23p.p. | -0.0053 | -0.0284 | 3 |
| 8 | `macro_ipp_produtos_metal_yoy` | 16.67p.p. | 5.48p.p. | 0.0092 | 0.0540 | 3 |
| 9 | `risco_cvar_historico_95_252d_delta_yoy` | 16.67p.p. | 4.82p.p. | 0.0237 | 0.1378 | 3 |
| 10 | `macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_indice_delta_yoy` | 15.38p.p. | 5.40p.p. | 0.0508 | 0.2820 | 3 |
| 11 | `macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy` | 15.38p.p. | 4.81p.p. | 0.0518 | 0.2890 | 3 |
| 12 | `risco_drawdown_weg_252d_delta_yoy` | 15.38p.p. | 3.09p.p. | -0.0017 | -0.0066 | 3 |
| 13 | `macro_ipp_produtos_metal_yoy_delta_1t` | 14.10p.p. | 4.69p.p. | 0.0061 | 0.0366 | 3 |
| 14 | `macro_ipp_metalurgia_yoy_delta_yoy` | 12.82p.p. | 5.25p.p. | 0.0325 | 0.1867 | 3 |
| 15 | `risco_volatilidade_weg_252d_anualizada_delta_yoy` | 12.82p.p. | 4.79p.p. | 0.0322 | 0.1851 | 3 |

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
| `baseline_occam` | ridge | 38.5% | 0.4269 | 5.5% |
| `baseline_occam` | lasso | 34.6% | 0.4917 | 4.0% |
| `baseline_occam` | elastic_net | 42.3% | 0.4800 | 5.3% |
| `mvp_atual` | ridge | 38.5% | 0.4401 | 5.4% |
| `mvp_atual` | lasso | 38.5% | 0.5317 | 5.0% |
| `mvp_atual` | elastic_net | 38.5% | 0.5018 | 5.0% |
