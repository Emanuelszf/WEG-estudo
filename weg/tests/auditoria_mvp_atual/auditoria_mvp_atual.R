#!/usr/bin/env Rscript

# Auditoria do MVP atual WEG/WEGE3.
# Le apenas bases/outputs existentes e grava resultados nesta pasta de auditoria.

options(stringsAsFactors = FALSE, warn = 1)

`%||%` <- function(x, y) if (is.null(x) || length(x) == 0 || is.na(x)) y else x

get_script_path <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (length(file_arg) == 0) return(normalizePath(getwd(), winslash = "/", mustWork = FALSE))
  normalizePath(sub("^--file=", "", file_arg[[1]]), winslash = "/", mustWork = FALSE)
}

SCRIPT_PATH <- get_script_path()
AUDIT_DIR <- if (file.exists(SCRIPT_PATH)) dirname(SCRIPT_PATH) else normalizePath(getwd(), winslash = "/", mustWork = FALSE)

find_root <- function(start_path) {
  current <- normalizePath(start_path, winslash = "/", mustWork = FALSE)
  for (i in 1:10) {
    if (file.exists(file.path(current, "agent.md")) && dir.exists(file.path(current, "weg", "model"))) {
      return(current)
    }
    parent <- dirname(current)
    if (identical(parent, current)) break
    current <- parent
  }
  stop("Nao consegui localizar a raiz do projeto a partir de: ", start_path)
}

ROOT <- find_root(AUDIT_DIR)
MODEL_DIR <- file.path(ROOT, "weg", "model")
MODEL_OUTPUT_DIR <- file.path(MODEL_DIR, "outputs")
TEST_OUTPUT_DIR <- file.path(ROOT, "weg", "tests")

dir.create(AUDIT_DIR, recursive = TRUE, showWarnings = FALSE)

TARGET_RAW <- "retorno_futuro_63p_preco_bruto"
TARGET_IBOV <- "ibov_retorno_futuro_63p_aprox"
TARGET_EXCESS <- "retorno_excesso_futuro_63p_vs_ibov"

FEATURES <- c(
  "retorno_21p_preco_bruto",
  "retorno_63p_preco_bruto",
  "retorno_252p_preco_bruto",
  "margem_bruta",
  "margem_liquida",
  "roe_trimestral_simples",
  "cfo_sobre_receita",
  "receita_liquida_yoy",
  "macro_juros_selic_over_media_mes",
  "macro_cambio_comercial_media",
  "macro_producao_bens_capital"
)

RIDGE_LAMBDAS <- c(0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 1, 3, 10, 30, 100)
LASSO_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_L1_RATIOS <- c(0.25, 0.50, 0.75)

GRIDS <- list(
  ridge = expand.grid(lambda = RIDGE_LAMBDAS, l1_ratio = 0),
  lasso = expand.grid(lambda = LASSO_LAMBDAS, l1_ratio = 1),
  elastic_net = expand.grid(lambda = ELASTIC_LAMBDAS, l1_ratio = ELASTIC_L1_RATIOS)
)

detect_sep <- function(path) {
  first <- readLines(path, n = 1, warn = FALSE, encoding = "UTF-8")
  semicolons <- lengths(regmatches(first, gregexpr(";", first, fixed = TRUE)))
  commas <- lengths(regmatches(first, gregexpr(",", first, fixed = TRUE)))
  ifelse(semicolons > commas, ";", ",")
}

read_csv_auto <- function(path) {
  if (!file.exists(path)) return(NULL)
  read.csv(
    path,
    sep = detect_sep(path),
    stringsAsFactors = FALSE,
    check.names = FALSE,
    fileEncoding = "UTF-8-BOM"
  )
}

write_csv <- function(df, filename) {
  write.csv(df, file.path(AUDIT_DIR, filename), row.names = FALSE, fileEncoding = "UTF-8")
}

write_lines <- function(lines, filename) {
  writeLines(lines, file.path(AUDIT_DIR, filename), useBytes = TRUE)
}

to_numeric_general <- function(x) {
  if (is.numeric(x)) return(x)
  text <- trimws(as.character(x))
  text[text %in% c("", "NA", "NaN", "NULL", "Inf", "-Inf")] <- NA_character_
  text <- gsub("\"", "", text, fixed = TRUE)
  text <- gsub("%", "", text, fixed = TRUE)
  has_comma <- grepl(",", text, fixed = TRUE)
  text[has_comma] <- gsub("\\.", "", text[has_comma])
  text[has_comma] <- gsub(",", ".", text[has_comma], fixed = TRUE)
  suppressWarnings(as.numeric(text))
}

to_date_safe <- function(x) {
  text <- trimws(as.character(x))
  out <- as.Date(rep(NA_character_, length(text)))
  iso <- grepl("^\\d{4}-\\d{2}-\\d{2}$", text)
  br <- grepl("^\\d{1,2}/\\d{1,2}/\\d{4}$", text)
  dot <- grepl("^\\d{1,2}\\.\\d{1,2}\\.\\d{4}$", text)
  out[iso] <- as.Date(text[iso], format = "%Y-%m-%d")
  out[br] <- as.Date(text[br], format = "%d/%m/%Y")
  out[dot] <- as.Date(text[dot], format = "%d.%m.%Y")
  out
}

fmt_pct <- function(x) {
  if (length(x) == 0 || is.na(x)) return("NA")
  sprintf("%.1f%%", 100 * x)
}

fmt_num <- function(x, digits = 4) {
  if (length(x) == 0 || is.na(x)) return("NA")
  sprintf(paste0("%.", digits, "f"), x)
}

rmse <- function(y_true, y_pred) sqrt(mean((y_true - y_pred)^2, na.rm = TRUE))
mae <- function(y_true, y_pred) mean(abs(y_true - y_pred), na.rm = TRUE)

r2_score <- function(y_true, y_pred) {
  denom <- sum((y_true - mean(y_true, na.rm = TRUE))^2, na.rm = TRUE)
  if (denom == 0) return(NA_real_)
  1 - sum((y_true - y_pred)^2, na.rm = TRUE) / denom
}

directional_accuracy <- function(y_true, y_pred) {
  valid <- !is.na(y_true) & !is.na(y_pred)
  if (sum(valid) == 0) return(NA_real_)
  mean(sign(y_true[valid]) == sign(y_pred[valid]))
}

max_drawdown <- function(returns) {
  returns <- returns[!is.na(returns)]
  if (length(returns) == 0) return(NA_real_)
  wealth <- cumprod(1 + returns)
  peak <- cummax(wealth)
  min(wealth / peak - 1, na.rm = TRUE)
}

split_train_validation <- function(df) {
  val_size <- max(5, round(nrow(df) * 0.25))
  val_size <- min(val_size, max(3, nrow(df) - 10))
  fit_end <- nrow(df) - val_size
  list(fit = df[seq_len(fit_end), ], validation = df[(fit_end + 1):nrow(df), ])
}

