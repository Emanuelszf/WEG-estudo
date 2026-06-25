#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Bootstrap em blocos das estrategias comparadas
#
# Objetivo:
#   Medir a incerteza das metricas fora da amostra preservando dependencia
#   temporal local por blocos contiguos. O teste responde se a decisao tatica
#   gerada pelos scores continua benefica contra Ibovespa e contra buy-and-hold
#   em WEGE3 quando nao tratamos cada trimestre como independente.
#
# Como rodar:
#   Rscript weg/tests/bootstrap_blocos_comparacao_modelos/bootstrap_blocos_comparacao_modelos.R
#
# Observacao:
#   Este bootstrap reamostra as previsoes ja geradas. Ele nao reestima os
#   modelos em cada amostra, pois o objetivo e medir fragilidade das decisoes
#   fora da amostra.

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
DEFAULT_XGB_DIR <- file.path(TEST_DIR, "xgboost_comparacao")
DEFAULT_OUTPUT_DIR <- file.path(TEST_DIR, "bootstrap_blocos_comparacao_modelos")
DEFAULT_IID_BOOTSTRAP <- file.path(TEST_DIR, "bootstrap_comparacao_modelos", "bootstrap_metricas_comparacao.csv")

parse_bool <- function(x) {
  if (is.logical(x)) return(x)
  value <- tolower(trimws(as.character(x)))
  value %in% c("1", "true", "t", "yes", "y", "sim", "s")
}

parse_integer_list <- function(x) {
  parts <- unlist(strsplit(as.character(x), ",", fixed = TRUE))
  values <- suppressWarnings(as.integer(trimws(parts)))
  values <- values[!is.na(values) & values > 0]
  unique(values)
}

