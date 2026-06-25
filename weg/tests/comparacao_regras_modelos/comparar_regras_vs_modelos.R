#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Comparacao de regras simples vs modelos regularizados
#
# Objetivo:
#   Comparar regras simples, ridge, lasso, elastic net e ensembles simples
#   na mesma amostra walk-forward, com o mesmo target e benchmark.
#
# Como rodar:
#   Rscript weg/tests/comparacao_regras_modelos/comparar_regras_vs_modelos.R
#
# Horizonte semestral aproximado por eventos trimestrais:
#   Rscript weg/tests/comparacao_regras_modelos/comparar_regras_vs_modelos.R --horizon-quarters 2

if (!requireNamespace("glmnet", quietly = TRUE)) {
  stop("Pacote 'glmnet' nao instalado. Rode: install.packages('glmnet')")
}

# -------------------------------------------------------------------------
# Caminhos e argumentos
# -------------------------------------------------------------------------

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

MODEL_DIR <- file.path(ROOT, "weg", "model")
MODEL_DATA_DIR <- file.path(MODEL_DIR, "data")
TEST_DIR <- file.path(ROOT, "weg", "tests")

DEFAULT_DATASET <- file.path(MODEL_DATA_DIR, "dataset_mvp_wege3_trimestral_asof_estimado.csv")
DEFAULT_OUTPUT_DIR <- file.path(TEST_DIR, "comparacao_regras_modelos")

find_default_ibov_csv <- function() {
  search_dirs <- c(MODEL_DATA_DIR, MODEL_DIR, file.path(ROOT, "weg"))
  for (dir in search_dirs) {
    candidates <- list.files(
      dir,
      pattern = "Ibovespa.*\\.csv$",
      full.names = TRUE,
      ignore.case = TRUE
    )
    if (length(candidates) > 0) return(candidates[[1]])
  }
  stop("Nao encontrei CSV do Ibovespa em ", paste(search_dirs, collapse = ", "))
}

parse_args <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  out <- list(
    dataset = DEFAULT_DATASET,
    ibov_csv = find_default_ibov_csv(),
    output_dir = DEFAULT_OUTPUT_DIR,
    target_mode = "excess",
    min_train = 28L,
    horizon_quarters = 1L,
    neutral_quantile = 0.60
  )

  i <- 1
  while (i <= length(args)) {
    key <- args[[i]]
    value <- if (i + 1 <= length(args)) args[[i + 1]] else NA_character_
    if (key == "--dataset") out$dataset <- value
    if (key == "--ibov-csv") out$ibov_csv <- value
    if (key == "--output-dir") out$output_dir <- value
    if (key == "--target-mode") out$target_mode <- value
    if (key == "--min-train") out$min_train <- as.integer(value)
    if (key == "--horizon-quarters") out$horizon_quarters <- as.integer(value)
    if (key == "--neutral-quantile") out$neutral_quantile <- as.numeric(value)
    i <- i + 2
  }

  if (!out$target_mode %in% c("excess", "raw")) {
    stop("--target-mode deve ser 'excess' ou 'raw'")
  }
  if (is.na(out$horizon_quarters) || out$horizon_quarters < 1 || out$horizon_quarters > 4) {
    stop("--horizon-quarters deve ficar entre 1 e 4")
  }
  if (is.na(out$neutral_quantile) || out$neutral_quantile <= 0 || out$neutral_quantile >= 1) {
    stop("--neutral-quantile deve ficar entre 0 e 1")
  }

  out
}

# -------------------------------------------------------------------------
# Constantes
# -------------------------------------------------------------------------

TARGET_RAW_252 <- "retorno_futuro_252p_preco_bruto"

MODEL_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "roe_trimestral_simples",
  "receita_liquida_yoy_delta_1t",
  "macro_expec_ipca_12meses_delta_yoy",
  "macro_ipca_12meses_delta_1t",
  "macro_cambio_comercial_media_delta_1t"
)

RULE_FEATURES <- c(
  "retorno_252p_preco_bruto",
  "retorno_252p_rel_ibov",
  "receita_liquida_yoy_delta_1t",
  "macro_expec_ipca_12meses_delta_yoy",
  "macro_juros_selic_over_media_mes_delta_1t",
  "macro_ipca_12meses_delta_1t",
  "macro_cambio_comercial_media_delta_1t",
  "macro_producao_industrial_geral_delta_1t"
)

SCORE_RULES <- c(
  "regra_momentum_absoluto",
  "regra_momentum_relativo",
  "regra_receita_aceleracao",
  "regra_macro_inflacao_juros",
  "regra_cambio",
  "score_equal_weight_occam"
)

FIXED_RULES <- c("always_wege3", "always_ibov")

RIDGE_LAMBDAS <- c(0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 1, 3, 10, 30, 100)
LASSO_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_L1_RATIOS <- c(0.25, 0.50, 0.75)

