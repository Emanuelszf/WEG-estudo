#!/usr/bin/env Rscript

# MVP WEG/WEGE3 - Torneio de variaveis novas
#
# Objetivo:
#   Avaliar, em walk-forward, quanto cada variavel melhora o poder preditivo
#   dos tres modelos iniciais: ridge, lasso e elastic net.
#
# O torneio roda tres tipos de teste:
#   1. baseline_occam: conjunto parcimonioso de 4 variaveis.
#   2. single_feature: cada variavel isolada.
#   3. baseline_plus_feature: baseline + uma variavel candidata.
#
# Saidas:
#   weg/tests/torneio_variaveis/
#     - metricas_todos_cenarios.csv
#     - deltas_variaveis_por_modelo.csv
#     - ranking_variaveis.csv
#     - relatorio_torneio_variaveis_novas.md
#
# Como rodar:
#   Rscript weg/tests/torneio_variaveis_novas/torneio_variaveis_novas_regularized.R
#
# Para testar horizonte semestral aproximado por 2 eventos trimestrais:
#   Rscript weg/tests/torneio_variaveis_novas/torneio_variaveis_novas_regularized.R --horizon-quarters 2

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
DEFAULT_OUTPUT_DIR <- file.path(TEST_DIR, "torneio_variaveis_novas")

find_default_ibov_csv <- function() {
  search_dirs <- c(MODEL_DATA_DIR, MODEL_DIR)
  for (dir in search_dirs) {
    candidates <- list.files(
      dir,
      pattern = "Ibovespa.*\\.csv$",
      full.names = TRUE,
      ignore.case = TRUE
    )
    if (length(candidates) > 0) return(candidates[[1]])
  }
  stop("Nao encontrei CSV do Ibovespa em ", paste(search_dirs, collapse = " nem "))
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
    max_candidates = NA_integer_,
    candidate_scope = "all"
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
    if (key == "--max-candidates") out$max_candidates <- as.integer(value)
    if (key == "--candidate-scope") out$candidate_scope <- value
    i <- i + 2
  }

  if (!out$target_mode %in% c("excess", "raw")) {
    stop("--target-mode deve ser 'excess' ou 'raw'")
  }
  if (!out$candidate_scope %in% c("all", "new")) {
    stop("--candidate-scope deve ser 'all' ou 'new'")
  }
  if (is.na(out$horizon_quarters) || out$horizon_quarters < 1 || out$horizon_quarters > 4) {
    stop("--horizon-quarters deve ficar entre 1 e 4")
  }
  out
}

# -------------------------------------------------------------------------
# Constantes do MVP
# -------------------------------------------------------------------------

TARGET_RAW_252 <- "retorno_futuro_252p_preco_bruto"

