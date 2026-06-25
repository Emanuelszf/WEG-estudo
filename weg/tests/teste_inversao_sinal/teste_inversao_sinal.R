#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Teste de inversao de sinal
#
# Objetivo:
#   Diagnosticar se os modelos estao aprendendo uma relacao com sinal trocado.
#   O script compara:
#     1. previsao original;
#     2. previsao invertida (-previsao);
#     3. decisao original com threshold do modelo;
#     4. decisao invertida com threshold do modelo.
#
# Como rodar:
#   Rscript weg/tests/teste_inversao_sinal/teste_inversao_sinal.R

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

DEFAULT_PREDICTIONS <- file.path(ROOT, "weg", "model", "outputs", "previsoes_teste.csv")
DEFAULT_METRICS <- file.path(ROOT, "weg", "model", "outputs", "metricas_modelos.csv")
DEFAULT_OUTPUT_DIR <- file.path(ROOT, "weg", "tests", "teste_inversao_sinal")

parse_args <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  out <- list(
    predictions = DEFAULT_PREDICTIONS,
    metrics = DEFAULT_METRICS,
    output_dir = DEFAULT_OUTPUT_DIR,
    target_col = "retorno_excesso_futuro_63p_vs_ibov",
    raw_col = "retorno_futuro_63p_preco_bruto",
    ibov_col = "ibov_retorno_futuro_63p_aprox"
  )

  i <- 1
  while (i <= length(args)) {
    key <- args[[i]]
    value <- if (i + 1 <= length(args)) args[[i + 1]] else NA_character_
    if (key == "--predictions") out$predictions <- value
    if (key == "--metrics") out$metrics <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--target-col") out$target_col <- value
    if (key == "--raw-col") out$raw_col <- value
    if (key == "--ibov-col") out$ibov_col <- value
    i <- i + 2
  }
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

mean_safe <- function(x) {
  if (length(x) == 0) return(NA_real_)
  mean(x, na.rm = TRUE)
}

detect_models <- function(predictions) {
  pred_cols <- names(predictions)[grepl("^pred_", names(predictions))]
  sub("^pred_", "", pred_cols)
}

get_threshold <- function(metrics, model_name) {
  row <- metrics[metrics$modelo == model_name, ]
  if (nrow(row) == 0 || !"limiar_sinal" %in% names(metrics)) return(0)
  threshold <- to_numeric_general(row$limiar_sinal[[1]])
  ifelse(is.na(threshold), 0, threshold)
}

evaluate_model <- function(predictions, metrics, model_name, target_col, raw_col, ibov_col) {
  pred_col <- paste0("pred_", model_name)
  threshold <- get_threshold(metrics, model_name)

  pred <- to_numeric_general(predictions[[pred_col]])
  target <- to_numeric_general(predictions[[target_col]])
  raw_ret <- to_numeric_general(predictions[[raw_col]])
  ibov_ret <- to_numeric_general(predictions[[ibov_col]])

  valid <- !is.na(pred) & !is.na(target) & !is.na(raw_ret) & !is.na(ibov_ret)
  pred <- pred[valid]
  target <- target[valid]
  raw_ret <- raw_ret[valid]
  ibov_ret <- ibov_ret[valid]

  choose_original <- pred > threshold
  choose_inverted <- pred < threshold

  retorno_original <- ifelse(choose_original, raw_ret, ibov_ret)
  retorno_invertido <- ifelse(choose_inverted, raw_ret, ibov_ret)

  data.frame(
    modelo = model_name,
    n = length(pred),
    limiar_sinal = threshold,
    acc_sinal_original = mean(sign(target) == sign(pred)),
    acc_sinal_invertido = mean(sign(target) == sign(-pred)),
    delta_acc_sinal_invertido_menos_original =
      mean(sign(target) == sign(-pred)) - mean(sign(target) == sign(pred)),
    acc_decisao_original = mean((target > 0) == choose_original),
    acc_decisao_invertida = mean((target > 0) == choose_inverted),
    delta_acc_decisao_invertida_menos_original =
      mean((target > 0) == choose_inverted) - mean((target > 0) == choose_original),
    retorno_medio_original = mean_safe(retorno_original),
    retorno_medio_invertido = mean_safe(retorno_invertido),
    delta_retorno_invertido_menos_original =
      mean_safe(retorno_invertido) - mean_safe(retorno_original),
    pct_wege3_original = mean(choose_original),
    pct_wege3_invertido = mean(choose_inverted),
    stringsAsFactors = FALSE
  )
}

