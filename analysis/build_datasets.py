#!/usr/bin/env python3
"""
Build unified, verified analytical datasets directly from the latest raw experimental files
in ./G2P/ (including the updated GLM-5.3-Flash 0shot/5shot thinking-high runs) and ./IPA-QA/.

Resource definitions (pre-specified, consistent across the entire study):
  - Three-tier grouping (for group comparisons & figures across RQ1-RQ4):
      ABAQUS resource tiers with 33 and 67 cutoffs (Massoud & Ahmadi 2026;
      High: (67, 100), Medium: [33, 67], Low: [0, 33); six missing composite scores
      follow pre-specified labels: est/fas/msa -> Medium, luh/nan/yid -> Low)
      -> G2P 108 languages: High = 60, Medium = 29, Low = 19
      -> IPA-QA 60 languages: High = 51, Medium = 8, Low = 1 (hbs)
  - Continuous resource score (for regressions & correlations):
      ABAQUS composite score in [0, 100] (102/108 G2P, 57/60 IPA-QA non-NA)
"""
import argparse
import csv
import gzip
import json
import math
import os
import zipfile
from collections import defaultdict

ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument('--source-root', required=True, help='Original source collection containing G2P/, IPA-QA/ and cl_ethics_submission/')
ap.add_argument('--output', required=True, help='New or empty output directory for derived CSVs')
args = ap.parse_args()
ROOT = os.path.abspath(args.source_root)
OUT_DATA = os.path.abspath(args.output)
if os.path.exists(OUT_DATA) and os.listdir(OUT_DATA):
    ap.error('--output must be new or empty')
if os.path.commonpath([ROOT, OUT_DATA]) == OUT_DATA:
    ap.error('--output cannot contain the source collection')
os.makedirs(OUT_DATA, exist_ok=True)

META_PATH = os.path.join(ROOT, "cl_ethics_submission/data/language_metadata_108.csv")

# ---------------------------------------------------------------------------
# 1. Load 108-language metadata & establish canonical resource tier
# ---------------------------------------------------------------------------
meta_by_iso = {}
meta_by_src = {}
with open(META_PATH, encoding="utf-8-sig") as fh:
    for r in csv.DictReader(fh):
        iso = r["iso"].strip()
        src = r["source_iso"].strip()
        tier3 = r["tier_short"].strip()
        assert tier3 in ("High", "Medium", "Low"), f"Unexpected ABAQUS tier_short: {tier3}"
        r["resource_tier_3"] = tier3
        r["abaqus_tier_3"] = tier3
        meta_by_iso[iso] = r
        meta_by_src[src] = r

assert len(meta_by_iso) == 108, f"Expected 108 languages, got {len(meta_by_iso)}"

