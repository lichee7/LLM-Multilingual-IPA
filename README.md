# LLM Multilingual IPA

Experimental data for **Cross-lingual Equity in the Phonological Competence of Large Language Models**: word-level G2P and paired orthographic/IPA reading comprehension.

## Start here / 快速入口

| Content | Entry point |
|---|---|
| Paper G2P / 论文转写实验 | [data/paper/g2p](data/paper/g2p) |
| Paper IPA-QA / 论文阅读理解实验 | [data/paper/ipa-qa](data/paper/ipa-qa) |
| Additional experiments / 补充探索 | [data/exploratory](data/exploratory) |
| Shared source data / 共享来源 | [data/shared](data/shared) |
| All conditions / 精简总索引 | [manifest.csv](manifest.csv) |
| Summary data / 汇总数据 | [data/summary](data/summary) |
| Manuscript figures / 论文用图 | [figures](figures) |
| Analysis and plotting / 分析与绘图代码 | [analysis](analysis) |

## Download and reproduce

Clone or download this repository, then run with Python 3.10+ (standard library only):

```bash
python3 scripts/download.py --output downloads
python3 scripts/summarize.py downloads/dataset --output reproduced_metrics
```

The downloader verifies the fixed [v1.0.0 Release](https://github.com/lichee7/LLM-Multilingual-IPA/releases/tag/v1.0.0) and writes only the selected final datasets to `downloads/dataset/`. It reads the ZIP parts directly; initial results, intermediate batches and superseded versions are not extracted. GitHub's automatic Source code ZIP includes figures, analysis code and summary data. Large per-item score/response archives are distributed through the Release assets.

## Layout

```text
README.md                 project overview and navigation
manifest.csv              compact 12-column experiment index
CITATION.cff              citation metadata
LICENSE                   code license
data/                     experiment indexes and included summary data
  paper/g2p/              paper transcription conditions
  paper/ipa-qa/           paper comprehension conditions
  exploratory/            additional experiments
  shared/                 shared full-vocabulary sources
  summary/                analysis inputs, statistics and aggregate metrics
figures/                  manuscript figures with a figure-to-source index
analysis/                 dataset preparation, statistical and plotting code
scripts/                  download.py, organize.py, summarize.py
docs/                     data.md, sources.md and reproduce.md
metadata/                 experiment index, file checksums and release download list
```

### Data paths and naming

Downloaded results use `data/<collection>/<task>/<model>/<dataset>/<condition>/`, containing `scores.csv.gz`, `responses.jsonl.gz` and `config.json`. Collections are `paper`, `exploratory` and `shared`. Conditions name the shot count, reasoning effort, input representation and any distinct prompt strategy; stages are not separate directories.

`variant` distinguishes experimental designs, while `run` is uniformly `final`. Names preserve meaningful model versions and dataset sizes; `mixed`, `unknown` and `unspecified` remain recorded settings. Supporting resources use descriptive names such as `language-specific-prompts`, `step-by-step-prompts` and `backend-comparison`. Stable entry IDs join metadata and results. Exact source-to-final paths and checksums are in [`metadata/files.csv`](metadata/files.csv).

To regenerate the statistical figures directly from the included summary data:

```bash
Rscript analysis/plot_figures.R --output outputs/figures
```

See [analysis instructions](analysis) for statistical recomputation and source-data preparation, and [the figure index](figures/index.csv) for the mapping to manuscript figure numbers.

## Scope

The paper-primary collection contains 28 LLM G2P conditions (108 languages; 604,800 scored records), 12 IPA-QA input conditions (six models × orthography/IPA; 72,000 scored records), and one CharsiuG2P baseline. The specialist baseline is evaluated across the same 108 languages. The final-only index contains 88 entries: 41 paper entries, 46 exploratory entries and one shared baseline source. Different experimental settings remain separate; intermediate runs are not counted as experiments.

The compact index lists target, score and response counts separately and retains availability status. Field definitions and interpretation notes are in [Data](docs/data.md).

## Documentation and reuse

* [Data](docs/data.md): file formats, fields, scoring and usage.
* [Sources and licensing](docs/sources.md): data attribution, CC BY-SA 4.0 dataset terms and MIT code license.
* [Reproduction](docs/reproduce.md): download, verification, summaries, statistics and plotting.
* [Complete machine-readable manifest](metadata/manifest_full.csv) · [File inventory and checksums](metadata/files.csv)

Public data redact private endpoints, credential fields and internal path prefixes while preserving model answers and experimental prompts. Release checksums and recorded experimental settings are retained. This reorganization does not establish previously unobserved model settings or change scores.


## Raw response archives

R200 raw responses for GLM-5.3 Flash, Qwen3.5-27B, GPT-6.1 Sol and GPT-6.2 Sol are available in [v1.0.1](https://github.com/lichee7/LLM-Multilingual-IPA/releases/tag/v1.0.1), with file formats and SHA-256 checksums.
