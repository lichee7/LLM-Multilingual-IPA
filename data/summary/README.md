# Summary data

All compact analysis inputs, statistical tables and aggregate metrics are collected here.

| Directory | Contents |
|---|---|
| `inputs/` | Language metadata, G2P language metrics, confidence summaries, paired QA results and supporting reference statistics |
| `statistics/` | RQ1–RQ4 tables used by the plotting suite and manuscript-model checks |
| `metrics/` | Run-level and language-level aggregation of the public Release's primary score tables |

The main G2P input has 3,024 rows (28 conditions × 108 languages). The QA input has 360 model-language pairs and 72,000 scored input records; the latter CSV is gzip-compressed without changing its contents. The specialist baseline is a separate 108-row language table.

These are derived analysis data. The raw experiment indexes remain under `data/paper/`, `data/exploratory/`, `data/history/` and `data/shared/`, and the large score/response files are obtained through [the downloader](../../scripts/download.py). Analytical G2P metrics use language-level aggregation; the public Release summary tables also expose pooled metrics, which should not be substituted for language means.

See [analysis instructions](../../analysis) and [artifact hashes](../../metadata/paper_assets.json). Source CSV contents are retained; the formerly named `g2p_all27_updated_lang_level.csv` is now `g2p_language_metrics.csv` because the file contains 28 conditions.