model_grids <- function() {
  list(
    ridge = expand.grid(lambda = RIDGE_LAMBDAS, l1_ratio = 0),
    lasso = expand.grid(lambda = LASSO_LAMBDAS, l1_ratio = 1),
    elastic_net = expand.grid(lambda = ELASTIC_LAMBDAS, l1_ratio = ELASTIC_L1_RATIOS)
  )
}

# -------------------------------------------------------------------------
# I/O e preparacao dos dados
# -------------------------------------------------------------------------

detect_sep <- function(path) {
  first <- readLines(path, n = 1, warn = FALSE, encoding = "UTF-8")
  semicolons <- lengths(regmatches(first, gregexpr(";", first, fixed = TRUE)))
  commas <- lengths(regmatches(first, gregexpr(",", first, fixed = TRUE)))
  ifelse(semicolons > commas, ";", ",")
}

read_csv_auto <- function(path) {
  sep <- detect_sep(path)
  read.csv(path, sep = sep, stringsAsFactors = FALSE,
           check.names = FALSE, fileEncoding = "UTF-8-BOM")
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

parse_ibov_number <- function(x) {
  text <- trimws(as.character(x))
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

month_end <- function(dates) {
  first <- as.Date(format(dates, "%Y-%m-01"))
  next_month <- as.Date(format(first + 32, "%Y-%m-01"))
  next_month - 1
}

load_ibov_monthly <- function(path) {
  raw <- read.csv(path, stringsAsFactors = FALSE, check.names = FALSE,
                  fileEncoding = "UTF-8-BOM", colClasses = "character")
  names_lower <- tolower(names(raw))
  close_idx <- grep("ltimo|ultimo", names_lower)
  if (length(close_idx) == 0) close_idx <- 2
  close_col <- names(raw)[[close_idx[[1]]]]
  if (!"Data" %in% names(raw)) stop("CSV do Ibovespa precisa ter coluna Data.")

  out <- data.frame(
    data_original = parse_mixed_date(raw[["Data"]]),
    ibov_fechamento = parse_ibov_number(raw[[close_col]]),
    stringsAsFactors = FALSE
  )
  out$data_benchmark_ref <- month_end(out$data_original)
  out <- out[!is.na(out$data_benchmark_ref) & !is.na(out$ibov_fechamento), ]
  out <- out[order(out$data_benchmark_ref), ]
  out <- out[!duplicated(out$data_benchmark_ref, fromLast = TRUE), ]
  rownames(out) <- NULL
  out
}

last_index_on_or_before <- function(dates, target_date) {
  idx <- findInterval(target_date, dates)
  ifelse(idx >= 1, idx, NA_integer_)
}

add_ibov_benchmark <- function(df, ibov) {
  dates <- ibov$data_benchmark_ref
  closes <- ibov$ibov_fechamento

  df$ibov_data_ref_aprox <- NA_character_
  df$ibov_fechamento_ref_aprox <- NA_real_
  df$ibov_retorno_1m_aprox <- NA_real_
  df$ibov_retorno_3m_aprox <- NA_real_
  df$ibov_retorno_12m_aprox <- NA_real_

  for (i in seq_len(nrow(df))) {
    start_idx <- last_index_on_or_before(dates, df$data_preco_ref[[i]])
    if (is.na(start_idx)) next

    df$ibov_data_ref_aprox[[i]] <- as.character(dates[[start_idx]])
    df$ibov_fechamento_ref_aprox[[i]] <- closes[[start_idx]]

    for (months in c(1, 3, 12)) {
      lag_idx <- start_idx - months
      col <- paste0("ibov_retorno_", months, "m_aprox")
      if (lag_idx >= 1 && closes[[lag_idx]] != 0) {
        df[[col]][[i]] <- closes[[start_idx]] / closes[[lag_idx]] - 1
      }
    }
  }

  df
}

lag_n <- function(x, n) {
  if (n <= 0) return(x)
  if (length(x) <= n) return(rep(NA_real_, length(x)))
  c(rep(NA_real_, n), x[seq_len(length(x) - n)])
}

lead_n <- function(x, n) {
  if (n <= 0) return(x)
  if (length(x) <= n) return(rep(NA_real_, length(x)))
  c(x[(n + 1):length(x)], rep(NA_real_, n))
}

add_receita_yoy <- function(df) {
  if (!"receita_liquida_ttm" %in% names(df)) return(df)
  receita <- to_numeric_general(df$receita_liquida_ttm)
  lag4 <- lag_n(receita, 4)
  df$receita_liquida_yoy <- ifelse(!is.na(lag4) & lag4 != 0, receita / lag4 - 1, NA_real_)
  df
}

add_derived_features <- function(df) {
  df$retorno_252p_rel_ibov <- to_numeric_general(df$retorno_252p_preco_bruto) -
    to_numeric_general(df$ibov_retorno_12m_aprox)

  derivable <- c(
    "receita_liquida_yoy",
    "macro_expec_ipca_12meses",
    "macro_juros_selic_over_media_mes",
    "macro_ipca_12meses",
    "macro_cambio_comercial_media",
    "macro_producao_industrial_geral"
  )

  for (feature in derivable) {
    if (!feature %in% names(df)) next
    values <- to_numeric_general(df[[feature]])
    df[[paste0(feature, "_delta_1t")]] <- values - lag_n(values, 1)
    df[[paste0(feature, "_delta_yoy")]] <- values - lag_n(values, 4)
  }

  df
}

add_targets <- function(df, horizon_quarters) {
  if (horizon_quarters == 1) {
    raw_col <- "retorno_futuro_63p_preco_bruto"
    ibov_col <- "ibov_retorno_futuro_63p_aprox"
    excess_col <- "retorno_excesso_futuro_63p_vs_ibov"

    df[[raw_col]] <- lead_n(to_numeric_general(df$retorno_63p_preco_bruto), 1)
    df[[ibov_col]] <- lead_n(to_numeric_general(df$ibov_retorno_3m_aprox), 1)
    df[[excess_col]] <- df[[raw_col]] - df[[ibov_col]]
  } else {
    raw_col <- paste0("retorno_futuro_", horizon_quarters, "q_preco_bruto")
    ibov_col <- paste0("ibov_retorno_futuro_", horizon_quarters, "q_aprox")
    excess_col <- paste0("retorno_excesso_futuro_", horizon_quarters, "q_vs_ibov")

    price <- to_numeric_general(df$preco_fechamento_b3)
    ibov <- to_numeric_general(df$ibov_fechamento_ref_aprox)
    df[[raw_col]] <- ifelse(!is.na(price) & price != 0, lead_n(price, horizon_quarters) / price - 1, NA_real_)
    df[[ibov_col]] <- ifelse(!is.na(ibov) & ibov != 0, lead_n(ibov, horizon_quarters) / ibov - 1, NA_real_)
    df[[excess_col]] <- df[[raw_col]] - df[[ibov_col]]
  }

  attr(df, "target_raw_col") <- raw_col
  attr(df, "target_ibov_col") <- ibov_col
  attr(df, "target_excess_col") <- excess_col
  df
}

prepare_model_df <- function(data, target, raw_target, ibov_target) {
  required <- unique(c(target, raw_target, ibov_target, MODEL_FEATURES, RULE_FEATURES))
  missing <- setdiff(required, names(data))
  if (length(missing) > 0) {
    stop("Colunas ausentes na base preparada: ", paste(missing, collapse = ", "))
  }

  for (col in required) data[[col]] <- to_numeric_general(data[[col]])
  complete <- complete.cases(data[, required, drop = FALSE])
  out <- data[complete, ]
  rownames(out) <- NULL
  out
}

# -------------------------------------------------------------------------
# Metricas e thresholds
# -------------------------------------------------------------------------

rmse <- function(y_true, y_pred) sqrt(mean((y_true - y_pred)^2, na.rm = TRUE))
mae <- function(y_true, y_pred) mean(abs(y_true - y_pred), na.rm = TRUE)

r2_score <- function(y_true, y_pred) {
  denom <- sum((y_true - mean(y_true, na.rm = TRUE))^2, na.rm = TRUE)
  if (denom == 0) return(NA_real_)
  1 - sum((y_true - y_pred)^2, na.rm = TRUE) / denom
}

mean_safe <- function(x) {
  if (length(x) == 0 || all(is.na(x))) return(NA_real_)
  mean(x, na.rm = TRUE)
}

standardize_with_ref <- function(values, ref_values) {
  ref_values <- ref_values[!is.na(ref_values)]
  if (length(ref_values) < 2) return(rep(NA_real_, length(values)))
  mu <- mean(ref_values)
  sigma <- sd(ref_values)
  if (is.na(sigma) || sigma == 0) sigma <- 1
  (values - mu) / sigma
}

optimize_threshold <- function(scores, y_true, raw_ret, ibov_ret) {
  valid <- !is.na(scores) & !is.na(y_true) & !is.na(raw_ret) & !is.na(ibov_ret)
  if (sum(valid) < 5) return(0)

  scores <- scores[valid]
  y_true <- y_true[valid]
  raw_ret <- raw_ret[valid]
  ibov_ret <- ibov_ret[valid]

  candidates <- unique(c(0, as.numeric(quantile(scores, probs = seq(0.05, 0.95, 0.05), na.rm = TRUE))))
  rows <- data.frame()
  for (threshold in candidates) {
    choose_weg <- scores > threshold
    strategy_ret <- ifelse(choose_weg, raw_ret, ibov_ret)
    rows <- rbind(rows, data.frame(
      threshold = threshold,
      acc = mean((y_true > 0) == choose_weg),
      ret = mean(strategy_ret, na.rm = TRUE),
      exposure = mean(choose_weg),
      stringsAsFactors = FALSE
    ))
  }

  rows <- rows[order(-rows$acc, -rows$ret, abs(rows$exposure - 0.5)), ]
  rows$threshold[[1]]
}

neutral_threshold <- function(scores, neutral_quantile) {
  valid <- scores[!is.na(scores)]
  if (length(valid) < 5) return(0)
  as.numeric(quantile(valid, probs = neutral_quantile, na.rm = TRUE))
}

evaluate_method <- function(method_name, method_type, decision_rule, test_df, target,
                            raw_target, ibov_target, scores, choose_weg,
                            threshold_value, prediction_in_target_units) {
  y_true <- to_numeric_general(test_df[[target]])
  raw_ret <- to_numeric_general(test_df[[raw_target]])
  ibov_ret <- to_numeric_general(test_df[[ibov_target]])

  valid <- !is.na(y_true) & !is.na(raw_ret) & !is.na(ibov_ret) & !is.na(choose_weg)
  if (!all(valid)) {
    y_true <- y_true[valid]
    raw_ret <- raw_ret[valid]
    ibov_ret <- ibov_ret[valid]
    scores <- scores[valid]
    choose_weg <- choose_weg[valid]
  }

  strategy_ret <- ifelse(choose_weg, raw_ret, ibov_ret)
  strategy_excess <- strategy_ret - ibov_ret
  buy_rows <- choose_weg
  ibov_rows <- !choose_weg

  data.frame(
    metodo = method_name,
    tipo = method_type,
    regra_decisao = decision_rule,
    n_teste = length(y_true),
    threshold = threshold_value,
    acuracia_direcional = mean((y_true > 0) == choose_weg),
    acuracia_sinal_score = ifelse(all(is.na(scores)), NA_real_, mean(sign(y_true) == sign(scores), na.rm = TRUE)),
    retorno_medio_estrategia = mean_safe(strategy_ret),
    retorno_medio_wege3 = mean_safe(raw_ret),
    retorno_medio_ibov = mean_safe(ibov_ret),
    excesso_medio_estrategia_vs_ibov = mean_safe(strategy_excess),
    excesso_medio_wege3_vs_ibov = mean_safe(raw_ret - ibov_ret),
    pct_exposicao_wege3 = mean(choose_weg),
    hit_rate_quando_compra_wege3 = ifelse(sum(buy_rows) == 0, NA_real_, mean(y_true[buy_rows] > 0)),
    hit_rate_quando_fica_ibov = ifelse(sum(ibov_rows) == 0, NA_real_, mean(y_true[ibov_rows] <= 0)),
    mae = ifelse(prediction_in_target_units, mae(y_true, scores), NA_real_),
    rmse = ifelse(prediction_in_target_units, rmse(y_true, scores), NA_real_),
    r2 = ifelse(prediction_in_target_units, r2_score(y_true, scores), NA_real_),
    stringsAsFactors = FALSE
  )
}

# -------------------------------------------------------------------------
# Regras simples
# -------------------------------------------------------------------------

z_feature <- function(df, center_df, feature) {
  values <- to_numeric_general(df[[feature]])
  ref <- to_numeric_general(center_df[[feature]])
  standardize_with_ref(values, ref)
}

compute_rule_scores <- function(df, center_df, rule_name) {
  if (rule_name == "regra_momentum_absoluto") {
    return(to_numeric_general(df$retorno_252p_preco_bruto))
  }
  if (rule_name == "regra_momentum_relativo") {
    return(to_numeric_general(df$retorno_252p_rel_ibov))
  }
  if (rule_name == "regra_receita_aceleracao") {
    return(to_numeric_general(df$receita_liquida_yoy_delta_1t))
  }
  if (rule_name == "regra_macro_inflacao_juros") {
    ipca <- z_feature(df, center_df, "macro_expec_ipca_12meses_delta_yoy")
    selic <- z_feature(df, center_df, "macro_juros_selic_over_media_mes_delta_1t")
    return((-ipca - selic) / 2)
  }
  if (rule_name == "regra_cambio") {
    return(to_numeric_general(df$macro_cambio_comercial_media_delta_1t))
  }
  if (rule_name == "score_equal_weight_occam") {
    parts <- cbind(
      z_feature(df, center_df, "retorno_252p_rel_ibov"),
      z_feature(df, center_df, "receita_liquida_yoy_delta_1t"),
      z_feature(df, center_df, "macro_expec_ipca_12meses_delta_yoy"),
      z_feature(df, center_df, "macro_ipca_12meses_delta_1t"),
      z_feature(df, center_df, "macro_cambio_comercial_media_delta_1t"),
      z_feature(df, center_df, "macro_producao_industrial_geral_delta_1t")
    )
    return(rowMeans(parts, na.rm = TRUE))
  }

  stop("Regra desconhecida: ", rule_name)
}

walk_forward_rule_scores <- function(model_df, rule_name, min_train) {
  pred_index <- seq(min_train + 1, nrow(model_df))
  scores <- rep(NA_real_, length(pred_index))

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    scores[[j]] <- compute_rule_scores(test_slice, train_slice, rule_name)
  }

  scores
}

# -------------------------------------------------------------------------
# Modelos regularizados
# -------------------------------------------------------------------------

split_train_validation <- function(df) {
  val_size <- max(5, round(nrow(df) * 0.25))
  val_size <- min(val_size, max(3, nrow(df) - 10))
  fit_end <- nrow(df) - val_size
  list(fit = df[seq_len(fit_end), ], validation = df[(fit_end + 1):nrow(df), ])
}

preprocess_fit <- function(train_df, other_df, features) {
  train_x <- as.data.frame(lapply(train_df[, features, drop = FALSE], to_numeric_general))
  other_x <- as.data.frame(lapply(other_df[, features, drop = FALSE], to_numeric_general))

  medians <- vapply(train_x, function(col) median(col, na.rm = TRUE), numeric(1))
  for (feature in features) {
    train_x[[feature]][is.na(train_x[[feature]])] <- medians[[feature]]
    other_x[[feature]][is.na(other_x[[feature]])] <- medians[[feature]]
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
  for (feature in features) x[[feature]][is.na(x[[feature]])] <- medians[[feature]]
  scale(as.matrix(x), center = means, scale = sds)
}

fit_glmnet_once <- function(x, y, lambda, l1_ratio) {
  glmnet::glmnet(
    x = x,
    y = y,
    alpha = l1_ratio,
    lambda = lambda,
    standardize = FALSE,
    intercept = TRUE
  )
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
      dir_acc = mean(sign(y_val) == sign(pred)),
      stringsAsFactors = FALSE
    ))
  }

  has_variation <- length(unique(sign(y_val[!is.na(y_val)]))) > 1
  if (has_variation) {
    scores[order(-scores$dir_acc, scores$rmse), ][1, ]
  } else {
    scores[order(scores$rmse), ][1, ]
  }
}