preprocess_fit <- function(train_df, other_df, features) {
  train_x <- as.data.frame(lapply(train_df[, features, drop = FALSE], to_numeric_general))
  other_x <- as.data.frame(lapply(other_df[, features, drop = FALSE], to_numeric_general))

  medians <- vapply(train_x, function(col) {
    med <- median(col, na.rm = TRUE)
    ifelse(is.na(med), 0, med)
  }, numeric(1))

  for (f in features) {
    train_x[[f]][is.na(train_x[[f]])] <- medians[[f]]
    other_x[[f]][is.na(other_x[[f]])] <- medians[[f]]
  }

  means <- vapply(train_x, mean, numeric(1))
  sds <- vapply(train_x, sd, numeric(1))
  sds[is.na(sds) | sds == 0] <- 1

  list(
    x_train = scale(as.matrix(train_x), center = means, scale = sds),
    x_other = scale(as.matrix(other_x), center = means, scale = sds),
    medians = medians,
    means = means,
    sds = sds
  )
}

standardize_with_params <- function(df, features, medians, means, sds) {
  x <- as.data.frame(lapply(df[, features, drop = FALSE], to_numeric_general))
  for (f in features) x[[f]][is.na(x[[f]])] <- medians[[f]]
  scale(as.matrix(x), center = means, scale = sds)
}

HAS_GLMNET <- requireNamespace("glmnet", quietly = TRUE)

fit_glmnet_once <- function(x, y, lambda, l1_ratio) {
  glmnet::glmnet(x = x, y = y, alpha = l1_ratio, lambda = lambda,
                 standardize = FALSE, intercept = TRUE)
}

choose_params <- function(train_df, target, features, grid) {
  split <- split_train_validation(train_df)
  prep <- preprocess_fit(split$fit, split$validation, features)
  y_fit <- to_numeric_general(split$fit[[target]])
  y_val <- to_numeric_general(split$validation[[target]])

  scores <- data.frame()
  for (i in seq_len(nrow(grid))) {
    model <- fit_glmnet_once(prep$x_train, y_fit, grid$lambda[[i]], grid$l1_ratio[[i]])
    pred <- as.numeric(predict(model, newx = prep$x_other, s = grid$lambda[[i]]))
    scores <- rbind(scores, data.frame(
      lambda = grid$lambda[[i]],
      l1_ratio = grid$l1_ratio[[i]],
      rmse = rmse(y_val, pred),
      dir_acc = directional_accuracy(y_val, pred)
    ))
  }

  has_variation <- length(unique(sign(y_val[!is.na(y_val)]))) > 1
  if (has_variation) {
    scores[order(-scores$dir_acc, scores$rmse), ][1, ]
  } else {
    scores[order(scores$rmse), ][1, ]
  }
}

fit_final_model <- function(train_df, target, features, lambda, l1_ratio) {
  prep <- preprocess_fit(train_df, train_df, features)
  y_train <- to_numeric_general(train_df[[target]])
  model <- fit_glmnet_once(prep$x_train, y_train, lambda, l1_ratio)
  list(model = model, lambda = lambda, l1_ratio = l1_ratio,
       features = features, medians = prep$medians, means = prep$means, sds = prep$sds)
}

predict_fit <- function(fit, df) {
  x <- standardize_with_params(df, fit$features, fit$medians, fit$means, fit$sds)
  as.numeric(predict(fit$model, newx = x, s = fit$lambda))
}

run_walk_forward_preds <- function(model_df, target_col, features, grid, min_train,
                                   permute_feature = NULL, permuted_values = NULL) {
  pred_index <- seq(min_train + 1, nrow(model_df))
  preds <- rep(NA_real_, length(pred_index))
  lambdas <- rep(NA_real_, length(pred_index))
  l1_ratios <- rep(NA_real_, length(pred_index))

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    if (!is.null(permute_feature)) {
      test_slice[[permute_feature]] <- permuted_values[[j]]
    }
    best_params <- choose_params(train_slice, target_col, features, grid)
    fit <- fit_final_model(train_slice, target_col, features, best_params$lambda, best_params$l1_ratio)
    preds[[j]] <- predict_fit(fit, test_slice)
    lambdas[[j]] <- best_params$lambda
    l1_ratios[[j]] <- best_params$l1_ratio
  }

  list(
    test_df = model_df[pred_index, ],
    preds = preds,
    lambdas = lambdas,
    l1_ratios = l1_ratios
  )
}

evaluate_preds <- function(model_name, rule_name, test_df, preds, threshold = 0) {
  y_true <- to_numeric_general(test_df[[TARGET_EXCESS]])
  raw <- to_numeric_general(test_df[[TARGET_RAW]])
  ibov <- to_numeric_general(test_df[[TARGET_IBOV]])
  choose_weg <- preds > threshold
  strategy_ret <- ifelse(choose_weg, raw, ibov)

  data.frame(
    metodo = model_name,
    regra_decisao = rule_name,
    n_teste = length(preds),
    threshold = threshold,
    acuracia_direcional = directional_accuracy(y_true, preds),
    acuracia_decisao = mean((y_true > 0) == choose_weg, na.rm = TRUE),
    retorno_medio_estrategia = mean(strategy_ret, na.rm = TRUE),
    retorno_medio_wege3 = mean(raw, na.rm = TRUE),
    retorno_medio_ibov = mean(ibov, na.rm = TRUE),
    excesso_medio_estrategia_vs_ibov = mean(strategy_ret - ibov, na.rm = TRUE),
    delta_medio_vs_wege3 = mean(strategy_ret - raw, na.rm = TRUE),
    pct_exposicao_wege3 = mean(choose_weg, na.rm = TRUE),
    mae = mae(y_true, preds),
    rmse = rmse(y_true, preds),
    r2 = r2_score(y_true, preds)
  )
}

