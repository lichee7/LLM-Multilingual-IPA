# Provenance and version relationships

The original 99-row manifest and file inventory are retained byte-for-byte as `manifest_v1.0.0.csv` and `files_v1.0.0.csv`. `relationships.csv` preserves subset, merge, rerun and shared-source relationships. Source availability and configuration scope remain in `../manifest_full.csv`; item-level gaps and pending batches are preserved from the original release under `release-files/` after downloading.

The compact manifest is a navigation view, not a replacement for these records. In particular, `paper` means the primary conditions; history rows must not be counted as additional independent experiments. The Charsiu R200 baseline has 21,600 target items and 21,579 archived score/response rows; missing items are not silently filled. Historical model versions and unobserved runtime settings are not inferred.

The v1.0.0 Release assets and checksums are unchanged. Directory conversion changes paths and indexes, not the recorded experiment outputs or scores.
