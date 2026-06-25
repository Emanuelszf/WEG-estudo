# WEG Alpha Sentinel: MVP Quant AI para WEGE3 em R  (v2)

## Alinhamento com o edital

Este MVP foi estruturado para atender ao guia inicial do Desafio Itau Asset Quant AI: hipotese clara, dados consistentes, modelo explicavel, backtest funcional, analise critica e uso documentado de IA generativa.

## Tese da estrategia

A WEG tende a gerar alpha positivo ou negativo contra o Ibovespa em janelas trimestrais de acordo com momentum, qualidade operacional, juros e crescimento. O robo estima esse alpha esperado com 11 variaveis e decide entre WEGE3 e Ibovespa.

## Melhorias v2

1. **Objetivo do tuning**: `choose_params` agora minimiza erros direcionais (antes: RMSE).
2. **Feature de crescimento**: `receita_liquida_yoy` substitui o nivel absoluto `receita_liquida_ttm`.
3. **Threshold adaptativo**: `signal_threshold` otimizado via previsoes OOF no treino (antes: fixo em 0).
4. **Features expandidas**: de 4 para 11 variaveis com suporte economico.
5. **Target trimestral**: janelas de ~63 pregoes (nao sobrepostas) em vez de 252 pregoes.

## Regras objetivas

- Nome do robo: `WEG Alpha Sentinel`
- Universo inicial: WEGE3 versus Ibovespa.
- Frequencia de decisao: trimestral.
- Alvo do modelo: `retorno_excesso_futuro_63p_vs_ibov` (alpha futuro trimestral de WEGE3 contra o Ibovespa (~63 pregoes)).
- Regra de investimento: se a previsao de alpha esperado for maior que o threshold otimizado, alocar em WEGE3; caso contrario, alocar em Ibovespa.
- Horizonte do backtest: aproximadamente 63 pregoes por periodo.

## Escopo tecnico

- Base: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- Benchmark: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/Dados Históricos - Ibovespa.csv`
- Target principal: `retorno_excesso_futuro_63p_vs_ibov`
- Amostra de modelagem: 55 linhas
- Janela inicial de treino: 28 linhas, de 4T11 a 3T18
- Previsoes walk-forward: 27 linhas, de 4T18 a 2T25
- Backtest: walk-forward com reestimacao a cada trimestre usando apenas dados anteriores.

O MVP usa Ridge, Lasso e Elastic Net via `glmnet`. Janelas trimestrais nao sobrepostas tornam o walk-forward mais confiavel que o horizonte anual anterior.

## Features usadas (11)

- `retorno_21p_preco_bruto`
- `retorno_63p_preco_bruto`
- `retorno_252p_preco_bruto`
- `margem_bruta`
- `margem_liquida`
- `roe_trimestral_simples`
- `cfo_sobre_receita`
- `receita_liquida_yoy`
- `macro_juros_selic_over_media_mes`
- `macro_cambio_comercial_media`
- `macro_producao_bens_capital`

## Resultados no teste

| Modelo | Threshold | RMSE | MAE | R2 | Acuracia direcional | Retorno medio estrategia | Retorno medio WEGE3 | Retorno medio IBOV |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| elastic_net | -0.0148 | 0.2544 | 0.2001 | -0.1283 | 51.9% | 3.7% | 6.2% | 3.4% |
| lasso | -0.0148 | 0.3056 | 0.2367 | -0.6281 | 51.9% | 3.7% | 6.2% | 3.4% |
| ridge | -0.0047 | 0.2546 | 0.2012 | -0.1306 | 44.4% | 2.6% | 6.2% | 3.4% |

## Melhor modelo por acuracia direcional

- Modelo: `elastic_net`
- Acuracia direcional: 51.9%
- RMSE: 0.2544
- MAE: 0.2001

## Cuidados de leitura

- A amostra e pequena (56 obs. trimestrais); os resultados devem ser tratados como MVP.
- O benchmark do Ibovespa esta em frequencia mensal; retornos trimestrais sao aproximados.
- O retorno de WEGE3 e retorno bruto de preco, sem ajuste por proventos e eventos corporativos.
- O threshold otimizado pode apresentar overfitting com amostras pequenas; interpretar com cautela.

## Uso de IA generativa no processo

A IA generativa foi usada como apoio pratico para estruturar a tese, documentar variaveis, revisar riscos de look-ahead bias, escrever o codigo do MVP e organizar os entregaveis. O modelo quantitativo em si permanece uma regressao regularizada explicavel.

## Proximos passos

1. Substituir o benchmark mensal por serie diaria oficial do Ibovespa.
2. Usar precos ajustados por proventos e eventos corporativos para WEGE3.
3. Adicionar custos, slippage e restricoes de liquidez.
4. Expandir para ranking multiativos.
5. Testar modelos nao lineares (XGBoost, Random Forest) com validacao cruzada robusta.