compare_csv_files <- function(label, ref_path, new_path, keys = NULL, tolerance = 1e-10) {
  ref <- read_csv_auto(ref_path)
  new <- read_csv_auto(new_path)
  if (is.null(ref) || is.null(new)) {
    return(data.frame(
      arquivo = label,
      status = "arquivo_ausente",
      n_ref = ifelse(is.null(ref), NA, nrow(ref)),
      n_rerun = ifelse(is.null(new), NA, nrow(new)),
      n_cols_comuns = NA_integer_,
      n_numeric_cols = NA_integer_,
      max_abs_diff = NA_real_,
      mean_abs_diff = NA_real_,
      n_diffs_acima_tolerancia = NA_integer_,
      stringsAsFactors = FALSE
    ))
  }

  common_cols <- intersect(names(ref), names(new))
  use_keys <- !is.null(keys) && all(keys %in% names(ref)) && all(keys %in% names(new))
  if (use_keys) {
    merged <- merge(ref[, common_cols, drop = FALSE], new[, common_cols, drop = FALSE],
                    by = keys, suffixes = c(".ref", ".new"), all = TRUE)
    compare_cols <- setdiff(common_cols, keys)
    diffs <- c()
    for (col in compare_cols) {
      ref_col <- paste0(col, ".ref")
      new_col <- paste0(col, ".new")
      if (!ref_col %in% names(merged) || !new_col %in% names(merged)) next
      a <- to_numeric_general(merged[[ref_col]])
      b <- to_numeric_general(merged[[new_col]])
      valid <- !is.na(a) | !is.na(b)
      if (sum(valid) > 0 && (any(!is.na(a[valid])) || any(!is.na(b[valid])))) {
        diffs <- c(diffs, abs(a[valid] - b[valid]))
      }
    }
  } else {
    n <- min(nrow(ref), nrow(new))
    diffs <- c()
    for (col in common_cols) {
      a <- to_numeric_general(ref[[col]][seq_len(n)])
      b <- to_numeric_general(new[[col]][seq_len(n)])
      valid <- !is.na(a) | !is.na(b)
      if (sum(valid) > 0 && (any(!is.na(a[valid])) || any(!is.na(b[valid])))) {
        diffs <- c(diffs, abs(a[valid] - b[valid]))
      }
    }
  }

  diffs <- diffs[!is.na(diffs)]
  data.frame(
    arquivo = label,
    status = ifelse(length(diffs) == 0, "sem_colunas_numericas", "comparado"),
    n_ref = nrow(ref),
    n_rerun = nrow(new),
    n_cols_comuns = length(common_cols),
    n_numeric_cols = NA_integer_,
    max_abs_diff = ifelse(length(diffs) == 0, NA_real_, max(diffs)),
    mean_abs_diff = ifelse(length(diffs) == 0, NA_real_, mean(diffs)),
    n_diffs_acima_tolerancia = ifelse(length(diffs) == 0, NA_integer_, sum(diffs > tolerance)),
    stringsAsFactors = FALSE
  )
}

run_reproducibility <- function() {
  repro_dir <- file.path(AUDIT_DIR, "reprodutibilidade_rerun")
  dir.create(repro_dir, recursive = TRUE, showWarnings = FALSE)
  model_script <- file.path(MODEL_DIR, "run_mvp_regularized_models.R")
  rscript <- file.path(R.home("bin"), ifelse(.Platform$OS.type == "windows", "Rscript.exe", "Rscript"))

  if (!file.exists(model_script) || !file.exists(rscript) || !HAS_GLMNET) {
    status <- data.frame(
      etapa = "rerun_script_principal",
      status = "indisponivel",
      detalhe = paste("model_script", file.exists(model_script), "rscript", file.exists(rscript), "glmnet", HAS_GLMNET),
      stringsAsFactors = FALSE
    )
    write_csv(status, "reprodutibilidade_status.csv")
    return(list(status = status, comparison = data.frame()))
  }

  args <- c(shQuote(model_script), "--output-dir", shQuote(repro_dir))
  output <- tryCatch(
    system2(rscript, args = args, stdout = TRUE, stderr = TRUE),
    error = function(e) structure(conditionMessage(e), status = 1)
  )
  status_code <- attr(output, "status") %||% 0
  write_lines(as.character(output), "reprodutibilidade_rerun.log")

  status <- data.frame(
    etapa = "rerun_script_principal",
    status = ifelse(status_code == 0, "ok", "falhou"),
    detalhe = paste0("exit_status=", status_code),
    stringsAsFactors = FALSE
  )

  comparisons <- rbind(
    compare_csv_files(
      "metricas_modelos.csv",
      file.path(MODEL_OUTPUT_DIR, "metricas_modelos.csv"),
      file.path(repro_dir, "metricas_modelos.csv"),
      keys = c("modelo", "target")
    ),
    compare_csv_files(
      "previsoes_teste.csv",
      file.path(MODEL_OUTPUT_DIR, "previsoes_teste.csv"),
      file.path(repro_dir, "previsoes_teste.csv"),
      keys = c("periodo", "data_preco_ref")
    ),
    compare_csv_files(
      "coeficientes_modelos.csv",
      file.path(MODEL_OUTPUT_DIR, "coeficientes_modelos.csv"),
      file.path(repro_dir, "coeficientes_modelos.csv"),
      keys = c("modelo", "variavel")
    )
  )

  write_csv(status, "reprodutibilidade_status.csv")
  write_csv(comparisons, "reprodutibilidade_comparacao.csv")
  list(status = status, comparison = comparisons)
}

audit_temporal_integrity <- function(data_all, preds) {
  checks <- data.frame()
  add <- function(check_id, ok_vec, detail) {
    checks <<- rbind(checks, data.frame(
      check_id = check_id,
      status = ifelse(all(ok_vec, na.rm = TRUE), "ok", "falha"),
      n_total = length(ok_vec),
      n_falhas = sum(!ok_vec, na.rm = TRUE),
      detalhe = detail,
      stringsAsFactors = FALSE
    ))
  }

  data_preco_ref <- to_date_safe(data_all$data_preco_ref)
  data_disp <- to_date_safe(data_all$data_disponibilidade_fundamentos)
  data_periodo <- to_date_safe(data_all$data_periodo)
  data_macro <- to_date_safe(data_all$data_macro_ref)
  data_futuro <- to_date_safe(data_all$data_futuro_252p)

  add("data_periodo <= disponibilidade", data_periodo <= data_disp, "Fundamentos ficam disponiveis depois do fim do trimestre.")
  add("disponibilidade <= data_preco_ref", data_disp <= data_preco_ref, "Preco de referencia nao deve anteceder a disponibilidade dos fundamentos.")
  add("data_macro_ref <= data_preco_ref", data_macro <= data_preco_ref, "Macro deve estar alinhada ate a data de decisao.")
  add("data_preco_ref ordenada", c(TRUE, diff(data_preco_ref) >= 0), "A serie de modelagem deve estar em ordem temporal.")
  add("data_futuro_252p > data_preco_ref", data_futuro > data_preco_ref | is.na(data_futuro), "Datas futuras devem ficar depois da data de decisao.")

  forbidden <- FEATURES[grepl("futuro|target|excesso|data_", FEATURES, ignore.case = TRUE)]
  add("features sem colunas futuras", length(forbidden) == 0, paste("Features proibidas:", paste(forbidden, collapse = ", ")))

  if (!is.null(preds) && nrow(preds) > 0) {
    pred_dates <- to_date_safe(preds$data_preco_ref)
    add("previsoes_teste ordenadas", c(TRUE, diff(pred_dates) >= 0), "Previsoes fora da amostra em ordem temporal.")
  }

  write_csv(checks, "integridade_temporal.csv")
  checks
}

