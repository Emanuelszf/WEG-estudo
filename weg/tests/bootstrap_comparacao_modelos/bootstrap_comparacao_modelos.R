#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Bootstrap das estrategias comparadas
#
# Objetivo:
#   Estimar incerteza das metricas fora da amostra por reamostragem
#   das previsoes/decisoes geradas pelo comparador.
#
# Como rodar:
#   Rscript weg/tests/bootstrap_comparacao_modelos/bootstrap_comparacao_modelos.R
#
# Observacao:
#   O bootstrap reamostra as linhas fora da amostra. Ele nao reestima os
#   modelos em cada amostra, pois o objetivo aqui e medir fragilidade das
#   metricas observadas, nao fazer uma validacao aninhada completa.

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
DEFAULT_INPUT_DIR <- file.path(TEST_DIR, "comparacao_regras_modelos")
DEFAULT_OUTPUT_DIR <- file.path(TEST_DIR, "bootstrap_comparacao_modelos")

parse_args <- function() {
  cli <- commandArgs(trailingOnly = TRUE)
  out <- list(
    input_dir = DEFAULT_INPUT_DIR,
    output_dir = DEFAULT_OUTPUT_DIR,
    n_boot = 5000L,
    seed = 123L,
    target_col = "retorno_excesso_futuro_63p_vs_ibov",
    raw_col = "retorno_futuro_63p_preco_bruto",
    ibov_col = "ibov_retorno_futuro_63p_aprox"
  )

  i <- 1
  while (i <= length(cli)) {
    key <- cli[[i]]
    value <- if (i + 1 <= length(cli)) cli[[i + 1]] else NA_character_
    if (key == "--input-dir") out$input_dir <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--n-boot") out$n_boot <- as.integer(value)
    if (key == "--seed") out$seed <- as.integer(value)
    if (key == "--target-col") out$target_col <- value
    if (key == "--raw-col") out$raw_col <- value
    if (key == "--ibov-col") out$ibov_col <- value
    i <- i + 2
  }

  if (is.na(out$n_boot) || out$n_boot < 100) stop("--n-boot deve ser pelo menos 100")
  out
}

to_numeric_general <- function(x) {
  if (is.numeric(x)) return(x)
  text <- trimws(as.character(x))
  text[text %in% c("", "NA", "NaN", "NULL")] <- NA_character_
  text <- gsub("\"", "", text, fixed = TRUE)
  text <- gsub("%", "", text, fixed = TRUE)
  has_comma <- grepl(",", text, fixed = TRUE)
  text[has_comma] <- gsub("\\.", "", text[has_comma])
  text[has_comma] <- gsub(",", ".", text[has_comma], fixed = TRUE)
  suppressWarnings(as.numeric(text))
}

read_csv_utf8 <- function(path) {
  read.csv(path, stringsAsFactors = FALSE, check.names = FALSE, fileEncoding = "UTF-8-BOM")
}

quant <- function(x, p) {
  as.numeric(quantile(x, probs = p, na.rm = TRUE, names = FALSE))
}

score_column_for_method <- function(method) {
  paste0("score_", method)
}

reconstruct_decision <- function(metric_row, score_table) {
  method <- metric_row$metodo
  if (method == "always_wege3") return(rep(TRUE, nrow(score_table)))
  if (method == "always_ibov") return(rep(FALSE, nrow(score_table)))

  score_col <- score_column_for_method(method)
  if (!score_col %in% names(score_table)) {
    return(NULL)
  }

  threshold <- to_numeric_general(metric_row$threshold)
  if (length(threshold) == 0 || is.na(threshold)) threshold <- 0
  to_numeric_general(score_table[[score_col]]) > threshold
}

bootstrap_one <- function(metric_row, score_table, args) {
  choose_weg <- reconstruct_decision(metric_row, score_table)
  if (is.null(choose_weg)) return(NULL)

  y <- to_numeric_general(score_table[[args$target_col]])
  raw_ret <- to_numeric_general(score_table[[args$raw_col]])
  ibov_ret <- to_numeric_general(score_table[[args$ibov_col]])
  valid <- !is.na(y) & !is.na(raw_ret) & !is.na(ibov_ret) & !is.na(choose_weg)

  y <- y[valid]
  raw_ret <- raw_ret[valid]
  ibov_ret <- ibov_ret[valid]
  choose_weg <- choose_weg[valid]
  strategy_ret <- ifelse(choose_weg, raw_ret, ibov_ret)
  strategy_excess <- strategy_ret - ibov_ret

  n <- length(y)
  if (n == 0) return(NULL)

  boot_acc <- numeric(args$n_boot)
  boot_ret <- numeric(args$n_boot)
  boot_excess <- numeric(args$n_boot)
  boot_exposure <- numeric(args$n_boot)

  for (b in seq_len(args$n_boot)) {
    idx <- sample.int(n, size = n, replace = TRUE)
    boot_acc[[b]] <- mean((y[idx] > 0) == choose_weg[idx])
    boot_ret[[b]] <- mean(strategy_ret[idx], na.rm = TRUE)
    boot_excess[[b]] <- mean(strategy_excess[idx], na.rm = TRUE)
    boot_exposure[[b]] <- mean(choose_weg[idx])
  }

  data.frame(
    metodo = metric_row$metodo,
    tipo = metric_row$tipo,
    regra_decisao = metric_row$regra_decisao,
    n = n,
    acc_observada = mean((y > 0) == choose_weg),
    acc_boot_media = mean(boot_acc),
    acc_p025 = quant(boot_acc, 0.025),
    acc_p500 = quant(boot_acc, 0.500),
    acc_p975 = quant(boot_acc, 0.975),
    prob_acc_maior_50 = mean(boot_acc > 0.50),
    retorno_observado = mean(strategy_ret, na.rm = TRUE),
    retorno_boot_media = mean(boot_ret),
    retorno_p025 = quant(boot_ret, 0.025),
    retorno_p500 = quant(boot_ret, 0.500),
    retorno_p975 = quant(boot_ret, 0.975),
    excesso_observado = mean(strategy_excess, na.rm = TRUE),
    excesso_boot_media = mean(boot_excess),
    excesso_p025 = quant(boot_excess, 0.025),
    excesso_p500 = quant(boot_excess, 0.500),
    excesso_p975 = quant(boot_excess, 0.975),
    prob_excesso_positivo = mean(boot_excess > 0),
    exposicao_observada = mean(choose_weg),
    exposicao_boot_media = mean(boot_exposure),
    stringsAsFactors = FALSE
  )
}

