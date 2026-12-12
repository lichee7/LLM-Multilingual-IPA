# Data dictionary

## Compact navigation index: manifest.csv

The root index has 12 columns. `entry_id` joins the full record; `collection`, `task` and `model` identify the experiment group; `condition` combines dataset, shot, reasoning, input and prompt variant; `target_rows`, `score_rows` and `response_rows` retain the three different counts; `status` retains availability state; and `score_path`, `response_path`, `config_path` locate the principal files in the downloaded layout.

## Complete experiment metadata: metadata/manifest_full.csv

The fields below describe the complete machine-readable record, not additional columns in the compact index. The original manifest is preserved separately in `metadata/provenance/manifest_v1.0.0.csv`.

| Fields | Meaning |
|---|---|
| `entry_id` | Stable identifier for an archived condition/version; links configurations and relationships. |
| `partition`, `role`, `record_state` | Paper/exploratory grouping, analytical role and acquired-file state. |
| `task`, `dataset` | `g2p` or `ipa-qa`, and source evaluation inventory. |
| `model`, `model_slug`, `shot`, `reasoning`, `input`, `variant` | Recorded experimental condition. Empty or unknown settings are not inferred. |
| `target_rows`, `score_rows`, `response_rows` | Target count and counts in acquired artifacts; these are not response-success rates. |
| `score_expected` | Whether an independent score file is expected for this artifact. Some raw reruns are paired through relationships. |
| `full_api_rows`, `reply_text_rows`, `failure_event_rows`, `native_output_rows`, `api_response_entries` | Acquired response archival levels/counts, not valid-answer counts. |
| `missing_score_rows`, `missing_response_rows` | Known archival gaps relative to the intended source inventory. |
| `score_path`, `response_path`, `config_path` | Public bundle-relative paths; empty means no acquired file at that location. |
| `config_refs`, `process_refs`, `analysis_refs` | JSON arrays of bundle-relative references. |
| `score_sha256`, `response_sha256` | SHA-256 of the distributed public file bytes. |
| `notes`, `overlap_note`, `config_status`, `verification`, `public_transform` | Provenance qualifications, overlap warnings and public-copy transformations. |

`metadata/provenance/files_v1.0.0.csv` enumerates the original public bundle files, with their unchanged byte hashes. `metadata/path_map.csv` translates their paths; the organized download also has its own `SHA256SUMS.txt`. File references are translated where a corresponding public file is available. References to complete directories or unrecovered sources, and paths embedded in the original configuration bytes, may retain archival spelling; consult the path map. The active manifest contains final results only. Original source inventories remain provenance records; they are not additional experimental datasets.

## G2P score CSVs

`id` identifies a word item; match by ID and language, not row position. `iso`/`source_iso` retain study/source language codes; Charsiu additionally has `paper_iso`. `word` is the orthographic form. `R200_references`/`references`/`reference_ipa_json` encode accepted reference pronunciations. `ipa` is the parsed prediction, `confidence` the recorded self-report, `status` the parser/scorer state, and `finish_reason` the API termination state.

`word_error` is 0 for an exact accepted transcription and 1 for error; `correct` is its complement when supplied. `phoneme_edits` (alias `edits`) and `reference_tokens` (alias `ref_tokens`) are the archived edit-count denominator pair. `word_per` is an item rate; do not average it and call that pooled PER. Charsiu uses `strict_exact_match`, `strict_edits`, `strict_reference_tokens`, plus separate `no_stress_dot_*` diagnostics. Original/merged files may include `original_*`, `was_rerun` or `truncation_rerun` fields.

## IPA-QA score CSVs

`id` identifies the Belebele item/variant; `belebele_variant` and `study_iso` link the language inventory. `answer` is the parsed option (A–D), `gold_answer` is the reference, `correct` may be `True/False` or `1/0`, and `confidence`, `status`, `finish_reason` retain recorded metadata. The `input` condition (orthography/IPA) is in the manifest and filename. Pair items using both language/variant and item ID.

## Raw JSONL / native outputs

Each line is a JSON record. Envelopes vary historically: a full API object may be under `response`; choices commonly store the final answer under `choices[].message.content` and reasoning in `reasoning_content`/`reasoning`. Other providers use output arrays. `request`, token `usage`, termination reasons, IDs and model identifiers are retained where acquired. Native Charsiu outputs are not API responses. `archive_level` describes the preservation level, not scoring correctness. Do not count candidate IPA mentioned only in reasoning as an explicit final answer.

Missing values may be empty CSV fields, JSON null or historical sentinel strings (`None`, `NA`, `null`). A missing original response file is different from a present response with null final content. UTF-8 and gzip are used; some CSVs have a UTF-8 BOM.

The active `run` field is uniformly `final`; it does not divide files into runtime stages. `variant` distinguishes different prompt or decoding designs. Only final results are in the active indexes; source inventories remain under provenance.
