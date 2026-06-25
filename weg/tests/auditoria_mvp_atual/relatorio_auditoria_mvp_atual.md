# Auditoria do MVP atual WEG/WEGE3

## Escopo

- Universo auditado: WEGE3 versus Ibovespa.
- Target auditado: `retorno_excesso_futuro_63p_vs_ibov`.
- Nenhuma base de dados foi alterada; os novos artefatos foram gravados apenas nesta pasta de auditoria.
- A auditoria inclui reprodutibilidade, integridade temporal, alvo, baselines, thresholds, bootstrap, macro, inversao de sinal, risco, regimes, placebo, permutation importance e sensibilidade do treino.

## Conclusao executiva

- Integridade temporal: sem falhas nos checks implementados.
- Consistencia do target: target recalculado bate com retorno WEG menos Ibovespa.
- Reprodutibilidade numerica do rerun: indisponivel; rerun status = falhou. Ver `reprodutibilidade_rerun.log`.
- Coerencia entre outputs oficiais e comparador de regras: divergente, max diff = 0.47064317.
- Melhor regra/modelo existente por retorno: `ridge` / `threshold_zero` com retorno medio 13.1%, excesso vs Ibovespa 9.9% e acuracia 69.2%.
- Bootstrap em blocos do melhor ranking: excesso observado 9.9%, IC 95% [2.9%, 18.2%], prob. excesso > 0 = 99.9%.
- Leitura de investimento: o MVP tem sinal empirico promissor, mas ainda deve ser tratado como experimental por amostra pequena, risco de overfitting, vies de selecao/universo unico, benchmark aproximado e ausencia de preco ajustado por proventos.

## Evidencias principais

- Sem macro: melhor retorno cai de 13.1% para 8.5%; isso sugere dependencia parcial de variaveis macro.
- Placebo de target no pipeline recalculado sobre `dataset_modelagem_com_ibov`: probabilidade de placebo igualar/superar o excesso observado = 75.0%; aqui o valor alto e alerta de fragilidade/instabilidade, nao confirmacao robusta.
- Custos: com custo de 0,50% por troca, excesso medio liquido vs Ibovespa = 9.7%.
- Risco: retorno acumulado da estrategia auditada = 1626.9%, max drawdown = -18.5%.
- Concentracao: top 3 trimestres respondem por 69.7% do excesso total; isso mede fragilidade por poucos eventos.

## Arquivos gerados

- `reprodutibilidade_status.csv` e `reprodutibilidade_comparacao.csv`
- `coerencia_outputs_existentes.csv`
- `integridade_temporal.csv` e `consistencia_alvo.csv`
- `baseline_resumo_por_tipo.csv` e `robustez_thresholds.csv`
- `bootstrap_iid_resumo_top10.csv` e `bootstrap_blocos_resumo_top10.csv`
- `dependencia_macro.csv` e `inversao_sinal_resumo.csv`
- `metricas_risco.csv`, `custos_friccoes.csv`, `regime_temporal.csv` e `concentracao_ganhos.csv`
- `placebo_target_resumo.csv`, `placebo_target_iteracoes.csv`, `permutation_importance_oos.csv` e `sensibilidade_min_train.csv`
- `estabilidade_coeficientes_resumo.csv` e `xgboost_importancia_resumo.csv`

## Proximas leituras

- Se o objetivo for apresentacao, priorizar a narrativa do modelo simples `ridge/threshold_zero` versus baselines e bootstrap em blocos.
- Se o objetivo for producao, ainda faltam preco ajustado por proventos, custos/slippage mais realistas, benchmark diario oficial e validacao em outros ativos ou periodos.

## Regimes temporais

    regime  n retorno_medio_estrategia retorno_medio_wege3 retorno_medio_ibov
 2018-2020  7               0.28705315          0.26648052        0.058564402
 2021-2022  8               0.05814211         -0.04502519        0.002681136
 2023-2025 11               0.08414946          0.01507185        0.037032128
 excesso_medio_vs_ibov delta_medio_vs_wege3 acuracia_decisao
            0.22848875           0.02057263        0.7142857
            0.05546097           0.10316730        0.7500000
            0.04711733           0.06907761        0.6363636
 pct_exposicao_wege3
           0.7142857
           0.3750000
           0.6363636

## Permutation importance - top impactos

       variavel_permutada delta_excesso_vs_base delta_acc_vs_base
        cfo_sobre_receita          -0.003641799        0.00000000
 retorno_252p_preco_bruto          -0.002032240       -0.03703704
             margem_bruta          -0.002032240       -0.03703704
  retorno_21p_preco_bruto           0.000000000        0.00000000
           margem_liquida           0.000000000        0.00000000

## Sensibilidade ao treino inicial

 min_train      metodo retorno_medio_estrategia acuracia_direcional
        24       lasso               0.03964554           0.5806452
        24 elastic_net               0.03964554           0.5806452
        24       ridge               0.02787709           0.5161290
        28       lasso               0.03906893           0.5185185
        28 elastic_net               0.03906893           0.5185185
        28       ridge               0.02555700           0.4444444
        32       lasso               0.03533018           0.5652174
        32 elastic_net               0.03533018           0.5652174
        32       ridge               0.01946835           0.4782609
 excesso_medio_estrategia_vs_ibov
                      0.004646095
                      0.004646095
                     -0.007122361
                      0.005334405
                      0.005334405
                     -0.008177525
                      0.006262128
                      0.006262128
                     -0.009599704
