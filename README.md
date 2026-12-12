# LLM Multilingual IPA

Public experimental data for **Cross-lingual Equity in the Phonological Competence of Large Language Models** (manuscript in preparation).

Two tasks are released: word-level grapheme-to-phoneme transcription (**G2P**) and paired orthographic/IPA reading comprehension (**IPA-QA**). The archive distinguishes paper experiments from preliminary experiments and supplementary explorations that are **not reported in the current manuscript**.

## Download the data

Download **all data ZIP parts** and `release_assets.json` from [release v1.0.0](https://github.com/lichee7/LLM-Multilingual-IPA/releases/tag/v1.0.0). Each ZIP is independently extractable; extract every part into the **same directory**. They are not byte-split archives. The automatic GitHub “Source code” ZIP contains repository documentation and utilities, **not the full dataset**.

Or use Python 3.10+ (standard library only):

```bash
python3 download_data.py --output downloads
python3 summarize_scores.py downloads/dataset --output reproduced_metrics
```

The downloader verifies each asset's SHA-256 before extracting it. `dataset/SHA256SUMS.txt` lists the public files' checksums.

## Scope and counts

| Group | Conditions | Scored item-condition records |
|---|---:|---:|
| Paper G2P, nine LLM labels, 108 languages | 28 × 21,600 | 604,800 |
| Paper IPA-QA, six LLMs, 60 languages | 12 × 6,000 | 72,000 |
| CharsiuG2P specialist baseline, R200 subset | 1 | 21,579 of 21,600 targets |

The LLM paper experiments comprise **676,800 scored item-condition records**. The release also includes preliminary experiments, supplementary explorations and historical versions. Use the manifest to select conditions and `relationships.csv` to identify overlapping versions.

`论文主实验` contains 41 primary entries (28 G2P + 12 QA + the specialist baseline) and two G2P pre-rerun historical versions. `预实验与补充探索` contains the additional acquired experiments and historical batch index. Use `role=paper_primary` for the paper's primary conditions; use `relationships.csv` to identify overlaps and reruns.

## Directory layout after extraction

```text
dataset/
  manifest.csv                 # authoritative experiment/condition index
  files_manifest.csv           # public file sizes and SHA-256
  relationships.csv            # subset, merge, rerun and shared-source links
  pending_batches.csv          # source batches still awaiting recovery
  missing_items.csv.gz         # item-level archival gaps
  论文主实验/
    评分表/                    # scores
    原始回复/                  # API responses or native model outputs
    配置/                      # prompts, acquired protocols, entry descriptors
    分析资料/                  # metadata and derived analysis tables
    分析代码/                  # historical analysis scripts
  预实验与补充探索/
    评分表/
    原始回复/
    配置/
    过程记录/
    派生分析/
```

All manifest paths are relative to the extracted `dataset/` directory. **An archival configuration descriptor is not a complete original runtime configuration.** Missing settings and historical model versions have not been inferred. Available parameters, prompt text, token usage, finish reasons and response content are preserved where present.

## Documentation and reuse

* [Data dictionary](DATA_DICTIONARY.md): IDs, score columns, JSON envelopes and missing values.
* [Reproduction](REPRODUCIBILITY.md): portable summary commands and limits of historical scripts.
* [Usage notes](LIMITATIONS.md): reruns, model labels, historical settings and analysis conventions.
* [Data sources and attribution](DATA_SOURCES.md): WikiPron/Wiktionary, Belebele and other resources.
* [Licensing](LICENSE_DATA.md): data under CC BY-SA 4.0; original code under MIT. Upstream rights remain in force.

The public copy removes internal endpoint addresses, local/cluster home prefixes and credential fields. Model answers, reasoning text and experimental prompts are preserved as JSON string values. JSON envelopes may be reserialized; use **public** checksums, not private archival checksums. The unpublished manuscript and internal source-copy logs are not distributed.

## Citation and version

Use this repository URL for discovery and cite the **v1.0.0 release**, including its date (2026-12-12), for the dataset version. `CITATION.cff` identifies the repository maintainer; it is not a declaration of the manuscript's final author list. No publication DOI or archival DOI has been assigned by this release. Please also cite the underlying datasets listed in `DATA_SOURCES.md`. Report issues through [GitHub Issues](https://github.com/lichee7/LLM-Multilingual-IPA/issues).

## 中文说明

论文主实验与“预实验与补充探索”分别保留评分表、原始回复和配置。后者包含当前论文未报告的实验。下载所有数据分包并解压到同一目录即可使用。实验条件见 `manifest.csv`，字段和分析口径见配套文档。