make_report <- function(path, args, results) {
  best_signal <- results[order(-results$delta_acc_sinal_invertido_menos_original), ][1, ]
  best_return <- results[order(-results$delta_retorno_invertido_menos_original), ][1, ]

  lines <- c(
    "# Teste de inversao de sinal - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Verificar se as previsoes dos modelos iniciais apresentam relacao invertida com o target.",
    "A leitura principal e comparar a previsao original com `-previsao` e comparar tambem a regra de decisao original com a regra oposta.",
    "",
    "## Configuracao",
    "",
    paste0("- Previsoes: `", normalizePath(args$predictions, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Metricas: `", normalizePath(args$metrics, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Target: `", args$target_col, "`"),
    paste0("- Retorno WEGE3: `", args$raw_col, "`"),
    paste0("- Retorno Ibovespa: `", args$ibov_col, "`"),
    "",
    "## Resultado",
    "",
    "| Modelo | Acc. sinal original | Acc. sinal invertido | Delta acc. sinal | Acc. decisao original | Acc. decisao invertida | Ret. original | Ret. invertido | Delta ret. |",
    "|---|---:|---:|---:|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(results))) {
    row <- results[i, ]
    lines <- c(lines, sprintf(
      "| %s | %.1f%% | %.1f%% | %.1fp.p. | %.1f%% | %.1f%% | %.1f%% | %.1f%% | %.1fp.p. |",
      row$modelo,
      100 * row$acc_sinal_original,
      100 * row$acc_sinal_invertido,
      100 * row$delta_acc_sinal_invertido_menos_original,
      100 * row$acc_decisao_original,
      100 * row$acc_decisao_invertida,
      100 * row$retorno_medio_original,
      100 * row$retorno_medio_invertido,
      100 * row$delta_retorno_invertido_menos_original
    ))
  }

  lines <- c(
    lines,
    "",
    "## Leitura",
    "",
    paste0("- Maior ganho de acuracia por inversao: `", best_signal$modelo, "` com ",
           sprintf("%.1fp.p.", 100 * best_signal$delta_acc_sinal_invertido_menos_original)),
    paste0("- Maior ganho de retorno medio por inversao: `", best_return$modelo, "` com ",
           sprintf("%.1fp.p.", 100 * best_return$delta_retorno_invertido_menos_original)),
    "- Se a inversao melhora acuracia e retorno de forma consistente, ha indicio de sinal economico trocado ou target desalinhado.",
    "- Se a inversao melhora retorno mas piora acuracia, o problema pode estar na calibragem do threshold ou na distribuicao dos retornos, nao necessariamente no sinal do modelo.",
    "- Este teste e diagnostico; nao deve ser usado sozinho para escolher o modelo final."
  )

  writeLines(lines, path, useBytes = TRUE)
}

main <- function() {
  args <- parse_args()
  predictions_path <- normalizePath(args$predictions, winslash = "/", mustWork = TRUE)
  metrics_path <- normalizePath(args$metrics, winslash = "/", mustWork = TRUE)
  output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  predictions <- read_csv_utf8(predictions_path)
  metrics <- read_csv_utf8(metrics_path)

  required <- c(args$target_col, args$raw_col, args$ibov_col)
  missing <- setdiff(required, names(predictions))
  if (length(missing) > 0) {
    stop(paste("Colunas ausentes em previsoes:", paste(missing, collapse = ", ")))
  }

  models <- detect_models(predictions)
  if (length(models) == 0) stop("Nenhuma coluna pred_* encontrada no arquivo de previsoes.")

  results <- data.frame()
  for (model_name in models) {
    results <- rbind(results, evaluate_model(
      predictions, metrics, model_name,
      args$target_col, args$raw_col, args$ibov_col
    ))
  }

  results <- results[order(-results$delta_acc_sinal_invertido_menos_original), ]
  rownames(results) <- NULL

  write.csv(results, file.path(output_dir, "resultado_inversao_sinal.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  make_report(file.path(output_dir, "relatorio_inversao_sinal.md"), args, results)

  print(results)
  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
