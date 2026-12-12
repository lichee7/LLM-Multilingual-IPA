# Manuscript figures

The 12 PNG files are the exact images referenced by the manuscript source snapshot `740f070`. Files use descriptive names. [index.csv](index.csv) maps manuscript figure numbers and original `image*.png` names to these files, with SHA-256 hashes and available code.

| Figure | File stem | Content |
|---|---|---|
| 1 | `task-overview` | Transcription and paired comprehension examples |
| 2 | `study-design` | Tasks, models, outputs and research questions |
| 3 | `g2p-per-heatmap` | Language-by-model zero-shot PER |
| 4 | `g2p-error-by-resource-tier` | PER/WER by resource tier |
| 5 | `g2p-shapley-decomposition` | Resource, script and family contributions |
| 6 | `confidence-accuracy-coverage` | Acc@90 and Coverage@90 |
| 7 | `confidence-reliability-by-tier` | Reliability curves and tier metrics |
| 8 | `model-upgrade-effects` | Model progressions |
| 9 | `few-shot-effects` | Zero-shot to five-shot changes |
| 10 | `reasoning-effort-effects` | Reasoning sweeps |
| 11 | `reading-comprehension-by-language` | Orthography and IPA accuracy |
| 12 | `g2p-comprehension-coupling` | G2P error and IPA comprehension loss |

Figures 3–12 can be regenerated with [analysis/plot_figures.R](../analysis/plot_figures.R). Nine original vector PDFs are also included.

Figure 1 includes its original editable SVG and PDF. Figure 2 is provided as the manuscript PNG.
