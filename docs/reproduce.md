# Reproduction

## Portable checks and basic summaries

Requirements: Python 3.10 or newer, standard library only for the two release utilities. Model serving infrastructure is not required to inspect scores.

```bash
python3 scripts/download.py --output downloads
python3 scripts/summarize.py downloads/dataset --output reproduced_metrics
```

The downloader verifies downloaded ZIP checksums and safely extracts every independent ZIP to one directory. To verify extracted data on macOS/Linux:

```bash
cd downloads/dataset
shasum -a 256 -c SHA256SUMS.txt
```

The summary script reads `role=paper_primary` entries only and writes run-level and language-level tables. It reports:

* G2P valid-answer rate using archived parsed IPA and status; both all-item exact accuracy and answered-only exact accuracy; archived edit-count PER for all items and valid answers. Per-language rates and unweighted means across languages are separate from pooled micro rates.
* IPA-QA parsed A–D answer rate and exact answer accuracy across all scored items.
* Charsiu strict exact accuracy and strict PER over acquired rows only, with its 21-item gap explicitly left missing.

These are aggregations of **archived scores**, not a new implementation of reference selection, IPA segmentation or feature extraction. Archived invalid/missing-output penalties are retained through their edit-count fields; no new penalty is invented. PFER is not recomputed. Do not present answered-only accuracy as all-item accuracy or a micro PER as a language-macro PER.

## Paper figures and analyses

The current compact analysis inputs and statistical tables are collected in [`data/summary/`](../data/summary). The manuscript images are in [`figures/`](../figures). Portable statistical and plotting commands, dependencies and the categorical-tier manuscript model are described in [`analysis/`](../analysis). The ten statistical plots can be generated without downloading the raw Release. The study-design diagram is provided as the archived manuscript PNG; its editable source is unavailable.

## Experimental configurations

`data/<collection>/<task>/<model>/<dataset>/<condition>/config.json` contains one descriptor per manifest entry. `actual_config_refs` links acquired prompt files, launch protocols or shared inputs. `observed_request_sample` may cover only the first 20 archived records and is explicitly not proof of homogeneous runtime settings. Preserve model IDs, shot, reasoning effort, token limits, temperature/seed where available; do not fill missing values from adjacent runs.

For new inference, configure your own endpoint and credentials. Public `[LOCAL_HOME]`, `[CLUSTER_ROOT]`, `[INTERNAL_API_HOST]`, `[PRIVATE_IP]` and `[REDACTED]` markers replace private operational details and are not working runtime values. Original model answers, reasoning strings and experimental prompt content are preserved; public gzip/JSON bytes may differ from private source archives.
