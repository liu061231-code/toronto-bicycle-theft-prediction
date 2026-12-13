# Model card · Toronto bicycle-theft record forecasts

**Question:** how many published rows will fall in a neighbourhood and
occurrence month? The target is neither unique events nor individual bicycles.
It is not a measure of personal risk. Use it to study aggregate forecasting
and seasonal patterns, not to rank individuals, addresses or enforcement needs.

## Evidence from the archived snapshot

The [September 2026 snapshot](data_manifest.md) contains 40,583 raw rows.
After date filtering, 40,524 rows remain, with 36,398 distinct event IDs.
The historical panel uses January 2014 through December 2025, one row per
month for each of 140 neighbourhoods and the non-geographic NSA bucket.
A zero means no matching published rows, not proof that no theft occurred.

| Forecast at each origin | Selected model | Mean RMSE | Seasonal naive RMSE | Mean MAE | Mean total bias |
|---|---|---:|---:|---:|---:|
| Next month, 12 origins in 2024 | Penalised Poisson with area effects | 1.563 | 2.310 | 1.007 | +17.0% |
| Next 12 months, 6 origins covering 2019–24 | Ridge on log counts | 2.931 | 2.930 | 1.383 | −5.9% |

Each metric is averaged over origins, not pooled across all cells. Seasonal
naive repeats the same neighbourhood’s count from the same month one year
earlier. Its annual mean MAE was 1.455: ridge won on MAE within the 1% RMSE
band, **not** by reducing annual RMSE. Monthly Poisson reduced mean fold RMSE
by 32.3% relative to seasonal naive, but monthly ridge had lower MAE (0.905).
The model choice depends on which errors matter.

[Fold-level scores](output/tables/backtest_folds.csv) ·
[Summary](output/tables/backtest_summary.csv) ·
[Run provenance](output/run_manifest.json)

## How to interpret a new run

1. **Check the input version.** Compare the converted CSV and reference hashes
   with the run manifest. Fetching the current feed cannot recreate an earlier
   snapshot if the publisher has revised it. Metric changes across different
   snapshots do not by themselves demonstrate model improvements.
2. **Separate selection and refitting.** The historical evaluation trains
   through 2024 and treats 2025 as a repeatedly viewed retrospective, not a
   blind test. A forward annual run evaluates candidates before its configured
   final year, then refits the annual winner including that year to predict
   the following January through December. A saved model’s cutoff is its last
   training month, not the file creation time.
3. **Check coverage and bias.** Inspect row count, year, selected model,
   neighbourhood coverage and totals. Having all twelve occurrence months
   does not rule out incomplete reporting. In the [2025 retrospective](output/tables/retrospective_2025.csv),
   annual ridge underpredicted the total by 37.4%. Temporal validation on
   one revised snapshot is not a reconstruction of data available in real time.
4. **Treat predictions as point estimates.** Predictions can be fractional;
   they are not probabilities or prediction intervals. The model does not
   identify effects of infrastructure, reporting policies or interventions.

[Reproduction commands](README.md#reproducibility) ·
[Scheduled outputs](README.md#automated-refresh-and-forecasting) ·
[Definitions](data_dictionary.md)
