# Analysis and plotting

The programs are adapted from the local analysis collection used for the manuscript snapshot `740f070`. Paths are configurable; the statistical and plotting calculations are retained. Outputs default to `outputs/` so the archived manuscript artifacts remain available for comparison.

## Recreate the ten statistical figures

Requirements: Python 3.10+ for data utilities; R with Cairo graphics and the recommended package `nlme` for the statistical analysis. The plotting script uses base R, `grid` and `grDevices`.

From the repository root:

```bash
Rscript analysis/plot_figures.R --output outputs/figures
```

This uses the checked-in inputs and statistical tables in `data/summary/`; downloading the large raw-data Release is unnecessary for this step. PNG and vector PDF files are generated. The archived manuscript images and the mapping to their source files are in [figures](../figures).

## Recompute statistics

```bash
Rscript analysis/run_statistics.R --output outputs/statistics
Rscript analysis/check_paper_models.R --output outputs/paper-model-checks
Rscript analysis/plot_figures.R --results-dir outputs/statistics --output outputs/recomputed-figures
```

`run_statistics.R` runs RQ1–RQ4 analyses, including the 30 paired intervention contrasts, language bootstrap with B = 2,000 and seed 20261208, confidence reliability, Shapley decomposition and the reading-comprehension GLMM. The analysis suite contains the model specifications and comparisons used in the manuscript.

`check_paper_models.R` independently implements the manuscript's categorical-tier model with crossed language/model intercepts on the balanced 108 × 7 design. It also computes categorical Shapley decompositions and supplementary script/coupling checks. Its `rq1_tier_crossed_model_*.csv` outputs correspond to the manuscript's categorical-tier model.

All R programs accept `--data-dir`; plotting and paper-model checks also accept `--results-dir`. Input defaults are repository-relative, so commands can be invoked from another working directory.

## Rebuild derived inputs from the original source collection

```bash
python3 analysis/build_datasets.py --source-root /path/to/source-collection --output outputs/derived-inputs
```

The source collection here is the original `G2P/`, `IPA-QA/` and `cl_ethics_submission/` layout, not the reorganized public Release. This program preserves the original source-format readers and aggregation logic. It does not submit inference requests. The checked-in derived inputs are sufficient to run the R analyses and plots; the public Release has its own [summary utility](../scripts/summarize.py) for its standardized score format.

`g2p_language_metrics.csv` contains 28 LLM conditions × 108 languages. The 30 intervention contrasts are comparisons between conditions, not 30 inference runs. Historical analysis labels and archived runtime descriptors remain distinct; for example, the analytical GLM `high` condition corresponds to a manifest descriptor with `reasoning=mixed`. Consult the original configuration when interpreting runtime settings.
