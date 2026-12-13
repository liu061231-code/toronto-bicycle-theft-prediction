# Toronto Bicycle Theft Prediction

A spatio-temporal machine learning project that forecasts monthly published
bicycle-theft record counts across Toronto neighbourhoods, combining temporal
modelling, seasonal harmonics, and radial-basis-function spatial smoothing —
plus a descriptive hourly hotspot analysis that explores when and where thefts
concentrate within the day.

> This project began as a STAT3888 spatio-temporal data science course
> assignment and was extended into a reproducible research portfolio project.
> See the [bilingual project introduction](docs/project_introduction.md) for
> the full story, methodology, limitations, and research framing.

## At a glance

- **Next month:** in the [archived backtests](output/tables/backtest_summary.csv),
  penalised Poisson reduced mean fold RMSE from 2.310 to 1.563 versus using
  the same month a year earlier (32.3% lower across 12 origins in 2024).
  It also overpredicted totals by 17.0% on average; it did not minimise MAE.
- **Next twelve months:** ridge and seasonal naive were within 1% on RMSE
  across six annual origins. Ridge won the MAE tie-break (1.38 vs 1.46).
- **Interpretation:** these are historical, snapshot-specific results, not
  a live forecast or a performance claim for a fresh refit. See the
  [model card](MODEL_CARD.md) and [reproduction steps](#reproducibility).

## Overview

This repository builds a predictive model for **monthly bicycle-theft record
rows per neighbourhood** in the City of Toronto over 2014–2025. The data are a
balanced panel (141 neighbourhood units × 144 months) with strong temporal
autocorrelation, a pronounced annual cycle, and heavy over-dispersion in the
count target. The goal is a model that generalises to *unseen future months*
rather than one that merely fits the past.

The panel has 140 named neighbourhoods plus one `NSA` ("Not Specified Area")
bucket that the publisher uses for records with no known location. `NSA` is
treated as an *unknown area*: it is retained for count reconciliation but
excluded from all spatial features (its coordinates are missing/zero and would
otherwise distort the spatial scale ~65×). See `data_dictionary.md` for the full
counting and geography calibre.

The project originated as a hands-on exercise in a spatio-temporal data science
course, and has since been reworked into a standalone predictive-modelling
project: a rigorous time-aware validation strategy, fair baseline and
multi-model comparison, nested chronological hyperparameter tuning, and
interpretable diagnostics. The dataset was subsequently refreshed from the
official open-data source (40,583 raw rows; 40,524 retained from 2014 onwards),
which extended the study period through 2025 and unlocked two new signal
fields — **hour of day** and **premises type** — used in the hotspot analysis.

Model selection is driven by **predeclared rolling-origin backtests** over two
separate forecast tasks — horizon 1 (predict next month) and horizon 12
(predict next year) — not by any single held-out year. Under that protocol the
two tasks select different models: the ridge-penalised Poisson regression wins
the monthly-updating task, while the ridge-on-log model wins the annual-ahead
task (see Model Comparison). Calendar 2025 is kept as a repeatedly-viewed
*retrospective* window and plays no role in selection.

## Project architecture

```mermaid
flowchart LR
    A[Official Toronto Police<br/>open-data snapshot] --> B[scripts/download_data.py<br/>ArcGIS pagination + ID completeness]
    B --> C[scripts/convert_data.py<br/>schema checks + staged conversion]
    C --> D[data/raw/bicycle.csv<br/>and bicycle_enhanced.csv]
    D --> E[src/prepare_data.R<br/>audit + monthly panel]
    R[data/reference/<br/>neighborhood_coordinates.csv] --> E
    E --> F[src/features.R<br/>time, season, spatial, context features]
    F --> G[src/validation.R + src/backtest.R<br/>chronological folds]
    G --> H[src/models.R<br/>baselines, Ridge, Poisson, NB]
    H --> I[src/run_pipeline.R<br/>horizon-specific selection]
    I --> J[output/tables/<br/>backtests, predictions, diagnostics]
    I --> K[output/models/<br/>RDS + provenance metadata]
    K --> L[src/predict.R<br/>future forecast from cutoff]
    D --> M[src/hotspot_analysis.R<br/>descriptive hourly analysis]
    M --> N[output/figures/<br/>hour and premises plots]
    style A fill:#e8f1f5,stroke:#1b4965
    style I fill:#fff3cd,stroke:#b7791f
    style K fill:#e6f4ea,stroke:#2f855a
```

## Research journey and improvement loop

```mermaid
flowchart TD
    A[STAT3888 course assignment<br/>initial spatio-temporal model] --> B[Initial panel and baseline models]
    B --> C[Audit the score and data-generating process]
    C --> D{What can leak<br/>or mislead?}
    D --> E[Future-derived coordinates]
    D --> F[Random / unfair validation]
    D --> G[Ambiguous record and late-reporting fields]
    E --> H[Frozen training-period coordinate reference]
    F --> I[Nested chronological tuning<br/>horizon 1 and horizon 12]
    G --> J[Source IDs, report dates,<br/>download and conversion manifests]
    H --> K[Refresh official data and<br/>add hour/premises fields]
    I --> K
    J --> K
    K --> L[Compare Ridge, penalised Poisson,<br/>NB and transparent baselines]
    L --> M[Save model artifacts,<br/>hashes, tests and figures]
    M --> N[GitHub research portfolio<br/>with explicit limitations]
```

## Problem Definition

- **Task type**: supervised regression (count prediction).
- **Prediction target**: `theft_count` — the number of published record rows
  for a given neighbourhood and occurrence month. Repeated event IDs mean this
  is not yet verified as a count of distinct cases or bicycles.
- **Features**: temporal position (month index), calendar month (seasonality),
  neighbourhood identity and centroid coordinates (spatial structure), and
  neighbourhood-level context (historical share of outdoor and commercial
  thefts, learned from training data only).
- **Evaluation objective**: minimise out-of-sample prediction error on future
  months, measured by MAE, RMSE, and R². Because the target is a skewed count,
  MAE is emphasised alongside RMSE.

## Dataset

- **Source**: [Toronto Police Service — Bicycle Thefts Open Data](https://data.torontopolice.on.ca/datasets/TorontoPS::bicycle-thefts-open-data)
  (also listed on the [City of Toronto Open Data Portal](https://open.toronto.ca/dataset/bicycle-thefts/)). Individual incident
  records with occurrence date, neighbourhood, cost, premises type, and
  coordinates. Location coordinates are deliberately offset to the nearest road
  intersection by the publisher for privacy; all analysis is therefore at
  neighbourhood, not address, granularity.
- **Archived data**: 40,524 retained rows (2014 through June 2026) → 20,304 neighbourhood-month
  observations (141 neighbourhood units × 144 months, 2014-01 to 2025-12;
  140 named neighbourhoods + the `NSA` unknown area).
- **Key variables**: `date`, `neighborhood`, `bike_cost`, `location`
  (premises category), `long`/`lat` (neighbourhood centroid), plus `hour` and
  `premises_type` from the official feed (used in the hotspot analysis).
- **Target**: `theft_count` (monthly count per neighbourhood).

The raw CSV is not redistributed in this repository. To reproduce, run
`scripts/download_data.py` followed by `scripts/convert_data.py`, which fetch
the current official dataset and convert it to the two files the pipeline
expects under `data/raw/`:

- `bicycle.csv` — schema used by the monthly model, including `objectid`,
  `event_unique_id`, occurrence/report dates and the modelling fields;
- `bicycle_enhanced.csv` — additional fields (`hour`, `premises_type`,
  `location_type`, `division`) used by the hourly hotspot analysis.

## Data Preparation

- **Schema validation**: the raw CSV is checked for the required columns.
- **Aggregation**: incidents are aggregated into monthly counts per
  neighbourhood; months with no thefts are filled with zero so every
  neighbourhood has a complete 144-month series (balanced panel). The
  in-progress 2026 records are excluded so the panel stays balanced.
- **Availability**: converted files retain occurrence and report dates.
  `records_as_of()` can exclude records reported after a chosen cutoff. Because
  the repository has one current snapshot rather than historical snapshots,
  this is an availability filter, not a complete reconstruction of past data
  revisions.
- **Data-quality audit**: the pipeline reports missing cells, exact duplicate
  rows, quarter-field inconsistencies, implausible `bike_cost` values, and the
  number of unknown-area (`NSA`) and zero-coordinate records.
- **Coordinates**: neighbourhood centroids come from a **frozen reference
  table** (`data/reference/neighborhood_coordinates.csv`), built once from the
  2014–2017 initial training window as the median of *valid* incident coordinates
  per neighbourhood and frozen thereafter. It is a versioned training-period
  estimate, rather than an official geographic centroid. This
  removes a subtle leakage channel: recomputing centroids from the full raw
  file would let future incidents move the spatial features of past training
  months. Records in the `NSA` unknown area (which carry zero/missing
  coordinates) are excluded from the spatial basis so a synthetic `(0,0)`
  point cannot inflate the spatial scale.

## Exploratory Data Analysis

Key findings that motivated the modelling choices:

1. **Strong seasonality**: thefts peak in the warmer months and drop sharply in
   winter, with a clear annual cycle (lag-12 autocorrelation ≈ 0.85).
2. **Strong temporal autocorrelation**: month-to-month persistence is high
   (lag-1 autocorrelation ≈ 0.83), ruling out random train/test splits.
3. **Heavy over-dispersion**: the target's variance-to-mean ratio is ≈ 12.8,
   far above the Poisson assumption of 1, and ~55% of observations are zero.
4. **Clear spatial hotspots**: a small number of neighbourhoods (e.g. the
   waterfront and downtown corridors) account for a disproportionate share of
   thefts.
5. **A sustained citywide decline**: thefts peaked in 2018 (~3,990/year) and
   have fallen every year since, reaching ~2,125 in 2025 — a decade low. This
   structural drift directly affects how well any historically-trained model
   can predict the latest year (see Error Analysis).

## Validation Strategy

This is the most important design decision in the project.

The panel has **temporal dependence** (high autocorrelation and annual
periodicity) and **spatial dependence** (persistent neighbourhood-level
differences). A random `train_test_split` would leak future observations into
training and inflate scores, so the project uses a purely chronological scheme.

**Two separate forecast tasks** are evaluated, and never merged into one
conclusion:

- **Horizon 1 (monthly updating)** — each origin refits on all prior months
  and predicts the next month. Twelve monthly rolling origins cover calendar
  2024 (the last year of the training span), sampling every season.
- **Horizon 12 (annual planning)** — each origin refits on all prior months
  and predicts the next 12 months at once. Six expanding annual origins cover
  2019–2024.

**Hyperparameter tuning is nested and chronological**: for every outer origin,
each tuned model's λ is selected by expanding-window *inner* folds inside that
origin's training window only (same 14-point λ grid for every tuned model,
RMSE primary metric, tie-break = strongest regularisation within 1% of the best
RMSE). No random K-fold is used anywhere; the full per-origin tuning trail is
saved to `output/tables/tuning_traces.csv`.

**Model-selection rule (predeclared)**:

> Primary metric: mean outer-fold RMSE, per horizon.
> Among models tied for best mean RMSE or less than 1% above it, choose
> the lowest mean MAE.
> Break exact MAE ties by lower mean RMSE, then alphabetical model name.
> Selection is made per horizon; if the horizons disagree, both selections are
> reported — no global champion is forced.
> 2025 retrospective scores are descriptive and do not change selection.

**Retrospective window**: calendar year **2025** is held out from all training
and tuning. It has, however, been *viewed repeatedly* across earlier diagnostic
rounds of this project, so its scores are reported as descriptive retrospective
evidence only — never as a "never touched" estimate and never as an input to
selection.

Crucially, the spline boundary knots, spatial centres, neighbourhood context
features, and all λ choices are **re-fit on each fold's training data only**,
so early folds do not silently assume knowledge of the full timeline (which
would otherwise cause explosive extrapolation and leakage).

## Baseline Models

Four simple baselines provide reference forecasts:

| Baseline | Description |
|---|---|
| Global mean | Predict the citywide mean theft count for every cell |
| Neighbourhood mean | Predict each neighbourhood's historical mean |
| Recent 12-mo mean | Predict each neighbourhood's mean over its most recent 12 training months |
| Seasonal naive | Same neighbourhood, same month one year earlier |

The seasonal naive baseline is again strong (test R² ≈ 0.62), underscoring how
much signal lives in the annual cycle. The recent-12-month mean is a realistic
deployment baseline that tracks the ongoing decline better than a full-history
mean (test R² 0.581).

## Models

Candidate models, all evaluated under the same rolling-origin backtests and
the same nested chronological tuning protocol:

- **Basis OLS (log)** — ordinary least squares on `log1p(theft_count)`.
- **Basis Ridge (tuned)** — ridge-regularised least squares on
  `log1p(theft_count)`; λ tuned per outer origin.
- **Poisson (compact)** — penalised Poisson regression (log link) on the compact
  basis (time + seasonality + spatial RBF, no neighbourhood one-hot).
- **Poisson (area, tuned)** — penalised Poisson with the full basis including
  the neighbourhood one-hot block; λ tuned per outer origin through the same
  grid, inner folds, metric and tie-break as the ridge model. A candidate
  count-mean model with a log link; it does **not** by itself resolve
  zero-inflation, and standard Poisson does not model over-dispersion.
- **Negative-binomial** — NB regression (`MASS::glm.nb`) on the compact basis to
  absorb over-dispersion.

The basis design matrix contains: temporal cubic B-splines, annual sine/cosine
harmonics, spatial radial basis functions over normalised coordinates,
neighbourhood one-hot indicators, and two neighbourhood-level context features
(historical outdoor/commercial theft shares learned from training data only).

## Model Comparison

Selection follows the predeclared rule (mean outer-fold RMSE per horizon;
tie-break mean MAE within 1%). Full per-fold results:
`output/tables/backtest_folds.csv`; summaries: `backtest_summary.csv`.

**Horizon 1 — monthly updating** (12 rolling origins over 2024):

| Model | mean MAE | mean RMSE (±sd) | mean R² | mean total bias | worst-fold RMSE |
|---|---:|---:|---:|---:|---:|
| **Poisson (area, tuned)** ✓ selected | **1.007** | **1.563 ± 0.499** | **0.744** | **+17.0%** | **2.354** |
| Basis Ridge (tuned) | 0.905 | 1.608 ± 0.567 | 0.738 | -4.0% | 2.869 |
| Basis OLS (log) | 0.906 | 1.612 ± 0.555 | 0.734 | -3.6% | 2.832 |
| Recent 12-mo mean | 1.115 | 2.067 ± 0.571 | 0.241 | +40.0% | 3.219 |
| Neighbourhood mean | 1.245 | 2.198 ± 0.581 | -0.036 | +64.4% | 3.285 |
| Seasonal naive | 1.233 | 2.310 ± 0.806 | 0.447 | +8.0% | 3.418 |
| Poisson (compact) | 1.417 | 2.512 ± 0.990 | 0.448 | +8.1% | 4.113 |
| Negative-binomial | 1.471 | 2.651 ± 1.156 | 0.377 | +16.8% | 4.444 |
| Global mean | 2.174 | 3.573 ± 1.191 | -0.196 | +64.4% | 5.916 |

**Horizon 12 — annual planning** (6 expanding annual origins, 2019–2024):

| Model | mean MAE | mean RMSE (±sd) | mean R² | mean total bias | worst-fold RMSE |
|---|---:|---:|---:|---:|---:|
| **Basis Ridge (tuned)** ✓ selected | **1.383** | **2.931 ± 0.795** | **0.613** | **-5.9%** | **3.852** |
| Seasonal naive | 1.455 | 2.930 ± 0.357 | 0.605 | +6.9% | 3.442 |
| Basis OLS (log) | 1.392 | 2.943 ± 0.776 | 0.609 | -4.6% | 3.836 |
| Neighbourhood mean | 1.553 | 3.098 ± 0.545 | 0.570 | +12.4% | 3.810 |
| Recent 12-mo mean | 1.530 | 3.101 ± 0.585 | 0.569 | +6.9% | 3.849 |
| Poisson (area, tuned) | 1.640 | 3.653 ± 2.265 | 0.271 | +11.1% | 7.873 |
| Global mean | 2.480 | 4.724 ± 0.682 | -0.005 | +12.4% | 5.820 |
| Poisson (compact) | 2.723 | 5.933 ± 5.113 | -1.438 | +58.8% | 16.349 |
| Negative-binomial | 3.823 | 8.861 ± 8.299 | -5.040 | +116.3% | 25.396 |

Reading of the two tables:

- **Horizon 1 selects the penalised Poisson** (RMSE 1.56 vs ridge 1.61, a 2.7%
  margin, above the 1% tie-break band). Monthly refitting lets its conditional-
  mean count link track the level closely.
- **Horizon 12 selects the tuned ridge-on-log**, via the tie-break over the
  seasonal naive baseline (both mean RMSEs round to 2.93, lower mean MAE 1.38 vs 1.46).
  On the annual task the ridge is far more stable fold-to-fold (sd 0.80 vs
  Poisson's 2.27; worst fold 3.85 vs 7.87).
- The two horizons therefore name **different** models; both are reported.

**Fairness note**: the count GLMs (`Poisson (compact)`, `Negative-binomial`)
use the compact feature set (time + seasonality + spatial RBF, *no*
neighbourhood one-hot) because unpenalised MLE cannot handle the rank-deficient
one-hot block — `glmnet` 5.0 also has no negative-binomial family, so NB uses
`MASS::glm.nb` and cannot be penalised. `Poisson (area, tuned)` closes that gap
with the one-hot block *plus a ridge penalty*, tuned under the identical
protocol as the ridge model (same grid, inner folds, metric, tie-break).

## Hourly Hotspot Analysis (operational extension)

The refreshed dataset includes `OCC_HOUR` and `PREMISES_TYPE`, which the
monthly panel discards. `src/hotspot_analysis.R` provides a descriptive view
of these fields for complete calendar years 2014–2025:

- **Highest recorded hours**: 18:00, 17:00 and 12:00 have the largest row
  counts in the frozen snapshot. These counts do not adjust for exposure,
  reporting behaviour or the number of bicycles present.
- **Premises mix shifts by time of day**: outdoor theft dominates during
  daylight and evening hours (~30–33% of thefts), while apartment/house theft
  dominates overnight (~56% combined between 00:00–05:00).

These patterns can motivate operational hypotheses, but this observational
analysis does not estimate the effect or cost effectiveness of patrol changes.

## Interpretation

- **Neighbourhood identity is the single most informative signal.** Models that
  omit neighbourhood fixed effects (`Poisson (compact)`, `Negative-binomial`)
  collapse (2025 retrospective R² 0.38 / 0.31), confirming that theft risk is strongly and
  persistently localised — this holds for count models too, not just linear ones.
- **Seasonality is the second key driver.** The seasonal naive baseline already
  reaches R² ≈ 0.62, and the model's sine/cosine harmonics capture the annual
  cycle cleanly.
- **The long-term trend is now explicitly downward** — captured by the
  B-splines, but a smooth trend cannot fully absorb a structural decline that
  steepens near the end of the training window.

## Error Analysis

Retrospective 2025 scores (descriptive only; models refit on 2014–2024, per
`output/tables/retrospective_2025.csv`):

| Model | MAE | RMSE | R² | total bias |
|---|---:|---:|---:|---:|
| Poisson (area, tuned) | 1.06 | 1.69 | 0.754 | **+28.9%** |
| Basis Ridge (tuned) | 0.83 | 1.98 | 0.661 | **−37.4%** |

- **Training-only back-transform corrections do not improve the annual
  backtest overall.** Across the six horizon-12 folds, naive Ridge has mean
  RMSE 2.931 and mean total bias −5.9%; log-normal and Duan-smearing
  corrections have RMSE 3.021/3.026 and bias +12.8%/+13.5%. Corrections help
  some under-predicted folds and harm over-predicted folds. The experiment in
  `output/tables/backtransform_corrections.csv` therefore rejects a simple
  global multiplicative correction and provides no causal decomposition of
  the 2025 gap.
- **Check aggregate bias as well as cell-level error.** In the archived 2025
  window, the ridge model predicted about 1,331 rows and Poisson about 2,739,
  against 2,125 observed rows.
- **Largest absolute errors occur at high-count cells**: the target is a
  skewed count, so absolute error grows with the magnitude of the true count.
- **The ridge model tends to smooth peaks** — extremely high months are
  under-predicted, a known limitation of shrinkage on the log target.
- **The Poisson model is the mirror image**: it tracks the level on the
  monthly task but overshoots the 2025 total by ~29%, and its horizon-12
  fold-to-fold variance is large (sd 2.27, worst fold 7.87) — see the
  Model Comparison tables.

*Calibration note*: any calibration parameter (e.g. a multiplicative correction
to fix the citywide total) must be learned from training data or a time-ordered
hold-out only, never fitted on the 2025 totals and then evaluated on the same
year.

## Limitations

- **Count distribution**: the target is zero-inflated and over-dispersed. The
  penalised Poisson model does not model zero-inflation explicitly, and the
  over-dispersed NB model is not yet competitive under a fair feature/tuning
  budget (glmnet 5.0 lacks a negative-binomial family, so NB cannot use the
  same penalised one-hot block). A penalised zero-inflated NB model is a natural
  future extension.
- **Location precision**: the publisher offsets coordinates to the nearest
  intersection for privacy; the analysis is valid at neighbourhood granularity
  but not at address level.
- **External covariates**: weather, population density, policing effort, and
  bike-infrastructure changes are absent from the dataset.
- **Late reporting and revisions**: occurrence-month backtests use the current
  snapshot. Report-date filtering is available, but exact historical database
  states require versioned snapshots that are not available here.
- **Repeatedly-viewed retrospective window**: the 2025 year has been reused
  across diagnostic rounds, so its scores are descriptive evidence, not a
  clean untouched hold-out. The rolling-origin backtests (not 2025) drive
  model selection.
- **Horizon-12 instability of the count model**: the penalised Poisson's
  annual-ahead errors vary widely across folds (RMSE sd 2.27, worst fold
  7.87), so the horizon-1 selection should not be extrapolated to annual
  planning use.
- **Structural decline**: theft volume has fallen ~47% from the 2018 peak.
  Models trained on history inherit that history's level; on 2025 the ridge
  model under-predicts the total by ~37% while the Poisson model over-predicts
  it by ~29%. How much of the ridge's gap is back-transform bias versus
  genuine level shift is an open question (see Error Analysis).

## Future Improvements

- **Conditional calibration**: investigate time-varying or conditional
  calibration only after pre-registering it in nested backtests; global
  log-normal and Duan corrections did not improve mean annual RMSE.
- **Penalised zero-inflated / negative-binomial** model to explicitly handle the
  ~55% zeros and over-dispersion (needs a package that penalises a NB/zio family).
- **Online/rolling retraining** to track the sustained decline in theft volume.
- **External covariates**: weather, holidays, and neighbourhood demographics.
- **Daily or hourly prediction granularity** — the dataset now supports it, and
  the hotspot analysis shows strong within-day structure worth modelling.
- **Uncertainty quantification**: prediction intervals via bootstrap or
  conformal methods.
- **Deployment**: retrain on a rolling window and forecast the next month for
  city resource planning.

## Automated refresh and forecasting

Both jobs support manual runs under **Actions → Run workflow**. Scheduled
runs use the default branch. The jobs have read-only repository access: they
do not push commits, open pull requests or replace checked-in results.

| Job | Schedule (UTC) | Download from a successful run → Artifacts |
|---|---|---|
| [Monthly data refresh](.github/workflows/data-refresh.yml) | 03:17 on the first of each month | `monthly-data-refresh`: a JSON manifest with file hashes, counts and dates; no model refit |
| [Annual forecast](.github/workflows/annual-forecast.yml) | 03:23 on 7 January | `annual-forecast`: next-year forecast CSV, forecast manifest and model metadata |

Artifacts are retained for 30 days. Anyone with read access to this public
repository can download them when signed in. Raw source files and fitted
RDS objects are not uploaded. Review hashes, cutoff, target year and selected
model before using the results. Any change to the published tables is a
separate manual decision.

By default the annual job uses the previous UTC calendar year. A manual run
can specify an earlier complete year. It checks for **at least one occurrence
in each month**, reruns selection, then fits through the specified year and
forecasts the next twelve months. Month coverage does not establish that
late reports or revisions are complete. If the source is missing a month,
the run stops; retry manually after the source catches up.

The annual exporter requires the new run manifest from the same data,
reference coordinates, cutoff year and backtest summary. The archived
manifest pre-dates the summary hash; rerun the pipeline before exporting.
If a baseline wins the annual backtest, the exporter uses it rather than
forcing a tuned model.

## Repository Structure

```

├── README.md
├── MODEL_CARD.md         # evidence, intended use and interpretation
├── data_dictionary.md   # counting / time / geography / duplication calibre
├── requirements.txt
├── renv.lock             # pinned R dependency graph
├── LICENSE               # MIT license for repository code
├── .gitignore
├── data/
│   └── raw/            # place downloaded CSVs here (not committed)
├── scripts/
│   ├── download_data.py   # fetch the official dataset (ArcGIS API)
│   └── convert_data.py    # convert to the pipeline's schemas
├── src/
│   ├── config.R           # paths, package deps, seed
│   ├── prepare_data.R     # load, audit, monthly panel
│   ├── features.R         # basis-function design matrix
│   ├── validation.R       # time-aware split + expanding-window CV
│   ├── models.R           # baselines and candidate models
│   ├── evaluate.R         # comparison & final evaluation
│   ├── backtest.R         # rolling-origin backtest engine (per horizon)
│   ├── visualize.R        # EDA and diagnostic figures
│   ├── hotspot_analysis.R # hourly/premises operational analysis
│   ├── backtransform_bias.R # training-only correction experiment
│   ├── artifacts.R        # serialisable model fit/predict contract
│   ├── predict.R          # forecast from a saved artifact
│   ├── forecast_next_year.R # refit and forecast one complete calendar year
│   └── run_pipeline.R     # end-to-end entry point
├── test/
│   ├── helper.R           # synthetic-data builders
│   ├── run_tests.R        # R test entry point
│   ├── test-data-quality.R  # NSA / coordinate / panel tests
│   ├── test-leakage.R       # future-perturbation invariance
│   ├── test-validation.R    # expanding-window fold tests
│   ├── test-tuning.R        # nested chronological tuning tests
│   ├── test-backtest.R      # backtest engine tests
│   ├── test-completion.R    # metric/artifact/as-of boundary tests
│   ├── test_scripts.py      # downloader error-handling tests
│   └── test_conversion.py   # conversion and completeness tests
└── output/
    ├── figures/        # generated figures
    ├── models/         # local RDS models + committed provenance metadata
    ├── tables/         # audits, backtests, tuning traces and predictions
    └── run_manifest.json
```

## Reproducibility

- **Language**: R (4.6.1 in the archived run) for modelling; Python 3 for the data download and
  conversion scripts (standard library only).
- **Dependencies**: `renv.lock` pins the complete package graph. Restore it
  from the repository root with `Rscript -e 'renv::restore(prompt = FALSE)'`.
  The project’s `.Rprofile` bootstraps renv on first use. Use a clean checkout:
  running the pipeline rewrites files under `output/`.
- **Tests**: run the full suite from the project root:
  ```bash
  Rscript test/run_tests.R                 # R data/leakage/validation tests
  python3 -m unittest discover -s test -p 'test_*.py' -v
  Rscript test/smoke_pipeline.R            # prepare/tune/save/reload/predict
  ```
- **Fetch and prepare the data** (requires internet):
  ```bash
  python3 scripts/download_data.py   # writes data/raw/bicycle_raw_latest.csv
  python3 scripts/convert_data.py    # writes bicycle.csv + bicycle_enhanced.csv
  python3 scripts/build_data_refresh_manifest.py
  ```
- **Run the monthly pipeline** from the project root:
  ```bash
  Rscript src/run_pipeline.R
  ```
- **Use a saved model artifact** (forecast is relative to its recorded training
  cutoff; the example assumes ridge was selected in your run):
  ```bash
  Rscript src/predict.R output/models/basis_ridge_tuned_.rds 12 output/forecast.csv
  ```
- **Rehearse a complete-year forecast** in a clean checkout with prepared
  data. This example refits through 2025; its 2026 output is a retrospective
  exercise, not a prediction made in real time. Run as one Bash block:
  ```bash
  (
    set -e
    export STAT3888_END_YEAR=2025
    python3 scripts/check_complete_year.py "$STAT3888_END_YEAR"
    Rscript src/run_pipeline.R
    Rscript src/forecast_next_year.R "$STAT3888_END_YEAR"
  )
  ```
- **Run the hourly hotspot analysis**:
  ```bash
  Rscript src/hotspot_analysis.R
  ```
- **Random seed**: a fixed seed (`2023`) is set in `src/config.R` for
  reproducible fold assignment and any stochastic fitting.

## Key Takeaways

1. **Validation must respect the data's structure.** With strong temporal and
   spatial dependence, chronological expanding-window CV is essential; random
   splits would leak information and overstate performance.
2. **Neighbourhood and seasonality dominate the signal.** The selected models'
   predictive power comes chiefly from spatial fixed effects and the annual
   cycle, not from complex non-linearities — this holds for count models too.
3. **Match the model to the forecast horizon.**
   On the monthly-updating task a count link (Poisson, predicting `E[Y]`
   directly) has the best RMSE once the count model is given the same spatial
   structure and tuning protocol. On the
   annual-ahead task the same Poisson model is unstable and the tuned
   ridge-on-log wins on the tie-break. The earlier "ridge-on-log wins"
   conclusion was an artefact of an unfair comparison; "Poisson always wins"
   would be equally wrong.
4. **Baselines matter.** A seasonal naive model already explains ~62% of
   variance on the 2025 retrospective; any candidate model must convincingly
   beat it to justify its complexity — on horizon 12 the ridge only does so
   via the tie-break.
5. **Calibration must be tested out of sample.** Global training-only
   back-transform corrections improved some annual folds but worsened others,
   raising mean RMSE. The project therefore retains the uncorrected Ridge and
   does not assign the 2025 gap to a single cause.