audit_target_consistency <- function(data_all, preds) {
  one_source <- function(df, source_name) {
    if (is.null(df) || !all(c(TARGET_RAW, TARGET_IBOV, TARGET_EXCESS) %in% names(df))) {
      return(data.frame(fonte = source_name, n = NA_integer_, max_abs_error = NA_real_,
                        mean_abs_error = NA_real_, n_falhas_tol_1e_10 = NA_integer_))
    }
    raw <- to_numeric_general(df[[TARGET_RAW]])
    ibov <- to_numeric_general(df[[TARGET_IBOV]])
    target <- to_numeric_general(df[[TARGET_EXCESS]])
    err <- target - (raw - ibov)
    valid <- !is.na(err)
    data.frame(
      fonte = source_name,
      n = sum(valid),
      max_abs_error = max(abs(err[valid]), na.rm = TRUE),
      mean_abs_error = mean(abs(err[valid]), na.rm = TRUE),
      n_falhas_tol_1e_10 = sum(abs(err[valid]) > 1e-10),
      stringsAsFactors = FALSE
    )
  }
  out <- rbind(one_source(data_all, "dataset_modelagem_com_ibov"),
               one_source(preds, "previsoes_teste"))
  write_csv(out, "consistencia_alvo.csv")
  out
}

summarize_existing_tests <- function() {
  comp <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "comparacao_regras_modelos", "metricas_comparacao_regras_modelos.csv"))
  boot <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "bootstrap_comparacao_modelos", "bootstrap_metricas_comparacao.csv"))
  block <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "bootstrap_blocos_comparacao_modelos", "bootstrap_blocos_metricas_comparacao.csv"))
  no_macro <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "teste_sem_macro", "metricas_sem_macro.csv"))
  inversion <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "teste_inversao_sinal", "resultado_inversao_sinal.csv"))
  xgb <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "xgboost_comparacao", "metricas_xgboost.csv"))

  numeric_cols <- c("acuracia_direcional", "retorno_medio_estrategia", "retorno_medio_ibov",
                    "retorno_medio_wege3", "excesso_medio_estrategia_vs_ibov",
                    "pct_exposicao_wege3", "rmse", "mae", "r2")
  if (!is.null(comp)) {
    for (col in intersect(numeric_cols, names(comp))) comp[[col]] <- to_numeric_general(comp[[col]])
    comp_ordered <- comp[order(-comp$retorno_medio_estrategia, -comp$acuracia_direcional), ]
    best_by_type <- do.call(rbind, lapply(split(comp_ordered, comp_ordered$tipo), function(df) df[1, ]))
    write_csv(best_by_type, "baseline_resumo_por_tipo.csv")

    models <- comp[comp$tipo %in% c("modelo_regularizado", "ensemble_simples"), ]
    thresholds <- models[order(models$metodo, models$regra_decisao), ]
    write_csv(thresholds, "robustez_thresholds.csv")
  }

  if (!is.null(boot)) {
    for (col in names(boot)) if (col != "metodo" && col != "tipo" && col != "regra_decisao") boot[[col]] <- to_numeric_general(boot[[col]])
    boot_top <- boot[order(-boot$excesso_observado, -boot$prob_excesso_positivo), ][1:min(10, nrow(boot)), ]
    write_csv(boot_top, "bootstrap_iid_resumo_top10.csv")
  }

  if (!is.null(block)) {
    for (col in names(block)) if (!col %in% c("metodo", "tipo", "regra_decisao", "evidencia_vs_ibov", "evidencia_vs_wege3")) block[[col]] <- to_numeric_general(block[[col]])
    block4 <- block[block$block_len == 4, ]
    block_top <- block4[order(-block4$excesso_observado, -block4$prob_delta_vs_wege3_positivo), ][1:min(10, nrow(block4)), ]
    write_csv(block_top, "bootstrap_blocos_resumo_top10.csv")
  }

  if (!is.null(no_macro) && !is.null(comp)) {
    for (col in intersect(numeric_cols, names(no_macro))) no_macro[[col]] <- to_numeric_general(no_macro[[col]])
    best_full <- comp[order(-comp$retorno_medio_estrategia, -comp$acuracia_direcional), ][1, ]
    best_no_macro <- no_macro[order(-no_macro$retorno_medio_estrategia, -no_macro$acuracia_direcional), ][1, ]
    dep <- data.frame(
      cenario = c("completo", "sem_macro"),
      metodo = c(best_full$metodo, best_no_macro$metodo),
      regra_decisao = c(best_full$regra_decisao, best_no_macro$regra_decisao),
      retorno_medio_estrategia = c(best_full$retorno_medio_estrategia, best_no_macro$retorno_medio_estrategia),
      acuracia_direcional = c(best_full$acuracia_direcional, best_no_macro$acuracia_direcional),
      excesso_medio_estrategia_vs_ibov = c(best_full$excesso_medio_estrategia_vs_ibov, best_no_macro$excesso_medio_estrategia_vs_ibov),
      stringsAsFactors = FALSE
    )
    dep$delta_retorno_vs_completo <- dep$retorno_medio_estrategia - dep$retorno_medio_estrategia[[1]]
    write_csv(dep, "dependencia_macro.csv")
  }

  if (!is.null(inversion)) {
    for (col in setdiff(names(inversion), "modelo")) inversion[[col]] <- to_numeric_general(inversion[[col]])
    write_csv(inversion, "inversao_sinal_resumo.csv")
  }

  if (!is.null(xgb)) {
    for (col in setdiff(names(xgb), c("metodo", "tipo", "regra_decisao"))) xgb[[col]] <- to_numeric_general(xgb[[col]])
    xgb_top <- xgb[order(-xgb$retorno_medio_estrategia, -xgb$acuracia_direcional), ][1:min(10, nrow(xgb)), ]
    write_csv(xgb_top, "xgboost_resumo_top10.csv")
  }

  list(comp = comp, boot = boot, block = block, no_macro = no_macro, inversion = inversion, xgb = xgb)
}

