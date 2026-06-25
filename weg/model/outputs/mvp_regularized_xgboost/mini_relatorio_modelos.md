# Mini-relatorio - WEG Alpha Sentinel MVP

## Configuracao

- Dataset: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`.
- Ibovespa diario: `C:/Users/emanu/OneDrive/Documentos/itau/weg/model/data/Ibovespa_diario.csv`.
- Target: `retorno_excesso_futuro_63p_vs_ibov`.
- Retorno WEGE3: `retorno_futuro_63p_preco_bruto`.
- Benchmark: `ibov_retorno_futuro_63p_aprox`.
- Horizonte: 1 trimestre(s), aproximadamente 63 pregoes.
- Janela inicial de treino: 28 observacoes.

## Features usadas

- sem_economicas: retorno_252p_preco_bruto [momentum]; roe_trimestral_simples [fundamentalista]; receita_liquida_yoy_delta_1t [fundamentalista]; risco_cvar_historico_95_252d_delta_yoy [risco]; risco_volatilidade_weg_252d_anualizada_delta_yoy [risco].
- com_economicas: retorno_252p_preco_bruto [momentum]; roe_trimestral_simples [fundamentalista]; receita_liquida_yoy_delta_1t [fundamentalista]; risco_cvar_historico_95_252d_delta_yoy [risco]; risco_volatilidade_weg_252d_anualizada_delta_yoy [risco]; macro_ipp_metalurgia_yoy [economica]; macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy_delta_yoy [economica]; macro_ipp_industria_geral_yoy_delta_yoy [economica]; macro_ipp_metalurgia_indice_delta_yoy [economica]; macro_ipp_produtos_metal_indice_delta_1t [economica].

O bloco com economicas adiciona as IPPs/macros que passaram melhor no torneio. O bloco sem economicas preserva uma especificacao de Occam com momentum, qualidade/crescimento e risco.

## Resultado por retorno medio

1. com_economicas + ridge: retorno medio 8.0%; excesso medio vs IBOV 5.1%; acuracia direcional 70.6%; exposicao WEGE3 38.2%; RMSE 0.2330; MAE 0.1599; threshold 0.0228.
2. com_economicas + xgboost: retorno medio 6.8%; excesso medio vs IBOV 3.9%; acuracia direcional 55.9%; exposicao WEGE3 52.9%; RMSE 0.2374; MAE 0.1624; threshold -0.0070.
3. sem_economicas + lasso: retorno medio 5.6%; excesso medio vs IBOV 2.6%; acuracia direcional 55.9%; exposicao WEGE3 88.2%; RMSE 0.2536; MAE 0.1636; threshold -0.0546.
4. sem_economicas + ridge: retorno medio 5.3%; excesso medio vs IBOV 2.3%; acuracia direcional 50.0%; exposicao WEGE3 100.0%; RMSE 0.2355; MAE 0.1523; threshold -0.2415.
5. sem_economicas + elastic_net: retorno medio 4.8%; excesso medio vs IBOV 1.8%; acuracia direcional 52.9%; exposicao WEGE3 91.2%; RMSE 0.2468; MAE 0.1595; threshold -0.0435.
6. sem_economicas + xgboost: retorno medio 4.8%; excesso medio vs IBOV 1.8%; acuracia direcional 50.0%; exposicao WEGE3 94.1%; RMSE 0.2405; MAE 0.1587; threshold -0.0868.
7. com_economicas + lasso: retorno medio 4.4%; excesso medio vs IBOV 1.5%; acuracia direcional 50.0%; exposicao WEGE3 88.2%; RMSE 0.3050; MAE 0.2106; threshold -0.2083.
8. com_economicas + elastic_net: retorno medio 4.4%; excesso medio vs IBOV 1.4%; acuracia direcional 47.1%; exposicao WEGE3 91.2%; RMSE 0.2732; MAE 0.1845; threshold -0.2025.

## Resultado por acuracia direcional

1. com_economicas + ridge: retorno medio 8.0%; excesso medio vs IBOV 5.1%; acuracia direcional 70.6%; exposicao WEGE3 38.2%; RMSE 0.2330; MAE 0.1599; threshold 0.0228.
2. com_economicas + xgboost: retorno medio 6.8%; excesso medio vs IBOV 3.9%; acuracia direcional 55.9%; exposicao WEGE3 52.9%; RMSE 0.2374; MAE 0.1624; threshold -0.0070.
3. sem_economicas + lasso: retorno medio 5.6%; excesso medio vs IBOV 2.6%; acuracia direcional 55.9%; exposicao WEGE3 88.2%; RMSE 0.2536; MAE 0.1636; threshold -0.0546.
4. sem_economicas + elastic_net: retorno medio 4.8%; excesso medio vs IBOV 1.8%; acuracia direcional 52.9%; exposicao WEGE3 91.2%; RMSE 0.2468; MAE 0.1595; threshold -0.0435.
5. sem_economicas + ridge: retorno medio 5.3%; excesso medio vs IBOV 2.3%; acuracia direcional 50.0%; exposicao WEGE3 100.0%; RMSE 0.2355; MAE 0.1523; threshold -0.2415.
6. sem_economicas + xgboost: retorno medio 4.8%; excesso medio vs IBOV 1.8%; acuracia direcional 50.0%; exposicao WEGE3 94.1%; RMSE 0.2405; MAE 0.1587; threshold -0.0868.
7. com_economicas + lasso: retorno medio 4.4%; excesso medio vs IBOV 1.5%; acuracia direcional 50.0%; exposicao WEGE3 88.2%; RMSE 0.3050; MAE 0.2106; threshold -0.2083.
8. com_economicas + elastic_net: retorno medio 4.4%; excesso medio vs IBOV 1.4%; acuracia direcional 47.1%; exposicao WEGE3 91.2%; RMSE 0.2732; MAE 0.1845; threshold -0.2025.

## Leitura principal

- Melhor combinacao por retorno medio: com_economicas + ridge.
- Retorno medio da estrategia: 8.0%.
- Excesso medio contra Ibovespa: 5.1%.
- Acuracia direcional: 70.6%.
- Exposicao em WEGE3: 38.2%.

## Importancia XGBoost

- sem_economicas: receita_liquida_yoy_delta_1t (gain 0.337); roe_trimestral_simples (gain 0.232); retorno_252p_preco_bruto (gain 0.201); risco_cvar_historico_95_252d_delta_yoy (gain 0.115); risco_volatilidade_weg_252d_anualizada_delta_yoy (gain 0.114).
- com_economicas: macro_ipp_industria_geral_yoy_delta_yoy (gain 0.328); receita_liquida_yoy_delta_1t (gain 0.159); roe_trimestral_simples (gain 0.128); retorno_252p_preco_bruto (gain 0.100); macro_ipp_produtos_metal_indice_delta_1t (gain 0.097).

## Observacoes metodologicas

- O Ibovespa foi alinhado por fechamento diario na data de referencia ou no pregao anterior disponivel.
- O benchmark deixou de ser mensal aproximado no runner principal.
- O threshold foi calibrado com previsoes OOF apenas dentro da janela inicial de treino.
- O teste final segue walk-forward, com reestimacao a cada nova observacao trimestral.
- XGBoost foi mantido como comparacao controlada, com arvores rasas e regularizacao.
- A amostra ainda e pequena; os resultados devem guiar o MVP, nao encerrar a tese estatistica.