make_report <- function(path, args, summary_rows) {
  ranked <- summary_rows[order(-summary_rows$excesso_observado, -summary_rows$acc_observada), ]
  top <- head(ranked, 15)
  best <- top[1, ]

  lines <- c(
    "# Bootstrap da comparacao de modelos - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Medir a incerteza das metricas fora da amostra por reamostragem das previsoes do comparador.",
    "",
    "## Configuracao",
    "",
    paste0("- Input: `", normalizePath(args$input_dir, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Iteracoes bootstrap: ", args$n_boot),
    paste0("- Seed: ", args$seed),
    "",
    "## Melhor metodo por excesso observado",
    "",
    paste0("- Metodo: `", best$metodo, "`"),
    paste0("- Regra: `", best$regra_decisao, "`"),
    paste0("- Excesso observado: ", sprintf("%.1f%%", 100 * best$excesso_observado)),
    paste0("- IC 95% do excesso: [", sprintf("%.1f%%", 100 * best$excesso_p025), ", ", sprintf("%.1f%%", 100 * best$excesso_p975), "]"),
    paste0("- Probabilidade bootstrap de excesso positivo: ", sprintf("%.1f%%", 100 * best$prob_excesso_positivo)),
    paste0("- Acuracia observada: ", sprintf("%.1f%%", 100 * best$acc_observada)),
    "",
    "## Top 15",
    "",
    "| Rank | Metodo | Regra | Excesso obs. | IC 95% excesso | Prob. excesso > 0 | Acc. obs. | IC 95% acc. |",
    "|---:|---|---|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(top))) {
    row <- top[i, ]
    lines <- c(lines, sprintf(
      "| %d | `%s` | `%s` | %.1f%% | [%.1f%%, %.1f%%] | %.1f%% | %.1f%% | [%.1f%%, %.1f%%] |",
      i, row$metodo, row$regra_decisao,
      100 * row$excesso_observado,
      100 * row$excesso_p025,
      100 * row$excesso_p975,
      100 * row$prob_excesso_positivo,
      100 * row$acc_observada,
      100 * row$acc_p025,
      100 * row$acc_p975
    ))
  }

  lines <- c(
    lines,
    "",
    "## Leitura",
    "",
    "- Se o intervalo de 95% do excesso cruza zero, o resultado ainda e fragil.",
    "- `prob_excesso_positivo` ajuda a comparar robustez economica entre estrategias.",
    "- Este bootstrap nao reestima os modelos; ele mede incerteza das decisoes fora da amostra."
  )

  writeLines(lines, path, useBytes = TRUE)
}

main <- function() {
  args <- parse_args()
  input_dir <- normalizePath(args$input_dir, winslash = "/", mustWork = TRUE)
  output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  set.seed(args$seed)

  metrics_path <- file.path(input_dir, "metricas_comparacao_regras_modelos.csv")
  scores_path <- file.path(input_dir, "previsoes_scores_comparacao.csv")
  if (!file.exists(metrics_path)) stop("Nao encontrei: ", metrics_path)
  if (!file.exists(scores_path)) stop("Nao encontrei: ", scores_path)

  metrics <- read_csv_utf8(metrics_path)
  score_table <- read_csv_utf8(scores_path)

  needed <- c(args$target_col, args$raw_col, args$ibov_col)
  missing <- setdiff(needed, names(score_table))
  if (length(missing) > 0) stop("Colunas ausentes em previsoes_scores: ", paste(missing, collapse = ", "))

  rows <- data.frame()
  for (i in seq_len(nrow(metrics))) {
    result <- bootstrap_one(metrics[i, ], score_table, args)
    if (!is.null(result)) rows <- rbind(rows, result)
  }

  rows <- rows[order(-rows$excesso_observado, -rows$acc_observada), ]
  rownames(rows) <- NULL

  write.csv(rows, file.path(output_dir, "bootstrap_metricas_comparacao.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(head(rows, 20), file.path(output_dir, "ranking_bootstrap_excesso.csv"), row.names = FALSE, fileEncoding = "UTF-8")
  make_report(file.path(output_dir, "relatorio_bootstrap_comparacao.md"), args, rows)

  print(head(rows[, c("metodo", "regra_decisao", "excesso_observado", "excesso_p025", "excesso_p975", "prob_excesso_positivo", "acc_observada")], 20))
  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
