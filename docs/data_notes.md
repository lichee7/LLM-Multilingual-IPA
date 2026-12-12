# Data usage notes

* Each experimental condition is provided as one final result. Replacement responses are already incorporated; do not append them as new items. Different prompting strategies, shot counts and effort settings remain distinct experiments.
* CharsiuG2P covers 21,579 of the 21,600 R200 targets; 15 `cmn` and six `nya` targets were not found in the acquired native output source. No outputs or scores were fabricated for them. The same full native source is indexed under `data/shared/` in the organized layout (the original manifest's exploratory partition spelling is preserved in provenance).
* Scores, complete API objects, reply-text-only records, native outputs and event-only records are distinct archival levels. Consult the manifest counts. `full_api` can include null content, reasoning only, invalid JSON or a length finish reason.
* A `stop` finish reason does not prove that a final answer exists. Conversely, `invalid_json` does not prove refusal. Inspect final content separately from reasoning and check parsing rules.
* Some exploratory files have a broader language or word inventory, different prompting regimes, or an unknown historical model snapshot. Directory/model labels are experimental labels as recorded; they do not independently establish vendor model identity. Observed API model IDs are retained where available.
* In the localized-prompt 108-language subset, 68 use the target language and 40 use a fallback language; do not describe all 108 as target-language prompting, or all fallback prompts as English.
* Some original runtime protocols and software environment versions could not be recovered. Each entry has a descriptor, but a descriptor-only status must not be reported as a complete launch configuration.
* PFER is not present in every score schema. Do not substitute PER for PFER or compute a pooled feature rate from unrelated denominators. The v1.0.0 portable summary does not recompute phonological features.
* Reasoning traces may contain speculative or incorrect claims. They are model observations, not validated phonological reference material. This evaluation sample does not represent all languages or communities.
