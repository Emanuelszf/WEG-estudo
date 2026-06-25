#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - modelos regularizados + XGBoost
# Saida unica: mini_relatorio_modelos.md

need_pkg <- function(pkg) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    stop(sprintf("Pacote '%s' nao instalado. Rode: install.packages('%s')", pkg, pkg))
  }
}
need_pkg("glmnet")
need_pkg("xgboost")

STRATEGY_NAME <- "WEG Alpha Sentinel MVP"

get_script_path <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (length(file_arg) == 0) return(NULL)
  sub("^--file=", "", file_arg[[1]])
}

find_project_root <- function(start_path) {
  current <- normalizePath(start_path, winslash = "/", mustWork = FALSE)
  for (i in seq_len(8)) {
    marker <- file.path(current, "weg", "model", "run_mvp_regularized_models.R")
    if (file.exists(marker)) return(current)
    parent <- dirname(current)
    if (identical(parent, current)) break
    current <- parent
  }
  normalizePath(start_path, winslash = "/", mustWork = FALSE)
}

script_path <- get_script_path()
ROOT <- if (is.null(script_path)) find_project_root(getwd()) else find_project_root(dirname(script_path))
MODEL_DIR <- file.path(ROOT, "weg", "model")
MODEL_DATA_DIR <- file.path(MODEL_DIR, "data")
DEFAULT_DATASET <- file.path(MODEL_DATA_DIR, "dataset_mvp_wege3_trimestral_asof_estimado.csv")
DEFAULT_IBOV <- file.path(MODEL_DATA_DIR, "Ibovespa_diario.csv")
DEFAULT_OUTPUT_DIR <- file.path(MODEL_DIR, "outputs", "mvp_regularized_xgboost")

BASE_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "roe_trimestral_simples",
  "receita_liquida_yoy_delta_1t",
  "risco_cvar_historico_95_252d_delta_yoy",
  "risco_volatilidade_weg_252d_anualizada_delta_yoy"
)

ECON_FEATURES <- c(
  "macro_ipp_metalurgia_yoy",
  "macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy_delta_yoy",
  "macro_ipp_industria_geral_yoy_delta_yoy",
  "macro_ipp_metalurgia_indice_delta_yoy",
  "macro_ipp_produtos_metal_indice_delta_1t"
)

FEATURE_SETS <- list(
  sem_economicas = BASE_FEATURES,
  com_economicas = c(BASE_FEATURES, ECON_FEATURES)
)

MODEL_SPECS <- list(
  ridge = list(type = "glmnet", grid = expand.grid(
    lambda = c(0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 1, 3, 10, 30),
    l1_ratio = 0,
    KEEP.OUT.ATTRS = FALSE
  )),
  lasso = list(type = "glmnet", grid = expand.grid(
    lambda = c(0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3),
    l1_ratio = 1,
    KEEP.OUT.ATTRS = FALSE
  )),
  elastic_net = list(type = "glmnet", grid = expand.grid(
    lambda = c(0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3),
    l1_ratio = c(0.25, 0.50, 0.75),
    KEEP.OUT.ATTRS = FALSE
  )),
  xgboost = list(type = "xgboost", grid = expand.grid(
    max_depth = c(1, 2),
    eta = c(0.03, 0.07),
    nrounds = c(20, 50),
    min_child_weight = 2,
    KEEP.OUT.ATTRS = FALSE
  ))
)

parse_args <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  out <- list(
    dataset = DEFAULT_DATASET,
    ibov_csv = DEFAULT_IBOV,
    output_dir = DEFAULT_OUTPUT_DIR,
    horizon_quarters = 1L,
    target_mode = "excess",
    min_train = 28L,
    seed = 123L
  )

  if (length(args) == 1 && args[[1]] %in% c("-h", "--help")) {
    cat("Uso: Rscript run_mvp_regularized_models.R [opcoes]\n")
    cat("  --dataset PATH\n")
    cat("  --ibov-csv PATH\n")
    cat("  --output-dir PATH\n")
    cat("  --horizon-quarters N\n")
    cat("  --target-mode excess|raw\n")
    cat("  --min-train N\n")
    cat("  --seed N\n")
    quit(status = 0)
  }

  i <- 1
  while (i <= length(args)) {
    key <- args[[i]]
    value <- if (i + 1 <= length(args)) args[[i + 1]] else NA_character_
    if (key == "--dataset") out$dataset <- value
    if (key == "--ibov-csv") out$ibov_csv <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--horizon-quarters") out$horizon_quarters <- as.integer(value)
    if (key == "--target-mode") out$target_mode <- value
    if (key == "--min-train") out$min_train <- as.integer(value)
    if (key == "--seed") out$seed <- as.integer(value)
    i <- i + 2
  }

  if (!out$target_mode %in% c("excess", "raw")) stop("--target-mode deve ser 'excess' ou 'raw'.")
  if (is.na(out$horizon_quarters) || out$horizon_quarters < 1) stop("--horizon-quarters deve ser >= 1.")
  out
}

