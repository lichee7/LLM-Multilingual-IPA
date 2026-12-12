# Directory and naming guide

Repository folders:

* `data/`: task-specific experiment indexes; downloaded scores and responses use this same structure.
* `data/summary/`: analysis inputs, statistical tables and run/language aggregate metrics.
* `scripts/`: download, layout conversion and score summarization.
* `docs/`: data format, sources, reproduction and licensing.
* `metadata/`: complete manifest, path mappings, release checksums and provenance.

Downloaded experiment files follow:

    data/<collection>/<task>/<model>/<dataset>/<condition>/
        scores.csv.gz
        responses.jsonl.gz
        config.json

Collections are `paper`, `exploratory` and `shared`. Conditions spell out the shot count, requested reasoning effort, input representation and any distinct prompt strategy. `mixed`, `unknown` and `unspecified` retain their literal meanings; they are not inferred settings. Numeric dates, model versions and dataset sizes remain meaningful identifiers. Arbitrary ordering prefixes such as `01_` are removed from resource directories.

The root `manifest.csv` has 12 columns: identity, collection, task, model, condition, target/score/response counts, availability status and the three principal file paths. Its condition field combines dataset, shot, reasoning, input and prompt variant. The complete machine-readable fields are in `metadata/manifest_full.csv`.

## Descriptive resource names

| Previous numbered directory | Descriptive name |
|---|---|
| `01_测试语言提示` | `language-specific-prompts` |
| `02_CoT分步提示` | `step-by-step-prompts` |
| `03_通用自检提示` | `self-check-prompts` |
| `04_逐语言精细规则` | `language-specific-rules` |
| `05_规则开发160` | `rule-development-160` |
| `06_R200_10个正例` | `r200-ten-positive-examples` |
| `07_硅基流动后端对照` | `backend-comparison` |
| `08_全词表122语评测` | `full-vocabulary-122-languages` |
| `09_正反例与语言学家角色` | `examples-and-linguist-role` |
| `10_早期增强提示对照` | `early-prompt-comparison` |
| `11_早期仅IPA输出` | `early-ipa-only` |
| `12_Charsiu全词表共享来源` | `charsiu-shared-full-vocabulary` |

Score, response and entry-configuration files are grouped by model and explicit condition under `data/`; supporting resources use the descriptive names above under `resources/`. Stable entry IDs remain available for joining metadata and do not serve as unexplained directory order numbers.

`metadata/path_map.csv` maps the selected final files from the original Release to the current layout. `metadata/final_selection.json` records which superseded entries are represented by each final result. Raw score, response and configuration bytes are preserved. Embedded paths in original configuration files and historical scripts retain their archival spelling; resolve them with this mapping. The historical analysis environment is not newly reconstructed by the directory change.

## Paper artifacts

`data/summary/inputs/` contains derived inputs, `data/summary/statistics/` contains statistical tables, and `data/summary/metrics/` contains the public score aggregates formerly under `results/`. Executable programs are under `analysis/`, and the 12 exact manuscript images are under `figures/`. Figure numbers are recorded in `figures/index.csv`; names describe content.

## Final-only delivery

Every active entry represents the final available result for that experimental condition. Stage labels are absent from result directories. `run` is uniformly `final`; `variant` distinguishes genuine prompt/decoding designs. The downloader reads selected members directly from the source ZIPs and does not create an extracted intermediate archive. Original source inventories under `metadata/provenance/` are audit metadata, not additional datasets.