audit_cross_output_consistency <- function() {
  official <- read_csv_auto(file.path(MODEL_OUTPUT_DIR, "previsoes_teste.csv"))
  comparator <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "comparacao_regras_modelos", "previsoes_scores_comparacao.csv"))
  if (is.null(official) || is.null(comparator)) {
    out <- data.frame(
      check_id = "previsoes_oficiais_vs_comparador",
      status = "indisponivel",
      n_overlap = NA_integer_,
      coluna = NA_character_,
      max_abs_diff = NA_real_,
      mean_abs_diff = NA_real_,
      n_diff_gt_1e_10 = NA_integer_,
      stringsAsFactors = FALSE
    )
    write_csv(out, "coerencia_outputs_existentes.csv")
    return(out)
  }

  keys <- c("periodo", "data_preco_ref")
  common <- merge(
    official[, intersect(names(official), c(keys, TARGET_RAW, TARGET_IBOV, TARGET_EXCESS)), drop = FALSE],
    comparator[, intersect(names(comparator), c(keys, TARGET_RAW, TARGET_IBOV, TARGET_EXCESS)), drop = FALSE],
    by = keys,
    suffixes = c(".oficial", ".comparador")
  )

  rows <- data.frame()
  for (col in c(TARGET_RAW, TARGET_IBOV, TARGET_EXCESS)) {
    a_col <- paste0(col, ".oficial")
    b_col <- paste0(col, ".comparador")
    if (!all(c(a_col, b_col) %in% names(common))) next
    diff <- abs(to_numeric_general(common[[a_col]]) - to_numeric_general(common[[b_col]]))
    rows <- rbind(rows, data.frame(
      check_id = "previsoes_oficiais_vs_comparador",
      status = ifelse(all(diff <= 1e-10, na.rm = TRUE), "ok", "divergente"),
      n_overlap = nrow(common),
      coluna = col,
      max_abs_diff = max(diff, na.rm = TRUE),
      mean_abs_diff = mean(diff, na.rm = TRUE),
      n_diff_gt_1e_10 = sum(diff > 1e-10, na.rm = TRUE),
      stringsAsFactors = FALSE
    ))
  }

  if (nrow(rows) == 0) {
    rows <- data.frame(
      check_id = "previsoes_oficiais_vs_comparador",
      status = "sem_colunas_comparaveis",
      n_overlap = nrow(common),
      coluna = NA_character_,
      max_abs_diff = NA_real_,
      mean_abs_diff = NA_real_,
      n_diff_gt_1e_10 = NA_integer_,
      stringsAsFactors = FALSE
    )
  }

  write_csv(rows, "coerencia_outputs_existentes.csv")
  rows
}

build_strategy <- function(preds_scores, metodo, regra_decisao, threshold) {
  raw <- to_numeric_general(preds_scores[[TARGET_RAW]])
  ibov <- to_numeric_general(preds_scores[[TARGET_IBOV]])
  target <- to_numeric_general(preds_scores[[TARGET_EXCESS]])

  if (metodo == "always_wege3") {
    pos <- rep(TRUE, nrow(preds_scores))
    score <- rep(1, nrow(preds_scores))
  } else if (metodo == "always_ibov") {
    pos <- rep(FALSE, nrow(preds_scores))
    score <- rep(-1, nrow(preds_scores))
  } else {
    score_col <- paste0("score_", metodo)
    if (!score_col %in% names(preds_scores)) stop("Coluna de score ausente: ", score_col)
    score <- to_numeric_general(preds_scores[[score_col]])
    pos <- score > threshold
  }

  ret <- ifelse(pos, raw, ibov)
  data.frame(
    periodo = preds_scores$periodo,
    data_preco_ref = preds_scores$data_preco_ref,
    score = score,
    pos_wege3 = pos,
    retorno_estrategia = ret,
    retorno_wege3 = raw,
    retorno_ibov = ibov,
    excesso_vs_ibov = ret - ibov,
    delta_vs_wege3 = ret - raw,
    target = target,
    acerto_decisao = (target > 0) == pos,
    stringsAsFactors = FALSE
  )
}

risk_summary <- function(label, returns, excess_vs_ibov = NULL) {
  returns <- to_numeric_general(returns)
  data.frame(
    estrategia = label,
    n = sum(!is.na(returns)),
    retorno_medio = mean(returns, na.rm = TRUE),
    volatilidade = sd(returns, na.rm = TRUE),
    sharpe_simples = mean(returns, na.rm = TRUE) / sd(returns, na.rm = TRUE),
    retorno_acumulado = prod(1 + returns[!is.na(returns)]) - 1,
    pior_trimestre = min(returns, na.rm = TRUE),
    max_drawdown = max_drawdown(returns),
    pct_trimestres_positivos = mean(returns > 0, na.rm = TRUE),
    excesso_medio_vs_ibov = ifelse(is.null(excess_vs_ibov), NA_real_, mean(excess_vs_ibov, na.rm = TRUE)),
    stringsAsFactors = FALSE
  )
}

run_risk_cost_regime_tests <- function(existing) {
  preds_scores <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "comparacao_regras_modelos", "previsoes_scores_comparacao.csv"))
  comp <- existing$comp
  if (is.null(preds_scores) || is.null(comp)) return(NULL)

  for (col in c(TARGET_RAW, TARGET_IBOV, TARGET_EXCESS)) preds_scores[[col]] <- to_numeric_general(preds_scores[[col]])
  for (col in c("retorno_medio_estrategia", "acuracia_direcional", "threshold")) comp[[col]] <- to_numeric_general(comp[[col]])
  best <- comp[order(-comp$retorno_medio_estrategia, -comp$acuracia_direcional), ][1, ]
  best_strategy <- build_strategy(preds_scores, best$metodo, best$regra_decisao, best$threshold %||% 0)

  always_weg <- build_strategy(preds_scores, "always_wege3", "fixa", NA)
  always_ibov <- build_strategy(preds_scores, "always_ibov", "fixa", NA)
  risk <- rbind(
    risk_summary(paste(best$metodo, best$regra_decisao, sep = "__"), best_strategy$retorno_estrategia, best_strategy$excesso_vs_ibov),
    risk_summary("always_wege3", always_weg$retorno_estrategia, always_weg$excesso_vs_ibov),
    risk_summary("always_ibov", always_ibov$retorno_estrategia, always_ibov$excesso_vs_ibov)
  )
  write_csv(risk, "metricas_risco.csv")

  costs <- c(0, 0.001, 0.0025, 0.005, 0.01)
  pos <- as.integer(best_strategy$pos_wege3)
  turnover <- abs(diff(c(0, pos)))
  cost_rows <- do.call(rbind, lapply(costs, function(cost) {
    ret_liq <- best_strategy$retorno_estrategia - turnover * cost
    data.frame(
      custo_por_troca = cost,
      n_trocas = sum(turnover > 0, na.rm = TRUE),
      retorno_medio_liquido = mean(ret_liq, na.rm = TRUE),
      excesso_medio_liquido_vs_ibov = mean(ret_liq - best_strategy$retorno_ibov, na.rm = TRUE),
      delta_medio_liquido_vs_wege3 = mean(ret_liq - best_strategy$retorno_wege3, na.rm = TRUE),
      retorno_acumulado_liquido = prod(1 + ret_liq[!is.na(ret_liq)]) - 1,
      max_drawdown_liquido = max_drawdown(ret_liq),
      stringsAsFactors = FALSE
    )
  }))
  write_csv(cost_rows, "custos_friccoes.csv")

  dates <- to_date_safe(best_strategy$data_preco_ref)
  years <- as.integer(format(dates, "%Y"))
  regime <- ifelse(years <= 2020, "2018-2020",
                   ifelse(years <= 2022, "2021-2022", "2023-2025"))
  regime_rows <- do.call(rbind, lapply(split(best_strategy, regime), function(df) {
    data.frame(
      regime = unique(regime[best_strategy$periodo %in% df$periodo]),
      n = nrow(df),
      retorno_medio_estrategia = mean(df$retorno_estrategia, na.rm = TRUE),
      retorno_medio_wege3 = mean(df$retorno_wege3, na.rm = TRUE),
      retorno_medio_ibov = mean(df$retorno_ibov, na.rm = TRUE),
      excesso_medio_vs_ibov = mean(df$excesso_vs_ibov, na.rm = TRUE),
      delta_medio_vs_wege3 = mean(df$delta_vs_wege3, na.rm = TRUE),
      acuracia_decisao = mean(df$acerto_decisao, na.rm = TRUE),
      pct_exposicao_wege3 = mean(df$pos_wege3, na.rm = TRUE),
      stringsAsFactors = FALSE
    )
  }))
  regime_rows <- regime_rows[order(regime_rows$regime), ]
  write_csv(regime_rows, "regime_temporal.csv")

  ex <- best_strategy$excesso_vs_ibov
  total_ex <- sum(ex, na.rm = TRUE)
  ex_sorted <- sort(ex, decreasing = TRUE)
  concentration <- data.frame(
    estrategia = paste(best$metodo, best$regra_decisao, sep = "__"),
    n = length(ex),
    n_excesso_positivo = sum(ex > 0, na.rm = TRUE),
    n_excesso_negativo = sum(ex < 0, na.rm = TRUE),
    excesso_total = total_ex,
    top1_share_excesso_total = ifelse(total_ex == 0, NA_real_, ex_sorted[[1]] / total_ex),
    top3_share_excesso_total = ifelse(total_ex == 0, NA_real_, sum(head(ex_sorted, 3)) / total_ex),
    pior3_share_excesso_total = ifelse(total_ex == 0, NA_real_, sum(tail(sort(ex, decreasing = FALSE), 3)) / total_ex),
    stringsAsFactors = FALSE
  )
  write_csv(concentration, "concentracao_ganhos.csv")

  best_strategy
}