detect_sep <- function(path) {
  first <- readLines(path, n = 1, warn = FALSE, encoding = "UTF-8")
  semicolons <- lengths(regmatches(first, gregexpr(";", first, fixed = TRUE)))
  commas <- lengths(regmatches(first, gregexpr(",", first, fixed = TRUE)))
  ifelse(semicolons > commas, ";", ",")
}

read_csv_auto <- function(path) {
  read.csv(path, sep = detect_sep(path), stringsAsFactors = FALSE, check.names = FALSE, fileEncoding = "UTF-8-BOM")
}

to_numeric_general <- function(x) {
  if (is.numeric(x)) return(x)
  text <- trimws(as.character(x))
  text[text %in% c("", "NA", "NaN", "NULL", "null")] <- NA_character_
  text <- gsub("\"", "", text, fixed = TRUE)
  text <- gsub("%", "", text, fixed = TRUE)
  has_comma <- grepl(",", text, fixed = TRUE)
  text[has_comma] <- gsub("\\.", "", text[has_comma])
  text[has_comma] <- gsub(",", ".", text[has_comma], fixed = TRUE)
  suppressWarnings(as.numeric(text))
}

parse_ibov_number <- function(x) {
  text <- trimws(as.character(x))
  text[text %in% c("", "NA", "NaN", "NULL", "null")] <- NA_character_
  text <- gsub("\"", "", text, fixed = TRUE)
  text <- gsub("\\.", "", text)
  text <- gsub(",", ".", text, fixed = TRUE)
  suppressWarnings(as.numeric(text))
}

