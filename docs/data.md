# Data format and usage

## Compact navigation index: manifest.csv

The root index has 12 columns. `entry_id` joins the full record; `collection`, `task` and `model` identify the experiment group; `condition` combines dataset, shot, reasoning, input and prompt variant; `target_rows`, `score_rows` and `response_rows` retain the three different counts; `status` retains availability state; and `score_path`, `response_path`, `config_path` locate the principal files in the downloaded layout.

## Complete experiment metadata: metadata/manifest_full.csv

The fields below describe the complete machine-readable record, not additional columns in the compact index. The active manifest describes the 88 final experiment entries.

| Fields | Meaning |
|---|---|
| `entry_id` | Stable identifier joining the experiment index, score files and configurations. |
| `partition`, `role`, `record_state` | Paper/exploratory grouping, analytical role and acquired-file state. |
| `task`, `dataset` | `g2p` or `ipa-qa`, and source evaluation inventory. |
| `model`, `model_slug`, `shot`, `reasoning`, `input`, `variant` | Recorded experimental condition. Empty or unknown settings are not inferred. |
| `target_rows`, `score_rows`, `response_rows` | Target count and counts in acquired artifacts; these are not response-success rates. |
| `score_expected` | Whether an independent score file is expected for this artifact. |
| `full_api_rows`, `reply_text_rows`, `failure_event_rows`, `native_output_rows`, `api_response_entries` | Acquired response archival levels/counts, not valid-answer counts. |
| `missing_score_rows`, `missing_response_rows` | Known archival gaps relative to the intended source inventory. |
| `score_path`, `response_path`, `config_path` | Public bundle-relative paths; empty means no acquired file at that location. |
| `config_refs`, `process_refs`, `analysis_refs` | JSON arrays of bundle-relative references. |
| `score_sha256`, `response_sha256` | SHA-256 of the distributed public file bytes. |
| `notes`, `overlap_note`, `config_status`, `verification`, `public_transform` | Provenance qualifications, overlap warnings and public-copy transformations. |

`metadata/files.csv` has four columns: `source_path` (the member path below `dataset/` in the source ZIP), `path` (the final download path), `bytes` and `sha256`. This single inventory supplies path conversion and integrity checks. `metadata/release.json` supplies ZIP-level checksums. A completed download also has its own `SHA256SUMS.txt`. Paths embedded in acquired configurations may retain source spelling.

## G2P score CSVs

`id` identifies a word item; match by ID and language, not row position. `iso`/`source_iso` retain study/source language codes; Charsiu additionally has `paper_iso`. `word` is the orthographic form. `R200_references`/`references`/`reference_ipa_json` encode accepted reference pronunciations. `ipa` is the parsed prediction, `confidence` the recorded self-report, `status` the parser/scorer state, and `finish_reason` the API termination state.

`word_error` is 0 for an exact accepted transcription and 1 for error; `correct` is its complement when supplied. `phoneme_edits` (alias `edits`) and `reference_tokens` (alias `ref_tokens`) are the archived edit-count denominator pair. `word_per` is an item rate; do not average it and call that pooled PER. Charsiu uses `strict_exact_match`, `strict_edits`, `strict_reference_tokens`, plus separate `no_stress_dot_*` diagnostics. Original/merged files may include `original_*`, `was_rerun` or `truncation_rerun` fields.

## IPA-QA score CSVs

`id` identifies the Belebele item/variant; `belebele_variant` and `study_iso` link the language inventory. `answer` is the parsed option (A–D), `gold_answer` is the reference, `correct` may be `True/False` or `1/0`, and `confidence`, `status`, `finish_reason` retain recorded metadata. The `input` condition (orthography/IPA) is in the manifest and filename. Pair items using both language/variant and item ID.

## Raw JSONL / native outputs

Each line is a JSON record. Envelopes vary historically: a full API object may be under `response`; choices commonly store the final answer under `choices[].message.content` and reasoning in `reasoning_content`/`reasoning`. Other providers use output arrays. `request`, token `usage`, termination reasons, IDs and model identifiers are retained where acquired. Native Charsiu outputs are not API responses. `archive_level` describes the preservation level, not scoring correctness. Do not count candidate IPA mentioned only in reasoning as an explicit final answer.

Missing values may be empty CSV fields, JSON null or historical sentinel strings (`None`, `NA`, `null`). A missing original response file is different from a present response with null final content. UTF-8 and gzip are used; some CSVs have a UTF-8 BOM.

The active `run` field is uniformly `final`; it does not divide files into runtime stages. `variant` distinguishes different prompt or decoding designs. Only final results are in the active indexes.

## Usage notes

* Each experimental condition is provided as one final result. Replacement responses are already incorporated; do not append them as new items. Different prompting strategies, shot counts and effort settings remain distinct experiments.
* CharsiuG2P covers 21,579 of the 21,600 R200 targets; 15 `cmn` and six `nya` targets were not found in the acquired native output source. No outputs or scores were fabricated for them. The same full native source is indexed under `data/shared/` in the organized layout.
* Scores, complete API objects, reply-text-only records, native outputs and event-only records are distinct archival levels. Consult the manifest counts. `full_api` can include null content, reasoning only, invalid JSON or a length finish reason.
* A `stop` finish reason does not prove that a final answer exists. Conversely, `invalid_json` does not prove refusal. Inspect final content separately from reasoning and check parsing rules.
* Some exploratory files have a broader language or word inventory, different prompting regimes, or an unknown historical model snapshot. Directory/model labels are experimental labels as recorded; they do not independently establish vendor model identity. Observed API model IDs are retained where available.
* In the localized-prompt 108-language subset, 68 use the target language and 40 use a fallback language; do not describe all 108 as target-language prompting, or all fallback prompts as English.
* Some original runtime protocols and software environment versions could not be recovered. Each entry has a descriptor, but a descriptor-only status must not be reported as a complete launch configuration.
* PFER is not present in every score schema. Do not substitute PER for PFER or compute a pooled feature rate from unrelated denominators. The v1.0.0 portable summary does not recompute phonological features.
* Reasoning traces may contain speculative or incorrect claims. They are model observations, not validated phonological reference material. This evaluation sample does not represent all languages or communities.
