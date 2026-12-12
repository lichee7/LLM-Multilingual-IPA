# Provenance and version relationships

The original 99-row source manifest and file inventory are retained byte-for-byte as `manifest_v1.0.0.csv` and `files_v1.0.0.csv`. They document the source Release and are not active dataset indexes. `relationships.csv` records how source files relate to the selected final results. The current final-only index is `../../manifest.csv`, with full records in `../manifest_full.csv` and the selection in `../final_selection.json`.

The downloader materializes only the selected final files. Source-stage records in the original manifest are not additional independent experiments. Target and acquired record counts remain distinct, and unobserved runtime settings are not inferred.

The v1.0.0 Release assets and checksums are unchanged. Directory conversion changes paths and indexes, not the recorded experiment outputs or scores.