fit_final_model <- function(model_name, train_df, target, features, lambda, l1_ratio) {
  prep <- preprocess_fit(train_df, train_df, features)
  y_train <- to_numeric_general(train_df[[target]])
  model <- fit_glmnet_once(prep$x_train, y_train, lambda, l1_ratio)
  list(
    model_name = model_name,
    model = model,
    lambda = lambda,
    l1_ratio = l1_ratio,
    features = features,
    medians = prep$medians,
    means = prep$means,
    sds = prep$sds
  )
}

predict_final <- function(fit, df) {
  x <- standardize_with_params(df, fit$features, fit$medians, fit$means, fit$sds)
  as.numeric(predict(fit$model, newx = x, s = fit$lambda))
}

walk_forward_model_scores <- function(model_name, grid, model_df, target, features, min_train) {
  pred_index <- seq(min_train + 1, nrow(model_df))
  preds <- rep(NA_real_, length(pred_index))
  lambdas <- rep(NA_real_, length(pred_index))
  l1_ratios <- rep(NA_real_, length(pred_index))

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- model_df[seq_len(idx - 1), ]
    test_slice <- model_df[idx, , drop = FALSE]
    best_params <- choose_params(train_slice, target, features, grid)
    fit <- fit_final_model(model_name, train_slice, target, features,
                           best_params$lambda, best_params$l1_ratio)
    preds[[j]] <- predict_final(fit, test_slice)
    lambdas[[j]] <- best_params$lambda
    l1_ratios[[j]] <- best_params$l1_ratio
  }

  list(
    scores = preds,
    lambda_mediana = median(lambdas, na.rm = TRUE),
    l1_ratio_mediana = median(l1_ratios, na.rm = TRUE)
  )
}

