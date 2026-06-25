#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - XGBoost para comparacao
#
# Objetivo:
#   Rodar um XGBoost conservador no mesmo target e na mesma janela
#   walk-forward dos modelos regularizados, apenas para benchmark.
#
# Como rodar:
#   Rscript weg/tests/xgboost_comparacao/modelo_xgboost_comparacao.R
#
# Dependencia:
#   install.packages("xgboost")

if (!requireNamespace("xgboost", quietly = TRUE)) {
  stop("Pacote 'xgboost' nao instalado. Rode: install.packages('xgboost')")
}

get_script_path <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (length(file_arg) == 0) return(NULL)
  sub("^--file=", "", file_arg[[1]])
}

find_project_root <- function(start_path) {
  current <- normalizePath(start_path, winslash = "/", mustWork = FALSE)
  for (i in 1:10) {
    if (dir.exists(file.path(current, "weg", "model"))) return(current)
    parent <- dirname(current)
    if (identical(parent, current)) break
    current <- parent
  }
  normalizePath(start_path, winslash = "/", mustWork = FALSE)
}

script_path <- get_script_path()
ROOT <- if (is.null(script_path)) find_project_root(getwd()) else find_project_root(dirname(script_path))
TEST_DIR <- file.path(ROOT, "weg", "tests")
COMPARISON_SCRIPT <- file.path(TEST_DIR, "comparacao_regras_modelos", "comparar_regras_vs_modelos.R")

Sys.setenv(WEG_SKIP_MAIN = "1")
source(COMPARISON_SCRIPT, encoding = "UTF-8")
Sys.unsetenv("WEG_SKIP_MAIN")

parse_xgb_args <- function() {
  cli <- commandArgs(trailingOnly = TRUE)
  out <- list(
    dataset = DEFAULT_DATASET,
    ibov_csv = find_default_ibov_csv(),
    output_dir = file.path(TEST_DIR, "xgboost_comparacao"),
    target_mode = "excess",
    min_train = 28L,
    horizon_quarters = 1L,
    neutral_quantile = 0.60,
    seed = 123L
  )

  i <- 1
  while (i <= length(cli)) {
    key <- cli[[i]]
    value <- if (i + 1 <= length(cli)) cli[[i + 1]] else NA_character_
    if (key == "--dataset") out$dataset <- value
    if (key == "--ibov-csv") out$ibov_csv <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--target-mode") out$target_mode <- value
    if (key == "--min-train") out$min_train <- as.integer(value)
    if (key == "--horizon-quarters") out$horizon_quarters <- as.integer(value)
    if (key == "--neutral-quantile") out$neutral_quantile <- as.numeric(value)
    if (key == "--seed") out$seed <- as.integer(value)
    i <- i + 2
  }

  if (!out$target_mode %in% c("excess", "raw")) stop("--target-mode deve ser 'excess' ou 'raw'")
  out
}

XGB_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "roe_trimestral_simples",
  "receita_liquida_yoy_delta_1t",
  "macro_expec_ipca_12meses_delta_yoy",
  "macro_ipca_12meses_delta_1t",
  "macro_cambio_comercial_media_delta_1t"
)

prepare_xgb_df <- function(data, target, raw_target, ibov_target) {
  required <- unique(c(target, raw_target, ibov_target, XGB_FEATURES))
  missing <- setdiff(required, names(data))
  if (length(missing) > 0) stop("Colunas ausentes: ", paste(missing, collapse = ", "))
  for (col in required) data[[col]] <- to_numeric_general(data[[col]])
  out <- data[complete.cases(data[, required, drop = FALSE]), ]
  rownames(out) <- NULL
  out
}

xgb_grid <- function() {
  expand.grid(
    max_depth = c(1, 2),
    eta = c(0.03, 0.05),
    nrounds = c(20, 50),
    min_child_weight = c(1, 3),
    subsample = c(0.90),
    colsample_bytree = c(0.90),
    stringsAsFactors = FALSE
  )
}

make_x_matrix <- function(train_df, other_df, features) {
  prep <- preprocess_fit(train_df, other_df, features)
  list(
    x_train = prep$x_train,
    x_other = prep$x_other,
    medians = prep$medians,
    means = prep$means,
    sds = prep$sds
  )
}

fit_xgb_once <- function(x, y, params_row) {
  dtrain <- xgboost::xgb.DMatrix(data = x, label = y)
  params <- list(
    objective = "reg:squarederror",
    eval_metric = "rmse",
    max_depth = params_row$max_depth,
    eta = params_row$eta,
    min_child_weight = params_row$min_child_weight,
    subsample = params_row$subsample,
    colsample_bytree = params_row$colsample_bytree
  )
  xgboost::xgb.train(
    params = params,
    data = dtrain,
    nrounds = params_row$nrounds,
    verbose = 0
  )
}

