#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Teste de robustez sem variaveis macro
#
# Objetivo:
#   Repetir a comparacao central usando apenas variaveis nao macro.
#   Isto testa se o desempenho dos modelos depende excessivamente do bloco macro.
#
# Como rodar:
#   Rscript weg/tests/teste_sem_macro/teste_sem_macro.R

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

parse_sem_macro_args <- function() {
  cli <- commandArgs(trailingOnly = TRUE)
  out <- list(
    dataset = DEFAULT_DATASET,
    ibov_csv = find_default_ibov_csv(),
    output_dir = file.path(TEST_DIR, "teste_sem_macro"),
    target_mode = "excess",
    min_train = 28L,
    horizon_quarters = 1L,
    neutral_quantile = 0.60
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
    i <- i + 2
  }

  if (!out$target_mode %in% c("excess", "raw")) stop("--target-mode deve ser 'excess' ou 'raw'")
  out
}

NO_MACRO_MODEL_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "roe_trimestral_simples",
  "receita_liquida_yoy_delta_1t"
)

NO_MACRO_RULE_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "retorno_252p_rel_ibov",
  "roe_trimestral_simples",
  "receita_liquida_yoy_delta_1t"
)

compute_no_macro_occam_score <- function(df, center_df) {
  parts <- cbind(
    z_feature(df, center_df, "retorno_252p_rel_ibov"),
    z_feature(df, center_df, "roe_trimestral_simples"),
    z_feature(df, center_df, "receita_liquida_yoy_delta_1t")
  )
  rowMeans(parts, na.rm = TRUE)
}

walk_forward_no_macro_occam <- function(model_df, min_train) {
  pred_index <- seq(min_train + 1, nrow(model_df))
  scores <- rep(NA_real_, length(pred_index))
  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    scores[[j]] <- compute_no_macro_occam_score(test_slice, train_slice)
  }
  scores
}

prepare_no_macro_df <- function(data, target, raw_target, ibov_target) {
  required <- unique(c(target, raw_target, ibov_target, NO_MACRO_MODEL_FEATURES, NO_MACRO_RULE_FEATURES))
  missing <- setdiff(required, names(data))
  if (length(missing) > 0) stop("Colunas ausentes: ", paste(missing, collapse = ", "))
  for (col in required) data[[col]] <- to_numeric_general(data[[col]])
  out <- data[complete.cases(data[, required, drop = FALSE]), ]
  rownames(out) <- NULL
  out
}

make_sem_macro_report <- function(path, args, metrics, full_metrics_path) {
  best <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ][1, ]
  lines <- c(
    "# Teste sem variaveis macro - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Testar a robustez dos modelos removendo variaveis macro. O conjunto regularizado passa a usar apenas momentum, ROE e aceleracao de receita.",
    "",
    "## Variaveis usadas nos modelos regularizados",
    "",
    paste0("- `", NO_MACRO_MODEL_FEATURES, "`"),
    "",
    "## Melhor resultado",
    "",
    paste0("- Metodo: `", best$metodo, "`"),
    paste0("- Regra: `", best$regra_decisao, "`"),
    paste0("- Retorno medio: ", sprintf("%.1f%%", 100 * best$retorno_medio_estrategia)),
    paste0("- Acuracia direcional: ", sprintf("%.1f%%", 100 * best$acuracia_direcional)),
    paste0("- Exposicao WEGE3: ", sprintf("%.1f%%", 100 * best$pct_exposicao_wege3)),
    "",
    "## Top 15",
    "",
    "| Rank | Metodo | Tipo | Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 |",
    "|---:|---|---|---|---:|---:|---:|---:|"
  )

  top <- head(metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ], 15)
  for (i in seq_len(nrow(top))) {
    row <- top[i, ]
    lines <- c(lines, sprintf(
      "| %d | `%s` | %s | `%s` | %.1f%% | %.1f%% | %.1f%% | %.1f%% |",
      i, row$metodo, row$tipo, row$regra_decisao,
      100 * row$retorno_medio_estrategia,
      100 * row$acuracia_direcional,
      100 * row$excesso_medio_estrategia_vs_ibov,
      100 * row$pct_exposicao_wege3
    ))
  }

  lines <- c(
    lines,
    "",
    "## Leitura",
    "",
    "- Se o desempenho cair muito contra o comparador completo, o MVP depende materialmente das variaveis macro.",
    "- Se o desempenho permanecer competitivo, a tese fica mais robusta e mais parcimoniosa.",
    paste0("- Comparador completo esperado em: `", normalizePath(full_metrics_path, winslash = "/", mustWork = FALSE), "`")
  )

  writeLines(lines, path, useBytes = TRUE)
}