model_oof_scores <- function(model_name, grid, train_df, target, features, min_inner) {
  n <- nrow(train_df)
  if (n <= min_inner + 2) return(list(index = integer(0), scores = numeric(0)))

  pred_index <- seq(min_inner + 1, n)
  preds <- rep(NA_real_, length(pred_index))

  for (j in seq_along(pred_index)) {
    idx <- pred_index[[j]]
    train_slice <- train_df[seq_len(idx - 1), ]
    test_slice <- train_df[idx, , drop = FALSE]
    best_params <- tryCatch(
      choose_params(train_slice, target, features, grid),
      error = function(e) NULL
    )
    if (is.null(best_params)) next
    fit <- fit_final_model(model_name, train_slice, target, features,
                           best_params$lambda, best_params$l1_ratio)
    preds[[j]] <- predict_final(fit, test_slice)
  }

  list(index = pred_index, scores = preds)
}

# -------------------------------------------------------------------------
# Avaliacao
# -------------------------------------------------------------------------

evaluate_continuous_method <- function(method_name, method_type, train_scores, test_scores,
                                       train_df, test_df, target, raw_target, ibov_target,
                                       neutral_quantile, prediction_in_target_units) {
  train_y <- to_numeric_general(train_df[[target]])
  train_raw <- to_numeric_general(train_df[[raw_target]])
  train_ibov <- to_numeric_general(train_df[[ibov_target]])

  opt_t <- optimize_threshold(train_scores, train_y, train_raw, train_ibov)
  neutral_t <- neutral_threshold(train_scores, neutral_quantile)

  thresholds <- data.frame(
    regra_decisao = c("threshold_zero", "threshold_otimizado_treino", "zona_neutra"),
    threshold = c(0, opt_t, neutral_t),
    stringsAsFactors = FALSE
  )

  rows <- data.frame()
  for (i in seq_len(nrow(thresholds))) {
    threshold <- thresholds$threshold[[i]]
    choose_weg <- test_scores > threshold
    rows <- rbind(rows, evaluate_method(
      method_name, method_type, thresholds$regra_decisao[[i]], test_df,
      target, raw_target, ibov_target, test_scores, choose_weg,
      threshold, prediction_in_target_units
    ))
  }

  rows
}