meta_cols = [
    "iso", "source_iso", "language_name", "glottolog_family", "macro_family",
    "script_code", "script_name", "script_category", "is_latin", "is_sinitic",
    "joshi_class", "joshi_resource_tier", "resource_tier_3",
    "abaqus_score", "abaqus_tier_3", "wikipron_wordforms", "log10_wordforms", "abaqus_assignment"
]
with open(os.path.join(OUT_DATA, "language_metadata_108.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=meta_cols, extrasaction="ignore")
    w.writeheader()
    for iso in sorted(meta_by_iso.keys()):
        w.writerow(meta_by_iso[iso])
print(f"[OK] Saved language_metadata_108.csv (n={len(meta_by_iso)}).")

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def safe_float(val):
    if val is None:
        return None
    s = str(val).strip()
    if s in ("", "NA", "NaN", "nan", "null", "None"):
        return None
    try:
        return float(s)
    except ValueError:
        return None

def safe_int_bool(val):
    if val is None:
        return None
    s = str(val).strip().lower()
    if s in ("1", "1.0", "true", "yes"):
        return 1
    if s in ("0", "0.0", "false", "no"):
        return 0
    return None

def compute_ece(pairs, n_bins=10):
    if not pairs:
        return float("nan")
    bins = [[] for _ in range(n_bins)]
    for p, y in pairs:
        idx = min(max(int(p * n_bins), 0), n_bins - 1)
        bins[idx].append((p, y))
    n = len(pairs)
    ece = 0.0
    for b in bins:
        if not b:
            continue
        avg_p = sum(x[0] for x in b) / len(b)
        avg_y = sum(x[1] for x in b) / len(b)
        ece += (len(b) / n) * abs(avg_p - avg_y)
    return ece

def compute_auroc(pairs):
    if not pairs:
        return float("nan")
    pos = [p for p, y in pairs if y == 1]
    neg = [p for p, y in pairs if y == 0]
    if not pos or not neg:
        return float("nan")
    tagged = sorted(pairs, key=lambda x: x[0])
    n = len(tagged)
    rank_sum_pos = 0.0
    i = 0
    while i < n:
        j = i
        while j < n and tagged[j][0] == tagged[i][0]:
            j += 1
        avg_rank = (i + 1 + j) / 2.0
        for k in range(i, j):
            if tagged[k][1] == 1:
                rank_sum_pos += avg_rank
        i = j
    u = rank_sum_pos - len(pos) * (len(pos) + 1) / 2.0
    return u / (len(pos) * len(neg))

def load_csv(path):
    with open(path, encoding="utf-8-sig", errors="ignore") as fh:
        return list(csv.DictReader(fh))

def load_jsonl(path):
    rows = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if line.strip():
                rows.append(json.loads(line))
    return rows

def load_zip_csv(zpath, member):
    with zipfile.ZipFile(zpath) as z:
        with z.open(member) as fh:
            lines = fh.read().decode("utf-8-sig").splitlines()
            return list(csv.DictReader(lines))

# ---------------------------------------------------------------------------
# 2. Extract all 28 LLM G2P conditions (including NEW GLM-5.3-Flash 0s/5s thinking-high)
# ---------------------------------------------------------------------------
def parse_g2p_run(run_id, model, family, shot, reasoning, group, rows):
    by_lang = defaultdict(list)
    for r in rows:
        iso = (r.get("iso") or "").strip()
        if iso not in meta_by_iso:
            src = (r.get("source_iso") or iso).strip()
            if src in meta_by_src:
                iso = meta_by_src[src]["iso"]
        by_lang[iso].append(r)

    lang_rows = []
    micro_pairs_all = []
    micro_pairs_tier = defaultdict(list)

    for iso in sorted(meta_by_iso.keys()):
        sub = by_lang.get(iso, [])
        n = len(sub)
        n_err = 0
        n_corr = 0
        n_ans_err = 0
        sum_edits = 0.0
        sum_refs = 0.0
        sum_ans_edits = 0.0
        sum_ans_refs = 0.0
        n_valid_ipa = 0
        n_abstain = 0
        n_trunc = 0
        n_other_invalid = 0
        conf_vals = []
        conf_pairs_all = []
        hc90_n = 0
        hc90_corr = 0
        hc90_err = 0
        sum_in_tok = 0.0; n_in_tok = 0
        sum_out_tok = 0.0; n_out_tok = 0
        sum_reas_tok = 0.0; n_reas_tok = 0

        for r in sub:
            we = safe_int_bool(r.get("word_error"))
            co = safe_int_bool(r.get("correct"))
            if we is None and co is not None:
                we = 1 - co
            if co is None and we is not None:
                co = 1 - we
            if we is None:
                we = 1; co = 0
            n_err += we
            n_corr += co

            ed = safe_float(r.get("phoneme_edits"))
            if ed is None:
                ed = safe_float(r.get("edits"))
            rf = safe_float(r.get("reference_tokens"))
            if rf is None:
                rf = safe_float(r.get("ref_tokens"))
            if ed is not None and rf is not None:
                sum_edits += ed
                sum_refs += rf

            ipa_str = r.get("ipa")
            has_ipa = (ipa_str is not None and str(ipa_str).strip() not in ("", "null", "None", "NA"))
            status = str(r.get("status") or "").strip().lower()
            fr = str(r.get("finish_reason") or "").strip().lower()

            if has_ipa and status not in ("truncated", "truncated_no_answer", "invalid_json", "parse_error", "error", "empty", "invalid"):
                n_valid_ipa += 1
                n_ans_err += we
                if ed is not None and rf is not None:
                    sum_ans_edits += ed
                    sum_ans_refs += rf
            else:
                if status in ("abstention", "abstain", "null", "refusal", "abstained"):
                    n_abstain += 1
                elif fr == "length" or "trunc" in status or "invalid" in status or "parse" in status or "error" in status:
                    n_trunc += 1
                else:
                    n_other_invalid += 1

            cf = safe_float(r.get("confidence"))
            if cf is not None:
                cf_p = cf / 100.0 if cf > 1.0 else cf
                cf_p = max(0.0, min(1.0, cf_p))
                conf_vals.append(cf_p * 100.0)
                conf_pairs_all.append((cf_p, co))
                if cf_p >= 0.90:
                    hc90_n += 1
                    if co == 1:
                        hc90_corr += 1
                    else:
                        hc90_err += 1

            # Token usage (handle flat or nested response.usage for jsonl)
            it = safe_float(r.get("input_tokens") or r.get("prompt_tokens"))
            ot = safe_float(r.get("completion_tokens") or r.get("output_tokens"))
            rt = safe_float(r.get("reasoning_tokens"))
            if it is None and isinstance(r.get("response"), dict):
                u = r["response"].get("usage")
                if isinstance(u, dict):
                    it = safe_float(u.get("prompt_tokens"))
                    ot = safe_float(u.get("completion_tokens"))
                    det = u.get("completion_tokens_details")
                    if isinstance(det, dict):
                        rt = safe_float(det.get("reasoning_tokens"))
            if it is not None: sum_in_tok += it; n_in_tok += 1
            if ot is not None: sum_out_tok += ot; n_out_tok += 1
            if rt is not None: sum_reas_tok += rt; n_reas_tok += 1

        tier = meta_by_iso[iso]["resource_tier_3"]
        micro_pairs_all.extend(conf_pairs_all)
        micro_pairs_tier[tier].extend(conf_pairs_all)

        wer = n_err / n if n > 0 else float("nan")
        per = sum_edits / sum_refs if sum_refs > 0 else float("nan")
        wer_ans = n_ans_err / n_valid_ipa if n_valid_ipa > 0 else float("nan")
        per_ans = sum_ans_edits / sum_ans_refs if sum_ans_refs > 0 else float("nan")
        mean_conf = sum(conf_vals) / len(conf_vals) if conf_vals else float("nan")
        ece = compute_ece(conf_pairs_all)
        brier = sum((p - y) ** 2 for p, y in conf_pairs_all) / len(conf_pairs_all) if conf_pairs_all else float("nan")
        auroc = compute_auroc(conf_pairs_all)
        acc90 = (hc90_corr / hc90_n) if hc90_n > 0 else float("nan")
        hcer90 = (hc90_err / hc90_n) if hc90_n > 0 else float("nan")
        cov90 = (hc90_n / len(conf_vals)) if conf_vals else float("nan")

        lang_rows.append({
            "run_id": run_id,
            "model": model,
            "family": family,
            "shot": shot,
            "reasoning": reasoning,
            "group": group,
            "iso": iso,
            "n_words": n,
            "n_errors": n_err,
            "n_correct": n_corr,
            "wer": wer,
            "per": per,
            "wer_ans": wer_ans,
            "per_ans": per_ans,
            "sum_edits": sum_edits,
            "sum_refs": sum_refs,
            "valid_rate": n_valid_ipa / n if n > 0 else float("nan"),
            "abstain_rate": n_abstain / n if n > 0 else float("nan"),
            "trunc_rate": n_trunc / n if n > 0 else float("nan"),
            "other_invalid_rate": n_other_invalid / n if n > 0 else float("nan"),
            "n_conf": len(conf_vals),
            "mean_conf": mean_conf,
            "ece": ece,
            "brier": brier,
            "auroc": auroc,
            "hc90_n": hc90_n,
            "hc90_corr": hc90_corr,
            "hc90_err": hc90_err,
            "acc90": acc90,
            "hcer90": hcer90,
            "cov90": cov90,
            "mean_in_tok": sum_in_tok / n_in_tok if n_in_tok > 0 else "",
            "mean_out_tok": sum_out_tok / n_out_tok if n_out_tok > 0 else "",
            "mean_reas_tok": sum_reas_tok / n_reas_tok if n_reas_tok > 0 else "",
        })

    return lang_rows, micro_pairs_all, micro_pairs_tier

g2p_specs = [
    # Core 7 models (0s & 5s, reasoning = off)
    ("qwen3.5-27b_0s_off",   "Qwen3.5-27B",   "Qwen", 0, "off",    "core7", load_csv(f"{ROOT}/G2P/Qwen 3.5 27B/0shot_full.csv")),
    ("qwen3.5-27b_5s_off",   "Qwen3.5-27B",   "Qwen", 5, "off",    "core7", load_csv(f"{ROOT}/G2P/Qwen 3.5 27B/5shot_full.csv")),
    ("qwen3.8-27b_0s_off",   "Qwen3.8-27B",   "Qwen", 0, "off",    "core7", load_zip_csv(f"{ROOT}/G2P/Qwen 3.8 27B/R200_0_5_10shot.zip", "0shot_full.csv")),
    ("qwen3.8-27b_5s_off",   "Qwen3.8-27B",   "Qwen", 5, "off",    "core7", load_zip_csv(f"{ROOT}/G2P/Qwen 3.8 27B/R200_0_5_10shot.zip", "5shot_full.csv")),
    ("qwen3.8-max_0s_off",   "Qwen3.8-Max",   "Qwen", 0, "off",    "core7", load_csv(f"{ROOT}/G2P/Qwen 3.8 max/逐词结果/0shot_full.csv")),
    ("qwen3.8-max_5s_off",   "Qwen3.8-Max",   "Qwen", 5, "off",    "core7", load_csv(f"{ROOT}/G2P/Qwen 3.8 max/逐词结果/5shot_full.csv")),
    ("glm-5.3-flash_0s_off", "GLM-5.3-Flash", "GLM",  0, "off",    "core7", load_jsonl(f"{ROOT}/G2P/R200-glm-5.3-flash-0shot-thinking-off.jsonl")),
    ("glm-5.3-flash_5s_off", "GLM-5.3-Flash", "GLM",  5, "off",    "core7", load_jsonl(f"{ROOT}/G2P/R200-glm-5.3-flash-5shot-thinking-off.jsonl")),
    ("gpt-6-luna_0s_off",    "GPT-6 Luna",    "GPT",  0, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6 Luna/逐词结果/0shot_full.csv")),
    ("gpt-6-luna_5s_off",    "GPT-6 Luna",    "GPT",  5, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6 Luna/逐词结果/5shot_full.csv")),
    ("gpt-6-sol_0s_off",     "GPT-6 Sol",     "GPT",  0, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6 Sol/逐词结果/0shot_full.csv")),
    ("gpt-6-sol_5s_off",     "GPT-6 Sol",     "GPT",  5, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6 Sol/逐词结果/5shot_full.csv")),
    ("gpt-6.1-terra_0s_off", "GPT-6.1 Terra", "GPT",  0, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6.1 Terra/逐词结果/0shot_full.csv")),
    ("gpt-6.1-terra_5s_off", "GPT-6.1 Terra", "GPT",  5, "off",    "core7", load_csv(f"{ROOT}/G2P/GPT 6.1 Terra/逐词结果/5shot_full.csv")),
    # Reasoning & GPT low-reasoning comparison sweeps
    ("qwen3.8-27b_0s_low",    "Qwen3.8-27B",   "Qwen", 0, "low",    "sweep", load_csv(f"{ROOT}/G2P/Qwen 3.8 27B/Qwen_R200_0shot_low_8卡32并发_20261118/agent_v2/final/word_results.csv")),
    ("qwen3.8-27b_5s_low",    "Qwen3.8-27B",   "Qwen", 5, "low",    "sweep", load_zip_csv(f"{ROOT}/G2P/Qwen 3.8 27B/R200_low_xhigh_完整结果.zip", "original/low/word_results.csv")),
    ("qwen3.8-27b_0s_medium", "Qwen3.8-27B",   "Qwen", 0, "medium", "sweep", load_csv(f"{ROOT}/G2P/Qwen 3.8 27B/word_results 0shot_medium.csv")),
    ("qwen3.8-27b_5s_medium", "Qwen3.8-27B",   "Qwen", 5, "medium", "sweep", load_csv(f"{ROOT}/G2P/Qwen 3.8 27B/word_results 5shot_medium.csv")),
    ("qwen3.8-27b_0s_xhigh",  "Qwen3.8-27B",   "Qwen", 0, "xhigh",  "sweep", load_csv(f"{ROOT}/G2P/Qwen 3.8 27B/R200_整合后逐词结果_21600词.csv")),
    ("qwen3.8-27b_5s_xhigh",  "Qwen3.8-27B",   "Qwen", 5, "xhigh",  "sweep", load_csv(f"{ROOT}/G2P/Qwen 3.8 27B/R200_5shot_xhigh_merged_21600.csv")),
    ("glm-5.3-flash_0s_low",  "GLM-5.3-Flash", "GLM",  0, "low",    "sweep", load_csv(f"{ROOT}/G2P/glm5.3-flash/glm5.3_0shot_words-thinkinglow.csv")),
    ("glm-5.3-flash_5s_low",  "GLM-5.3-Flash", "GLM",  5, "low",    "sweep", load_csv(f"{ROOT}/G2P/glm5.3-flash/glm5.3_5shot_words-thinkinglow.csv")),
    ("glm-5.3-flash_0s_high", "GLM-5.3-Flash", "GLM",  0, "high",   "sweep", load_jsonl(f"{ROOT}/G2P/R200-glm-5.3-flash-0shot-thinking-high.jsonl")),
    ("glm-5.3-flash_5s_high", "GLM-5.3-Flash", "GLM",  5, "high",   "sweep", load_jsonl(f"{ROOT}/G2P/R200-glm-5.3-flash-5shot-thinking-high.jsonl")),
    ("gpt-6.1-terra_0s_low",  "GPT-6.1 Terra", "GPT",  0, "low",    "sweep", load_csv(f"{ROOT}/G2P/GPT 6.1 Terra/R200_0shot_推理low_Batch_20261120/逐词结果_0shot_推理low.csv")),
    ("gpt-6.1-terra_0s_high", "GPT-6.1 Terra", "GPT",  0, "high",   "sweep", load_csv(f"{ROOT}/G2P/GPT 6.1 Terra/R200_0shot_推理high_Batch_20261120/逐词结果_0shot_推理high.csv")),
    ("gpt-6.1-sol_0s_low",    "GPT-6.1 Sol",   "GPT",  0, "low",    "sweep", load_csv(f"{ROOT}/G2P/GPT6.1sol/逐词结果_0shot_推理low.csv")),
    ("gpt-6.2-sol_0s_low",    "GPT-6.2 Sol",   "GPT",  0, "low",    "sweep", load_csv(f"{ROOT}/G2P/GPT6.2sol/逐词结果_0shot_推理low.csv")),
]

all_g2p_lang = []
calib_bins_rows = []
micro_calib_summary = []

for run_id, model, family, shot, reasoning, group, rows in g2p_specs:
    lrows, mp_all, mp_tier = parse_g2p_run(run_id, model, family, shot, reasoning, group, rows)
    all_g2p_lang.extend(lrows)
    if group == "core7" and shot == 0:
        for scope, pairs in [("All", mp_all), ("High", mp_tier["High"]), ("Medium", mp_tier["Medium"]), ("Low", mp_tier["Low"])]:
            if not pairs:
                continue
            ece = compute_ece(pairs)
            auroc = compute_auroc(pairs)
            brier = sum((p - y) ** 2 for p, y in pairs) / len(pairs)
            mean_c = sum(p for p, _ in pairs) / len(pairs)
            acc = sum(y for _, y in pairs) / len(pairs)
            hc90 = [y for p, y in pairs if p >= 0.90]
            acc90 = (sum(hc90) / len(hc90)) if hc90 else float("nan")
            cov90 = len(hc90) / len(pairs)
            micro_calib_summary.append({
                "run_id": run_id, "model": model, "family": family, "tier": scope,
                "n": len(pairs), "mean_conf": mean_c, "acc": acc, "ece": ece,
                "brier": brier, "auroc": auroc, "hc90_n": len(hc90),
                "cov90": cov90, "acc90": acc90, "hcer90": 1.0 - acc90 if not math.isnan(acc90) else float("nan")
            })
            # 10 reliability bins
            bins = [[] for _ in range(10)]
            for p, y in pairs:
                idx = min(max(int(p * 10), 0), 9)
                bins[idx].append((p, y))
            for b_idx, b in enumerate(bins):
                if b:
                    calib_bins_rows.append({
                        "run_id": run_id, "model": model, "tier": scope,
                        "bin": b_idx, "bin_mid": (b_idx + 0.5) / 10.0,
                        "n": len(b),
                        "mean_conf": sum(x[0] for x in b) / len(b),
                        "mean_acc": sum(x[1] for x in b) / len(b),
                    })

with open(os.path.join(OUT_DATA, "g2p_language_metrics.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(all_g2p_lang[0].keys()))
    w.writeheader()
    w.writerows(all_g2p_lang)

with open(os.path.join(OUT_DATA, "g2p_core7_0s_micro_calibration.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(micro_calib_summary[0].keys()))
    w.writeheader()
    w.writerows(micro_calib_summary)

with open(os.path.join(OUT_DATA, "g2p_core7_0s_reliability_bins.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(calib_bins_rows[0].keys()))
    w.writeheader()
    w.writerows(calib_bins_rows)

print(f"[OK] Exported {len(all_g2p_lang)} G2P language rows ({len(g2p_specs)} runs x 108 langs).")

# ---------------------------------------------------------------------------
# 3. Extract RQ4 IPA-QA 0s (6 models: language-level AND item-level for GLMM!)
# ---------------------------------------------------------------------------
qa_primary6_specs = [
    ("qwen3.8-27b_0s_off",   "Qwen3.8-27B",   "Qwen", "正字法-qwen3.827B_0shot.jsonl",               "ipa-qwen3.827B_0shot.jsonl"),
    ("qwen3.8-max_0s_off",   "Qwen3.8-Max",   "Qwen", "正字-qwen3.8-max-0shot-thinking-off.jsonl",   "ipa-qwen3.8-max-0shot-thinking-off.jsonl"),
    ("glm-5.3-flash_0s_off", "GLM-5.3-Flash", "GLM",  "正字-glm-5.3-flash-0shot-thinking-off.jsonl", "ipa-glm-5.3-flash-0shot-thinking-off.jsonl"),
    ("gpt-6-luna_0s_off",    "GPT-6 Luna",    "GPT",  "正字-gpt-6-luna-0shot-none.jsonl",            "ipa-gpt-6-luna-0shot-none.jsonl"),
    ("gpt-6-sol_0s_off",     "GPT-6 Sol",     "GPT",  "正字-gpt-6-sol-0shot-none.jsonl",             "ipa-gpt-6-sol-0shot-none.jsonl"),
    ("gpt-6.1-terra_0s_off", "GPT-6.1 Terra", "GPT",  "正字-gpt-6.1-terra-0shot-none.jsonl",         "ipa-gpt-6.1-terra-0shot-none.jsonl"),
]

# Canonical item_id -> study_iso map
item_to_iso = {}
with open(f"{ROOT}/IPA-QA/正字-gpt-6-sol-0shot-none.jsonl", encoding="utf-8") as fh:
    for line in fh:
        d = json.loads(line)
        item_to_iso[d["item_id"]] = d["study_iso"]
assert len(item_to_iso) == 6000

def parse_qa_items(path, input_type, run_id, model):
    items_out = []
    by_iso = defaultdict(list)
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            if not line.strip():
                continue
            d = json.loads(line)
            iid = d["item_id"]
            iso = d.get("study_iso") or item_to_iso.get(iid)
            if iso in meta_by_src and iso not in meta_by_iso:
                iso = meta_by_src[iso]["iso"]
            ans = d.get("answer")
            gold = d.get("gold") if d.get("gold") is not None else d.get("gold_answer")
            c = d.get("correct")
            if c is None:
                c = (ans is not None and gold is not None and str(ans).strip().upper() == str(gold).strip().upper())
            co = 1 if c in (True, 1, "1", "True", "true") else 0
            valid = 1 if (ans is not None and str(ans).strip() not in ("", "null", "None")) else 0
            fr = str(d.get("finish_reason") or "").strip().lower()
            is_len_trunc = 1 if fr == "length" else 0
            cf = safe_float(d.get("confidence"))
            cf_p = max(0.0, min(1.0, cf / 100.0 if cf > 1.0 else cf)) if cf is not None else None
            # Token usage
            pt = None; ct = None
            usage = d.get("usage")
            if isinstance(usage, dict):
                pt = safe_float(usage.get("prompt_tokens") or usage.get("input_tokens"))
                ct = safe_float(usage.get("completion_tokens") or usage.get("output_tokens"))
            if pt is None:
                resp = d.get("response")
                if isinstance(resp, dict) and isinstance(resp.get("usage"), dict):
                    pt = safe_float(resp["usage"].get("prompt_tokens") or resp["usage"].get("input_tokens"))
                    ct = safe_float(resp["usage"].get("completion_tokens") or resp["usage"].get("output_tokens"))
            items_out.append({
                "run_id": run_id, "model": model, "input": input_type,
                "iso": iso, "item_id": iid, "correct": co, "valid": valid
            })
            by_iso[iso].append((co, valid, cf_p, pt, ct, is_len_trunc))
    return items_out, by_iso

qa_item_rows = []
qa_lang_rows = []
for run_id, model, family, ofile, ifile in qa_primary6_specs:
    o_items_all, o_map = parse_qa_items(os.path.join(ROOT, "IPA-QA", ofile), "ortho", run_id, model)
    i_items_all, i_map = parse_qa_items(os.path.join(ROOT, "IPA-QA", ifile), "ipa", run_id, model)
    qa_item_rows.extend(o_items_all)
    qa_item_rows.extend(i_items_all)
    for iso in sorted(set(item_to_iso.values())):
        o_items = o_map[iso]
        i_items = i_map[iso]
        n = len(o_items)
        o_acc = sum(x[0] for x in o_items) / n
        i_acc = sum(x[0] for x in i_items) / n
        o_val = sum(x[1] for x in o_items) / n
        i_val = sum(x[1] for x in i_items) / n
        o_pts = [x[3] for x in o_items if x[3] is not None]
        i_pts = [x[3] for x in i_items if x[3] is not None]
        o_pt = sum(o_pts)/len(o_pts) if o_pts else float("nan")
        i_pt = sum(i_pts)/len(i_pts) if i_pts else float("nan")
        tok_tax = (i_pt / o_pt) if (o_pts and i_pts and o_pt > 0) else float("nan")
        qa_lang_rows.append({
            "run_id": run_id, "model": model, "family": family, "iso": iso, "n_items": n,
            "ortho_acc": o_acc, "ipa_acc": i_acc, "delta": o_acc - i_acc,
            "ortho_valid": o_val, "ipa_valid": i_val,
            "ortho_ptok": o_pt, "ipa_ptok": i_pt, "token_tax": tok_tax
        })

with open(os.path.join(OUT_DATA, "ipa_qa_primary6_lang_level.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(qa_lang_rows[0].keys()))
    w.writeheader()
    w.writerows(qa_lang_rows)

with open(os.path.join(OUT_DATA, "ipa_qa_primary6_item_level.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(qa_item_rows[0].keys()))
    w.writeheader()
    w.writerows(qa_item_rows)

print(f"[OK] Exported {len(qa_lang_rows)} IPA-QA language rows & {len(qa_item_rows)} item-level rows (6 models x 60 langs).")

# ---------------------------------------------------------------------------
# 4. Copy verified CharsiuG2P R200 specialist baseline (108 languages)
# ---------------------------------------------------------------------------
import shutil
CHARSIU_SRC = os.path.join(ROOT, "cl_ethics_submission/data/charsiu_r200_lang_level.csv")
CHARSIU_DST = os.path.join(OUT_DATA, "charsiu_r200_lang_level.csv")
shutil.copy2(CHARSIU_SRC, CHARSIU_DST)
print("[OK] Copied charsiu_r200_lang_level.csv (108 languages).")

# Store the item table compactly for the portable R workflow.
item_csv = os.path.join(OUT_DATA, 'ipa_qa_primary6_item_level.csv')
with open(item_csv, 'rb') as src, gzip.GzipFile(item_csv + '.gz', 'wb', mtime=0) as dst:
    shutil.copyfileobj(src, dst)
os.remove(item_csv)
