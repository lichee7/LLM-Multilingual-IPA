# Sources and licensing

## Data sources

* **WikiPron / Wiktionary contributors**: multilingual orthography–pronunciation pairs and accepted IPA references. [WikiPron](https://github.com/CUNY-CL/wikipron), [WikiPron paper](https://aclanthology.org/2020.lrec-1.521/), [Wiktionary copyright policy](https://en.wiktionary.org/wiki/Wiktionary:Copyrights). WikiPron software's Apache-2.0 license is distinct from the Wiktionary-derived data's attribution/share-alike requirements. The release includes filtered/sampled word inventories and derived reference fields; per-file/item source identifiers are retained where acquired. Original scrape dates and source revisions are not known for every historical subset.
* **Belebele (Bandarkar et al., 2024)**: reading-comprehension items in parallel language variants. [Dataset](https://github.com/facebookresearch/belebele), [paper](https://aclanthology.org/2024.acl-long.44/), [data license](https://github.com/facebookresearch/belebele/blob/main/LICENSE_CC-BY-SA4.0). The released evaluation subset selects 60 overlapping languages, 100 items per language, with paired orthographic and IPA-rendered conditions. IPA versions and model requests are transformed evaluation inputs. This release does not redistribute the separate Belebele training-mixture collection or its assembly code.
* **CharsiuG2P**: specialist-model native predictions and an R200 subset derived by matching available item IDs. [Upstream project](https://github.com/lingjzhu/CharsiuG2P). No model weights are included; upstream software/model terms continue to apply.
* **Language metadata**: acquired study tables retain language families, scripts, resource scores and grouping rules. Family metadata cites Glottolog; resource tiers use the study's ABAQUS composite thresholds (Low <33, Medium 33–67 inclusive, High >67). Historical alternative resource fields are retained as separate columns. Consult the manuscript for the analysis rationale; do not treat resource tiers as intrinsic characteristics of speakers or communities.
* **Model-generated observations**: final replies, reasoning traces, confidence, usage, parser outcomes and derived score tables from the recorded experimental runs. Provider/model labels reflect archived metadata. Upstream datasets remain attributable even when quoted within prompts or reasoning.

Public preparation removes internal operational addresses, credential values and local/cluster home prefixes; it does not invent missing responses, infer missing runtime parameters or change parsed scores. JSON whitespace and gzip encoding can change. A public preparation summary and file-level redaction indicators accompany the dataset. Internal source-copy logs and the unpublished manuscript are excluded.

## Licensing

**Dataset and original data documentation: Creative Commons Attribution–ShareAlike 4.0 International (CC BY-SA 4.0).** See the [license deed](https://creativecommons.org/licenses/by-sa/4.0/) and [legal code](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en). Attribute this release and the underlying sources in [Data sources](#data-sources), identify modifications, link the license and apply the required share-alike terms to adaptations.

**Original project code: MIT**, as set out in [LICENSE](../LICENSE). This includes the newly supplied download and score-summary utilities. The MIT license applies to code, not to the underlying WikiPron/Wiktionary or Belebele data. Existing third-party notices and rights remain in force; this release does not relicense third-party code, model weights or source material.

The CC BY-SA license is granted only to the extent the contributors have rights to grant it. Dataset excerpts, transformations and prompts retain applicable upstream attribution/share-alike requirements. No model weights, credentials, internal service access or license to use provider APIs is supplied. Cite the data release and relevant source datasets rather than citing only the repository's software license.

Repository maintainer: [lichee7](https://github.com/lichee7). Formal manuscript authorship will be added with the paper; no author names or DOI are invented here.