CURRENT_MVP_FEATURES <- c(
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

OCCAM_BASELINE <- c(
  "retorno_252p_preco_bruto",
  "roe_trimestral_simples",
  "receita_liquida_yoy",
  "macro_juros_selic_over_media_mes"
)

EXTRA_LEVEL_FEATURES <- c(
  "retorno_21p_preco_bruto",
  "retorno_63p_preco_bruto",
  "retorno_252p_preco_bruto",
  "margem_bruta",
  "margem_liquida",
  "roe_trimestral_simples",
  "cfo_sobre_receita",
  "receita_liquida_yoy",
  "macro_juros_selic_over_media_mes",
  "macro_juros_selic_over_ultimo_mes",
  "macro_cambio_comercial_media",
  "macro_producao_bens_capital",
  "macro_producao_industrial_geral",
  "macro_ibcbr",
  "macro_ipca_12meses",
  "macro_expec_ipca_12meses"
)

DERIVABLE_FEATURES <- c(
  "margem_bruta",
  "margem_liquida",
  "roe_trimestral_simples",
  "cfo_sobre_receita",
  "receita_liquida_yoy",
  "macro_juros_selic_over_media_mes",
  "macro_juros_selic_over_ultimo_mes",
  "macro_cambio_comercial_media",
  "macro_producao_bens_capital",
  "macro_producao_industrial_geral",
  "macro_ibcbr",
  "macro_ipca_12meses",
  "macro_expec_ipca_12meses"
)

NEW_LEVEL_FEATURES <- c(
  "macro_cambio_real_efetivo_ipca_indice",
  "macro_ipp_industria_geral_yoy",
  "macro_ipp_metalurgia_yoy",
  "macro_ipp_produtos_metal_yoy",
  "macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_yoy",
  "macro_ipp_cnae28_maquinas_equipamentos_yoy",
  "macro_ipp_industria_geral_indice",
  "macro_ipp_metalurgia_indice",
  "macro_ipp_produtos_metal_indice",
  "macro_ipp_cnae27_maquinas_aparelhos_materiais_eletricos_indice",
  "macro_ipp_cnae28_maquinas_equipamentos_indice",
  "risco_volatilidade_weg_63d_anualizada",
  "risco_volatilidade_weg_252d_anualizada",
  "risco_drawdown_weg_252d",
  "risco_max_drawdown_weg_252d",
  "risco_var_historico_95_252d",
  "risco_cvar_historico_95_252d",
  "risco_liquidez_media_volume_financeiro_21d",
  "risco_liquidez_media_negocios_21d",
  "risco_amihud_iliquidez_21d"
)

NEW_DERIVED_FEATURES <- as.vector(t(outer(
  NEW_LEVEL_FEATURES,
  c("delta_1t", "delta_yoy"),
  paste,
  sep = "_"
)))

is_new_feature <- function(feature) {
  grepl("^(macro_ipp_|macro_cambio_real_|risco_)", feature)
}

RIDGE_LAMBDAS <- c(0.001, 0.003, 0.01, 0.03, 0.1, 0.3, 1, 3, 10, 30, 100)
LASSO_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_LAMBDAS <- c(0.0001, 0.0003, 0.001, 0.003, 0.01, 0.03, 0.1, 0.3)
ELASTIC_L1_RATIOS <- c(0.25, 0.50, 0.75)
GLMNET_DUMMY_FEATURE <- ".glmnet_dummy_zero"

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
                  colClasses = "character")
  names_lower <- tolower(names(raw))
  date_idx <- grep("Data", names(raw), fixed = TRUE)
  close_idx <- grep("ltimo|ultimo", names_lower)
  if (length(close_idx) == 0) close_idx <- 2
  if (length(date_idx) == 0) date_idx <- 1
  date_col <- names(raw)[[date_idx[[1]]]]
  close_col <- names(raw)[[close_idx[[1]]]]

  out <- data.frame(
    data_original = parse_mixed_date(raw[[date_col]]),
    ibov_fechamento = parse_ibov_number(raw[[close_col]]),
    stringsAsFactors = FALSE
  )
  out$data_benchmark_ref <- out$data_original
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
  trading_lags <- c("1m" = 21L, "3m" = 63L, "12m" = 252L)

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

    for (label in names(trading_lags)) {
      lag_idx <- start_idx - trading_lags[[label]]
      col <- paste0("ibov_retorno_", label, "_aprox")
      if (lag_idx >= 1 && closes[[lag_idx]] != 0) {
        df[[col]][[i]] <- closes[[start_idx]] / closes[[lag_idx]] - 1
      }
    }
  }

  df
}

lag_n <- function(x, n) {
  if (n <= 0) return(x)
  c(rep(NA_real_, n), x[seq_len(length(x) - n)])
}

lead_n <- function(x, n) {
  if (n <= 0) return(x)
  c(x[(n + 1):length(x)], rep(NA_real_, n))
}