main <- function() {
  args <- parse_sem_macro_args()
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

  model_df <- prepare_no_macro_df(data, target, raw_target, ibov_target)
  if (args$min_train < 16 || args$min_train >= nrow(model_df) - 4) {
    stop("--min-train deve deixar pelo menos 4 observacoes fora da amostra.")
  }

  train_df <- model_df[seq_len(args$min_train), ]
  test_df <- model_df[(args$min_train + 1):nrow(model_df), ]
  score_table <- test_df[, c("periodo", "data_preco_ref", target, raw_target, ibov_target)]
  metrics <- data.frame()

  metrics <- rbind(metrics, evaluate_fixed_rule("always_wege3", TRUE, test_df, target, raw_target, ibov_target))
  metrics <- rbind(metrics, evaluate_fixed_rule("always_ibov", FALSE, test_df, target, raw_target, ibov_target))

  for (rule_name in c("regra_momentum_absoluto", "regra_momentum_relativo", "regra_receita_aceleracao")) {
    train_scores <- compute_rule_scores(train_df, train_df, rule_name)
    test_scores <- walk_forward_rule_scores(model_df, rule_name, args$min_train)
    score_table[[paste0("score_", rule_name)]] <- test_scores
    metrics <- rbind(metrics, evaluate_continuous_method(
      rule_name, "regra_simples_sem_macro", train_scores, test_scores,
      train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, FALSE
    ))
  }

  train_score_occam <- compute_no_macro_occam_score(train_df, train_df)
  test_score_occam <- walk_forward_no_macro_occam(model_df, args$min_train)
  score_table$score_occam_sem_macro <- test_score_occam
  metrics <- rbind(metrics, evaluate_continuous_method(
    "score_occam_sem_macro", "regra_simples_sem_macro", train_score_occam, test_score_occam,
    train_df, test_df, target, raw_target, ibov_target,
    args$neutral_quantile, FALSE
  ))

  grids <- model_grids()
  model_params <- data.frame()
  min_inner <- max(16, floor(args$min_train * 0.55))

  for (model_name in names(grids)) {
    cat(sprintf("Rodando %s sem macro...\n", model_name))
    oof <- model_oof_scores(model_name, grids[[model_name]], train_df, target, NO_MACRO_MODEL_FEATURES, min_inner)
    wf <- walk_forward_model_scores(model_name, grids[[model_name]], model_df, target, NO_MACRO_MODEL_FEATURES, args$min_train)
    score_table[[paste0("score_", model_name, "_sem_macro")]] <- wf$scores
    threshold_train_df <- train_df[oof$index, ]
    metrics <- rbind(metrics, evaluate_continuous_method(
      paste0(model_name, "_sem_macro"), "modelo_regularizado_sem_macro",
      oof$scores, wf$scores, threshold_train_df, test_df,
      target, raw_target, ibov_target, args$neutral_quantile, TRUE
    ))
    model_params <- rbind(model_params, data.frame(
      modelo = paste0(model_name, "_sem_macro"),
      lambda_mediana = wf$lambda_mediana,
      l1_ratio_mediana = wf$l1_ratio_mediana,
      stringsAsFactors = FALSE
    ))
  }

  metrics <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ]
  rownames(metrics) <- NULL
  ranking_accuracy <- metrics[order(-metrics$acuracia_direcional, -metrics$retorno_medio_estrategia), ]

  write.csv(metrics, file.path(output_dir, "metricas_sem_macro.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(head(metrics, 20), file.path(output_dir, "ranking_sem_macro_por_retorno.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(head(ranking_accuracy, 20), file.path(output_dir, "ranking_sem_macro_por_acuracia.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(score_table, file.path(output_dir, "previsoes_scores_sem_macro.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(model_params, file.path(output_dir, "parametros_sem_macro.csv"), row.names = FALSE, fileEncoding = "UTF-8")

  make_sem_macro_report(
    file.path(output_dir, "relatorio_sem_macro.md"),
    args, metrics,
    file.path(TEST_DIR, "comparacao_regras_modelos", "metricas_comparacao_regras_modelos.csv")
  )

  print(head(metrics[, c("metodo", "tipo", "regra_decisao", "retorno_medio_estrategia", "acuracia_direcional", "pct_exposicao_wege3")], 20))
  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