run_model_based_tests <- function(data_all) {
  if (!HAS_GLMNET) {
    unavailable <- data.frame(teste = c("placebo", "permutation_importance", "sensibilidade_min_train"),
                              status = "indisponivel_sem_glmnet")
    write_csv(unavailable, "testes_modelo_status.csv")
    return(list(status = unavailable))
  }

  required <- c(FEATURES, TARGET_EXCESS, TARGET_RAW, TARGET_IBOV, "data_preco_ref", "periodo")
  model_df <- data_all[complete.cases(data_all[, required]), required]
  model_df$data_preco_ref <- to_date_safe(model_df$data_preco_ref)
  model_df <- model_df[order(model_df$data_preco_ref), ]
  rownames(model_df) <- NULL

  min_train <- 28
  set.seed(123)

  ridge_base <- run_walk_forward_preds(model_df, TARGET_EXCESS, FEATURES, GRIDS$ridge, min_train)
  ridge_base_metrics <- evaluate_preds("ridge", "threshold_zero_recalculado", ridge_base$test_df, ridge_base$preds, 0)

  n_placebo <- 100
  placebo_rows <- data.frame()
  for (i in seq_len(n_placebo)) {
    df_placebo <- model_df
    df_placebo$target_placebo <- sample(df_placebo[[TARGET_EXCESS]])
    wf <- run_walk_forward_preds(df_placebo, "target_placebo", FEATURES, GRIDS$ridge, min_train)
    met <- evaluate_preds("ridge_placebo", "threshold_zero", wf$test_df, wf$preds, 0)
    met$iteracao <- i
    placebo_rows <- rbind(placebo_rows, met)
  }
  write_csv(placebo_rows, "placebo_target_iteracoes.csv")
  placebo_summary <- data.frame(
    modelo_observado = "ridge_threshold_zero_recalculado",
    n_placebo = n_placebo,
    retorno_observado = ridge_base_metrics$retorno_medio_estrategia,
    acc_observada = ridge_base_metrics$acuracia_direcional,
    excesso_observado = ridge_base_metrics$excesso_medio_estrategia_vs_ibov,
    retorno_placebo_p025 = quantile(placebo_rows$retorno_medio_estrategia, 0.025, na.rm = TRUE),
    retorno_placebo_mediana = quantile(placebo_rows$retorno_medio_estrategia, 0.5, na.rm = TRUE),
    retorno_placebo_p975 = quantile(placebo_rows$retorno_medio_estrategia, 0.975, na.rm = TRUE),
    prob_placebo_retorno_maior_igual_observado = mean(placebo_rows$retorno_medio_estrategia >= ridge_base_metrics$retorno_medio_estrategia, na.rm = TRUE),
    prob_placebo_excesso_maior_igual_observado = mean(placebo_rows$excesso_medio_estrategia_vs_ibov >= ridge_base_metrics$excesso_medio_estrategia_vs_ibov, na.rm = TRUE),
    stringsAsFactors = FALSE
  )
  write_csv(placebo_summary, "placebo_target_resumo.csv")

  perm_rows <- data.frame()
  test_values <- ridge_base$test_df
  for (feature in FEATURES) {
    permuted <- sample(to_numeric_general(test_values[[feature]]))
    wf_perm <- run_walk_forward_preds(model_df, TARGET_EXCESS, FEATURES, GRIDS$ridge, min_train,
                                      permute_feature = feature, permuted_values = permuted)
    met_perm <- evaluate_preds("ridge", paste0("permuta_", feature), wf_perm$test_df, wf_perm$preds, 0)
    met_perm$variavel_permutada <- feature
    met_perm$delta_retorno_vs_base <- met_perm$retorno_medio_estrategia - ridge_base_metrics$retorno_medio_estrategia
    met_perm$delta_acc_vs_base <- met_perm$acuracia_direcional - ridge_base_metrics$acuracia_direcional
    met_perm$delta_excesso_vs_base <- met_perm$excesso_medio_estrategia_vs_ibov - ridge_base_metrics$excesso_medio_estrategia_vs_ibov
    perm_rows <- rbind(perm_rows, met_perm)
  }
  perm_rows <- perm_rows[order(perm_rows$delta_excesso_vs_base), ]
  write_csv(perm_rows, "permutation_importance_oos.csv")

  sens_rows <- data.frame()
  for (mt in c(24, 28, 32)) {
    for (model_name in names(GRIDS)) {
      wf <- run_walk_forward_preds(model_df, TARGET_EXCESS, FEATURES, GRIDS[[model_name]], mt)
      met <- evaluate_preds(model_name, "threshold_zero", wf$test_df, wf$preds, 0)
      met$min_train <- mt
      met$lambda_mediana <- median(wf$lambdas, na.rm = TRUE)
      met$l1_ratio_mediana <- median(wf$l1_ratios, na.rm = TRUE)
      sens_rows <- rbind(sens_rows, met)
    }
  }
  sens_rows <- sens_rows[order(sens_rows$min_train, -sens_rows$retorno_medio_estrategia), ]
  write_csv(sens_rows, "sensibilidade_min_train.csv")

  list(
    ridge_base = ridge_base_metrics,
    placebo = placebo_summary,
    permutation = perm_rows,
    sensitivity = sens_rows
  )
}