add_receita_yoy <- function(df) {
  if (!"receita_liquida_ttm" %in% names(df)) return(df)
  receita <- to_numeric_general(df$receita_liquida_ttm)
  lag4 <- lag_n(receita, 4)
  df$receita_liquida_yoy <- ifelse(!is.na(lag4) & lag4 != 0, receita / lag4 - 1, NA_real_)
  df
}

add_event_targets <- function(df, horizon_quarters) {
  raw_col <- paste0("retorno_futuro_", horizon_quarters, "q_preco_bruto")
  ibov_col <- paste0("ibov_retorno_futuro_", horizon_quarters, "q_aprox")
  excess_col <- paste0("retorno_excesso_futuro_", horizon_quarters, "q_vs_ibov")

  price <- to_numeric_general(df$preco_fechamento_b3)
  ibov <- to_numeric_general(df$ibov_fechamento_ref_aprox)

  df[[raw_col]] <- ifelse(!is.na(price) & price != 0, lead_n(price, horizon_quarters) / price - 1, NA_real_)
  df[[ibov_col]] <- ifelse(!is.na(ibov) & ibov != 0, lead_n(ibov, horizon_quarters) / ibov - 1, NA_real_)
  df[[excess_col]] <- df[[raw_col]] - df[[ibov_col]]

  attr(df, "target_raw_col") <- raw_col
  attr(df, "target_ibov_col") <- ibov_col
  attr(df, "target_excess_col") <- excess_col
  df
}

add_derived_features <- function(df) {
  df$retorno_63p_rel_ibov <- to_numeric_general(df$retorno_63p_preco_bruto) -
    to_numeric_general(df$ibov_retorno_3m_aprox)
  df$retorno_252p_rel_ibov <- to_numeric_general(df$retorno_252p_preco_bruto) -
    to_numeric_general(df$ibov_retorno_12m_aprox)

  for (feature in DERIVABLE_FEATURES) {
    if (!feature %in% names(df)) next
    values <- to_numeric_general(df[[feature]])
    df[[paste0(feature, "_delta_1t")]] <- values - lag_n(values, 1)
    df[[paste0(feature, "_delta_yoy")]] <- values - lag_n(values, 4)
  }

  df
}

usable_feature <- function(df, feature, min_rows) {
  if (!feature %in% names(df)) return(FALSE)
  values <- to_numeric_general(df[[feature]])
  valid <- !is.na(values)
  if (sum(valid) < min_rows) return(FALSE)
  sd(values[valid]) > 0
}

prepare_model_df <- function(df, target, raw_target, ibov_target, features) {
  required <- c(target, raw_target, ibov_target, features)
  complete <- complete.cases(df[, required, drop = FALSE])
  out <- df[complete, ]
  rownames(out) <- NULL
  out
}

# -------------------------------------------------------------------------
# Modelagem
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

  if (ncol(train_x) == 1) {
    train_x[[GLMNET_DUMMY_FEATURE]] <- 0
    other_x[[GLMNET_DUMMY_FEATURE]] <- 0
  }

  medians <- vapply(train_x, function(col) median(col, na.rm = TRUE), numeric(1))
  model_features <- names(train_x)
  for (feature in model_features) {
    train_x[[feature]][is.na(train_x[[feature]])] <- medians[[feature]]
    other_x[[feature]][is.na(other_x[[feature]])] <- medians[[feature]]
  }

  means <- vapply(train_x, mean, numeric(1))
  sds <- vapply(train_x, sd, numeric(1))
  sds[is.na(sds) | sds == 0] <- 1

  list(
    x_train = scale(as.matrix(train_x), center = means, scale = sds),
    x_other = scale(as.matrix(other_x), center = means, scale = sds),
    features = model_features,
    medians = medians,
    means = means,
    sds = sds
  )
}

