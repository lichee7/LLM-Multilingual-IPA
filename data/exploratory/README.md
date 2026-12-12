# Exploratory experiments / 补充探索

53 acquired conditions outside the current manuscript’s primary panel. See [index.csv](index.csv).

| Task | Dataset/condition family | Conditions | Content |
|---|---|---:|---|
| g2p | `full122` | 8 | Full-vocabulary evaluation over 122 languages |
| g2p | `nt50-122` | 6 | 122-language prompt comparisons |
| g2p | `nt50-122-controls` | 3 | Matched-word example and role controls |
| g2p | `pilot122-6068` | 4 | Early prompt comparison (6,068 words) |
| g2p | `pilot122-6100-ipa-only` | 2 | Early IPA-only output format |
| g2p | `prompt-cot` | 2 | Step-by-step prompting |
| g2p | `prompt-finerules` | 2 | Language-specific phonological rules |
| g2p | `prompt-localized` | 2 | Language-specific prompting |
| g2p | `prompt-selfcheck` | 2 | Self-check prompting |
| g2p | `provider-siliconflow` | 1 | Serving-backend comparison |
| g2p | `r200` | 1 | Additional R200 condition |
| g2p | `rules-dev160` | 4 | Rule-development set (160 items) |
| ipa-qa | `belebele` | 16 | Additional IPA reading-comprehension conditions |

Large files appear under `data/exploratory/<task>/<model>/<dataset>/<condition>/` after running the downloader. History and pending source-batch records are indexed separately under `data/history/`; shared full-vocabulary sources are under `data/shared/`. Do not pool overlapping versions as independent conditions.