summarize_coefficients <- function() {
  coefs <- read_csv_auto(file.path(MODEL_OUTPUT_DIR, "coeficientes_modelos.csv"))
  xgb_imp <- read_csv_auto(file.path(TEST_OUTPUT_DIR, "xgboost_comparacao", "importancia_xgboost.csv"))

  if (!is.null(coefs)) {
    coefs$coeficiente_padronizado <- to_numeric_general(coefs$coeficiente_padronizado)
    non_intercept <- coefs[coefs$variavel != "intercepto", ]
    rows <- do.call(rbind, lapply(split(non_intercept, non_intercept$modelo), function(df) {
      df$abs_coef <- abs(df$coeficiente_padronizado)
      df <- df[order(-df$abs_coef), ]
      data.frame(
        modelo = df$modelo[[1]],
        n_variaveis = nrow(df),
        n_coeficientes_nao_zero = sum(df$abs_coef > 1e-12, na.rm = TRUE),
        top_variavel = df$variavel[[1]],
        top_coeficiente = df$coeficiente_padronizado[[1]],
        top_abs_share = df$abs_coef[[1]] / sum(df$abs_coef, na.rm = TRUE),
        top3_abs_share = sum(head(df$abs_coef, 3), na.rm = TRUE) / sum(df$abs_coef, na.rm = TRUE),
        stringsAsFactors = FALSE
      )
    }))
    write_csv(rows, "estabilidade_coeficientes_resumo.csv")
  }

  if (!is.null(xgb_imp)) {
    xgb_imp$Gain <- to_numeric_general(xgb_imp$Gain)
    xgb_imp$gain_share <- xgb_imp$Gain / sum(xgb_imp$Gain, na.rm = TRUE)
    write_csv(xgb_imp, "xgboost_importancia_resumo.csv")
  }
}

