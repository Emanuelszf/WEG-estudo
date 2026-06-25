# WEG Alpha Sentinel

MVP quantitativo para WEGE3 contra Ibovespa, com decisao trimestral baseada em dados as-of, modelos regularizados e XGBoost.

## Estrutura

- `model/run_mvp_regularized_models.R`: script principal do modelo.
- `model/data/`: bases minimas para rodar o MVP.
- `model/outputs/`: relatorios Markdown gerados pelo modelo.
- `tests/`: scripts de testes/robustez e seus relatorios Markdown.
- `docs/`: relatorios metodologicos da base e lacunas do MVP.

## Dados mantidos

- `model/data/dataset_mvp_wege3_trimestral_asof_estimado.csv`
- `model/data/Ibovespa_diario.csv`

Os CSVs de output, backups, bases intermediarias, parquet, Excel, PDF, logs e estados locais do R foram removidos para deixar a pasta pronta para GitHub.

## Dependencias

No R:

```r
install.packages(c("glmnet", "xgboost"))
```

## Rodar modelo principal

Pela raiz do projeto:

```powershell
Rscript weg/model/run_mvp_regularized_models.R
```

Saida principal:

```text
weg/model/outputs/mvp_regularized_xgboost/mini_relatorio_modelos.md
```

## Modelo atual

- Universo: WEGE3 versus Ibovespa.
- Frequencia de decisao: trimestral.
- Target padrao: retorno em excesso contra Ibovespa.
- Modelos: Ridge, Lasso, Elastic Net e XGBoost.
- Validacao: walk-forward com reestimacao ao longo do tempo.
- Cenarios: `sem_economicas` e `com_economicas`.

## Testes

Cada subpasta em `tests/` contem o script `.R` do teste e seu relatorio `.md`.
As tabelas CSV de resultados nao ficam versionadas; elas sao recriadas quando os scripts sao executados.