choose_xgb_params <- function(train_df, target, features, grid) {
  split <- split_train_validation(train_df)
  prep <- make_x_matrix(split$fit, split$validation, features)
  y_fit <- to_numeric_general(split$fit[[target]])
  y_val <- to_numeric_general(split$validation[[target]])

  scores <- data.frame()
  for (i in seq_len(nrow(grid))) {
    model <- fit_xgb_once(prep$x_train, y_fit, grid[i, ])
    pred <- as.numeric(predict(model, newdata = prep$x_other))
    scores <- rbind(scores, data.frame(
      idx = i,
      rmse = rmse(y_val, pred),
      dir_acc = mean(sign(y_val) == sign(pred)),
      stringsAsFactors = FALSE
    ))
  }

  has_variation <- length(unique(sign(y_val[!is.na(y_val)]))) > 1
  if (has_variation) {
    best <- scores[order(-scores$dir_acc, scores$rmse), ][1, ]
  } else {
    best <- scores[order(scores$rmse), ][1, ]
  }

  grid[best$idx, ]
}

fit_xgb_final <- function(train_df, target, features, params_row) {
  prep <- make_x_matrix(train_df, train_df, features)
  y <- to_numeric_general(train_df[[target]])
  model <- fit_xgb_once(prep$x_train, y, params_row)
  list(model = model, features = features, medians = prep$medians, means = prep$means, sds = prep$sds, params = params_row)
}

predict_xgb_final <- function(fit, df) {
  x <- standardize_with_params(df, fit$features, fit$medians, fit$means, fit$sds)
  as.numeric(predict(fit$model, newdata = x))
}

walk_forward_xgb <- function(model_df, target, features, min_train) {
  grid <- xgb_grid()
  pred_index <- seq(min_train + 1, nrow(model_df))
  preds <- rep(NA_real_, length(pred_index))
  chosen <- data.frame()

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    params <- choose_xgb_params(train_slice, target, features, grid)
    fit <- fit_xgb_final(train_slice, target, features, params)
    preds[[j]] <- predict_xgb_final(fit, test_slice)
    chosen <- rbind(chosen, params)
  }

  list(scores = preds, params = chosen)
}

xgb_oof_scores <- function(train_df, target, features, min_inner) {
  grid <- xgb_grid()
  n <- nrow(train_df)
  if (n <= min_inner + 2) return(list(index = integer(0), scores = numeric(0)))

  pred_index <- seq(min_inner + 1, n)
  preds <- rep(NA_real_, length(pred_index))

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- train_df[seq_len(idx - 1), ]
    test_slice <- train_df[idx, , drop = FALSE]
    params <- choose_xgb_params(train_slice, target, features, grid)
    fit <- fit_xgb_final(train_slice, target, features, params)
    preds[[j]] <- predict_xgb_final(fit, test_slice)
  }

  list(index = pred_index, scores = preds)
}

fit_importance_model <- function(model_df, target, features) {
  grid <- xgb_grid()
  params <- choose_xgb_params(model_df, target, features, grid)
  fit <- fit_xgb_final(model_df, target, features, params)
  imp <- xgboost::xgb.importance(feature_names = features, model = fit$model)
  list(params = params, importance = imp)
}

make_xgb_report <- function(path, args, metrics, params_summary, importance, baseline_path) {
  best <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ][1, ]
  lines <- c(
    "# XGBoost para comparacao - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Rodar um modelo XGBoost conservador como benchmark contra os modelos lineares regularizados.",
    "",
    "## Variaveis usadas",
    "",
    paste0("- `", XGB_FEATURES, "`"),
    "",
    "## Melhor resultado XGBoost",
    "",
    paste0("- Regra: `", best$regra_decisao, "`"),
    paste0("- Retorno medio: ", sprintf("%.1f%%", 100 * best$retorno_medio_estrategia)),
    paste0("- Acuracia direcional: ", sprintf("%.1f%%", 100 * best$acuracia_direcional)),
    paste0("- Excesso vs Ibovespa: ", sprintf("%.1f%%", 100 * best$excesso_medio_estrategia_vs_ibov)),
    paste0("- Exposicao WEGE3: ", sprintf("%.1f%%", 100 * best$pct_exposicao_wege3)),
    "",
    "## Metricas por regra de decisao",
    "",
    "| Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 | RMSE |",
    "|---|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(metrics))) {
    row <- metrics[i, ]
    lines <- c(lines, sprintf(
      "| `%s` | %.1f%% | %.1f%% | %.1f%% | %.1f%% | %.4f |",
      row$regra_decisao,
      100 * row$retorno_medio_estrategia,
      100 * row$acuracia_direcional,
      100 * row$excesso_medio_estrategia_vs_ibov,
      100 * row$pct_exposicao_wege3,
      row$rmse
    ))
  }

  lines <- c(
    lines,
    "",
    "## Parametros medianos escolhidos no walk-forward",
    "",
    paste0("- `max_depth`: ", params_summary$max_depth),
    paste0("- `eta`: ", params_summary$eta),
    paste0("- `nrounds`: ", params_summary$nrounds),
    paste0("- `min_child_weight`: ", params_summary$min_child_weight),
    "",
    "## Importancia de variaveis",
    "",
    "| Variavel | Gain | Cover | Frequency |",
    "|---|---:|---:|---:|"
  )

  if (!is.null(importance) && nrow(importance) > 0) {
    for (i in seq_len(nrow(importance))) {
      row <- importance[i, ]
      lines <- c(lines, sprintf(
        "| `%s` | %.4f | %.4f | %.4f |",
        row$Feature, row$Gain, row$Cover, row$Frequency
      ))
    }
  }

  lines <- c(
    lines,
    "",
    "## Leitura",
    "",
    "- O XGBoost e apenas comparativo neste MVP, pois a amostra e pequena.",
    "- Se ele nao superar claramente ridge/lasso/elastic net, a escolha linear continua mais defensavel.",
    "- Se superar muito, exigir bootstrap e teste sem macro antes de considerar uso principal.",
    paste0("- Comparador linear esperado em: `", normalizePath(baseline_path, winslash = "/", mustWork = FALSE), "`")
  )

  writeLines(lines, path, useBytes = TRUE)
}