make_report <- function(results) {
  comp <- results$existing$comp
  boot <- results$existing$boot
  block <- results$existing$block
  no_macro <- read_csv_auto(file.path(AUDIT_DIR, "dependencia_macro.csv"))
  target_consistency <- results$target
  temporal <- results$temporal
  repro <- results$repro$comparison
  repro_status <- results$repro$status
  cross_output <- results$cross_output
  placebo <- read_csv_auto(file.path(AUDIT_DIR, "placebo_target_resumo.csv"))
  risk <- read_csv_auto(file.path(AUDIT_DIR, "metricas_risco.csv"))
  costs <- read_csv_auto(file.path(AUDIT_DIR, "custos_friccoes.csv"))
  regimes <- read_csv_auto(file.path(AUDIT_DIR, "regime_temporal.csv"))
  concentration <- read_csv_auto(file.path(AUDIT_DIR, "concentracao_ganhos.csv"))
  permutation <- read_csv_auto(file.path(AUDIT_DIR, "permutation_importance_oos.csv"))
  sensitivity <- read_csv_auto(file.path(AUDIT_DIR, "sensibilidade_min_train.csv"))

  best <- NULL
  if (!is.null(comp)) {
    for (col in c("retorno_medio_estrategia", "acuracia_direcional", "excesso_medio_estrategia_vs_ibov")) {
      comp[[col]] <- to_numeric_general(comp[[col]])
    }
    best <- comp[order(-comp$retorno_medio_estrategia, -comp$acuracia_direcional), ][1, ]
  }

  best_boot <- NULL
  if (!is.null(block)) {
    for (col in setdiff(names(block), c("metodo", "tipo", "regra_decisao", "evidencia_vs_ibov", "evidencia_vs_wege3"))) {
      block[[col]] <- to_numeric_general(block[[col]])
    }
    block4 <- block[block$block_len == 4, ]
    best_boot <- block4[order(-block4$excesso_observado, -block4$prob_delta_vs_wege3_positivo), ][1, ]
  }

  temporal_ok <- all(temporal$status == "ok")
  target_ok <- all(target_consistency$n_falhas_tol_1e_10 == 0, na.rm = TRUE)
  repro_ok <- !is.null(repro_status) && nrow(repro_status) > 0 && repro_status$status[[1]] == "ok"
  if (!is.null(repro) && nrow(repro) > 0 && any(!is.na(repro$max_abs_diff))) {
    repro_max <- max(repro$max_abs_diff, na.rm = TRUE)
    repro_text <- paste0("max diff = ", fmt_num(repro_max, 8), " nos arquivos comparados.")
  } else {
    repro_max <- NA_real_
    repro_text <- paste0("indisponivel; rerun status = ",
                         ifelse(!is.null(repro_status) && nrow(repro_status) > 0, repro_status$status[[1]], "NA"),
                         ". Ver `reprodutibilidade_rerun.log`.")
  }

  cross_divergent <- !is.null(cross_output) && nrow(cross_output) > 0 &&
    any(cross_output$status == "divergente", na.rm = TRUE)
  cross_max <- if (!is.null(cross_output) && nrow(cross_output) > 0 &&
                   any(!is.na(cross_output$max_abs_diff))) {
    max(cross_output$max_abs_diff, na.rm = TRUE)
  } else {
    NA_real_
  }

  lines <- c(
    "# Auditoria do MVP atual WEG/WEGE3",
    "",
    "## Escopo",
    "",
    "- Universo auditado: WEGE3 versus Ibovespa.",
    paste0("- Target auditado: `", TARGET_EXCESS, "`."),
    "- Nenhuma base de dados foi alterada; os novos artefatos foram gravados apenas nesta pasta de auditoria.",
    "- A auditoria inclui reprodutibilidade, integridade temporal, alvo, baselines, thresholds, bootstrap, macro, inversao de sinal, risco, regimes, placebo, permutation importance e sensibilidade do treino.",
    "",
    "## Conclusao executiva",
    "",
    paste0("- Integridade temporal: ", ifelse(temporal_ok, "sem falhas nos checks implementados.", "ha falhas; ver `integridade_temporal.csv`.")),
    paste0("- Consistencia do target: ", ifelse(target_ok, "target recalculado bate com retorno WEG menos Ibovespa.", "ha divergencias; ver `consistencia_alvo.csv`.")),
    paste0("- Reprodutibilidade numerica do rerun: ", repro_text),
    paste0("- Coerencia entre outputs oficiais e comparador de regras: ",
           ifelse(cross_divergent,
                  paste0("divergente, max diff = ", fmt_num(cross_max, 8), "."),
                  "sem divergencias relevantes nos checks implementados.")),
    if (!is.null(best)) paste0("- Melhor regra/modelo existente por retorno: `", best$metodo, "` / `", best$regra_decisao, "` com retorno medio ",
                               fmt_pct(best$retorno_medio_estrategia), ", excesso vs Ibovespa ",
                               fmt_pct(best$excesso_medio_estrategia_vs_ibov), " e acuracia ",
                               fmt_pct(best$acuracia_direcional), ".") else "- Melhor regra/modelo: indisponivel.",
    if (!is.null(best_boot)) paste0("- Bootstrap em blocos do melhor ranking: excesso observado ",
                                    fmt_pct(best_boot$excesso_observado), ", IC 95% [",
                                    fmt_pct(best_boot$excesso_p025), ", ", fmt_pct(best_boot$excesso_p975),
                                    "], prob. excesso > 0 = ", fmt_pct(best_boot$prob_excesso_positivo), ".") else "- Bootstrap em blocos: indisponivel.",
    "- Leitura de investimento: o MVP tem sinal empirico promissor, mas ainda deve ser tratado como experimental por amostra pequena, risco de overfitting, vies de selecao/universo unico, benchmark aproximado e ausencia de preco ajustado por proventos.",
    "",
    "## Evidencias principais",
    "",
    if (!is.null(no_macro) && nrow(no_macro) >= 2) paste0("- Sem macro: melhor retorno cai de ",
                                                          fmt_pct(no_macro$retorno_medio_estrategia[[1]]), " para ",
                                                          fmt_pct(no_macro$retorno_medio_estrategia[[2]]),
                                                          "; isso sugere dependencia parcial de variaveis macro.") else "- Sem macro: resumo indisponivel.",
    if (!is.null(placebo)) paste0("- Placebo de target no pipeline recalculado sobre `dataset_modelagem_com_ibov`: probabilidade de placebo igualar/superar o excesso observado = ",
                                  fmt_pct(placebo$prob_placebo_excesso_maior_igual_observado),
                                  "; aqui o valor alto e alerta de fragilidade/instabilidade, nao confirmacao robusta.") else "- Placebo de target: indisponivel.",
    if (!is.null(costs)) paste0("- Custos: com custo de 0,50% por troca, excesso medio liquido vs Ibovespa = ",
                                fmt_pct(costs$excesso_medio_liquido_vs_ibov[costs$custo_por_troca == 0.005][[1]]), ".") else "- Custos: indisponivel.",
    if (!is.null(risk)) paste0("- Risco: retorno acumulado da estrategia auditada = ",
                               fmt_pct(risk$retorno_acumulado[[1]]), ", max drawdown = ",
                               fmt_pct(risk$max_drawdown[[1]]), ".") else "- Risco: indisponivel.",
    if (!is.null(concentration)) paste0("- Concentracao: top 3 trimestres respondem por ",
                                        fmt_pct(concentration$top3_share_excesso_total[[1]]),
                                        " do excesso total; isso mede fragilidade por poucos eventos.") else "- Concentracao: indisponivel.",
    "",
    "## Arquivos gerados",
    "",
    "- `reprodutibilidade_status.csv` e `reprodutibilidade_comparacao.csv`",
    "- `coerencia_outputs_existentes.csv`",
    "- `integridade_temporal.csv` e `consistencia_alvo.csv`",
    "- `baseline_resumo_por_tipo.csv` e `robustez_thresholds.csv`",
    "- `bootstrap_iid_resumo_top10.csv` e `bootstrap_blocos_resumo_top10.csv`",
    "- `dependencia_macro.csv` e `inversao_sinal_resumo.csv`",
    "- `metricas_risco.csv`, `custos_friccoes.csv`, `regime_temporal.csv` e `concentracao_ganhos.csv`",
    "- `placebo_target_resumo.csv`, `placebo_target_iteracoes.csv`, `permutation_importance_oos.csv` e `sensibilidade_min_train.csv`",
    "- `estabilidade_coeficientes_resumo.csv` e `xgboost_importancia_resumo.csv`",
    "",
    "## Proximas leituras",
    "",
    "- Se o objetivo for apresentacao, priorizar a narrativa do modelo simples `ridge/threshold_zero` versus baselines e bootstrap em blocos.",
    "- Se o objetivo for producao, ainda faltam preco ajustado por proventos, custos/slippage mais realistas, benchmark diario oficial e validacao em outros ativos ou periodos."
  )

  if (!is.null(regimes)) {
    lines <- c(lines, "", "## Regimes temporais", "", capture.output(print(regimes, row.names = FALSE)))
  }

  if (!is.null(permutation)) {
    top_perm <- permutation[order(permutation$delta_excesso_vs_base), ][1:min(5, nrow(permutation)), c("variavel_permutada", "delta_excesso_vs_base", "delta_acc_vs_base")]
    lines <- c(lines, "", "## Permutation importance - top impactos", "", capture.output(print(top_perm, row.names = FALSE)))
  }

  if (!is.null(sensitivity)) {
    sens_short <- sensitivity[, c("min_train", "metodo", "retorno_medio_estrategia", "acuracia_direcional", "excesso_medio_estrategia_vs_ibov")]
    lines <- c(lines, "", "## Sensibilidade ao treino inicial", "", capture.output(print(sens_short, row.names = FALSE)))
  }

  write_lines(lines, "relatorio_auditoria_mvp_atual.md")
}

main <- function() {
  data_all <- read_csv_auto(file.path(MODEL_OUTPUT_DIR, "dataset_modelagem_com_ibov.csv"))
  preds <- read_csv_auto(file.path(MODEL_OUTPUT_DIR, "previsoes_teste.csv"))
  if (is.null(data_all)) stop("Output oficial ausente: dataset_modelagem_com_ibov.csv")

  repro <- run_reproducibility()
  temporal <- audit_temporal_integrity(data_all, preds)
  target <- audit_target_consistency(data_all, preds)
  cross_output <- audit_cross_output_consistency()
  existing <- summarize_existing_tests()
  best_strategy <- run_risk_cost_regime_tests(existing)
  model_tests <- run_model_based_tests(data_all)
  summarize_coefficients()

  manifest <- data.frame(
    arquivo = list.files(AUDIT_DIR, all.files = FALSE, recursive = FALSE),
    gerado_em = format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    stringsAsFactors = FALSE
  )
  write_csv(manifest, "manifest_auditoria.csv")

  make_report(list(
    repro = repro,
    temporal = temporal,
    target = target,
    cross_output = cross_output,
    existing = existing,
    best_strategy = best_strategy,
    model_tests = model_tests
  ))

  cat("Auditoria concluida em:", AUDIT_DIR, "\n")
}

main()