parse_mixed_date <- function(x) {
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

lead_n <- function(x, n) {
  out <- x
  out[] <- NA
  if (n < length(x)) out[seq_len(length(x) - n)] <- x[(n + 1):length(x)]
  out
}

load_ibov_daily <- function(path) {
  raw <- read.csv(path, stringsAsFactors = FALSE, check.names = FALSE, colClasses = "character")
  date_idx <- grep("^Data$", names(raw), ignore.case = TRUE)
  if (length(date_idx) == 0) date_idx <- 1
  close_idx <- grep("ultimo|ltimo|close|fech", tolower(names(raw)))
  if (length(close_idx) == 0) close_idx <- 2

  ibov <- data.frame(
    data = parse_mixed_date(raw[[date_idx[[1]]]]),
    ibov_fechamento = parse_ibov_number(raw[[close_idx[[1]]]]),
    stringsAsFactors = FALSE
  )
  ibov <- ibov[!is.na(ibov$data) & !is.na(ibov$ibov_fechamento), ]
  ibov <- ibov[order(ibov$data), ]
  ibov <- ibov[!duplicated(ibov$data, fromLast = TRUE), ]
  rownames(ibov) <- NULL
  ibov
}

add_ibov_reference <- function(df, ibov) {
  idx <- findInterval(df$data_preco_ref, ibov$data)
  valid <- idx >= 1
  df$ibov_data_ref <- as.Date(NA)
  df$ibov_fechamento_ref <- NA_real_
  df$ibov_data_ref[valid] <- ibov$data[idx[valid]]
  df$ibov_fechamento_ref[valid] <- ibov$ibov_fechamento[idx[valid]]
  df
}

target_columns <- function(horizon_quarters, target_mode) {
  days <- 63L * horizon_quarters
  raw <- paste0("retorno_futuro_", days, "p_preco_bruto")
  ibov <- paste0("ibov_retorno_futuro_", days, "p_aprox")
  excess <- paste0("retorno_excesso_futuro_", days, "p_vs_ibov")
  target <- if (target_mode == "excess") excess else raw
  list(raw = raw, ibov = ibov, excess = excess, target = target, days = days)
}

add_event_targets <- function(df, horizon_quarters, cols) {
  price_col <- if ("preco_fechamento_b3" %in% names(df)) "preco_fechamento_b3" else "preco_ref"
  if (!price_col %in% names(df)) stop("Dataset precisa ter preco_fechamento_b3 ou preco_ref.")

  price <- to_numeric_general(df[[price_col]])
  ibov <- to_numeric_general(df$ibov_fechamento_ref)
  future_price <- lead_n(price, horizon_quarters)
  future_ibov <- lead_n(ibov, horizon_quarters)

  df[[cols$raw]] <- ifelse(!is.na(price) & price != 0, future_price / price - 1, NA_real_)
  df[[cols$ibov]] <- ifelse(!is.na(ibov) & ibov != 0, future_ibov / ibov - 1, NA_real_)
  df[[cols$excess]] <- df[[cols$raw]] - df[[cols$ibov]]
  df$data_futuro_modelo <- lead_n(df$data_preco_ref, horizon_quarters)
  df
}

add_derived_features <- function(df) {
  n <- nrow(df)
  if (!"receita_liquida_yoy" %in% names(df) && "receita_liquida_ttm" %in% names(df)) {
    receita <- to_numeric_general(df$receita_liquida_ttm)
    lag4 <- c(rep(NA_real_, 4), receita[seq_len(n - 4)])
    df$receita_liquida_yoy <- ifelse(!is.na(lag4) & lag4 != 0, receita / lag4 - 1, NA_real_)
  }

  make_delta <- function(col) {
    if (!col %in% names(df)) return(df)
    x <- to_numeric_general(df[[col]])
    d1 <- paste0(col, "_delta_1t")
    d4 <- paste0(col, "_delta_yoy")
    if (!d1 %in% names(df)) df[[d1]] <- x - c(NA_real_, x[-n])
    if (!d4 %in% names(df)) df[[d4]] <- x - c(rep(NA_real_, 4), x[seq_len(n - 4)])
    df
  }

  for (col in c("receita_liquida_yoy", "cfo_sobre_receita", "roe_trimestral_simples")) {
    df <- make_delta(col)
  }
  df
}

split_train_validation <- function(df) {
  n <- nrow(df)
  val_size <- max(4, floor(n * 0.25))
  val_size <- min(val_size, n - 10)
  if (val_size < 3) stop("Amostra pequena demais para validacao.")
  fit_end <- n - val_size
  list(fit = df[seq_len(fit_end), ], validation = df[(fit_end + 1):n, ])
}

fit_preprocessor <- function(train_df, features, do_scale, add_dummy = FALSE) {
  train_x <- as.data.frame(lapply(train_df[, features, drop = FALSE], to_numeric_general))
  medians <- vapply(train_x, function(col) median(col, na.rm = TRUE), numeric(1))
  medians[!is.finite(medians)] <- 0
  for (f in features) train_x[[f]][is.na(train_x[[f]])] <- medians[[f]]

  means <- vapply(train_x, mean, numeric(1))
  sds <- vapply(train_x, sd, numeric(1))
  means[!is.finite(means)] <- 0
  sds[!is.finite(sds) | sds == 0] <- 1

  mat <- as.matrix(train_x)
  if (do_scale) mat <- scale(mat, center = means, scale = sds)
  use_dummy <- add_dummy && ncol(mat) == 1
  if (use_dummy) mat <- cbind(mat, dummy_zero = 0)

  list(features = features, medians = medians, means = means, sds = sds,
       do_scale = do_scale, use_dummy = use_dummy, x_train = mat)
}

transform_preprocessor <- function(df, prep) {
  x <- as.data.frame(lapply(df[, prep$features, drop = FALSE], to_numeric_general))
  for (f in prep$features) x[[f]][is.na(x[[f]])] <- prep$medians[[f]]
  mat <- as.matrix(x)
  if (prep$do_scale) mat <- scale(mat, center = prep$means, scale = prep$sds)
  if (prep$use_dummy) mat <- cbind(mat, dummy_zero = 0)
  mat
}

rmse <- function(y_true, y_pred) sqrt(mean((y_true - y_pred)^2, na.rm = TRUE))
mae <- function(y_true, y_pred) mean(abs(y_true - y_pred), na.rm = TRUE)

r2_score <- function(y_true, y_pred) {
  denom <- sum((y_true - mean(y_true, na.rm = TRUE))^2, na.rm = TRUE)
  if (!is.finite(denom) || denom == 0) return(NA_real_)
  1 - sum((y_true - y_pred)^2, na.rm = TRUE) / denom
}

choose_params <- function(spec, train_df, target, features, seed) {
  split <- split_train_validation(train_df)
  y_val <- to_numeric_general(split$validation[[target]])
  rows <- vector("list", nrow(spec$grid))

  for (i in seq_len(nrow(spec$grid))) {
    params <- spec$grid[i, , drop = FALSE]
    fit <- fit_model(spec, split$fit, target, features, params, seed)
    pred <- predict_model(fit, split$validation)
    rows[[i]] <- data.frame(
      row_id = i,
      rmse = rmse(y_val, pred),
      dir_acc = mean((y_val > 0) == (pred > 0), na.rm = TRUE),
      stringsAsFactors = FALSE
    )
  }

  scores <- do.call(rbind, rows)
  sign_variation <- length(unique(y_val[!is.na(y_val)] > 0)) > 1
  if (sign_variation) {
    scores <- scores[order(-scores$dir_acc, scores$rmse), ]
  } else {
    scores <- scores[order(scores$rmse), ]
  }
  spec$grid[scores$row_id[[1]], , drop = FALSE]
}

fit_model <- function(spec, train_df, target, features, params, seed) {
  y <- to_numeric_general(train_df[[target]])

  if (spec$type == "glmnet") {
    prep <- fit_preprocessor(train_df, features, do_scale = TRUE, add_dummy = TRUE)
    model <- glmnet::glmnet(
      x = prep$x_train,
      y = y,
      alpha = params$l1_ratio,
      lambda = params$lambda,
      standardize = FALSE,
      intercept = TRUE
    )
    return(list(type = "glmnet", model = model, prep = prep, params = params))
  }

  prep <- fit_preprocessor(train_df, features, do_scale = FALSE, add_dummy = FALSE)
  dtrain <- xgboost::xgb.DMatrix(data = prep$x_train, label = y, missing = NA)
  set.seed(seed)
  model <- xgboost::xgb.train(
    params = list(
      objective = "reg:squarederror",
      eval_metric = "rmse",
      max_depth = params$max_depth,
      eta = params$eta,
      min_child_weight = params$min_child_weight,
      subsample = 0.9,
      colsample_bytree = 0.9,
      lambda = 1,
      alpha = 0.1,
      nthread = 1
    ),
    data = dtrain,
    nrounds = params$nrounds,
    verbose = 0
  )
  list(type = "xgboost", model = model, prep = prep, params = params)
}

predict_model <- function(fit, df) {
  x <- transform_preprocessor(df, fit$prep)
  if (fit$type == "glmnet") return(as.numeric(predict(fit$model, newx = x, s = fit$params$lambda)))
  as.numeric(predict(fit$model, xgboost::xgb.DMatrix(data = x, missing = NA)))
}

get_oof_predictions <- function(spec, train_df, target, cols, features, min_inner, seed) {
  n <- nrow(train_df)
  if (n <= min_inner + 2) return(NULL)
  pred_idx <- seq(min_inner + 1, n)
  preds <- rep(NA_real_, length(pred_idx))

  for (j in seq_along(pred_idx)) {
    idx <- pred_idx[[j]]
    slice <- train_df[seq_len(idx - 1), ]
    point <- train_df[idx, , drop = FALSE]
    best <- tryCatch(choose_params(spec, slice, target, features, seed), error = function(e) NULL)
    if (is.null(best)) next
    fit <- fit_model(spec, slice, target, features, best, seed)
    preds[[j]] <- predict_model(fit, point)
  }

  data.frame(
    y_true = to_numeric_general(train_df[pred_idx, target]),
    y_pred = preds,
    raw_ret = to_numeric_general(train_df[pred_idx, cols$raw]),
    ibov_ret = to_numeric_general(train_df[pred_idx, cols$ibov]),
    stringsAsFactors = FALSE
  )
}

optimize_threshold <- function(oof) {
  if (is.null(oof)) return(0)
  valid <- complete.cases(oof)
  if (sum(valid) < 5) return(0)
  d <- oof[valid, ]
  candidates <- unique(c(0, as.numeric(quantile(d$y_pred, probs = seq(0.05, 0.95, by = 0.05), na.rm = TRUE))))

  scores <- lapply(candidates, function(thr) {
    choose_weg <- d$y_pred > thr
    strat_ret <- ifelse(choose_weg, d$raw_ret, d$ibov_ret)
    data.frame(
      threshold = thr,
      dir_acc = mean((d$y_true > 0) == choose_weg),
      retorno_medio = mean(strat_ret, na.rm = TRUE)
    )
  })
  scores <- do.call(rbind, scores)
  scores <- scores[order(-scores$dir_acc, -scores$retorno_medio, abs(scores$threshold)), ]
  scores$threshold[[1]]
}

evaluate_predictions <- function(cenario, model_name, test_df, y_pred, threshold, cols) {
  y_true <- to_numeric_general(test_df[[cols$target]])
  raw_ret <- to_numeric_general(test_df[[cols$raw]])
  ibov_ret <- to_numeric_general(test_df[[cols$ibov]])
  choose_weg <- y_pred > threshold
  strat_ret <- ifelse(choose_weg, raw_ret, ibov_ret)

  data.frame(
    cenario = cenario,
    modelo = model_name,
    n_teste = length(y_pred),
    acuracia_direcional = mean((y_true > 0) == choose_weg, na.rm = TRUE),
    retorno_medio_estrategia = mean(strat_ret, na.rm = TRUE),
    excesso_medio_vs_ibov = mean(strat_ret - ibov_ret, na.rm = TRUE),
    retorno_acumulado_estrategia = prod(1 + strat_ret, na.rm = TRUE) - 1,
    retorno_acumulado_wege3 = prod(1 + raw_ret, na.rm = TRUE) - 1,
    retorno_acumulado_ibov = prod(1 + ibov_ret, na.rm = TRUE) - 1,
    pct_exposicao_wege3 = mean(choose_weg, na.rm = TRUE),
    hit_rate_quando_wege3 = ifelse(any(choose_weg), mean(y_true[choose_weg] > 0, na.rm = TRUE), NA_real_),
    hit_rate_quando_ibov = ifelse(any(!choose_weg), mean(y_true[!choose_weg] <= 0, na.rm = TRUE), NA_real_),
    rmse = rmse(y_true, y_pred),
    mae = mae(y_true, y_pred),
    r2 = r2_score(y_true, y_pred),
    threshold = threshold,
    stringsAsFactors = FALSE
  )
}

run_walk_forward <- function(cenario, model_name, spec, model_df, cols, features, min_train, seed) {
  target <- cols$target
  min_inner <- max(16L, floor(min_train * 0.55))
  train_initial <- model_df[seq_len(min_train), ]
  oof <- get_oof_predictions(spec, train_initial, target, cols, features, min_inner, seed)
  threshold <- optimize_threshold(oof)

  pred_idx <- seq(min_train + 1, nrow(model_df))
  preds <- rep(NA_real_, length(pred_idx))

  for (j in seq_along(pred_idx)) {
    idx <- pred_idx[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    best <- choose_params(spec, train_slice, target, features, seed)
    fit <- fit_model(spec, train_slice, target, features, best, seed)
    preds[[j]] <- predict_model(fit, test_slice)
  }

  test_df <- model_df[pred_idx, ]
  metrics <- evaluate_predictions(cenario, model_name, test_df, preds, threshold, cols)
  metrics$n_features <- length(features)
  metrics$features <- paste(features, collapse = " | ")

  final_best <- choose_params(spec, model_df, target, features, seed)
  final_fit <- fit_model(spec, model_df, target, features, final_best, seed)

  xgb_importance <- character(0)
  if (spec$type == "xgboost") {
    imp <- xgboost::xgb.importance(feature_names = colnames(final_fit$prep$x_train), model = final_fit$model)
    if (nrow(imp) > 0) xgb_importance <- head(sprintf("%s (gain %.3f)", imp$Feature, imp$Gain), 5)
  }

  list(metrics = metrics, xgb_importance = xgb_importance)
}

prepare_model_data <- function(data, cols, features, min_train) {
  present <- features[features %in% names(data)]
  missing <- setdiff(features, present)
  if (length(present) == 0) stop("Nenhuma feature do cenario existe no dataset.")

  for (col in c(cols$target, cols$raw, cols$ibov, present)) data[[col]] <- to_numeric_general(data[[col]])

  has_signal <- vapply(
    data[, present, drop = FALSE],
    function(x) sum(!is.na(x)) >= max(8, floor(0.25 * nrow(data))),
    logical(1)
  )
  usable <- present[has_signal]
  dropped <- unique(c(missing, setdiff(present, usable)))

  required <- c("periodo", "data_preco_ref", "data_futuro_modelo", cols$target, cols$raw, cols$ibov)
  model_df <- data[complete.cases(data[, required]), ]
  rownames(model_df) <- NULL
  if (nrow(model_df) <= min_train + 4) stop("Amostra insuficiente para walk-forward apos filtros de target.")

  list(model_df = model_df, features = usable, dropped = dropped)
}

feature_type <- function(feature) {
  if (startsWith(feature, "macro_")) return("economica")
  if (startsWith(feature, "risco_")) return("risco")
  if (grepl("retorno", feature)) return("momentum")
  "fundamentalista"
}

fmt_pct <- function(x) ifelse(is.na(x), "NA", sprintf("%.1f%%", 100 * x))
fmt_num <- function(x) ifelse(is.na(x), "NA", sprintf("%.4f", x))

metric_line <- function(row) {
  sprintf(
    "%s + %s: retorno medio %s; excesso medio vs IBOV %s; acuracia direcional %s; exposicao WEGE3 %s; RMSE %s; MAE %s; threshold %s.",
    row$cenario,
    row$modelo,
    fmt_pct(row$retorno_medio_estrategia),
    fmt_pct(row$excesso_medio_vs_ibov),
    fmt_pct(row$acuracia_direcional),
    fmt_pct(row$pct_exposicao_wege3),
    fmt_num(row$rmse),
    fmt_num(row$mae),
    fmt_num(row$threshold)
  )
}

feature_lines <- function(cenario, features) {
  paste0("- ", cenario, ": ", paste(sprintf("%s [%s]", features, vapply(features, feature_type, character(1))), collapse = "; "), ".")
}

make_report <- function(path, args, cols, metrics, features_used, dropped, xgb_importance) {
  by_return <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ]
  by_acc <- metrics[order(-metrics$acuracia_direcional, -metrics$retorno_medio_estrategia), ]
  best <- by_return[1, ]

  lines <- c(
    paste0("# Mini-relatorio - ", STRATEGY_NAME),
    "",
    "## Configuracao",
    "",
    paste0("- Dataset: `", normalizePath(args$dataset, winslash = "/", mustWork = FALSE), "`."),
    paste0("- Ibovespa diario: `", normalizePath(args$ibov_csv, winslash = "/", mustWork = FALSE), "`."),
    paste0("- Target: `", cols$target, "`."),
    paste0("- Retorno WEGE3: `", cols$raw, "`."),
    paste0("- Benchmark: `", cols$ibov, "`."),
    paste0("- Horizonte: ", args$horizon_quarters, " trimestre(s), aproximadamente ", cols$days, " pregoes."),
    paste0("- Janela inicial de treino: ", args$min_train, " observacoes."),
    "",
    "## Features usadas",
    "",
    feature_lines("sem_economicas", features_used$sem_economicas),
    feature_lines("com_economicas", features_used$com_economicas),
    "",
    "O bloco com economicas adiciona as IPPs/macros que passaram melhor no torneio. O bloco sem economicas preserva uma especificacao de Occam com momentum, qualidade/crescimento e risco.",
    ""
  )

  if (length(unlist(dropped)) > 0) {
    lines <- c(lines, "Features solicitadas mas removidas por ausencia ou baixa cobertura:")
    for (nm in names(dropped)) {
      if (length(dropped[[nm]]) > 0) lines <- c(lines, paste0("- ", nm, ": ", paste(dropped[[nm]], collapse = "; "), "."))
    }
    lines <- c(lines, "")
  }

  lines <- c(
    lines,
    "## Resultado por retorno medio",
    "",
    paste0(seq_len(nrow(by_return)), ". ", vapply(seq_len(nrow(by_return)), function(i) metric_line(by_return[i, ]), character(1))),
    "",
    "## Resultado por acuracia direcional",
    "",
    paste0(seq_len(nrow(by_acc)), ". ", vapply(seq_len(nrow(by_acc)), function(i) metric_line(by_acc[i, ]), character(1))),
    "",
    "## Leitura principal",
    "",
    paste0("- Melhor combinacao por retorno medio: ", best$cenario, " + ", best$modelo, "."),
    paste0("- Retorno medio da estrategia: ", fmt_pct(best$retorno_medio_estrategia), "."),
    paste0("- Excesso medio contra Ibovespa: ", fmt_pct(best$excesso_medio_vs_ibov), "."),
    paste0("- Acuracia direcional: ", fmt_pct(best$acuracia_direcional), "."),
    paste0("- Exposicao em WEGE3: ", fmt_pct(best$pct_exposicao_wege3), "."),
    ""
  )

  if (length(xgb_importance) > 0) {
    lines <- c(lines, "## Importancia XGBoost", "")
    for (nm in names(xgb_importance)) {
      vals <- xgb_importance[[nm]]
      if (length(vals) > 0) lines <- c(lines, paste0("- ", nm, ": ", paste(vals, collapse = "; "), "."))
    }
    lines <- c(lines, "")
  }

  lines <- c(
    lines,
    "## Observacoes metodologicas",
    "",
    "- O Ibovespa foi alinhado por fechamento diario na data de referencia ou no pregao anterior disponivel.",
    "- O benchmark deixou de ser mensal aproximado no runner principal.",
    "- O threshold foi calibrado com previsoes OOF apenas dentro da janela inicial de treino.",
    "- O teste final segue walk-forward, com reestimacao a cada nova observacao trimestral.",
    "- XGBoost foi mantido como comparacao controlada, com arvores rasas e regularizacao.",
    "- A amostra ainda e pequena; os resultados devem guiar o MVP, nao encerrar a tese estatistica."
  )

  writeLines(lines, path, useBytes = TRUE)
}

main <- function() {
  args <- parse_args()
  set.seed(args$seed)
  args$dataset <- normalizePath(args$dataset, winslash = "/", mustWork = TRUE)
  args$ibov_csv <- normalizePath(args$ibov_csv, winslash = "/", mustWork = TRUE)
  args$output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(args$output_dir, recursive = TRUE, showWarnings = FALSE)

  cols <- target_columns(args$horizon_quarters, args$target_mode)

  data <- read_csv_auto(args$dataset)
  data$data_preco_ref <- parse_mixed_date(data$data_preco_ref)
  data <- data[order(data$data_preco_ref), ]
  data <- add_derived_features(data)
  data <- add_ibov_reference(data, load_ibov_daily(args$ibov_csv))
  data <- add_event_targets(data, args$horizon_quarters, cols)

  metrics_all <- data.frame()
  features_used <- list()
  dropped <- list()
  xgb_importance <- list()

  for (cenario in names(FEATURE_SETS)) {
    prep <- prepare_model_data(data, cols, FEATURE_SETS[[cenario]], args$min_train)
    model_df <- prep$model_df
    features <- prep$features
    features_used[[cenario]] <- features
    dropped[[cenario]] <- prep$dropped

    cat(sprintf("\n=== %s | n=%d | features=%d ===\n", cenario, nrow(model_df), length(features)))
    for (model_name in names(MODEL_SPECS)) {
      cat(sprintf("  Rodando %s...\n", model_name))
      result <- run_walk_forward(cenario, model_name, MODEL_SPECS[[model_name]], model_df, cols, features, args$min_train, args$seed)
      metrics_all <- rbind(metrics_all, result$metrics)
      if (length(result$xgb_importance) > 0) xgb_importance[[cenario]] <- result$xgb_importance
    }
  }

  report_path <- file.path(args$output_dir, "mini_relatorio_modelos.md")
  make_report(report_path, args, cols, metrics_all, features_used, dropped, xgb_importance)

  cat("\nResumo em memoria:\n")
  ranked <- metrics_all[order(-metrics_all$retorno_medio_estrategia, -metrics_all$acuracia_direcional), ]
  for (i in seq_len(nrow(ranked))) cat(sprintf("%d. %s\n", i, metric_line(ranked[i, ])))
  cat("\nMini-relatorio gravado em: ", report_path, "\n", sep = "")
}

main()