main <- function() {
  args <- parse_xgb_args()
  set.seed(args$seed)
  dataset_path <- normalizePath(args$dataset, winslash = "/", mustWork = TRUE)
  ibov_path <- normalizePath(args$ibov_csv, winslash = "/", mustWork = TRUE)
  output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  base <- read_csv_auto(dataset_path)
  base$data_preco_ref <- parse_mixed_date(base$data_preco_ref)
  base <- base[order(base$data_preco_ref), ]

  data <- add_ibov_benchmark(base, load_ibov_monthly(ibov_path))
  data <- add_receita_yoy(data)
  data <- add_derived_features(data)
  data <- add_targets(data, args$horizon_quarters)

  raw_target <- attr(data, "target_raw_col")
  ibov_target <- attr(data, "target_ibov_col")
  excess_target <- attr(data, "target_excess_col")
  target <- ifelse(args$target_mode == "excess", excess_target, raw_target)

  model_df <- prepare_xgb_df(data, target, raw_target, ibov_target)
  if (args$min_train < 16 || args$min_train >= nrow(model_df) - 4) {
    stop("--min-train deve deixar pelo menos 4 observacoes fora da amostra.")
  }

  train_df <- model_df[seq_len(args$min_train), ]
  test_df <- model_df[(args$min_train + 1):nrow(model_df), ]
  min_inner <- max(16, floor(args$min_train * 0.55))

  cat("Rodando OOF XGBoost no treino...\n")
  oof <- xgb_oof_scores(train_df, target, XGB_FEATURES, min_inner)
  threshold_train_df <- train_df[oof$index, ]

  cat("Rodando walk-forward XGBoost...\n")
  wf <- walk_forward_xgb(model_df, target, XGB_FEATURES, args$min_train)

  metrics <- evaluate_continuous_method(
    "xgboost", "modelo_nao_linear_comparativo", oof$scores, wf$scores,
    threshold_train_df, test_df, target, raw_target, ibov_target,
    args$neutral_quantile, TRUE
  )
  metrics <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ]
  rownames(metrics) <- NULL

  params_summary <- data.frame(
    max_depth = median(wf$params$max_depth, na.rm = TRUE),
    eta = median(wf$params$eta, na.rm = TRUE),
    nrounds = median(wf$params$nrounds, na.rm = TRUE),
    min_child_weight = median(wf$params$min_child_weight, na.rm = TRUE),
    subsample = median(wf$params$subsample, na.rm = TRUE),
    colsample_bytree = median(wf$params$colsample_bytree, na.rm = TRUE),
    stringsAsFactors = FALSE
  )

  importance_result <- fit_importance_model(model_df, target, XGB_FEATURES)
  importance <- importance_result$importance

  predictions <- test_df[, c("periodo", "data_preco_ref", target, raw_target, ibov_target)]
  predictions$score_xgboost <- wf$scores

  write.csv(metrics, file.path(output_dir, "metricas_xgboost.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(predictions, file.path(output_dir, "previsoes_xgboost.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(wf$params, file.path(output_dir, "parametros_xgboost_walk_forward.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(params_summary, file.path(output_dir, "parametros_xgboost_resumo.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(importance, file.path(output_dir, "importancia_xgboost.csv"), row.names = FALSE, fileEncoding = "UTF-8")

  make_xgb_report(
    file.path(output_dir, "relatorio_xgboost.md"),
    args, metrics, params_summary, importance,
    file.path(TEST_DIR, "comparacao_regras_modelos", "metricas_comparacao_regras_modelos.csv")
  )

  print(metrics[, c("metodo", "regra_decisao", "retorno_medio_estrategia", "acuracia_direcional", "pct_exposicao_wege3", "rmse")])
  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
