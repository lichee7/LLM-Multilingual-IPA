# LLM Multilingual IPA

Experimental data for **Cross-lingual Equity in the Phonological Competence of Large Language Models**: word-level G2P and paired orthographic/IPA reading comprehension.

## Start here / 快速入口

| Content | Entry point |
|---|---|
| Paper G2P / 论文转写实验 | [data/paper/g2p](data/paper/g2p) |
| Paper IPA-QA / 论文阅读理解实验 | [data/paper/ipa-qa](data/paper/ipa-qa) |
| Additional experiments / 补充探索 | [data/exploratory](data/exploratory) |
| Historical conditions / 历史条件 | [data/history](data/history) |
| Shared source data / 共享来源 | [data/shared](data/shared) |
| All conditions / 精简总索引 | [manifest.csv](manifest.csv) |
| Aggregate results / 汇总指标 | [results](results) |

## Download and reproduce

Clone or download this repository, then run with Python 3.10+ (standard library only):

```bash
python3 scripts/download.py --output downloads
python3 scripts/summarize.py downloads/dataset --output reproduced_metrics
```

The downloader verifies the fixed [v1.0.0 Release](https://github.com/lichee7/LLM-Multilingual-IPA/releases/tag/v1.0.0), extracts its independent ZIP parts and creates the organized layout below. The original extracted release remains under `downloads/archive-v1.0.0/`. GitHub's automatic Source code ZIP contains documentation, indexes and utilities; download the data through the script or Release assets.

## Layout

```text
README.md                 project overview and navigation
manifest.csv              compact 12-column experiment index
CITATION.cff              citation metadata
LICENSE                   code license
data/                     experiment indexes; data appear here after download
  paper/g2p/              paper transcription conditions
  paper/ipa-qa/           paper comprehension conditions
  exploratory/            additional experiments
  history/                historical conditions and batch availability
  shared/                 shared full-vocabulary sources
results/                  run-level and language-level paper metrics
scripts/                  download.py, organize.py, summarize.py
docs/                     format, sources, reproduction and licensing
metadata/                 full manifest, path map, provenance and release checksums
```

Downloaded condition folders use `data/<collection>/<task>/<model>/<dataset>/<condition>/`, with `scores.csv.gz`, `responses.jsonl.gz` and `config.json`. Names describe the task and condition rather than an unexplained experiment number. See [the naming guide](docs/layout.md).

## Scope

The paper-primary collection contains 28 LLM G2P conditions (108 languages; 604,800 scored records), 12 IPA-QA input conditions (six models × orthography/IPA; 72,000 scored records), and one CharsiuG2P baseline. The baseline has 21,600 target items and 21,579 archived scored items. Additional experiments are separate from the current manuscript's primary conditions.

The compact index lists target, score and response counts separately and retains availability status. Detailed field definitions and version relationships are grouped in [data format](docs/data_format.md), [data notes](docs/data_notes.md) and [provenance](metadata/provenance); these are needed when selecting independent experiments or reproducing analyses.

## Documentation and reuse

* [Data format](docs/data_format.md) · [Data sources](docs/data_sources.md) · [Reproduction](docs/reproduce.md)
* [Data license](docs/data_license.md): CC BY-SA 4.0; original code is MIT licensed. Upstream rights remain in force.
* [Complete machine-readable manifest](metadata/manifest_full.csv) · [Old-to-new paths](metadata/path_map.csv)

Public data redact private endpoints, credential fields and internal path prefixes while preserving model answers and experimental prompts. Existing v1.0.0 asset checksums and the original provenance records are retained. This reorganization does not establish previously unobserved model settings or change scores.

## Citation

Cite the [v1.0.0 dataset release](https://github.com/lichee7/LLM-Multilingual-IPA/releases/tag/v1.0.0), dated 2026-12-12, and the underlying datasets in [Data sources](docs/data_sources.md). `CITATION.cff` identifies the repository maintainer and does not declare the manuscript's final author list. No publication or archival DOI has been assigned.
