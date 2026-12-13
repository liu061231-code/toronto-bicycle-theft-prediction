# Produce a forward annual forecast after a complete-year data refresh.
# Usage: STAT3888_END_YEAR=2026 Rscript src/forecast_next_year.R 2026

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !grepl("^[0-9]{4}$", args[[1]])) {
  stop("Usage: Rscript src/forecast_next_year.R COMPLETE_YEAR (four digits)")
}
complete_year <- as.integer(args[[1]])
all_args <- commandArgs(trailingOnly = FALSE)
file_arg <- all_args[grepl("^--file=", all_args)]
script_path <- normalizePath(gsub("~+~", " ", sub("^--file=", "", file_arg[[1]]), fixed = TRUE))
ROOT <- normalizePath(file.path(dirname(script_path), ".."), mustWork = TRUE)

source(file.path(ROOT, "src", "config.R"))
source(file.path(ROOT, "src", "prepare_data.R"))
source(file.path(ROOT, "src", "features.R"))
source(file.path(ROOT, "src", "validation.R"))
source(file.path(ROOT, "src", "models.R"))
source(file.path(ROOT, "src", "artifacts.R"))
if (!identical(END_YEAR, complete_year)) stop("Set STAT3888_END_YEAR to COMPLETE_YEAR before running this script")

paths <- project_paths(ROOT)
ensure_packages()
summary_path <- file.path(paths$table_dir, "backtest_summary.csv")
manifest_path <- file.path(ROOT, "output", "run_manifest.json")
if (!file.exists(summary_path) || !file.exists(manifest_path)) {
  stop("Run src/run_pipeline.R before annual forecasting")
}
raw <- read_bicycle(paths$raw_data)
check_occurrence_coverage(raw, complete_year)
data_hash <- digest_file(paths$raw_data)
reference_hash <- digest_file(paths$reference_coordinates)
run <- jsonlite::read_json(manifest_path, simplifyVector = TRUE)
summary <- readr::read_csv(summary_path, show_col_types = FALSE)
chosen <- summary |>
  dplyr::filter(task_horizon == 12, selected)
if (nrow(chosen) != 1L) stop("Expected exactly one selected annual model")
if (!identical(run$retrospective_year, complete_year) ||
    !identical(run$data_hash, data_hash) ||
    !identical(run$reference_hash, reference_hash) ||
    !identical(run$summary_hash, digest_file(summary_path)) ||
    !identical(run$selected_h12, chosen$model)) {
  stop("Stale or inconsistent model selection; rerun src/run_pipeline.R for these inputs")
}

train <- make_monthly_panel(raw, load_reference_coordinates(paths$reference_coordinates))$panel
# Respect the backtest even if an untuned baseline wins. Only refit a
# hyperparameter for the two candidates that actually tuned one.
lambda <- NA_real_
lambda_grid <- exp(seq(log(4), log(1e-4), length.out = 14))
if (identical(chosen$model, "Basis Ridge (tuned)")) {
  lambda <- tune_lambda_time_cv(
    train, lambda_grid, model_ridge_log, path_model = ridge_log_path_model
  )$best_lambda
} else if (identical(chosen$model, "Poisson (area, tuned)")) {
  factory <- function(lambda) model_poisson_glm(alpha = 0, lambda = lambda, with_area = TRUE)
  lambda <- tune_lambda_time_cv(
    train, lambda_grid, factory, path_model = poisson_path_model(alpha = 0, with_area = TRUE)
  )$best_lambda
} else if (identical(chosen$model, "Poisson (compact)")) {
  lambda <- 0.01 # fixed by the comparator in run_pipeline.R
}
artifact <- fit_artifact(
  train, chosen$model, lambda, data_hash = data_hash,
  reference_hash = reference_hash, intended_horizons = 12L
)

target_year <- complete_year + 1L
future <- forecast_from_artifact(artifact, 12L) |>
  dplyr::transmute(
    model_id = artifact$model_id, training_cutoff = artifact$training_cutoff,
    lambda = artifact$lambda, data_hash = artifact$data_hash,
    reference_hash = artifact$reference_hash, month, neighborhood, lon, lat, predicted
  )

dir.create(paths$model_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(file.path(ROOT, "output", "forecasts"), recursive = TRUE, showWarnings = FALSE)
slug <- gsub("[^A-Za-z0-9]+", "_", tolower(chosen$model))
artifact_path <- file.path(paths$model_dir, paste0("forecast_", target_year, "_", slug, ".rds"))
save_artifact(artifact, artifact_path)
forecast_path <- file.path(ROOT, "output", "forecasts", paste0("forecast_", target_year, ".csv"))
readr::write_csv(future, forecast_path)
manifest <- list(schema_version = 1, complete_year = complete_year, target_year = target_year, model_id = chosen$model, lambda = artifact$lambda, training_cutoff = artifact$training_cutoff, data_hash = artifact$data_hash, reference_hash = artifact$reference_hash, rows = nrow(future))
jsonlite::write_json(manifest, file.path(ROOT, "output", "forecasts", paste0("forecast_", target_year, "_manifest.json")), pretty = TRUE, auto_unbox = TRUE, na = "null")
message("Wrote annual forecast: ", forecast_path)