standardize_with_params <- function(df, features, medians, means, sds) {
  x <- data.frame(row.names = seq_len(nrow(df)))
  for (feature in features) {
    if (feature == GLMNET_DUMMY_FEATURE) {
      x[[feature]] <- 0
    } else {
      x[[feature]] <- to_numeric_general(df[[feature]])
    }
  }
  for (feature in features) x[[feature]][is.na(x[[feature]])] <- medians[[feature]]
  scale(as.matrix(x), center = means, scale = sds)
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

fit_final_model <- function(model_name, train_df, target, features, lambda, l1_ratio) {
  prep <- preprocess_fit(train_df, train_df, features)
  y_train <- to_numeric_general(train_df[[target]])
  model <- fit_glmnet_once(prep$x_train, y_train, lambda, l1_ratio)
  list(
    model_name = model_name,
    model = model,
    lambda = lambda,
    l1_ratio = l1_ratio,
    features = prep$features,
    medians = prep$medians,
    means = prep$means,
    sds = prep$sds
  )
}

predict_final <- function(fit, df) {
  x <- standardize_with_params(df, fit$features, fit$medians, fit$means, fit$sds)
  as.numeric(predict(fit$model, newx = x, s = fit$lambda))
}

evaluate_predictions <- function(model_name, test_df, target, raw_target, ibov_target, y_pred) {
  y_true <- to_numeric_general(test_df[[target]])
  raw_ret <- to_numeric_general(test_df[[raw_target]])
  ibov_ret <- to_numeric_general(test_df[[ibov_target]])
  choose_weg <- y_pred > 0
  strat_ret <- ifelse(choose_weg, raw_ret, ibov_ret)

  data.frame(
    modelo = model_name,
    n_teste = nrow(test_df),
    mae = mae(y_true, y_pred),
    rmse = rmse(y_true, y_pred),
    r2 = r2_score(y_true, y_pred),
    acuracia_direcional = directional_accuracy(y_true, y_pred),
    retorno_medio_estrategia = mean(strat_ret, na.rm = TRUE),
    retorno_medio_wege3 = mean(raw_ret, na.rm = TRUE),
    retorno_medio_ibov = mean(ibov_ret, na.rm = TRUE),
    excesso_medio_wege3_vs_ibov = mean(raw_ret - ibov_ret, na.rm = TRUE),
    pct_sinais_wege3 = mean(choose_weg, na.rm = TRUE),
    limiar_sinal = 0,
    stringsAsFactors = FALSE
  )
}

run_walk_forward_model <- function(model_name, grid, model_df, target, raw_target,
                                   ibov_target, features, min_train) {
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

  test_df <- model_df[pred_index, ]
  metrics <- evaluate_predictions(model_name, test_df, target, raw_target, ibov_target, preds)
  metrics$param_lambda_mediana <- median(lambdas, na.rm = TRUE)
  metrics$param_l1_ratio_mediana <- median(l1_ratios, na.rm = TRUE)
  metrics
}

empty_metric_row <- function(featureset, scenario, added_feature, n_features, n_modelagem,
                             model_name, error_message) {
  data.frame(
    featureset = featureset,
    scenario = scenario,
    variavel_adicionada = added_feature,
    n_features = n_features,
    n_modelagem = n_modelagem,
    modelo = model_name,
    n_teste = NA_integer_,
    mae = NA_real_,
    rmse = NA_real_,
    r2 = NA_real_,
    acuracia_direcional = NA_real_,
    retorno_medio_estrategia = NA_real_,
    retorno_medio_wege3 = NA_real_,
    retorno_medio_ibov = NA_real_,
    excesso_medio_wege3_vs_ibov = NA_real_,
    pct_sinais_wege3 = NA_real_,
    limiar_sinal = 0,
    param_lambda_mediana = NA_real_,
    param_l1_ratio_mediana = NA_real_,
    erro = error_message,
    stringsAsFactors = FALSE
  )
}

run_feature_set_models <- function(model_df, target, raw_target, ibov_target, features,
                                   min_train, featureset, scenario, added_feature) {
  grids <- model_grids()
  rows <- data.frame()

  if (nrow(model_df) <= min_train + 3) {
    for (model_name in names(grids)) {
      rows <- rbind(rows, empty_metric_row(
        featureset, scenario, added_feature, length(features), nrow(model_df),
        model_name, "Amostra insuficiente para walk-forward"
      ))
    }
    return(rows)
  }

  for (model_name in names(grids)) {
    cat(sprintf("  - %s | %s | %s\n", scenario, added_feature, model_name))
    metric <- tryCatch(
      run_walk_forward_model(
        model_name, grids[[model_name]], model_df, target, raw_target,
        ibov_target, features, min_train
      ),
      error = function(e) e
    )

    if (inherits(metric, "error")) {
      rows <- rbind(rows, empty_metric_row(
        featureset, scenario, added_feature, length(features), nrow(model_df),
        model_name, metric$message
      ))
    } else {
      metric$featureset <- featureset
      metric$scenario <- scenario
      metric$variavel_adicionada <- added_feature
      metric$n_features <- length(features)
      metric$n_modelagem <- nrow(model_df)
      metric$erro <- NA_character_
      metric <- metric[, c(
        "featureset", "scenario", "variavel_adicionada", "n_features", "n_modelagem",
        "modelo", "n_teste", "mae", "rmse", "r2", "acuracia_direcional",
        "retorno_medio_estrategia", "retorno_medio_wege3", "retorno_medio_ibov",
        "excesso_medio_wege3_vs_ibov", "pct_sinais_wege3", "limiar_sinal",
        "param_lambda_mediana", "param_l1_ratio_mediana", "erro"
      )]
      rows <- rbind(rows, metric)
    }
  }

  rows
}

calculate_deltas <- function(base_rows, plus_rows) {
  ok_base <- is.na(base_rows$erro)
  ok_plus <- is.na(plus_rows$erro)
  merged <- merge(
    base_rows[ok_base, ],
    plus_rows[ok_plus, ],
    by = c("modelo", "variavel_adicionada"),
    suffixes = c("_baseline", "_plus")
  )

  if (nrow(merged) == 0) return(data.frame())

  data.frame(
    variavel = merged$variavel_adicionada,
    modelo = merged$modelo,
    n_modelagem = merged$n_modelagem_plus,
    n_teste = merged$n_teste_plus,
    n_features_baseline = merged$n_features_baseline,
    n_features_plus = merged$n_features_plus,
    acc_baseline = merged$acuracia_direcional_baseline,
    acc_plus = merged$acuracia_direcional_plus,
    delta_acuracia_direcional = merged$acuracia_direcional_plus - merged$acuracia_direcional_baseline,
    rmse_baseline = merged$rmse_baseline,
    rmse_plus = merged$rmse_plus,
    delta_rmse_reducao = merged$rmse_baseline - merged$rmse_plus,
    mae_baseline = merged$mae_baseline,
    mae_plus = merged$mae_plus,
    delta_mae_reducao = merged$mae_baseline - merged$mae_plus,
    r2_baseline = merged$r2_baseline,
    r2_plus = merged$r2_plus,
    delta_r2 = merged$r2_plus - merged$r2_baseline,
    retorno_estrategia_baseline = merged$retorno_medio_estrategia_baseline,
    retorno_estrategia_plus = merged$retorno_medio_estrategia_plus,
    delta_retorno_medio_estrategia =
      merged$retorno_medio_estrategia_plus - merged$retorno_medio_estrategia_baseline,
    pct_sinais_wege3_baseline = merged$pct_sinais_wege3_baseline,
    pct_sinais_wege3_plus = merged$pct_sinais_wege3_plus,
    stringsAsFactors = FALSE
  )
}

rank_variables <- function(deltas) {
  if (nrow(deltas) == 0) return(data.frame())

  agg_mean <- aggregate(
    cbind(
      delta_acuracia_direcional,
      delta_rmse_reducao,
      delta_mae_reducao,
      delta_r2,
      delta_retorno_medio_estrategia
    ) ~ variavel,
    data = deltas,
    FUN = mean,
    na.rm = TRUE
  )

  agg_sum <- aggregate(
    cbind(
      melhora_acuracia = delta_acuracia_direcional > 0,
      melhora_rmse = delta_rmse_reducao > 0,
      melhora_retorno = delta_retorno_medio_estrategia > 0
    ) ~ variavel,
    data = deltas,
    FUN = sum,
    na.rm = TRUE
  )

  ranking <- merge(agg_mean, agg_sum, by = "variavel", all.x = TRUE)
  ranking$n_modelos_testados <- as.integer(table(deltas$variavel)[ranking$variavel])

  ranking$score_mvp <- 100 * ranking$delta_acuracia_direcional +
    100 * ranking$delta_retorno_medio_estrategia +
    10 * ranking$delta_r2 +
    10 * ranking$delta_rmse_reducao

  ranking <- ranking[order(
    -ranking$delta_acuracia_direcional,
    -ranking$delta_retorno_medio_estrategia,
    -ranking$delta_rmse_reducao,
    -ranking$score_mvp
  ), ]
  rownames(ranking) <- NULL
  ranking
}

make_report <- function(path, args, target, raw_target, ibov_target, baseline_features,
                        candidate_pool, ranking, reference_metrics) {
  top <- head(ranking, 15)

  lines <- c(
    "# Torneio de variaveis novas - MVP WEG/WEGE3",
    "",
    "## Objetivo",
    "",
    "Avaliar quais variaveis melhoram o poder preditivo dos modelos iniciais ridge, lasso e elastic net.",
    "O teste principal compara `baseline_occam` contra `baseline_occam + variavel`, usando a mesma amostra para cada comparacao.",
    "",
    "## Configuracao",
    "",
    paste0("- Dataset: `", normalizePath(args$dataset, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Ibovespa: `", normalizePath(args$ibov_csv, winslash = "/", mustWork = FALSE), "`"),
    paste0("- Target usado: `", target, "`"),
    paste0("- Retorno bruto WEGE3 usado no backtest: `", raw_target, "`"),
    paste0("- Retorno Ibovespa usado no backtest: `", ibov_target, "`"),
    paste0("- Horizonte aproximado: ", args$horizon_quarters, " trimestre(s) evento-a-evento"),
    paste0("- Minimo inicial de treino: ", args$min_train, " observacoes"),
    "- Threshold do torneio: 0. Isso evita que a qualidade da variavel seja confundida com otimizacao de threshold em amostra pequena.",
    "",
    "## Baseline Occam",
    "",
    paste0("- `", baseline_features, "`"),
    "",
    "## Ranking das variaveis",
    "",
    "| Rank | Variavel | Delta acc. media | Delta retorno medio | Reducao RMSE | Delta R2 | Modelos com melhora de acc. |",
    "|---:|---|---:|---:|---:|---:|---:|"
  )

  if (nrow(top) > 0) {
    for (i in seq_len(nrow(top))) {
      lines <- c(lines, sprintf(
        "| %d | `%s` | %.2fp.p. | %.2fp.p. | %.4f | %.4f | %d |",
        i,
        top$variavel[[i]],
        100 * top$delta_acuracia_direcional[[i]],
        100 * top$delta_retorno_medio_estrategia[[i]],
        top$delta_rmse_reducao[[i]],
        top$delta_r2[[i]],
        top$melhora_acuracia[[i]]
      ))
    }
  } else {
    lines <- c(lines, "| - | Sem ranking valido | - | - | - | - | - |")
  }

  lines <- c(
    lines,
    "",
    "## Leituras recomendadas",
    "",
    "- Priorizar variaveis que melhoram acuracia, retorno medio e RMSE ao mesmo tempo.",
    "- Desconfiar de variaveis que melhoram apenas um modelo ou apenas retorno, mas pioram erro e estabilidade.",
    "- Usar o ranking como filtro inicial, nao como prova estatistica definitiva, porque a amostra e pequena.",
    "- Depois do torneio, montar uma especificacao final com 4 a 6 variaveis economicamente defensaveis.",
    "",
    "## Arquivos gerados",
    "",
    "- `metricas_todos_cenarios.csv`: metricas de todos os testes.",
    "- `deltas_variaveis_por_modelo.csv`: ganho/perda de cada variavel contra o baseline pareado.",
    "- `ranking_variaveis.csv`: ranking agregado das variaveis.",
    "",
    "## Metricas de referencia",
    "",
    "| Featureset | Modelo | Acc. direcional | RMSE | Retorno medio estrategia |",
    "|---|---|---:|---:|---:|"
  )

  ref_ok <- reference_metrics[is.na(reference_metrics$erro), ]
  if (nrow(ref_ok) > 0) {
    for (i in seq_len(nrow(ref_ok))) {
      lines <- c(lines, sprintf(
        "| `%s` | %s | %.1f%% | %.4f | %.1f%% |",
        ref_ok$featureset[[i]],
        ref_ok$modelo[[i]],
        100 * ref_ok$acuracia_direcional[[i]],
        ref_ok$rmse[[i]],
        100 * ref_ok$retorno_medio_estrategia[[i]]
      ))
    }
  }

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
  if (TARGET_RAW_252 %in% names(base)) base[[TARGET_RAW_252]] <- to_numeric_general(base[[TARGET_RAW_252]])
  base <- base[order(base$data_preco_ref), ]

  ibov <- load_ibov_monthly(ibov_path)
  data <- add_ibov_benchmark(base, ibov)
  data <- add_receita_yoy(data)
  data <- add_derived_features(data)
  data <- add_event_targets(data, args$horizon_quarters)

  raw_target <- attr(data, "target_raw_col")
  ibov_target <- attr(data, "target_ibov_col")
  excess_target <- attr(data, "target_excess_col")
  target <- ifelse(args$target_mode == "excess", excess_target, raw_target)

  numeric_cols <- unique(c(
    raw_target,
    ibov_target,
    excess_target,
    CURRENT_MVP_FEATURES,
    EXTRA_LEVEL_FEATURES,
    NEW_LEVEL_FEATURES,
    NEW_DERIVED_FEATURES,
    names(data)[grepl("_delta_1t$|_delta_yoy$|_rel_ibov$", names(data))]
  ))
  for (col in numeric_cols) {
    if (col %in% names(data)) data[[col]] <- to_numeric_general(data[[col]])
  }

  min_rows <- args$min_train + 4
  level_candidates <- unique(c(CURRENT_MVP_FEATURES, EXTRA_LEVEL_FEATURES, NEW_LEVEL_FEATURES))
  derived_candidates <- unique(c(
    NEW_DERIVED_FEATURES,
    names(data)[grepl("_delta_1t$|_delta_yoy$|_rel_ibov$", names(data))]
  ))
  candidate_pool <- unique(c(level_candidates, derived_candidates))
  candidate_pool <- candidate_pool[
    vapply(candidate_pool, function(x) usable_feature(data, x, min_rows), logical(1))
  ]

  baseline_features <- OCCAM_BASELINE[OCCAM_BASELINE %in% candidate_pool]
  if (length(baseline_features) < 3) {
    stop("Baseline Occam ficou com menos de 3 variaveis validas. Verifique a base.")
  }

  candidates_to_add <- setdiff(candidate_pool, baseline_features)
  if (args$candidate_scope == "new") {
    candidates_to_add <- candidates_to_add[vapply(candidates_to_add, is_new_feature, logical(1))]
  }
  if (!is.na(args$max_candidates)) {
    candidates_to_add <- head(candidates_to_add, args$max_candidates)
  }
  single_candidates <- if (args$candidate_scope == "new") candidates_to_add else candidate_pool

  cat(sprintf("Target: %s\n", target))
  cat(sprintf("Baseline: %s\n", paste(baseline_features, collapse = ", ")))
  cat(sprintf("Escopo de candidatas: %s\n", args$candidate_scope))
  cat(sprintf("Variaveis candidatas para baseline + feature: %d\n", length(candidates_to_add)))

  all_metrics <- data.frame()
  all_deltas <- data.frame()

  cat("\nRodando baseline Occam de referencia...\n")
  baseline_df <- prepare_model_df(data, target, raw_target, ibov_target, baseline_features)
  baseline_reference <- run_feature_set_models(
    baseline_df, target, raw_target, ibov_target, baseline_features,
    args$min_train, "baseline_occam", "baseline_occam", "nenhuma"
  )
  all_metrics <- rbind(all_metrics, baseline_reference)

  current_features <- CURRENT_MVP_FEATURES[CURRENT_MVP_FEATURES %in% candidate_pool]
  if (length(current_features) >= 3) {
    cat("\nRodando features atuais do MVP como referencia...\n")
    current_df <- prepare_model_df(data, target, raw_target, ibov_target, current_features)
    current_reference <- run_feature_set_models(
      current_df, target, raw_target, ibov_target, current_features,
      args$min_train, "mvp_atual", "full_current_mvp", "todas_mvp_atual"
    )
    all_metrics <- rbind(all_metrics, current_reference)
  }

  cat("\nRodando variaveis isoladas...\n")
  for (feature in single_candidates) {
    single_df <- prepare_model_df(data, target, raw_target, ibov_target, feature)
    single_rows <- run_feature_set_models(
      single_df, target, raw_target, ibov_target, feature,
      args$min_train, paste0("single__", feature), "single_feature", feature
    )
    all_metrics <- rbind(all_metrics, single_rows)
  }

  cat("\nRodando baseline + variavel candidata...\n")
  for (feature in candidates_to_add) {
    feature_set <- unique(c(baseline_features, feature))
    matched_df <- prepare_model_df(data, target, raw_target, ibov_target, feature_set)

    matched_baseline <- run_feature_set_models(
      matched_df, target, raw_target, ibov_target, baseline_features,
      args$min_train, paste0("baseline_matched__", feature),
      "baseline_matched", feature
    )

    plus_rows <- run_feature_set_models(
      matched_df, target, raw_target, ibov_target, feature_set,
      args$min_train, paste0("baseline_plus__", feature),
      "baseline_plus_feature", feature
    )

    all_metrics <- rbind(all_metrics, matched_baseline, plus_rows)
    all_deltas <- rbind(all_deltas, calculate_deltas(matched_baseline, plus_rows))
  }

  ranking <- rank_variables(all_deltas)

  write.csv(all_metrics, file.path(output_dir, "metricas_todos_cenarios.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(all_deltas, file.path(output_dir, "deltas_variaveis_por_modelo.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")
  write.csv(ranking, file.path(output_dir, "ranking_variaveis.csv"),
            row.names = FALSE, fileEncoding = "UTF-8")

  make_report(
    file.path(output_dir, "relatorio_torneio_variaveis_novas.md"),
    args, target, raw_target, ibov_target, baseline_features, candidate_pool,
    ranking, all_metrics[all_metrics$scenario %in% c("baseline_occam", "full_current_mvp"), ]
  )

  cat("\nTop variaveis por ganho medio de acuracia:\n")
  if (nrow(ranking) > 0) {
    print(head(ranking[, c(
      "variavel",
      "delta_acuracia_direcional",
      "delta_retorno_medio_estrategia",
      "delta_rmse_reducao",
      "melhora_acuracia"
    )], 10))
  } else {
    cat("Nenhuma variavel gerou ranking valido.\n")
  }

  cat("\nOutputs gravados em:", output_dir, "\n")
}

main()
