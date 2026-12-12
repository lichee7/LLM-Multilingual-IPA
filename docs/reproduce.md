# Reproduction

## Download, verify and summarize

Run the following commands from the repository root with Python 3.10+ (standard library only):

```bash
python3 scripts/download.py --output downloads
python3 scripts/summarize.py downloads/dataset --output reproduced_metrics
```

The downloader verifies the source ZIP checksums and extracts only selected final files into `downloads/dataset/`. To verify extracted data on macOS/Linux:

```bash
cd downloads/dataset
shasum -a 256 -c SHA256SUMS.txt
```

The summary script reads the 41 `role=paper_primary` entries and writes condition-level and language-level metrics. It aggregates existing scores: G2P PER, exact accuracy and valid-answer rates, IPA-QA answer accuracy, and Charsiu strict accuracy/PER. Language means and pooled rates are separate. See [data definitions and usage](data.md) for scoring denominators, response states and interpretation.

## Paper figures and analyses

The included [`data/summary/`](../data/summary) tables are sufficient to generate the ten statistical plots with R; the large raw Release is unnecessary for this step:

```bash
Rscript analysis/plot_figures.R --output outputs/figures
```

For statistical recomputation and the manuscript's categorical-tier model:

```bash
Rscript analysis/run_statistics.R --output outputs/statistics
Rscript analysis/check_paper_models.R --output outputs/paper-model-checks
```

Dependencies and additional options are documented in [`analysis/`](../analysis). The archived manuscript images and available editable sources are in [`figures/`](../figures).

## Experimental configurations

`data/<collection>/<task>/<model>/<dataset>/<condition>/config.json` contains one descriptor per manifest entry. `actual_config_refs` links acquired prompt files, launch protocols or shared inputs. `observed_request_sample` may cover only the first 20 archived records and is explicitly not proof of homogeneous runtime settings. Preserve model IDs, shot, reasoning effort, token limits, temperature/seed where available; do not fill missing values from adjacent runs.

For new inference, configure your own endpoint and credentials. Public `[LOCAL_HOME]`, `[CLUSTER_ROOT]`, `[INTERNAL_API_HOST]`, `[PRIVATE_IP]` and `[REDACTED]` markers replace private operational details and are not working runtime values. Original model answers, reasoning strings and experimental prompt content are preserved; public gzip/JSON bytes may differ from private source archives.