evaluate_fixed_rule <- function(method_name, choose_weg, test_df, target, raw_target, ibov_target) {
  scores <- rep(ifelse(choose_weg, 1, -1), nrow(test_df))
  evaluate_method(
    method_name, "regra_fixa", "fixa", test_df,
    target, raw_target, ibov_target, scores,
    rep(choose_weg, nrow(test_df)), NA_real_, FALSE
  )
}

top_rows <- function(metrics, order_col, descending = TRUE, n = 15) {
  ok <- !is.na(metrics[[order_col]])
  rows <- metrics[ok, ]
  if (descending) {
    rows <- rows[order(-rows[[order_col]], -rows$retorno_medio_estrategia), ]
  } else {
    rows <- rows[order(rows[[order_col]], -rows$retorno_medio_estrategia), ]
  }
  head(rows, n)
}

make_report <- function(path, args, target, raw_target, ibov_target, model_df,
                        metrics, best_return, best_accuracy) {
  best_ret <- best_return[1, ]
  best_acc <- best_accuracy[1, ]

  lines <- c(
    "# Comparacao de regras simples vs modelos regularizados",
    "",
    "## Objetivo",
    "",
    "Comparar regras simples, ridge, lasso, elastic net e ensembles simples usando a mesma amostra walk-forward.",
    "A avaliacao separa poder preditivo, retorno medio e exposicao em WEGE3.",
    "",
    "## Configuracao",
    "",
    paste0("- Dataset: `", normalizePath(args$dataset, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Ibovespa: `", normalizePath(args$ibov_csv, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Target: `", target, "`"),
    paste0("- Retorno WEGE3: `", raw_target, "`"),
    paste0("- Retorno Ibovespa: `", ibov_target, "`"),
    paste0("- Horizonte: ", args$horizon_quarters, " trimestre(s) evento-a-evento"),
    paste0("- Minimo inicial de treino: ", args$min_train),
    paste0("- Amostra de modelagem apos filtros: ", nrow(model_df), " linhas"),
    paste0("- Previsoes fora da amostra: ", nrow(model_df) - args$min_train, " linhas"),
    paste0("- Quantil da zona neutra: ", sprintf("%.0f%%", 100 * args$neutral_quantile)),
    "",
    "## Melhor resultado por retorno medio",
    "",
    paste0("- Metodo: `", best_ret$metodo, "`"),
    paste0("- Regra de decisao: `", best_ret$regra_decisao, "`"),
    paste0("- Retorno medio estrategia: ", sprintf("%.1f%%", 100 * best_ret$retorno_medio_estrategia)),
    paste0("- Acuracia direcional: ", sprintf("%.1f%%", 100 * best_ret$acuracia_direcional)),
    paste0("- Exposicao em WEGE3: ", sprintf("%.1f%%", 100 * best_ret$pct_exposicao_wege3)),
    "",
    "## Melhor resultado por acuracia direcional",
    "",
    paste0("- Metodo: `", best_acc$metodo, "`"),
    paste0("- Regra de decisao: `", best_acc$regra_decisao, "`"),
    paste0("- Acuracia direcional: ", sprintf("%.1f%%", 100 * best_acc$acuracia_direcional)),
    paste0("- Retorno medio estrategia: ", sprintf("%.1f%%", 100 * best_acc$retorno_medio_estrategia)),
    paste0("- Exposicao em WEGE3: ", sprintf("%.1f%%", 100 * best_acc$pct_exposicao_wege3)),
    "",
    "## Top 15 por retorno medio",
    "",
    "| Rank | Metodo | Tipo | Regra | Retorno | Acc. | Excesso vs IBOV | Exposicao WEGE3 | Hit compra | Hit IBOV |",
    "|---:|---|---|---|---:|---:|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(best_return))) {
    row <- best_return[i, ]
    lines <- c(lines, sprintf(
      "| %d | `%s` | %s | `%s` | %.1f%% | %.1f%% | %.1f%% | %.1f%% | %.1f%% | %.1f%% |",
      i, row$metodo, row$tipo, row$regra_decisao,
      100 * row$retorno_medio_estrategia,
      100 * row$acuracia_direcional,
      100 * row$excesso_medio_estrategia_vs_ibov,
      100 * row$pct_exposicao_wege3,
      100 * row$hit_rate_quando_compra_wege3,
      100 * row$hit_rate_quando_fica_ibov
    ))
  }

  lines <- c(
    lines,
    "",
    "## Top 15 por acuracia direcional",
    "",
    "| Rank | Metodo | Tipo | Regra | Acc. | Retorno | Excesso vs IBOV | Exposicao WEGE3 |",
    "|---:|---|---|---|---:|---:|---:|---:|"
  )

  for (i in seq_len(nrow(best_accuracy))) {
    row <- best_accuracy[i, ]
    lines <- c(lines, sprintf(
      "| %d | `%s` | %s | `%s` | %.1f%% | %.1f%% | %.1f%% | %.1f%% |",
      i, row$metodo, row$tipo, row$regra_decisao,
      100 * row$acuracia_direcional,
      100 * row$retorno_medio_estrategia,
      100 * row$excesso_medio_estrategia_vs_ibov,
      100 * row$pct_exposicao_wege3
    ))
  }

  lines <- c(
    lines,
    "",
    "## Leitura metodologica",
    "",
    "- `threshold_zero` testa a leitura direta do sinal.",
    "- `threshold_otimizado_treino` calibra o limiar usando apenas o treino inicial.",
    "- `zona_neutra` compra WEGE3 apenas quando o score fica acima do quantil escolhido no treino.",
    "- O threshold e uma nao linearidade da decisao, nao uma prova de relacao nao linear entre variaveis e retorno.",
    "- Ensembles incluidos sao simples e compativeis com MVP: media de lasso/elastic net, voto simples e score combinado.",
    "",
    "## Arquivos gerados",
    "",
    "- `metricas_comparacao_regras_modelos.csv`",
    "- `ranking_por_retorno.csv`",
    "- `ranking_por_acuracia.csv`",
    "- `previsoes_scores_comparacao.csv`"
  )

  writeLines(lines, path, useBytes = TRUE)
}

# -------------------------------------------------------------------------
# Main
# -------------------------------------------------------------------------

main <- function() {
  args <- parse_args()
  dataset_path <- normalizePath(args$dataset, winslash = "/", mustWork = TRUE)
  ibov_path <- normalizePath(args$ibov_csv, winslash = "/", mustWork = TRUE)
  output_dir <- normalizePath(args$output_dir, winslash = "/", mustWork = FALSE)
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  cat("Carregando e preparando dados...\n")
  base <- read_csv_auto(dataset_path)
  base$data_preco_ref <- parse_mixed_date(base$data_preco_ref)
  base <- base[order(base$data_preco_ref), ]

  ibov <- load_ibov_monthly(ibov_path)
  data <- add_ibov_benchmark(base, ibov)
  data <- add_receita_yoy(data)
  data <- add_derived_features(data)
  data <- add_targets(data, args$horizon_quarters)

  raw_target <- attr(data, "target_raw_col")
  ibov_target <- attr(data, "target_ibov_col")
  excess_target <- attr(data, "target_excess_col")
  target <- ifelse(args$target_mode == "excess", excess_target, raw_target)

  model_df <- prepare_model_df(data, target, raw_target, ibov_target)
  if (args$min_train < 16 || args$min_train >= nrow(model_df) - 4) {
    stop("--min-train deve deixar pelo menos 4 observacoes fora da amostra.")
  }

  train_df <- model_df[seq_len(args$min_train), ]
  test_df <- model_df[(args$min_train + 1):nrow(model_df), ]

  cat(sprintf("Amostra final: %d linhas | teste: %d linhas\n", nrow(model_df), nrow(test_df)))

  metrics <- data.frame()
  score_table <- test_df[, c("periodo", "data_preco_ref", target, raw_target, ibov_target)]

  # Regras fixas
  metrics <- rbind(metrics, evaluate_fixed_rule("always_wege3", TRUE, test_df, target, raw_target, ibov_target))
  metrics <- rbind(metrics, evaluate_fixed_rule("always_ibov", FALSE, test_df, target, raw_target, ibov_target))

  # Regras simples com score continuo
  for (rule_name in SCORE_RULES) {
    cat(sprintf("Rodando regra simples: %s\n", rule_name))
    train_scores <- compute_rule_scores(train_df, train_df, rule_name)
    test_scores <- walk_forward_rule_scores(model_df, rule_name, args$min_train)
    score_table[[paste0("score_", rule_name)]] <- test_scores

    metrics <- rbind(metrics, evaluate_continuous_method(
      rule_name, "regra_simples", train_scores, test_scores,
      train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, FALSE
    ))
  }

  # Modelos regularizados
  grids <- model_grids()
  model_scores <- list()
  model_oof <- list()
  model_params <- data.frame()
  min_inner <- max(16, floor(args$min_train * 0.55))

  for (model_name in names(grids)) {
    cat(sprintf("Rodando modelo regularizado: %s\n", model_name))
    oof <- model_oof_scores(model_name, grids[[model_name]], train_df, target, MODEL_FEATURES, min_inner)
    wf <- walk_forward_model_scores(model_name, grids[[model_name]], model_df, target, MODEL_FEATURES, args$min_train)

    model_oof[[model_name]] <- oof
    model_scores[[model_name]] <- wf$scores
    score_table[[paste0("score_", model_name)]] <- wf$scores

    threshold_train_df <- train_df[oof$index, ]
    metrics <- rbind(metrics, evaluate_continuous_method(
      model_name, "modelo_regularizado", oof$scores, wf$scores,
      threshold_train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, TRUE
    ))

    model_params <- rbind(model_params, data.frame(
      modelo = model_name,
      lambda_mediana = wf$lambda_mediana,
      l1_ratio_mediana = wf$l1_ratio_mediana,
      stringsAsFactors = FALSE
    ))
  }

  # Ensembles simples
  if (all(c("lasso", "elastic_net") %in% names(model_scores))) {
    common_oof_idx <- intersect(model_oof$lasso$index, model_oof$elastic_net$index)
    lasso_oof <- model_oof$lasso$scores[match(common_oof_idx, model_oof$lasso$index)]
    elastic_oof <- model_oof$elastic_net$scores[match(common_oof_idx, model_oof$elastic_net$index)]
    threshold_train_df <- train_df[common_oof_idx, ]

    lasso_oof_z <- standardize_with_ref(lasso_oof, lasso_oof)
    elastic_oof_z <- standardize_with_ref(elastic_oof, elastic_oof)
    lasso_test_z <- standardize_with_ref(model_scores$lasso, lasso_oof)
    elastic_test_z <- standardize_with_ref(model_scores$elastic_net, elastic_oof)

    ensemble_train <- rowMeans(cbind(lasso_oof_z, elastic_oof_z), na.rm = TRUE)
    ensemble_test <- rowMeans(cbind(lasso_test_z, elastic_test_z), na.rm = TRUE)
    score_table$score_ensemble_lasso_elastic_mean <- ensemble_test
    metrics <- rbind(metrics, evaluate_continuous_method(
      "ensemble_lasso_elastic_mean", "ensemble_simples", ensemble_train, ensemble_test,
      threshold_train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, FALSE
    ))

    simple_train_all <- compute_rule_scores(train_df, train_df, "score_equal_weight_occam")
    simple_train <- simple_train_all[common_oof_idx]
    simple_test <- score_table$score_score_equal_weight_occam
    simple_train_z <- standardize_with_ref(simple_train, simple_train)
    simple_test_z <- standardize_with_ref(simple_test, simple_train)

    vote_train <- rowMeans(cbind(sign(simple_train_z), sign(lasso_oof_z), sign(elastic_oof_z)), na.rm = TRUE)
    vote_test <- rowMeans(cbind(sign(simple_test_z), sign(lasso_test_z), sign(elastic_test_z)), na.rm = TRUE)
    score_table$score_ensemble_voto_occam <- vote_test
    metrics <- rbind(metrics, evaluate_continuous_method(
      "ensemble_voto_occam", "ensemble_simples", vote_train, vote_test,
      threshold_train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, FALSE
    ))

    combined_train <- rowMeans(cbind(simple_train_z, elastic_oof_z), na.rm = TRUE)
    combined_test <- rowMeans(cbind(simple_test_z, elastic_test_z), na.rm = TRUE)
    score_table$score_ensemble_score_combinado <- combined_test
    metrics <- rbind(metrics, evaluate_continuous_method(
      "ensemble_score_combinado", "ensemble_simples", combined_train, combined_test,
      threshold_train_df, test_df, target, raw_target, ibov_target,
      args$neutral_quantile, FALSE
    ))
  }

  metrics <- metrics[order(-metrics$retorno_medio_estrategia, -metrics$acuracia_direcional), ]
  rownames(metrics) <- NULL

  ranking_return <- top_rows(metrics, "retorno_medio_estrategia", TRUE, 20)
  ranking_accuracy <- top_rows(metrics, "acuracia_direcional", TRUE, 20)

  write.csv(metrics, file.path(output_dir, "metricas_comparacao_regras_modelos.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(ranking_return, file.path(output_dir, "ranking_por_retorno.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(ranking_accuracy, file.path(output_dir, "ranking_por_acuracia.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(score_table, file.path(output_dir, "previsoes_scores_comparacao.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(model_params, file.path(output_dir, "parametros_modelos_regularizados.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")

  make_report(
    file.path(output_dir, "relatorio_comparacao_regras_modelos.md"),
    args, target, raw_target, ibov_target, model_df,
    metrics, ranking_return[seq_len(min(15, nrow(ranking_return))), ],
    ranking_accuracy[seq_len(min(15, nrow(ranking_accuracy))), ]
  )

  cat("\nTop por retorno medio:\n")
  print(ranking_return[, c(
    "metodo", "tipo", "regra_decisao", "retorno_medio_estrategia",
    "acuracia_direcional", "pct_exposicao_wege3"
  )])

  cat("\nTop por acuracia direcional:\n")
  print(ranking_accuracy[, c(
    "metodo", "tipo", "regra_decisao", "acuracia_direcional",
    "retorno_medio_estrategia", "pct_exposicao_wege3"
  )])

  cat("\nOutputs gravados em:", output_dir, "\n")
}

if (!identical(Sys.getenv("WEG_SKIP_MAIN"), "1")) {
  main()
}
