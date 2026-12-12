# Paper analysis data and statistical results

These 26 CSV files are not 26 tables displayed in the article. They contain numerical results reported in the text, figures and tables, together with language/model summaries and joined data used to compute those results. One figure may use several files, and a file may support several reported findings.

| Directory | CSVs | Manuscript use |
|---|---:|---|
| `rq1/` | 8 | Section 4.1: G2P disparity, specialist baseline, categorical-tier model and Shapley decomposition; Figures 3–5 |
| `rq2/` | 5 | Section 4.2: confidence accuracy, coverage and calibration across resource tiers; Figures 6–7 |
| `rq3/` | 6 | Section 4.3: model upgrades, shot and reasoning comparisons; Figures 8–10; reply-quality and intervention results in Appendices B–C |
| `rq4/` | 7 | Section 4.4: paired comprehension, disparity and G2P coupling; Figures 11–12, comprehension tables and Appendix D |

## RQ1

| File | Role |
|---|---|
| `language_ranking.csv` | Language-mean PER and ranking; supports the heatmap and language comparisons |
| `charsiu_baseline.csv` | Specialist baseline summaries and comparison with LLM error |
| `disparity.csv` | Model and seven-model-mean PER, tier means and disparity intervals |
| `wer_summary.csv` | Seven-model-mean WER and tier/disparity summaries |
| `wer_pairwise_tests.csv` | Pairwise resource-tier tests for WER |
| `tier_model_coefficients.csv` | Coefficients of the manuscript's categorical-tier crossed-intercept model |
| `tier_model_tests.csv` | Block likelihood-ratio tests for that model |
| `shapley_r2.csv` | PER/WER variance decomposition, including the Non-Han analysis |

## RQ2

| File | Role |
|---|---|
| `confidence_by_model.csv` | Acc@90, Coverage@90 and bootstrap intervals by model |
| `calibration_by_language.csv` | Language-level confidence summaries used for tier analyses |
| `reliability_by_tier.csv` | Binned confidence and accuracy for the reliability curves |
| `tier_tests.csv` | Across-tier tests of confidence metrics |
| `tier_pairwise_tests.csv` | Pairwise tier tests of confidence metrics |

## RQ3

| File | Role |
|---|---|
| `response_quality.csv` | Reply states and error summaries across the G2P conditions; Appendix B |
| `condition_means.csv` | Tier means for every G2P condition; plots and Appendix C |
| `intervention_comparisons.csv` | The 30 paired intervention contrasts and disparity intervals |
| `reasoning_tests.csv` | Within-model Friedman tests across reasoning effort levels |
| `shot_effort_coefficients.csv` | Coefficients of the shot × effort models |
| `shot_effort_tests.csv` | Interaction tests for those models |

## RQ4

| File | Role |
|---|---|
| `comprehension_by_language.csv` | Six-model language summaries for orthography/IPA comprehension |
| `comprehension_tests.csv` | Paired accuracy comparisons and item-level GLMM interaction tests |
| `disparity.csv` | Probability/log-odds disparity summaries and paired bootstrap intervals |
| `coupling_by_model.csv` | Joined G2P and comprehension data: six models × 60 languages |
| `coupling_mean.csv` | Joined six-model language means used by the coupling plot and regressions |
| `correlation_by_model.csv` | Within-model G2P/comprehension correlations |
| `correlation_mean.csv` | Correlations of the six-model language means |

The language summaries, reliability bins and joined coupling datasets are supporting analysis data; they are not displayed as standalone manuscript tables. See [the analysis instructions](../../../analysis) for regeneration commands.