parse_args <- function() {
  cli <- commandArgs(trailingOnly = TRUE)
  out <- list(
    input_dir = DEFAULT_INPUT_DIR,
    xgb_dir = DEFAULT_XGB_DIR,
    output_dir = DEFAULT_OUTPUT_DIR,
    iid_bootstrap = DEFAULT_IID_BOOTSTRAP,
    include_xgboost = TRUE,
    n_boot = 5000L,
    seed = 123L,
    block_lengths = c(2L, 4L, 6L),
    main_block = 4L,
    target_col = "retorno_excesso_futuro_63p_vs_ibov",
    raw_col = "retorno_futuro_63p_preco_bruto",
    ibov_col = "ibov_retorno_futuro_63p_aprox"
  )

  i <- 1
  while (i <= length(cli)) {
    key <- cli[[i]]
    value <- if (i + 1 <= length(cli)) cli[[i + 1]] else NA_character_
    if (key == "--input-dir") out$input_dir <- value
    if (key == "--xgb-dir") out$xgb_dir <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--iid-bootstrap") out$iid_bootstrap <- value
    if (key == "--include-xgboost") out$include_xgboost <- parse_bool(value)
    if (key == "--n-boot") out$n_boot <- as.integer(value)
    if (key == "--seed") out$seed <- as.integer(value)
    if (key == "--block-lengths") out$block_lengths <- parse_integer_list(value)
    if (key == "--main-block") out$main_block <- as.integer(value)
    if (key == "--target-col") out$target_col <- value
    if (key == "--raw-col") out$raw_col <- value
    if (key == "--ibov-col") out$ibov_col <- value
    i <- i + 2
  }

  if (is.na(out$n_boot) || out$n_boot < 100) stop("--n-boot deve ser pelo menos 100")
  if (length(out$block_lengths) == 0) stop("--block-lengths precisa ter pelo menos um inteiro positivo")
  if (is.na(out$main_block) || out$main_block <= 0) stop("--main-block precisa ser positivo")
  if (!out$main_block %in% out$block_lengths) out$block_lengths <- unique(c(out$block_lengths, out$main_block))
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

fmt_pct <- function(x) {
  if (is.na(x)) return("NA")
  sprintf("%.1f%%", 100 * x)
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

make_circular_block_index <- function(n, block_len) {
  n_blocks <- ceiling(n / block_len)
  starts <- sample.int(n, size = n_blocks, replace = TRUE)
  idx <- integer(0)
  for (start in starts) {
    idx <- c(idx, ((start - 1L + seq_len(block_len) - 1L) %% n) + 1L)
  }
  idx[seq_len(n)]
}

benefit_label <- function(p025, prob_positive) {
  if (!is.na(p025) && p025 > 0) return("forte")
  if (!is.na(prob_positive) && prob_positive >= 0.80) return("favoravel_fragil")
  "inconclusivo"
}

bootstrap_one <- function(metric_row, score_table, args, block_len) {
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

  n <- length(y)
  if (n == 0 || block_len >= n) return(NULL)

  strategy_ret <- ifelse(choose_weg, raw_ret, ibov_ret)
  strategy_excess <- strategy_ret - ibov_ret
  buyhold_wege3_excess <- raw_ret - ibov_ret
  delta_vs_wege3 <- strategy_ret - raw_ret

  boot_acc <- numeric(args$n_boot)
  boot_ret <- numeric(args$n_boot)
  boot_excess <- numeric(args$n_boot)
  boot_delta_vs_wege3 <- numeric(args$n_boot)
  boot_buyhold_excess <- numeric(args$n_boot)
  boot_exposure <- numeric(args$n_boot)

  for (b in seq_len(args$n_boot)) {
    idx <- make_circular_block_index(n, block_len)
    boot_acc[[b]] <- mean((y[idx] > 0) == choose_weg[idx])
    boot_ret[[b]] <- mean(strategy_ret[idx], na.rm = TRUE)
    boot_excess[[b]] <- mean(strategy_excess[idx], na.rm = TRUE)
    boot_delta_vs_wege3[[b]] <- mean(delta_vs_wege3[idx], na.rm = TRUE)
    boot_buyhold_excess[[b]] <- mean(buyhold_wege3_excess[idx], na.rm = TRUE)
    boot_exposure[[b]] <- mean(choose_weg[idx])
  }

  excess_p025 <- quant(boot_excess, 0.025)
  excess_prob <- mean(boot_excess > 0)
  delta_p025 <- quant(boot_delta_vs_wege3, 0.025)
  delta_prob <- mean(boot_delta_vs_wege3 > 0)

  data.frame(
    metodo = metric_row$metodo,
    tipo = metric_row$tipo,
    regra_decisao = metric_row$regra_decisao,
    block_len = block_len,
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
    excesso_p025 = excess_p025,
    excesso_p500 = quant(boot_excess, 0.500),
    excesso_p975 = quant(boot_excess, 0.975),
    prob_excesso_positivo = excess_prob,
    buyhold_wege3_excesso_observado = mean(buyhold_wege3_excess, na.rm = TRUE),
    buyhold_wege3_excesso_boot_media = mean(boot_buyhold_excess),
    buyhold_wege3_excesso_p025 = quant(boot_buyhold_excess, 0.025),
    buyhold_wege3_excesso_p975 = quant(boot_buyhold_excess, 0.975),
    delta_vs_wege3_observado = mean(delta_vs_wege3, na.rm = TRUE),
    delta_vs_wege3_boot_media = mean(boot_delta_vs_wege3),
    delta_vs_wege3_p025 = delta_p025,
    delta_vs_wege3_p500 = quant(boot_delta_vs_wege3, 0.500),
    delta_vs_wege3_p975 = quant(boot_delta_vs_wege3, 0.975),
    prob_delta_vs_wege3_positivo = delta_prob,
    exposicao_observada = mean(choose_weg),
    exposicao_boot_media = mean(boot_exposure),
    evidencia_vs_ibov = benefit_label(excess_p025, excess_prob),
    evidencia_vs_wege3 = benefit_label(delta_p025, delta_prob),
    stringsAsFactors = FALSE
  )
}

load_inputs <- function(args) {
  input_dir <- normalizePath(args$input_dir, winslash = "/", mustWork = TRUE)
  metrics_path <- file.path(input_dir, "metricas_comparacao_regras_modelos.csv")
  scores_path <- file.path(input_dir, "previsoes_scores_comparacao.csv")
  if (!file.exists(metrics_path)) stop("Nao encontrei: ", metrics_path)
  if (!file.exists(scores_path)) stop("Nao encontrei: ", scores_path)

  metrics <- read_csv_utf8(metrics_path)
  score_table <- read_csv_utf8(scores_path)
  sources <- c("comparacao_regras_modelos")

  if (isTRUE(args$include_xgboost)) {
    xgb_metrics_path <- file.path(args$xgb_dir, "metricas_xgboost.csv")
    xgb_scores_path <- file.path(args$xgb_dir, "previsoes_xgboost.csv")
    if (file.exists(xgb_metrics_path) && file.exists(xgb_scores_path)) {
      xgb_metrics <- read_csv_utf8(xgb_metrics_path)
      xgb_scores <- read_csv_utf8(xgb_scores_path)
      if ("score_xgboost" %in% names(xgb_scores)) {
        key_ok <- nrow(xgb_scores) == nrow(score_table)
        if (key_ok && all(c("periodo", "data_preco_ref") %in% names(score_table)) &&
            all(c("periodo", "data_preco_ref") %in% names(xgb_scores))) {
          key_ok <- all(score_table$periodo == xgb_scores$periodo) &&
            all(as.character(score_table$data_preco_ref) == as.character(xgb_scores$data_preco_ref))
        }
        if (key_ok) {
          metrics <- rbind(metrics, xgb_metrics)
          score_table$score_xgboost <- xgb_scores$score_xgboost
          sources <- c(sources, "xgboost_comparacao")
        } else {
          warning("XGBoost encontrado, mas as previsoes nao alinham por periodo/data. Ignorando XGBoost.")
        }
      }
    }
  }

  needed <- c(args$target_col, args$raw_col, args$ibov_col)
  missing <- setdiff(needed, names(score_table))
  if (length(missing) > 0) stop("Colunas ausentes em previsoes_scores: ", paste(missing, collapse = ", "))

  list(metrics = metrics, score_table = score_table, sources = sources)
}

compare_with_iid <- function(rows, args) {
  if (is.null(args$iid_bootstrap) || !file.exists(args$iid_bootstrap)) return(rows)
  iid <- read_csv_utf8(args$iid_bootstrap)
  keep <- c(
    "metodo", "regra_decisao",
    "excesso_p025", "excesso_p975", "prob_excesso_positivo"
  )
  if (!all(keep %in% names(iid))) return(rows)
  iid <- iid[, keep, drop = FALSE]
  names(iid) <- c(
    "metodo", "regra_decisao",
    "iid_excesso_p025", "iid_excesso_p975", "iid_prob_excesso_positivo"
  )
  merge(rows, iid, by = c("metodo", "regra_decisao"), all.x = TRUE, sort = FALSE)
}

make_report <- function(path, args, rows, sources) {
  main_rows <- rows[rows$block_len == args$main_block, ]
  main_rows <- main_rows[order(-main_rows$excesso_observado, -main_rows$prob_excesso_positivo), ]
  top <- head(main_rows, 15)
  best <- top[1, ]

  conclusion <- if (best$excesso_p025 > 0 && best$delta_vs_wege3_p025 > 0) {
    "O melhor metodo segue forte no bootstrap em blocos: melhora contra Ibovespa e tambem contra buy-and-hold em WEGE3 com limite inferior positivo."
  } else if (best$prob_excesso_positivo >= 0.80 && best$prob_delta_vs_wege3_positivo >= 0.60) {
    "O sinal e favoravel, mas fragil: o ganho esperado aparece na maior parte das reamostragens em blocos, enquanto o intervalo ainda permite cenarios ruins."
  } else if (best$prob_excesso_positivo >= 0.80) {
    "O sinal e favoravel contra Ibovespa, mas nao prova melhora consistente contra simplesmente ficar em WEGE3."
  } else {
    "O bootstrap em blocos nao sustenta evidencia suficiente de beneficio."
  }

  iid_line <- ""
  if ("iid_excesso_p025" %in% names(best) && !is.na(best$iid_excesso_p025)) {
    iid_line <- paste0(
      "- Comparacao iid anterior para o melhor metodo: IC 95% excesso [",
      fmt_pct(best$iid_excesso_p025), ", ", fmt_pct(best$iid_excesso_p975),
      "], prob. excesso > 0 = ", fmt_pct(best$iid_prob_excesso_positivo), "."
    )
  }

  lines <- c(
    "# Bootstrap em blocos da comparacao de modelos - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Testar se as decisoes fora da amostra continuam beneficas quando a reamostragem preserva blocos temporais contiguos.",
    "",
    "## Configuracao",
    "",
    paste0("- Fontes: `", paste(sources, collapse = "`, `"), "`"),
    paste0("- Input principal: `", normalizePath(args$input_dir, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Iteracoes bootstrap: ", args$n_boot),
    paste0("- Tamanhos de bloco testados: ", paste(args$block_lengths, collapse = ", ")),
    paste0("- Bloco principal do relatorio: ", args$main_block),
    paste0("- Seed: ", args$seed),
    "",
    "## Conclusao",
    "",
    conclusion,
    "",
    "## Melhor metodo por excesso observado",
    "",
    paste0("- Metodo: `", best$metodo, "`"),
    paste0("- Regra: `", best$regra_decisao, "`"),
    paste0("- Excesso observado vs Ibovespa: ", fmt_pct(best$excesso_observado)),
    paste0("- IC 95% em blocos do excesso: [", fmt_pct(best$excesso_p025), ", ", fmt_pct(best$excesso_p975), "]"),
    paste0("- Probabilidade em blocos de excesso positivo: ", fmt_pct(best$prob_excesso_positivo)),
    paste0("- Delta observado vs buy-and-hold WEGE3: ", fmt_pct(best$delta_vs_wege3_observado)),
    paste0("- IC 95% em blocos do delta vs WEGE3: [", fmt_pct(best$delta_vs_wege3_p025), ", ", fmt_pct(best$delta_vs_wege3_p975), "]"),
    paste0("- Probabilidade em blocos de bater buy-and-hold WEGE3: ", fmt_pct(best$prob_delta_vs_wege3_positivo)),
    paste0("- Acuracia observada: ", fmt_pct(best$acc_observada)),
    iid_line,
    "",
    "## Top 15 - bloco principal",
    "",
    "| Rank | Metodo | Regra | Excesso obs. | IC 95% excesso | Prob. excesso > 0 | Delta vs WEGE3 | IC 95% delta | Prob. delta > 0 | Acc. |",
    "|---:|---|---|---:|---:|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(top))) {
    row <- top[i, ]
    lines <- c(lines, sprintf(
      "| %d | `%s` | `%s` | %s | [%s, %s] | %s | %s | [%s, %s] | %s | %s |",
      i, row$metodo, row$regra_decisao,
      fmt_pct(row$excesso_observado),
      fmt_pct(row$excesso_p025),
      fmt_pct(row$excesso_p975),
      fmt_pct(row$prob_excesso_positivo),
      fmt_pct(row$delta_vs_wege3_observado),
      fmt_pct(row$delta_vs_wege3_p025),
      fmt_pct(row$delta_vs_wege3_p975),
      fmt_pct(row$prob_delta_vs_wege3_positivo),
      fmt_pct(row$acc_observada)
    ))
  }

  top_keys <- paste(top$metodo, top$regra_decisao, sep = "||")
  sens <- rows[paste(rows$metodo, rows$regra_decisao, sep = "||") %in% head(top_keys, 5), ]
  sens <- sens[order(sens$metodo, sens$regra_decisao, sens$block_len), ]

  lines <- c(
    lines,
    "",
    "## Sensibilidade dos top 5 por tamanho de bloco",
    "",
    "| Metodo | Regra | Bloco | Prob. excesso > 0 | IC 95% excesso | Prob. delta vs WEGE3 > 0 | IC 95% delta |",
    "|---|---|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(sens))) {
    row <- sens[i, ]
    lines <- c(lines, sprintf(
      "| `%s` | `%s` | %d | %s | [%s, %s] | %s | [%s, %s] |",
      row$metodo, row$regra_decisao, row$block_len,
      fmt_pct(row$prob_excesso_positivo),
      fmt_pct(row$excesso_p025),
      fmt_pct(row$excesso_p975),
      fmt_pct(row$prob_delta_vs_wege3_positivo),
      fmt_pct(row$delta_vs_wege3_p025),
      fmt_pct(row$delta_vs_wege3_p975)
    ))
  }

  lines <- c(
    lines,
    "",
    "## Leitura metodologica",
    "",
    "- O bootstrap em blocos e mais conservador que reamostrar linhas isoladas em serie temporal.",
    "- `excesso` mede a estrategia contra Ibovespa.",
    "- `delta vs WEGE3` mede se a decisao tatica agrega valor contra comprar e manter WEGE3.",
    "- Como a amostra fora da amostra tem poucas observacoes, probabilidade alta com intervalo cruzando zero deve ser lida como sinal, nao prova."
  )

  writeLines(lines[nzchar(lines) | lines == ""], path, useBytes = TRUE)
}

main <- function() {
  args <- parse_args()
  output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
  set.seed(args$seed)

  loaded <- load_inputs(args)
  metrics <- loaded$metrics
  score_table <- loaded$score_table

  rows <- data.frame()
  for (block_len in args$block_lengths) {
    for (i in seq_len(nrow(metrics))) {
      result <- bootstrap_one(metrics[i, ], score_table, args, block_len)
      if (!is.null(result)) rows <- rbind(rows, result)
    }
  }

  if (nrow(rows) == 0) stop("Nenhum resultado de bootstrap foi gerado.")

  rows <- compare_with_iid(rows, args)
  rows <- rows[order(rows$block_len, -rows$excesso_observado, -rows$prob_excesso_positivo), ]
  rownames(rows) <- NULL

  main_rows <- rows[rows$block_len == args$main_block, ]
  main_rows <- main_rows[order(-main_rows$excesso_observado, -main_rows$prob_excesso_positivo), ]
  ranking_vs_wege3 <- main_rows[order(-main_rows$delta_vs_wege3_observado, -main_rows$prob_delta_vs_wege3_positivo), ]

  write.csv(rows, file.path(output_dir, "bootstrap_blocos_metricas_comparacao.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(head(main_rows, 20), file.path(output_dir, "ranking_bootstrap_blocos_excesso.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(head(ranking_vs_wege3, 20), file.path(output_dir, "ranking_bootstrap_blocos_vs_wege3.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  make_report(file.path(output_dir, "relatorio_bootstrap_blocos.md"), args, rows, loaded$sources)

  print(head(main_rows[, c(
    "metodo", "regra_decisao", "block_len", "excesso_observado",
    "excesso_p025", "excesso_p975", "prob_excesso_positivo",
    "delta_vs_wege3_observado", "delta_vs_wege3_p025",
    "delta_vs_wege3_p975", "prob_delta_vs_wege3_positivo"
  )], 20))
  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
