#!/usr/bin/env Rscript
# ============================================================================
# Comprehensive Statistical Analysis Suite (Final Research Design: RQ1 - RQ4)
# Pure R (nlme, stats, boot) + Exact 31-point Gauss-Hermite Binomial GLMM
# Conventions:
#   - Core 7 models: Qwen3.5-27B, Qwen3.8-27B, Qwen3.8-Max, GLM-5.3-Flash,
#                    GPT-6 Luna, GPT-6 Sol, GPT-6.1 Terra
#   - Resource grouping (uniform across entire paper):
#       ABAQUS three-tier taxonomy (Low [0, 33), Medium [33, 67], High (67, 100))
#       G2P 108 langs: High=60, Medium=29, Low=19
#       IPA-QA 60 langs: High=51, Medium=8, Low=1 (hbs)
#   - Continuous resource predictor (regressions & correlations):
#       ABAQUS composite score [0, 100] (Massoud & Ahmadi 2026)
#   - Disparity metrics: cross-lingual SD, Low - High resource group difference
#   - Bootstrap: B = 2000 language-level resamples (seed = 20261208)
#   - Multiple comparisons: Holm correction
# ============================================================================

suppressPackageStartupMessages({
  library(nlme)
  library(stats)
})

set.seed(20261208)
B_BOOT <- 2000

# Repository-relative inputs; optional command-line paths allow isolated outputs.
script_arg <- grep("^--file=", commandArgs(FALSE), value=TRUE)[1]
script_dir <- dirname(normalizePath(sub("^--file=", "", script_arg)))
ROOT <- dirname(script_dir)
args <- commandArgs(TRUE)
option <- function(name, default) {
  k <- match(name, args)
  if (is.na(k)) return(default)
  if (k == length(args)) stop(paste("Missing value for", name))
  args[k + 1L]
}
DATA_DIR <- option("--data-dir", file.path(ROOT, "data", "summary", "inputs"))
RES_DIR <- option("--output", file.path(ROOT, "outputs", "statistics"))
dir.create(RES_DIR, showWarnings = FALSE, recursive = TRUE)
for (rq in c("rq1", "rq2", "rq3", "rq4")) dir.create(file.path(RES_DIR, rq), recursive=TRUE, showWarnings=FALSE)

sink(file.path(RES_DIR, "full_statistical_report.txt"), split = TRUE)

cat("========================================================================\n")
cat("STATISTICAL ANALYSIS REPORT — FINAL RESEARCH DESIGN (RQ1 - RQ4)\n")
cat("========================================================================\n\n")

# ----------------------------------------------------------------------------
# Load datasets
# ----------------------------------------------------------------------------
meta    <- read.csv(file.path(DATA_DIR, "language_metadata_108.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))
g2p     <- read.csv(file.path(DATA_DIR, "g2p_language_metrics.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))
rel_bin <- read.csv(file.path(DATA_DIR, "g2p_core7_0s_reliability_bins.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))
qa_lang <- read.csv(file.path(DATA_DIR, "ipa_qa_primary6_lang_level.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))
qa_item <- read.csv(file.path(DATA_DIR, "ipa_qa_primary6_item_level.csv.gz"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))

meta$tier3 <- factor(meta$resource_tier_3, levels = c("High", "Medium", "Low"))
meta$res10 <- meta$abaqus_score / 10.0  # per 10 ABAQUS points (range 0..10)
meta$res_z <- as.numeric(scale(meta$abaqus_score))

g2p <- merge(g2p, meta, by = "iso", all.x = TRUE)
g2p$per_pct <- 100 * g2p$per
g2p$wer_pct <- 100 * g2p$wer
g2p$acc90_pct <- 100 * g2p$acc90
g2p$hcer90_pct <- 100 * g2p$hcer90
g2p$cov90_pct <- 100 * g2p$cov90
g2p$ece_pct <- 100 * g2p$ece
g2p$valid_pct <- 100 * g2p$valid_rate
g2p$trunc_pct <- 100 * g2p$trunc_rate

qa_lang <- merge(qa_lang, meta, by = "iso", all.x = TRUE)
qa_lang$ortho_pct <- 100 * qa_lang$ortho_acc
qa_lang$ipa_pct   <- 100 * qa_lang$ipa_acc
qa_lang$delta_pp  <- 100 * qa_lang$delta
# Smoothed empirical logit for log-odds verification (n = 100 items/lang)
qa_lang$ortho_logit <- qlogis((qa_lang$ortho_acc * qa_lang$n_items + 0.5) / (qa_lang$n_items + 1))
qa_lang$ipa_logit   <- qlogis((qa_lang$ipa_acc   * qa_lang$n_items + 0.5) / (qa_lang$n_items + 1))

CORE7_MODELS <- c("Qwen3.5-27B", "Qwen3.8-27B", "Qwen3.8-Max",
                  "GLM-5.3-Flash", "GPT-6 Luna", "GPT-6 Sol", "GPT-6.1 Terra")
QA6_MODELS   <- c("Qwen3.8-27B", "Qwen3.8-Max", "GLM-5.3-Flash",
                  "GPT-6 Luna", "GPT-6 Sol", "GPT-6.1 Terra")

cat("Resource Tier Counts (ABAQUS 33/67 — Unified Three-Tier Grouping):\n")
cat("  G2P (108 languages):    "); print(table(meta$tier3))
qa_isos <- unique(qa_lang$iso)
cat("  IPA-QA (60 languages):  "); print(table(meta$tier3[meta$iso %in% qa_isos]))
cat(sprintf("  Continuous ABAQUS non-NA: %d/108 G2P, %d/60 IPA-QA\n\n",
            sum(!is.na(meta$abaqus_score)),
            sum(!is.na(meta$abaqus_score[meta$iso %in% qa_isos]))))

# ----------------------------------------------------------------------------
# Helper functions: language-level bootstrap, Dunn's test, Nakagawa R2
# ----------------------------------------------------------------------------
boot_ci <- function(vals, alpha = 0.05) {
  qs <- quantile(vals, probs = c(alpha / 2, 1 - alpha / 2), na.rm = TRUE, names = FALSE)
  c(lo = qs[1], hi = qs[2])
}

resample_idx <- function(idx) {
  if (length(idx) <= 1L) return(idx)
  sample(idx, length(idx), replace = TRUE)
}

# Language-level bootstrap for SD and Low - High difference of a single vector y with tier3
boot_disparity <- function(y, tier3, B = B_BOOT) {
  idx_H <- which(tier3 == "High")
  idx_M <- which(tier3 == "Medium")
  idx_L <- which(tier3 == "Low")
  n <- length(y)
  sd_obs  <- sd(y, na.rm = TRUE)
  gap_obs <- mean(y[idx_L], na.rm = TRUE) - mean(y[idx_H], na.rm = TRUE)
  can_gap_ci <- (length(idx_L) >= 2L && length(idx_H) >= 2L)
  sd_b  <- numeric(B)
  gap_b <- rep(NA_real_, B)
  for (b in seq_len(B)) {
    sAll <- sample.int(n, n, replace = TRUE)
    sd_b[b] <- sd(y[sAll], na.rm = TRUE)
    if (can_gap_ci) {
      sH <- resample_idx(idx_H)
      sL <- resample_idx(idx_L)
      gap_b[b] <- mean(y[sL], na.rm = TRUE) - mean(y[sH], na.rm = TRUE)
    }
  }
  gap_lo <- if (can_gap_ci) boot_ci(gap_b)[["lo"]] else NA_real_
  gap_hi <- if (can_gap_ci) boot_ci(gap_b)[["hi"]] else NA_real_
  c(sd = sd_obs, sd_lo = boot_ci(sd_b)[["lo"]], sd_hi = boot_ci(sd_b)[["hi"]],
    gap_lh = gap_obs, gap_lo = gap_lo, gap_hi = gap_hi)
}

# Paired language-level bootstrap for change in mean, SD, Low-High gap, and Non-High-High gap (after - before)
boot_disparity_change <- function(y_before, y_after, tier3, B = B_BOOT) {
  idx_H  <- which(tier3 == "High")
  idx_M  <- which(tier3 == "Medium")
  idx_L  <- which(tier3 == "Low")
  idx_NH <- which(tier3 %in% c("Low", "Medium"))
  n <- length(y_before)
  dmean_obs <- mean(y_after, na.rm = TRUE) - mean(y_before, na.rm = TRUE)
  dsd_obs   <- sd(y_after, na.rm = TRUE)   - sd(y_before, na.rm = TRUE)
  gap_b0 <- mean(y_before[idx_L], na.rm = TRUE) - mean(y_before[idx_H], na.rm = TRUE)
  gap_a0 <- mean(y_after[idx_L],  na.rm = TRUE) - mean(y_after[idx_H],  na.rm = TRUE)
  dgap_obs <- gap_a0 - gap_b0
  nh_b0 <- mean(y_before[idx_NH], na.rm = TRUE) - mean(y_before[idx_H], na.rm = TRUE)
  nh_a0 <- mean(y_after[idx_NH],  na.rm = TRUE) - mean(y_after[idx_H],  na.rm = TRUE)
  dnh_obs <- nh_a0 - nh_b0
  can_gap_ci <- (length(idx_L) >= 2L && length(idx_H) >= 2L)
  can_nh_ci  <- (length(idx_NH) >= 2L && length(idx_H) >= 2L)
  dmean_b <- numeric(B); dsd_b <- numeric(B)
  dgap_b  <- rep(NA_real_, B); dnh_b <- rep(NA_real_, B)
  for (b in seq_len(B)) {
    sAll <- sample.int(n, n, replace = TRUE)
    dmean_b[b] <- mean(y_after[sAll], na.rm = TRUE) - mean(y_before[sAll], na.rm = TRUE)
    dsd_b[b]   <- sd(y_after[sAll], na.rm = TRUE)   - sd(y_before[sAll], na.rm = TRUE)
    if (can_gap_ci) {
      sH <- resample_idx(idx_H)
      sL <- resample_idx(idx_L)
      dgap_b[b] <- (mean(y_after[sL], na.rm = TRUE) - mean(y_after[sH], na.rm = TRUE)) -
                   (mean(y_before[sL], na.rm = TRUE) - mean(y_before[sH], na.rm = TRUE))
    }
    if (can_nh_ci) {
      sH  <- resample_idx(idx_H)
      sNH <- resample_idx(idx_NH)
      dnh_b[b] <- (mean(y_after[sNH], na.rm = TRUE) - mean(y_after[sH], na.rm = TRUE)) -
                  (mean(y_before[sNH], na.rm = TRUE) - mean(y_before[sH], na.rm = TRUE))
    }
  }
  c(dmean = dmean_obs, dmean_lo = boot_ci(dmean_b)[["lo"]], dmean_hi = boot_ci(dmean_b)[["hi"]],
    dsd = dsd_obs, dsd_lo = boot_ci(dsd_b)[["lo"]], dsd_hi = boot_ci(dsd_b)[["hi"]],
    gap_before = gap_b0, gap_after = gap_a0,
    dgap = dgap_obs,
    dgap_lo = if (can_gap_ci) boot_ci(dgap_b)[["lo"]] else NA_real_,
    dgap_hi = if (can_gap_ci) boot_ci(dgap_b)[["hi"]] else NA_real_,
    nh_before = nh_b0, nh_after = nh_a0,
    dnh = dnh_obs,
    dnh_lo = if (can_nh_ci) boot_ci(dnh_b)[["lo"]] else NA_real_,
    dnh_hi = if (can_nh_ci) boot_ci(dnh_b)[["hi"]] else NA_real_)
}

# Exact Dunn's post-hoc test with tie correction + Holm adjustment
dunn_test_holm <- function(y, g) {
  ok <- !is.na(y) & !is.na(g)
  y <- y[ok]; g <- droplevels(factor(g[ok]))
  N <- length(y)
  r <- rank(y, ties.method = "average")
  tie_counts <- table(r)
  tie_corr <- sum(tie_counts^3 - tie_counts) / (12 * (N - 1))
  var_base <- N * (N + 1) / 12 - tie_corr
  levs <- levels(g)
  pairs <- combn(levs, 2, simplify = FALSE)
  rows <- lapply(pairs, function(pr) {
    r1 <- r[g == pr[1]]; r2 <- r[g == pr[2]]
    n1 <- length(r1); n2 <- length(r2)
    z <- (mean(r1) - mean(r2)) / sqrt(var_base * (1 / n1 + 1 / n2))
    p <- 2 * pnorm(-abs(z))
    data.frame(group1 = pr[1], group2 = pr[2],
               median1 = median(y[g == pr[1]]), median2 = median(y[g == pr[2]]),
               mean1 = mean(y[g == pr[1]]), mean2 = mean(y[g == pr[2]]),
               z = z, p_raw = p, stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, rows)
  out$p_holm <- p.adjust(out$p_raw, method = "holm")
  out
}

nakagawa_r2 <- function(mod) {
  X <- model.matrix(formula(mod), data = mod$data)
  beta <- fixef(mod)
  var_f <- var(as.numeric(X %*% beta))
  vc <- as.numeric(VarCorr(mod)[, "Variance"])
  list(R2m = var_f / (var_f + vc[1] + vc[2]),
       R2c = (var_f + vc[1]) / (var_f + vc[1] + vc[2]),
       ICC = vc[1] / (vc[1] + vc[2]))
}

# ============================================================================
# SECTION 4.1: OPERATIONAL DIAGNOSTICS (Valid Reply Rate & Truncation)
# ============================================================================
cat("========================================================================\n")
cat("PRELIMINARY: VALID REPLY RATES & OPERATIONAL DIAGNOSTICS\n")
cat("========================================================================\n")
op_sum <- do.call(rbind, lapply(unique(g2p$run_id), function(rid) {
  sub <- g2p[g2p$run_id == rid, ]
  data.frame(
    run_id = rid, model = sub$model[1], shot = sub$shot[1], reasoning = sub$reasoning[1],
    group = sub$group[1],
    mean_per = mean(sub$per_pct), mean_wer = mean(sub$wer_pct),
    valid_pct = mean(sub$valid_pct), abstain_pct = mean(sub$abstain_rate)*100,
    trunc_pct = mean(sub$trunc_pct),
    valid_H = mean(sub$valid_pct[sub$tier3 == "High"]),
    valid_M = mean(sub$valid_pct[sub$tier3 == "Medium"]),
    valid_L = mean(sub$valid_pct[sub$tier3 == "Low"]),
    stringsAsFactors = FALSE
  )
}))
print(op_sum, digits = 3, row.names = FALSE)
write.csv(op_sum, file.path(RES_DIR, "rq3/response_quality.csv"), row.names = FALSE)

# ============================================================================
# RQ1: HOW UNEQUAL IS LLM G2P PERFORMANCE, AND WHAT EXPLAINS THIS DISPARITY?
# Data: G2P 0s, Core 7 models
# ============================================================================
cat("\n========================================================================\n")
cat("RQ1: CROSS-LINGUAL G2P DISPARITY & LINGUISTIC DETERMINANTS (0s, CORE 7)\n")
cat("========================================================================\n")

c7_0s <- g2p[g2p$group == "core7" & g2p$shot == 0, ]
c7_0s$model <- factor(c7_0s$model, levels = CORE7_MODELS)

# 1A. Friedman test (language = groups, model = blocks) + Kendall's W
fr_rq1 <- friedman.test(per_pct ~ iso | model, data = c7_0s)
k_langs <- length(unique(c7_0s$iso))
b_mods  <- length(CORE7_MODELS)
kendall_W <- as.numeric(fr_rq1$statistic) / (b_mods * (k_langs - 1))
cat(sprintf("1A. Friedman test (languages as groups k=%d, models as blocks b=%d):\n", k_langs, b_mods))
cat(sprintf("    chi2 = %.2f, df = %d, p = %.3e | Kendall's W = %.4f\n\n",
            fr_rq1$statistic, fr_rq1$parameter, fr_rq1$p.value, kendall_W))

# Also verify WER Friedman & W for completeness
fr_wer <- friedman.test(wer_pct ~ iso | model, data = c7_0s)
W_wer  <- as.numeric(fr_wer$statistic) / (b_mods * (k_langs - 1))
cat(sprintf("    [Check WER] chi2 = %.2f, df = %d, p = %.3e | Kendall's W = %.4f\n\n",
            fr_wer$statistic, fr_wer$parameter, fr_wer$p.value, W_wer))

# 1B. Magnitude of disparity: SD & Low - High PER difference (with language-bootstrap 95% CIs)
lang_mean_0s <- merge(
  aggregate(cbind(per_pct, wer_pct, valid_pct, mean_conf, ece_pct, auroc, acc90_pct, hcer90_pct, cov90_pct) ~ iso,
            data = c7_0s, FUN = function(x) mean(x, na.rm = TRUE), na.action = na.pass),
  meta, by = "iso", all.x = TRUE
)

rq1_disp_rows <- lapply(c(CORE7_MODELS, "7-Model Mean"), function(mname) {
  sub <- if (mname == "7-Model Mean") lang_mean_0s else c7_0s[c7_0s$model == mname, ]
  bd <- boot_disparity(sub$per_pct, sub$tier3, B = B_BOOT)
  data.frame(
    model = mname,
    overall_per = mean(sub$per_pct),
    high_per    = mean(sub$per_pct[sub$tier3 == "High"]),
    med_per     = mean(sub$per_pct[sub$tier3 == "Medium"]),
    low_per     = mean(sub$per_pct[sub$tier3 == "Low"]),
    sd_per      = bd["sd"], sd_lo = bd["sd_lo"], sd_hi = bd["sd_hi"],
    gap_lh      = bd["gap_lh"], gap_lo = bd["gap_lo"], gap_hi = bd["gap_hi"],
    min_per     = min(sub$per_pct), max_per = max(sub$per_pct),
    stringsAsFactors = FALSE
  )
})
rq1_disp <- do.call(rbind, rq1_disp_rows)
cat("1B. Cross-Lingual PER Disparity (SD & Low-High Gap with 95% Language-Bootstrap CIs):\n")
print(rq1_disp, digits = 3, row.names = FALSE)
write.csv(rq1_disp, file.path(RES_DIR, "rq1/disparity.csv"), row.names = FALSE)

# Specialist baseline: CharsiuG2P (R200, 108 languages) for Fig 1 comparison
charsiu <- read.csv(file.path(DATA_DIR, "charsiu_r200_lang_level.csv"), stringsAsFactors = FALSE)
charsiu <- merge(charsiu, meta, by = "iso", all.x = TRUE)
charsiu$per_pct <- 100 * charsiu$per
charsiu$wer_pct <- 100 * charsiu$wer
bd_ch <- boot_disparity(charsiu$per_pct, charsiu$tier3, B = B_BOOT)
ch_m  <- merge(charsiu[, c("iso", "per_pct", "official_support")], lang_mean_0s[, c("iso", "per_pct")], by = "iso", suffixes = c("_ch", "_llm"))
sp_ch <- suppressWarnings(cor.test(ch_m$per_pct_ch, ch_m$per_pct_llm, method = "spearman", exact = FALSE))
ch_sum <- data.frame(
  model = "CharsiuG2P (Baseline)",
  overall_per = mean(charsiu$per_pct), median_per = median(charsiu$per_pct),
  overall_wer = mean(charsiu$wer_pct),
  high_per = mean(charsiu$per_pct[charsiu$tier3 == "High"]),
  med_per  = mean(charsiu$per_pct[charsiu$tier3 == "Medium"]),
  low_per  = mean(charsiu$per_pct[charsiu$tier3 == "Low"]),
  sd_per = bd_ch["sd"], sd_lo = bd_ch["sd_lo"], sd_hi = bd_ch["sd_hi"],
  gap_lh = bd_ch["gap_lh"], gap_lo = bd_ch["gap_lo"], gap_hi = bd_ch["gap_hi"],
  supported_n = sum(charsiu$official_support == 1),
  supported_per = mean(charsiu$per_pct[charsiu$official_support == 1]),
  unsupported_n = sum(charsiu$official_support == 0),
  unsupported_per = mean(charsiu$per_pct[charsiu$official_support == 0]),
  rho_with_7model_mean = as.numeric(sp_ch$estimate),
  p_with_7model_mean = sp_ch$p.value,
  stringsAsFactors = FALSE
)
cat("\n    [Baseline: CharsiuG2P on R200 (108 languages)]:\n")
print(ch_sum, digits = 3, row.names = FALSE)
write.csv(ch_sum, file.path(RES_DIR, "rq1/charsiu_baseline.csv"), row.names = FALSE)

# Also check Kruskal-Wallis + Dunn on 7-Model Mean PER & WER across resource tiers
kw_rq1_per <- kruskal.test(per_pct ~ tier3, data = lang_mean_0s)
dn_rq1_per <- dunn_test_holm(lang_mean_0s$per_pct, lang_mean_0s$tier3)
cat(sprintf("\n    7-Model Mean PER Kruskal-Wallis by tier: H = %.2f, df = %d, p = %.3e\n",
            kw_rq1_per$statistic, kw_rq1_per$parameter, kw_rq1_per$p.value))
print(dn_rq1_per, digits = 4, row.names = FALSE)

bd_wer_mean <- boot_disparity(lang_mean_0s$wer_pct, lang_mean_0s$tier3, B = B_BOOT)
kw_rq1_wer <- kruskal.test(wer_pct ~ tier3, data = lang_mean_0s)
dn_rq1_wer <- dunn_test_holm(lang_mean_0s$wer_pct, lang_mean_0s$tier3)
cat(sprintf("\n    7-Model Mean WER overall = %.2f%% | High = %.2f%%, Med = %.2f%%, Low = %.2f%%\n",
            mean(lang_mean_0s$wer_pct),
            mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "High"]),
            mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Medium"]),
            mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Low"])))
cat(sprintf("    7-Model Mean WER SD = %.2f [%.2f, %.2f] | Low - High = +%.2f [%.2f, %.2f]\n",
            bd_wer_mean["sd"], bd_wer_mean["sd_lo"], bd_wer_mean["sd_hi"],
            bd_wer_mean["gap_lh"], bd_wer_mean["gap_lo"], bd_wer_mean["gap_hi"]))
cat(sprintf("    7-Model Mean WER Kruskal-Wallis by tier: H = %.2f, df = %d, p = %.3e\n",
            kw_rq1_wer$statistic, kw_rq1_wer$parameter, kw_rq1_wer$p.value))
print(dn_rq1_wer, digits = 4, row.names = FALSE)
wer_summary_df <- data.frame(
  metric = "WER_7ModelMean",
  overall = mean(lang_mean_0s$wer_pct),
  high_mean = mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "High"]),
  med_mean  = mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Medium"]),
  low_mean  = mean(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Low"]),
  high_med  = median(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "High"]),
  med_med   = median(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Medium"]),
  low_med   = median(lang_mean_0s$wer_pct[lang_mean_0s$tier3 == "Low"]),
  sd = bd_wer_mean["sd"], sd_lo = bd_wer_mean["sd_lo"], sd_hi = bd_wer_mean["sd_hi"],
  gap_lh = bd_wer_mean["gap_lh"], gap_lo = bd_wer_mean["gap_lo"], gap_hi = bd_wer_mean["gap_hi"],
  kw_H = as.numeric(kw_rq1_wer$statistic), kw_p = kw_rq1_wer$p.value,
  stringsAsFactors = FALSE
)
write.csv(wer_summary_df, file.path(RES_DIR, "rq1/wer_summary.csv"), row.names = FALSE)
write.csv(dn_rq1_wer, file.path(RES_DIR, "rq1/wer_pairwise_tests.csv"), row.names = FALSE)

# Top 5 best and worst languages (7-Model Mean PER)
ord_lang <- lang_mean_0s[order(lang_mean_0s$per_pct), c("iso", "language_name", "tier3", "abaqus_score", "script_category", "macro_family", "per_pct")]
cat("\n    Top 5 lowest-PER languages (7-Model Mean):\n"); print(head(ord_lang, 5), digits = 3, row.names = FALSE)
cat("    Top 5 highest-PER languages (7-Model Mean):\n"); print(tail(ord_lang, 5), digits = 3, row.names = FALSE)
write.csv(ord_lang, file.path(RES_DIR, "rq1/language_ranking.csv"), row.names = FALSE)

# 1C. The manuscript categorical-tier crossed-intercept model is implemented
# in check_paper_models.R and has its own coefficient and block-LRT outputs.

# 1D. Shapley R^2 decomposition (language-level cross-model mean PER)
cat("\n1D. Exact 3-Block Shapley R^2 Decomposition (Cross-Model Mean PER):\n")
shapley3 <- function(df, ycol, res_col) {
  blks <- c(res_col, "script_category", "macro_family")
  r2m <- list()
  for (mask in 0:7) {
    sel <- blks[as.logical(intToBits(mask)[1:3])]
    r2m[[as.character(mask)]] <- if (length(sel) == 0) 0 else
      summary(lm(as.formula(paste(ycol, "~", paste(sel, collapse = " + "))), data = df))$r.squared
  }
  res <- numeric(3); names(res) <- c("Resource", "Script", "Family")
  for (i in 1:3) {
    bi <- bitwShiftL(1, i - 1)
    for (mask in 0:7) {
      if (bitwAnd(mask, bi) == 0) {
        s <- sum(as.logical(intToBits(mask)[1:3]))
        w <- factorial(s) * factorial(3 - s - 1) / factorial(3)
        res[i] <- res[i] + w * (r2m[[as.character(mask + bi)]] - r2m[[as.character(mask)]])
      }
    }
  }
  tot <- r2m[["7"]]
  data.frame(
    predictor = names(res),
    shapley_r2 = as.numeric(res),
    share_of_r2_pct = 100 * as.numeric(res) / tot,
    total_r2 = tot,
    stringsAsFactors = FALSE
  )
}

sh_tier3 <- shapley3(lang_mean_0s, "per_pct", "tier3")
sh_tier3$spec <- "PER: ABAQUS 3-Tier (n=108)"
sh_wer_tier3 <- shapley3(lang_mean_0s, "wer_pct", "tier3")
sh_wer_tier3$spec <- "WER: ABAQUS 3-Tier (n=108)"
sh_nonhan_t3 <- shapley3(lang_mean_0s[lang_mean_0s$is_sinitic == 0, ], "per_pct", "tier3")
sh_nonhan_t3$spec <- "PER: Non-Han ABAQUS 3-Tier (n=95)"
sh_wer_nonhan_t3 <- shapley3(lang_mean_0s[lang_mean_0s$is_sinitic == 0, ], "wer_pct", "tier3")
sh_wer_nonhan_t3$spec <- "WER: Non-Han ABAQUS 3-Tier (n=95)"

sh_all <- rbind(sh_tier3, sh_wer_tier3, sh_nonhan_t3, sh_wer_nonhan_t3)
print(sh_all, digits = 4, row.names = FALSE)
write.csv(sh_all, file.path(RES_DIR, "rq1/shapley_r2.csv"), row.names = FALSE)

# ============================================================================
# RQ2: TO WHAT EXTENT DO VERBALIZED CONFIDENCE SCORES REFLECT CORRECTNESS?
# Data: G2P 0s, Core 7 models
# ============================================================================
cat("\n========================================================================\n")
cat("RQ2: RELIABILITY OF VERBALIZED CONFIDENCE ACROSS LANGUAGES (0s, CORE 7)\n")
cat("========================================================================\n")

# 2A. Acc@90 (= 1 - HCER@90) and Coverage@90 per model with language-cluster bootstrap 95% CIs
boot_acc90_cov90 <- function(sub_df, B = B_BOOT) {
  # sub_df: 108 language rows for one model (or aggregated sums across 7 models per language)
  n <- nrow(sub_df)
  acc_obs <- 100 * sum(sub_df$hc90_corr) / sum(sub_df$hc90_n)
  cov_obs <- 100 * sum(sub_df$hc90_n)    / sum(sub_df$n_conf)
  acc_b <- numeric(B); cov_b <- numeric(B)
  for (b in seq_len(B)) {
    idx <- sample.int(n, n, replace = TRUE)
    hn <- sum(sub_df$hc90_n[idx])
    acc_b[b] <- if (hn > 0) 100 * sum(sub_df$hc90_corr[idx]) / hn else NA
    cov_b[b] <- 100 * hn / sum(sub_df$n_conf[idx])
  }
  c(acc90 = acc_obs, acc90_lo = boot_ci(acc_b)[["lo"]], acc90_hi = boot_ci(acc_b)[["hi"]],
    cov90 = cov_obs, cov90_lo = boot_ci(cov_b)[["lo"]], cov90_hi = boot_ci(cov_b)[["hi"]],
    hc90_n = sum(sub_df$hc90_n), n_conf = sum(sub_df$n_conf),
    mean_ece = mean(sub_df$ece_pct, na.rm = TRUE),
    mean_auroc = mean(sub_df$auroc, na.rm = TRUE))
}

rq2_mod_rows <- lapply(CORE7_MODELS, function(mname) {
  sub <- c7_0s[c7_0s$model == mname, ]
  res <- boot_acc90_cov90(sub, B = B_BOOT)
  data.frame(model = mname, t(res), stringsAsFactors = FALSE)
})
# Unweighted 7-Model Mean (equal weight across the 7 core models; language-cluster bootstrap)
isos_108 <- sort(unique(c7_0s$iso))
n_l <- length(isos_108)
n_m <- length(CORE7_MODELS)
hc_corr_mat <- matrix(0, nrow = n_l, ncol = n_m)
hc_n_mat    <- matrix(0, nrow = n_l, ncol = n_m)
n_conf_mat  <- matrix(0, nrow = n_l, ncol = n_m)
for (j in seq_len(n_m)) {
  sub <- c7_0s[c7_0s$model == CORE7_MODELS[j], ]
  idx <- match(isos_108, sub$iso)
  hc_corr_mat[, j] <- sub$hc90_corr[idx]
  hc_n_mat[, j]    <- sub$hc90_n[idx]
  n_conf_mat[, j]  <- sub$n_conf[idx]
}
acc_m_obs <- 100 * colSums(hc_corr_mat) / colSums(hc_n_mat)
cov_m_obs <- 100 * colSums(hc_n_mat)    / colSums(n_conf_mat)
acc_mean_obs <- mean(acc_m_obs)
cov_mean_obs <- mean(cov_m_obs)
acc_mean_b <- numeric(B_BOOT); cov_mean_b <- numeric(B_BOOT)
for (b in seq_len(B_BOOT)) {
  idx <- sample.int(n_l, n_l, replace = TRUE)
  acc_mean_b[b] <- mean(100 * colSums(hc_corr_mat[idx, , drop = FALSE]) / colSums(hc_n_mat[idx, , drop = FALSE]))
  cov_mean_b[b] <- mean(100 * colSums(hc_n_mat[idx, , drop = FALSE])    / colSums(n_conf_mat[idx, , drop = FALSE]))
}
rq2_mod_rows[[length(rq2_mod_rows) + 1]] <- data.frame(
  model = "7-Model Mean",
  acc90 = acc_mean_obs, acc90_lo = boot_ci(acc_mean_b)[["lo"]], acc90_hi = boot_ci(acc_mean_b)[["hi"]],
  cov90 = cov_mean_obs, cov90_lo = boot_ci(cov_mean_b)[["lo"]], cov90_hi = boot_ci(cov_mean_b)[["hi"]],
  hc90_n = round(mean(colSums(hc_n_mat))), n_conf = round(mean(colSums(n_conf_mat))),
  mean_ece = mean(sapply(rq2_mod_rows, function(x) x$mean_ece)),
  mean_auroc = mean(sapply(rq2_mod_rows, function(x) x$mean_auroc)),
  stringsAsFactors = FALSE
)

rq2_mod_df <- do.call(rbind, rq2_mod_rows)
cat("2A. High-Confidence Accuracy (Acc@90) and Coverage@90 by Model (95% Language-Bootstrap CIs):\n")
print(rq2_mod_df, digits = 3, row.names = FALSE)
write.csv(rq2_mod_df, file.path(RES_DIR, "rq2/confidence_by_model.csv"), row.names = FALSE)

# 2B. Resource-tier differences in Acc@90, ECE, AUROC
#     Unit = language (n=108), taking cross-model average first!
cat("\n2B. Resource-Tier Comparisons (Unit = Language Cross-Model Mean; Kruskal-Wallis + Dunn-Holm):\n")
rq2_lang <- merge(
  aggregate(cbind(acc90_pct, hcer90_pct, cov90_pct, ece_pct, auroc, mean_conf) ~ iso,
            data = c7_0s, FUN = function(x) mean(x, na.rm = TRUE), na.action = na.pass),
  meta, by = "iso", all.x = TRUE
)
write.csv(rq2_lang, file.path(RES_DIR, "rq2/calibration_by_language.csv"), row.names = FALSE)

rq2_kw_rows <- list()
rq2_dunn_rows <- list()
for (met in c("acc90_pct", "ece_pct", "auroc", "cov90_pct")) {
  sub <- rq2_lang[!is.na(rq2_lang[[met]]), ]
  kw <- kruskal.test(as.formula(paste(met, "~ tier3")), data = sub)
  dn <- dunn_test_holm(sub[[met]], sub$tier3)
  dn$metric <- met
  rq2_dunn_rows[[met]] <- dn
  # Tier summaries + bootstrap CI for Low - High
  bd <- boot_disparity(sub[[met]], sub$tier3, B = B_BOOT)
  rq2_kw_rows[[met]] <- data.frame(
    metric = met, n_langs = nrow(sub),
    high_mean = mean(sub[[met]][sub$tier3 == "High"]),
    med_mean  = mean(sub[[met]][sub$tier3 == "Medium"]),
    low_mean  = mean(sub[[met]][sub$tier3 == "Low"]),
    high_med  = median(sub[[met]][sub$tier3 == "High"]),
    med_med   = median(sub[[met]][sub$tier3 == "Medium"]),
    low_med   = median(sub[[met]][sub$tier3 == "Low"]),
    gap_lh    = bd["gap_lh"], gap_lo = bd["gap_lo"], gap_hi = bd["gap_hi"],
    kw_H = as.numeric(kw$statistic), kw_df = as.numeric(kw$parameter), kw_p = kw$p.value,
    stringsAsFactors = FALSE
  )
}
rq2_kw_df <- do.call(rbind, rq2_kw_rows)
rq2_kw_df$kw_p_holm <- p.adjust(rq2_kw_df$kw_p, method = "holm")
rq2_dunn_df <- do.call(rbind, rq2_dunn_rows)
print(rq2_kw_df, digits = 4, row.names = FALSE)
cat("\n    Dunn's Post-Hoc Pairwise Comparisons (Holm-adjusted within each metric):\n")
print(rq2_dunn_df[, c("metric", "group1", "group2", "mean1", "mean2", "z", "p_raw", "p_holm")], digits = 4, row.names = FALSE)
write.csv(rq2_kw_df, file.path(RES_DIR, "rq2/tier_tests.csv"), row.names = FALSE)
write.csv(rq2_dunn_df, file.path(RES_DIR, "rq2/tier_pairwise_tests.csv"), row.names = FALSE)

# Aggregate grouped reliability bins across the 7 core models (weighted by bin n)
rel_tier <- rel_bin[rel_bin$tier %in% c("High", "Medium", "Low"), ]
rel_tier$w_conf <- rel_tier$n * rel_tier$mean_conf
rel_tier$w_acc  <- rel_tier$n * rel_tier$mean_acc
rel_agg <- aggregate(cbind(n, w_conf, w_acc) ~ tier + bin + bin_mid, data = rel_tier, FUN = sum)
rel_agg$mean_conf <- 100 * rel_agg$w_conf / rel_agg$n
rel_agg$mean_acc  <- 100 * rel_agg$w_acc  / rel_agg$n
# Also compute model-level SD across 7 models per bin/tier for ribbon/error bars
rel_sd <- aggregate(mean_acc ~ tier + bin, data = rel_tier, FUN = function(x) 100 * sd(x))
names(rel_sd)[3] <- "acc_sd_models"
rel_agg <- merge(rel_agg, rel_sd, by = c("tier", "bin"), all.x = TRUE)
rel_agg <- rel_agg[order(rel_agg$tier, rel_agg$bin), ]
write.csv(rel_agg, file.path(RES_DIR, "rq2/reliability_by_tier.csv"), row.names = FALSE)

# ============================================================================
# RQ3: HOW DO IMPROVEMENT TECHNIQUES AFFECT PERFORMANCE AND DISPARITIES?
# ============================================================================
cat("\n========================================================================\n")
cat("RQ3: DISTRIBUTIONAL EFFECTS OF PERFORMANCE-IMPROVEMENT TECHNIQUES\n")
cat("========================================================================\n")

# Helper to evaluate a paired step (before_rid -> after_rid)
eval_step <- function(category, label, rid_before, rid_after) {
  b <- g2p[g2p$run_id == rid_before, c("iso", "per_pct", "tier3", "abaqus_score")]
  a <- g2p[g2p$run_id == rid_after,  c("iso", "per_pct")]
  m <- merge(b, a, by = "iso", suffixes = c("_b", "_a"))
  m <- m[order(m$iso), ]
  # Wilcoxon paired (after vs before)
  wt <- wilcox.test(m$per_pct_a, m$per_pct_b, paired = TRUE, exact = FALSE)
  # Bootstrap change in mean, SD, Low-High gap
  bc <- boot_disparity_change(m$per_pct_b, m$per_pct_a, m$tier3, B = B_BOOT)
  # Gain-bias Spearman: gain = PER_before - PER_after vs continuous resource
  m$gain <- m$per_pct_b - m$per_pct_a
  ok_res <- !is.na(m$abaqus_score)
  sp <- suppressWarnings(cor.test(m$gain[ok_res], m$abaqus_score[ok_res], method = "spearman", exact = FALSE))
  data.frame(
    category = category, comparison = label,
    rid_before = rid_before, rid_after = rid_after,
    per_before = mean(m$per_pct_b), per_after = mean(m$per_pct_a),
    dper = bc["dmean"], dper_lo = bc["dmean_lo"], dper_hi = bc["dmean_hi"],
    high_b = mean(m$per_pct_b[m$tier3=="High"]), high_a = mean(m$per_pct_a[m$tier3=="High"]),
    med_b  = mean(m$per_pct_b[m$tier3=="Medium"]), med_a = mean(m$per_pct_a[m$tier3=="Medium"]),
    low_b  = mean(m$per_pct_b[m$tier3=="Low"]),  low_a  = mean(m$per_pct_a[m$tier3=="Low"]),
    sd_before = sd(m$per_pct_b), sd_after = sd(m$per_pct_a),
    dsd = bc["dsd"], dsd_lo = bc["dsd_lo"], dsd_hi = bc["dsd_hi"],
    gap_before = bc["gap_before"], gap_after = bc["gap_after"],
    dgap = bc["dgap"], dgap_lo = bc["dgap_lo"], dgap_hi = bc["dgap_hi"],
    wilcox_V = as.numeric(wt$statistic), wilcox_p = wt$p.value,
    gain_rho = as.numeric(sp$estimate), gain_p = sp$p.value,
    stringsAsFactors = FALSE
  )
}

step_specs <- list(
  # 1. Qwen iteration (0s)
  c("Qwen Iteration (0s)", "Qwen3.5-27B -> Qwen3.8-27B", "qwen3.5-27b_0s_off", "qwen3.8-27b_0s_off"),
  c("Qwen Iteration (0s)", "Qwen3.8-27B -> Qwen3.8-Max", "qwen3.8-27b_0s_off", "qwen3.8-max_0s_off"),
  # 2. GPT comparison (0s, non-reasoning)
  c("GPT Non-Reasoning (0s)", "GPT-6 Luna -> GPT-6 Sol",      "gpt-6-luna_0s_off", "gpt-6-sol_0s_off"),
  c("GPT Non-Reasoning (0s)", "GPT-6 Sol -> GPT-6.1 Terra",   "gpt-6-sol_0s_off",  "gpt-6.1-terra_0s_off"),
  # 3. GPT comparison (0s-low, low-reasoning)
  c("GPT Low-Reasoning (0s-low)", "GPT-6.1 Terra -> GPT-6.1 Sol", "gpt-6.1-terra_0s_low", "gpt-6.1-sol_0s_low"),
  c("GPT Low-Reasoning (0s-low)", "GPT-6.1 Sol -> GPT-6.2 Sol",   "gpt-6.1-sol_0s_low",   "gpt-6.2-sol_0s_low"),
  # 4. Few-shot (0s -> 5s, Core 7)
  c("Few-Shot (0s -> 5s)", "Qwen3.5-27B (0s -> 5s)",   "qwen3.5-27b_0s_off",   "qwen3.5-27b_5s_off"),
  c("Few-Shot (0s -> 5s)", "Qwen3.8-27B (0s -> 5s)",   "qwen3.8-27b_0s_off",   "qwen3.8-27b_5s_off"),
  c("Few-Shot (0s -> 5s)", "Qwen3.8-Max (0s -> 5s)",   "qwen3.8-max_0s_off",   "qwen3.8-max_5s_off"),
  c("Few-Shot (0s -> 5s)", "GLM-5.3-Flash (0s -> 5s)", "glm-5.3-flash_0s_off", "glm-5.3-flash_5s_off"),
  c("Few-Shot (0s -> 5s)", "GPT-6 Luna (0s -> 5s)",    "gpt-6-luna_0s_off",    "gpt-6-luna_5s_off"),
  c("Few-Shot (0s -> 5s)", "GPT-6 Sol (0s -> 5s)",     "gpt-6-sol_0s_off",     "gpt-6-sol_5s_off"),
  c("Few-Shot (0s -> 5s)", "GPT-6.1 Terra (0s -> 5s)", "gpt-6.1-terra_0s_off", "gpt-6.1-terra_5s_off"),
  # 5. Reasoning effort (0s): pairwise steps for Qwen3.8-27B (4 levels), GLM-5.3-Flash, GPT-6.1 Terra
  c("Reasoning Effort (0s): Qwen3.8-27B", "Qwen3.8-27B (off -> low)",      "qwen3.8-27b_0s_off",    "qwen3.8-27b_0s_low"),
  c("Reasoning Effort (0s): Qwen3.8-27B", "Qwen3.8-27B (low -> medium)",   "qwen3.8-27b_0s_low",    "qwen3.8-27b_0s_medium"),
  c("Reasoning Effort (0s): Qwen3.8-27B", "Qwen3.8-27B (medium -> xhigh)", "qwen3.8-27b_0s_medium", "qwen3.8-27b_0s_xhigh"),
  c("Reasoning Effort (0s): Qwen3.8-27B", "Qwen3.8-27B (off -> xhigh)",    "qwen3.8-27b_0s_off",    "qwen3.8-27b_0s_xhigh"),
  c("Reasoning Effort (0s): GLM-5.3-Flash", "GLM-5.3-Flash (off -> low)",  "glm-5.3-flash_0s_off",  "glm-5.3-flash_0s_low"),
  c("Reasoning Effort (0s): GLM-5.3-Flash", "GLM-5.3-Flash (low -> high)", "glm-5.3-flash_0s_low",  "glm-5.3-flash_0s_high"),
  c("Reasoning Effort (0s): GLM-5.3-Flash", "GLM-5.3-Flash (off -> high)", "glm-5.3-flash_0s_off",  "glm-5.3-flash_0s_high"),
  c("Reasoning Effort (0s): GPT-6.1 Terra", "GPT-6.1 Terra (off -> low)",  "gpt-6.1-terra_0s_off",  "gpt-6.1-terra_0s_low"),
  c("Reasoning Effort (0s): GPT-6.1 Terra", "GPT-6.1 Terra (low -> high)", "gpt-6.1-terra_0s_low",  "gpt-6.1-terra_0s_high"),
  c("Reasoning Effort (0s): GPT-6.1 Terra", "GPT-6.1 Terra (off -> high)", "gpt-6.1-terra_0s_off",  "gpt-6.1-terra_0s_high"),
  # 6. 5-shot + Reasoning steps (for completeness in Table 2 & Fig 8)
  c("Shot x Reasoning (5s): Qwen3.8-27B",   "Qwen3.8-27B 5s (off -> low)",      "qwen3.8-27b_5s_off",    "qwen3.8-27b_5s_low"),
  c("Shot x Reasoning (5s): Qwen3.8-27B",   "Qwen3.8-27B 5s (low -> medium)",   "qwen3.8-27b_5s_low",    "qwen3.8-27b_5s_medium"),
  c("Shot x Reasoning (5s): Qwen3.8-27B",   "Qwen3.8-27B 5s (medium -> xhigh)", "qwen3.8-27b_5s_medium", "qwen3.8-27b_5s_xhigh"),
  c("Shot x Reasoning (5s): Qwen3.8-27B",   "Qwen3.8-27B 5s (off -> xhigh)",    "qwen3.8-27b_5s_off",    "qwen3.8-27b_5s_xhigh"),
  c("Shot x Reasoning (5s): GLM-5.3-Flash", "GLM-5.3-Flash 5s (off -> low)",    "glm-5.3-flash_5s_off",  "glm-5.3-flash_5s_low"),
  c("Shot x Reasoning (5s): GLM-5.3-Flash", "GLM-5.3-Flash 5s (low -> high)",   "glm-5.3-flash_5s_low",  "glm-5.3-flash_5s_high"),
  c("Shot x Reasoning (5s): GLM-5.3-Flash", "GLM-5.3-Flash 5s (off -> high)",   "glm-5.3-flash_5s_off",  "glm-5.3-flash_5s_high")
)

tab2_df <- do.call(rbind, lapply(step_specs, function(s) eval_step(s[1], s[2], s[3], s[4])))

# Holm adjustment within each comparison family!
tab2_df$wilcox_p_holm <- NA_real_
tab2_df$gain_p_holm   <- NA_real_
for (cat_name in unique(tab2_df$category)) {
  idx <- which(tab2_df$category == cat_name)
  tab2_df$wilcox_p_holm[idx] <- p.adjust(tab2_df$wilcox_p[idx], method = "holm")
  tab2_df$gain_p_holm[idx]   <- p.adjust(tab2_df$gain_p[idx],   method = "holm")
}

cat("Table 2: Summary of Improvement Techniques — PER, Disparity Changes (95% Boot CI), Wilcoxon & Gain-Bias Spearman:\n")
print(tab2_df[, c("comparison", "per_before", "per_after", "dper", "dsd", "dsd_lo", "dsd_hi",
                  "dgap", "dgap_lo", "dgap_hi", "wilcox_p_holm", "gain_rho", "gain_p_holm")],
      digits = 3, row.names = FALSE)
write.csv(tab2_df, file.path(RES_DIR, "rq3/intervention_comparisons.csv"), row.names = FALSE)

# Per-model Friedman test for Reasoning Effort (0s)
cat("\n3B. Per-Model Friedman Tests Across Reasoning Effort Levels (0s):\n")
fr_specs <- list(
  list(name = "Qwen3.8-27B (off/low/medium/xhigh)", rids = c("qwen3.8-27b_0s_off", "qwen3.8-27b_0s_low", "qwen3.8-27b_0s_medium", "qwen3.8-27b_0s_xhigh")),
  list(name = "GLM-5.3-Flash (off/low/high)",       rids = c("glm-5.3-flash_0s_off", "glm-5.3-flash_0s_low", "glm-5.3-flash_0s_high")),
  list(name = "GPT-6.1 Terra (off/low/high)",       rids = c("gpt-6.1-terra_0s_off", "gpt-6.1-terra_0s_low", "gpt-6.1-terra_0s_high"))
)
fr_rq3_rows <- lapply(fr_specs, function(sp) {
  sub <- g2p[g2p$run_id %in% sp$rids, ]
  sub$eff <- factor(sub$run_id, levels = sp$rids)
  sub$iso <- factor(sub$iso)
  fr <- friedman.test(per_pct ~ eff | iso, data = sub)
  W <- as.numeric(fr$statistic) / (length(unique(sub$iso)) * (length(sp$rids) - 1))
  data.frame(model_sweep = sp$name, chi2 = as.numeric(fr$statistic), df = as.numeric(fr$parameter),
             p_value = fr$p.value, kendall_W = W, stringsAsFactors = FALSE)
})
fr_rq3_df <- do.call(rbind, fr_rq3_rows)
fr_rq3_df$p_holm <- p.adjust(fr_rq3_df$p_value, method = "holm")
print(fr_rq3_df, digits = 4, row.names = FALSE)
write.csv(fr_rq3_df, file.path(RES_DIR, "rq3/reasoning_tests.csv"), row.names = FALSE)

# 3C. Shot x Effort Factorial LMM per model (2x4 Qwen3.8-27B, 2x3 GLM-5.3-Flash):
#     PER ~ shot * effort + shot * resource + effort * resource + (1 | language)
cat("\n3C. Shot x Effort Factorial LMMs (2x4 Qwen3.8-27B, 2x3 GLM-5.3-Flash):\n")
run_2x3_lmm <- function(m_label, rids, eff_levels) {
  sub <- g2p[g2p$run_id %in% rids & !is.na(g2p$res10), ]
  sub$shot_f <- factor(ifelse(sub$shot == 0, "0s", "5s"), levels = c("0s", "5s"))
  sub$effort_f <- factor(sub$reasoning, levels = eff_levels)
  sub$res_c <- sub$res10 - mean(unique(sub[, c("iso", "res10")])$res10)  # centered per-10-pt ABAQUS
  sub$iso <- factor(sub$iso)

  f_full <- per_pct ~ shot_f * effort_f + shot_f * res_c + effort_f * res_c
  m_reml <- lme(f_full, random = ~ 1 | iso, data = sub, method = "REML")
  m_ml   <- lme(f_full, random = ~ 1 | iso, data = sub, method = "ML")
  r2 <- nakagawa_r2(m_reml)
  tt <- as.data.frame(summary(m_reml)$tTable)
  ci <- intervals(m_reml, which = "fixed")$fixed
  coef_df <- data.frame(
    model = m_label, term = rownames(tt),
    estimate = tt$Value, se = tt$Std.Error, df = tt$DF,
    t_value = tt$`t-value`, p_value = tt$`p-value`,
    ci_lo = ci[, "lower"], ci_hi = ci[, "upper"],
    R2m = r2$R2m, R2c = r2$R2c,
    stringsAsFactors = FALSE
  )
  # LRTs for the 3 interaction terms
  int_specs <- list(
    "shot:effort"   = per_pct ~ shot_f + effort_f + res_c + shot_f:res_c + effort_f:res_c,
    "shot:resource" = per_pct ~ shot_f + effort_f + res_c + shot_f:effort_f + effort_f:res_c,
    "effort:resource" = per_pct ~ shot_f + effort_f + res_c + shot_f:effort_f + shot_f:res_c
  )
  lrt_df <- do.call(rbind, lapply(names(int_specs), function(iname) {
    m_red <- lme(int_specs[[iname]], random = ~ 1 | iso, data = sub, method = "ML")
    an <- anova(m_red, m_ml)
    data.frame(model = m_label, interaction = iname, chi2 = an$L.Ratio[2],
               df = an$df[2] - an$df[1], p_value = an$`p-value`[2], stringsAsFactors = FALSE)
  }))
  lrt_df$p_holm <- p.adjust(lrt_df$p_value, method = "holm")
  list(coef = coef_df, lrt = lrt_df)
}

lmm_qwen2x4 <- run_2x3_lmm("Qwen3.8-27B",
  c("qwen3.8-27b_0s_off", "qwen3.8-27b_0s_low", "qwen3.8-27b_0s_medium", "qwen3.8-27b_0s_xhigh",
    "qwen3.8-27b_5s_off", "qwen3.8-27b_5s_low", "qwen3.8-27b_5s_medium", "qwen3.8-27b_5s_xhigh"),
  c("off", "low", "medium", "xhigh"))

lmm_glm2x3 <- run_2x3_lmm("GLM-5.3-Flash",
  c("glm-5.3-flash_0s_off", "glm-5.3-flash_0s_low", "glm-5.3-flash_0s_high",
    "glm-5.3-flash_5s_off", "glm-5.3-flash_5s_low", "glm-5.3-flash_5s_high"),
  c("off", "low", "high"))

rq3_lmm_coef <- rbind(lmm_qwen2x4$coef, lmm_glm2x3$coef)
rq3_lmm_lrt  <- rbind(lmm_qwen2x4$lrt,  lmm_glm2x3$lrt)
cat("    Fixed Effects (res_c = centered ABAQUS/10):\n")
print(rq3_lmm_coef[, c("model", "term", "estimate", "se", "t_value", "p_value")], digits = 3, row.names = FALSE)
cat("\n    Interaction Likelihood-Ratio Tests (Holm-adjusted within model):\n")
print(rq3_lmm_lrt, digits = 4, row.names = FALSE)
write.csv(rq3_lmm_coef, file.path(RES_DIR, "rq3/shot_effort_coefficients.csv"), row.names = FALSE)
write.csv(rq3_lmm_lrt,  file.path(RES_DIR, "rq3/shot_effort_tests.csv"),  row.names = FALSE)

# Also save per-tier means for all conditions needed by Fig 6, Fig 7, Fig 8
fig_tier_means <- do.call(rbind, lapply(unique(g2p$run_id), function(rid) {
  sub <- g2p[g2p$run_id == rid, ]
  data.frame(
    run_id = rid, model = sub$model[1], family = sub$family[1],
    shot = sub$shot[1], reasoning = sub$reasoning[1],
    overall_per = mean(sub$per_pct),
    high_per    = mean(sub$per_pct[sub$tier3 == "High"]),
    med_per     = mean(sub$per_pct[sub$tier3 == "Medium"]),
    low_per     = mean(sub$per_pct[sub$tier3 == "Low"]),
    sd_per      = sd(sub$per_pct),
    gap_lh      = mean(sub$per_pct[sub$tier3 == "Low"]) - mean(sub$per_pct[sub$tier3 == "High"]),
    stringsAsFactors = FALSE
  )
}))
write.csv(fig_tier_means, file.path(RES_DIR, "rq3/condition_means.csv"), row.names = FALSE)

# ============================================================================
# RQ4: HOW DOES CROSS-LINGUAL PHONOLOGICAL INEQUITY MANIFEST IN IPA-QA?
# Data: IPA-QA 0s (Ortho + IPA), 6 models, 60 shared languages
# ============================================================================
cat("\n========================================================================\n")
cat("RQ4: CONTEXTUAL IPA COMPREHENSION — LOSS, HETEROGENEITY, DISPARITY, G2P\n")
cat("========================================================================\n")

# Exact 31-point Gauss-Hermite Binomial GLMM: correct ~ input * language + (1 | item)
gh_rule <- function(n = 31) {
  i <- 1:(n - 1); J <- matrix(0, n, n)
  J[cbind(i, i + 1)] <- sqrt(i / 2); J[cbind(i + 1, i)] <- sqrt(i / 2)
  eg <- eigen(J, symmetric = TRUE)
  list(x = eg$values * sqrt(2), w = eg$vectors[1, ]^2)
}
GH31 <- gh_rule(31)

fit_rq4_glmm <- function(d_model) {
  o  <- d_model[d_model$input == "ortho", c("iso", "item_id", "correct")]
  ip <- d_model[d_model$input == "ipa",   c("iso", "item_id", "correct")]
  m  <- merge(o, ip, by = c("iso", "item_id"), suffixes = c("_o", "_i"))
  isos <- sort(unique(m$iso)); K <- length(isos)
  cnt <- matrix(0, nrow = K, ncol = 4)
  for (k in seq_len(K)) {
    sub <- m[m$iso == isos[k], ]
    cnt[k, 1] <- sum(sub$correct_o == 0 & sub$correct_i == 0)
    cnt[k, 2] <- sum(sub$correct_o == 0 & sub$correct_i == 1)
    cnt[k, 3] <- sum(sub$correct_o == 1 & sub$correct_i == 0)
    cnt[k, 4] <- sum(sub$correct_o == 1 & sub$correct_i == 1)
  }
  eval_ll <- function(a, b_vec, log_sig) {
    sig <- exp(log_sig)
    eta0 <- outer(a, sig * GH31$x, "+")
    eta1 <- outer(a + b_vec, sig * GH31$x, "+")
    p0 <- plogis(eta0); p1 <- plogis(eta1)
    r00 <- (1 - p0) * (1 - p1); r01 <- (1 - p0) * p1
    r10 <- p0 * (1 - p1);       r11 <- p0 * p1
    q00 <- pmax(as.vector(r00 %*% GH31$w), 1e-300)
    q01 <- pmax(as.vector(r01 %*% GH31$w), 1e-300)
    q10 <- pmax(as.vector(r10 %*% GH31$w), 1e-300)
    q11 <- pmax(as.vector(r11 %*% GH31$w), 1e-300)
    nll <- -sum(cnt[,1]*log(q00) + cnt[,2]*log(q01) + cnt[,3]*log(q10) + cnt[,4]*log(q11))
    w00 <- (cnt[,1] / q00) * r00; w01 <- (cnt[,2] / q01) * r01
    w10 <- (cnt[,3] / q10) * r10; w11 <- (cnt[,4] / q11) * r11
    d_eta0 <- w00 * (0 - p0) + w01 * (0 - p0) + w10 * (1 - p0) + w11 * (1 - p0)
    d_eta1 <- w00 * (0 - p1) + w01 * (1 - p1) + w10 * (0 - p1) + w11 * (1 - p1)
    ga <- -as.vector((d_eta0 + d_eta1) %*% GH31$w)
    gb <- -as.vector(d_eta1 %*% GH31$w)
    gsig <- -sum((d_eta0 + d_eta1) %*% (sig * GH31$x * GH31$w))
    list(nll = nll, ga = ga, gb = gb, gsig = gsig)
  }
  f0 <- function(par) eval_ll(par[1:K], rep(par[K+1], K), par[K+2])$nll
  g0 <- function(par) { e <- eval_ll(par[1:K], rep(par[K+1], K), par[K+2]); c(e$ga, sum(e$gb), e$gsig) }
  f1 <- function(par) eval_ll(par[1:K], par[(K+1):(2*K)], par[2*K+1])$nll
  g1 <- function(par) { e <- eval_ll(par[1:K], par[(K+1):(2*K)], par[2*K+1]); c(e$ga, e$gb, e$gsig) }

  p0 <- qlogis(pmin(pmax((cnt[,3]+cnt[,4]+0.5)/(rowSums(cnt)+1), 0.01), 0.99))
  p1 <- qlogis(pmin(pmax((cnt[,2]+cnt[,4]+0.5)/(rowSums(cnt)+1), 0.01), 0.99))
  opt0 <- optim(c(p0, mean(p1 - p0), 0.2), f0, g0, method = "L-BFGS-B",
                lower = c(rep(-14, K), -14, -6), upper = c(rep(14, K), 14, 3),
                control = list(maxit = 4000, factr = 1e5))
  opt1 <- optim(c(opt0$par[1:K], rep(opt0$par[K+1], K), opt0$par[K+2]), f1, g1, method = "L-BFGS-B",
                lower = c(rep(-14, K), rep(-14, K), -6), upper = c(rep(14, K), rep(14, K), 3),
                control = list(maxit = 4000, factr = 1e5))
  lrt <- 2 * (opt0$value - opt1$value)
  pval <- pchisq(lrt, df = K - 1, lower.tail = FALSE)
  list(lrt_chi2 = lrt, df = K - 1, p_value = pval,
       sigma_item = exp(opt1$par[2*K+1]),
       beta_common = opt0$par[K+1],
       conv0 = opt0$convergence, conv1 = opt1$convergence)
}

# 4A & 4B: Paired Wilcoxon + Item-Level GLMM interaction LRT
rq4_wilc_glmm <- do.call(rbind, lapply(QA6_MODELS, function(mname) {
  sub_l <- qa_lang[qa_lang$model == mname, ]
  sub_i <- qa_item[qa_item$model == mname, ]
  wt <- wilcox.test(sub_l$ortho_pct, sub_l$ipa_pct, paired = TRUE, exact = FALSE)
  gl <- fit_rq4_glmm(sub_i)
  data.frame(
    model = mname,
    ortho_mean = mean(sub_l$ortho_pct), ipa_mean = mean(sub_l$ipa_pct),
    delta_mean = mean(sub_l$delta_pp),  delta_sd = sd(sub_l$delta_pp),
    delta_min = min(sub_l$delta_pp),    delta_max = max(sub_l$delta_pp),
    wilcox_V = as.numeric(wt$statistic), wilcox_p = wt$p.value,
    glmm_chi2 = gl$lrt_chi2, glmm_df = gl$df, glmm_p = gl$p_value,
    glmm_sigma_item = gl$sigma_item, glmm_beta_ipa = gl$beta_common,
    glmm_conv = paste0(gl$conv0, "/", gl$conv1),
    stringsAsFactors = FALSE
  )
}))
rq4_wilc_glmm$wilcox_p_holm <- p.adjust(rq4_wilc_glmm$wilcox_p, method = "holm")
rq4_wilc_glmm$glmm_p_holm   <- p.adjust(rq4_wilc_glmm$glmm_p,   method = "holm")
cat("4A & 4B. IPA Comprehension Loss (Paired Wilcoxon) & Language Heterogeneity (GLMM input*language LRT):\n")
print(rq4_wilc_glmm[, c("model", "ortho_mean", "ipa_mean", "delta_mean", "delta_min", "delta_max",
                        "wilcox_p_holm", "glmm_chi2", "glmm_p_holm", "glmm_sigma_item", "glmm_conv")],
      digits = 3, row.names = FALSE)
write.csv(rq4_wilc_glmm, file.path(RES_DIR, "rq4/comprehension_tests.csv"), row.names = FALSE)

# 4C. Table 3: Does IPA amplify orthographic disparity? (Probability scale AND Log-odds scale!)
# Note: For accuracy, Gap_HL = High - Low (positive = High outperforms Low) OR Low - High (negative).
# Let's report exact Low - High as specified AND High - Low (absolute gap) clearly!
# Wait: If Gap = High - Low (>0), then dGap = Gap(IPA) - Gap(Ortho) > 0 means widening!
# If Low - High (<0), then (Low - High)_IPA - (Low - High)_Ortho < 0 means widening!
# We save BOTH explicitly so there is zero sign ambiguity!
qa_mean_lang <- merge(
  aggregate(cbind(ortho_pct, ipa_pct, delta_pp, ortho_logit, ipa_logit) ~ iso,
            data = qa_lang, FUN = mean),
  aggregate(token_tax ~ iso, data = qa_lang, FUN = function(x) mean(x, na.rm = TRUE), na.action = na.pass),
  by = "iso", all.x = TRUE
)
qa_mean_lang <- merge(qa_mean_lang, meta, by = "iso", all.x = TRUE)

eval_rq4_disp <- function(mname, sub) {
  # Probability scale (pp)
  bc_p <- boot_disparity_change(sub$ortho_pct, sub$ipa_pct, sub$tier3, B = B_BOOT)
  # Log-odds scale
  bc_l <- boot_disparity_change(sub$ortho_logit, sub$ipa_logit, sub$tier3, B = B_BOOT)
  data.frame(
    model = mname,
    # Probability scale (pp)
    sd_ortho_pp = sd(sub$ortho_pct), sd_ipa_pp = sd(sub$ipa_pct),
    dsd_pp = bc_p["dsd"], dsd_pp_lo = bc_p["dsd_lo"], dsd_pp_hi = bc_p["dsd_hi"],
    lh_ortho_pp = bc_p["gap_before"], lh_ipa_pp = bc_p["gap_after"],
    dlh_pp = bc_p["dgap"], dlh_pp_lo = bc_p["dgap_lo"], dlh_pp_hi = bc_p["dgap_hi"],
    nh_ortho_pp = bc_p["nh_before"], nh_ipa_pp = bc_p["nh_after"],
    dnh_pp = bc_p["dnh"], dnh_pp_lo = bc_p["dnh_lo"], dnh_pp_hi = bc_p["dnh_hi"],
    # Log-odds scale
    sd_ortho_lo = sd(sub$ortho_logit), sd_ipa_lo = sd(sub$ipa_logit),
    dsd_logit = bc_l["dsd"], dsd_logit_lo = bc_l["dsd_lo"], dsd_logit_hi = bc_l["dsd_hi"],
    lh_ortho_lo = bc_l["gap_before"], lh_ipa_lo = bc_l["gap_after"],
    dlh_logit = bc_l["dgap"], dlh_logit_lo = bc_l["dgap_lo"], dlh_logit_hi = bc_l["dgap_hi"],
    nh_ortho_lo = bc_l["nh_before"], nh_ipa_lo = bc_l["nh_after"],
    dnh_logit = bc_l["dnh"], dnh_logit_lo = bc_l["dnh_lo"], dnh_logit_hi = bc_l["dnh_hi"],
    # Tier means (pp)
    ortho_H = mean(sub$ortho_pct[sub$tier3=="High"]), ortho_M = mean(sub$ortho_pct[sub$tier3=="Medium"]), ortho_L = mean(sub$ortho_pct[sub$tier3=="Low"]),
    ortho_NH = mean(sub$ortho_pct[sub$tier3 %in% c("Low", "Medium")]),
    ipa_H   = mean(sub$ipa_pct[sub$tier3=="High"]),   ipa_M   = mean(sub$ipa_pct[sub$tier3=="Medium"]),   ipa_L   = mean(sub$ipa_pct[sub$tier3=="Low"]),
    ipa_NH  = mean(sub$ipa_pct[sub$tier3 %in% c("Low", "Medium")]),
    stringsAsFactors = FALSE
  )
}

tab3_rows <- lapply(QA6_MODELS, function(mname) eval_rq4_disp(mname, qa_lang[qa_lang$model == mname, ]))
tab3_rows[[length(tab3_rows) + 1]] <- eval_rq4_disp("6-Model Mean", qa_mean_lang)
tab3_df <- do.call(rbind, tab3_rows)
cat("\n4C. Table 3: Disparity Amplification Under IPA (Probability Scale & Log-Odds Verification, 95% Boot CIs):\n")
cat("    Note: Under ABAQUS 33/67, IPA-QA Low has n=1 (hbs), so Low-High is a single-language point difference (no group CI),\n")
cat("          while Non-High (Low+Medium, n=9) - High (n=51) provides full stratified language-bootstrap CIs.\n")
cat("    [Probability Scale (pp): SD & Non-High - High (n=9 vs 51) & Low - High (hbs vs 51)]\n")
print(tab3_df[, c("model", "sd_ortho_pp", "sd_ipa_pp", "dsd_pp", "dsd_pp_lo", "dsd_pp_hi",
                  "nh_ortho_pp", "nh_ipa_pp", "dnh_pp", "dnh_pp_lo", "dnh_pp_hi",
                  "lh_ortho_pp", "lh_ipa_pp", "dlh_pp")], digits = 3, row.names = FALSE)
cat("\n    [Log-Odds Scale Verification]:\n")
print(tab3_df[, c("model", "sd_ortho_lo", "sd_ipa_lo", "dsd_logit", "dsd_logit_lo", "dsd_logit_hi",
                  "nh_ortho_lo", "nh_ipa_lo", "dnh_logit", "dnh_logit_lo", "dnh_logit_hi",
                  "lh_ortho_lo", "lh_ipa_lo", "dlh_logit")], digits = 3, row.names = FALSE)
write.csv(tab3_df, file.path(RES_DIR, "rq4/disparity.csv"), row.names = FALSE)

# 4D. Cross-task consistency with G2P (shared 60 languages): per-model Spearman rho
cat("\n4D. Cross-Task Coupling with Same-Model Word-Level G2P PER (60 Shared Languages; Spearman + Holm):\n")
g2p_0s_qa6 <- g2p[g2p$group == "core7" & g2p$shot == 0 & g2p$model %in% QA6_MODELS,
                  c("model", "iso", "per_pct", "wer_pct")]
coupled <- merge(qa_lang, g2p_0s_qa6, by = c("model", "iso"))
write.csv(coupled, file.path(RES_DIR, "rq4/coupling_by_model.csv"), row.names = FALSE)

rq4_sp_rows <- lapply(QA6_MODELS, function(mname) {
  sub <- coupled[coupled$model == mname, ]
  s_ipa <- suppressWarnings(cor.test(sub$per_pct, sub$ipa_pct,  method = "spearman", exact = FALSE))
  s_del <- suppressWarnings(cor.test(sub$per_pct, sub$delta_pp, method = "spearman", exact = FALSE))
  s_ort <- suppressWarnings(cor.test(sub$per_pct, sub$ortho_pct, method = "spearman", exact = FALSE))
  data.frame(
    model = mname, n_shared = nrow(sub),
    rho_per_ipa   = as.numeric(s_ipa$estimate), p_per_ipa   = s_ipa$p.value,
    rho_per_delta = as.numeric(s_del$estimate), p_per_delta = s_del$p.value,
    rho_per_ortho = as.numeric(s_ort$estimate), p_per_ortho = s_ort$p.value,
    stringsAsFactors = FALSE
  )
})
rq4_sp <- do.call(rbind, rq4_sp_rows)
rq4_sp$p_per_ipa_holm   <- p.adjust(rq4_sp$p_per_ipa,   method = "holm")
rq4_sp$p_per_delta_holm <- p.adjust(rq4_sp$p_per_delta, method = "holm")
rq4_sp$p_per_ortho_holm <- p.adjust(rq4_sp$p_per_ortho, method = "holm")
print(rq4_sp[, c("model", "n_shared", "rho_per_ipa", "p_per_ipa_holm",
                 "rho_per_delta", "p_per_delta_holm", "rho_per_ortho", "p_per_ortho_holm")],
      digits = 4, row.names = FALSE)
write.csv(rq4_sp, file.path(RES_DIR, "rq4/correlation_by_model.csv"), row.names = FALSE)

# Also compute 6-Model Mean cross-task correlations (PER vs Delta/IPA AND WER vs Delta/IPA) for Fig 10!
coup_mean <- merge(
  aggregate(cbind(per_pct, wer_pct, ortho_pct, ipa_pct, delta_pp) ~ iso, data = coupled, FUN = mean),
  meta, by = "iso", all.x = TRUE
)
write.csv(coup_mean, file.path(RES_DIR, "rq4/coupling_mean.csv"), row.names = FALSE)

sp_per_del <- suppressWarnings(cor.test(coup_mean$per_pct, coup_mean$delta_pp, method = "spearman", exact = FALSE))
sp_per_ipa <- suppressWarnings(cor.test(coup_mean$per_pct, coup_mean$ipa_pct,  method = "spearman", exact = FALSE))
pe_per_del <- cor.test(coup_mean$per_pct, coup_mean$delta_pp, method = "pearson")

sp_wer_del <- suppressWarnings(cor.test(coup_mean$wer_pct, coup_mean$delta_pp, method = "spearman", exact = FALSE))
sp_wer_ipa <- suppressWarnings(cor.test(coup_mean$wer_pct, coup_mean$ipa_pct,  method = "spearman", exact = FALSE))
pe_wer_del <- cor.test(coup_mean$wer_pct, coup_mean$delta_pp, method = "pearson")

rq4_mean_sp <- data.frame(
  g2p_metric = c("PER (%)", "WER (%)"),
  n_shared = c(nrow(coup_mean), nrow(coup_mean)),
  rho_delta = c(as.numeric(sp_per_del$estimate), as.numeric(sp_wer_del$estimate)),
  p_delta   = c(sp_per_del$p.value, sp_wer_del$p.value),
  r_delta   = c(as.numeric(pe_per_del$estimate), as.numeric(pe_wer_del$estimate)),
  r2_delta  = c(as.numeric(pe_per_del$estimate)^2, as.numeric(pe_wer_del$estimate)^2),
  rho_ipa   = c(as.numeric(sp_per_ipa$estimate), as.numeric(sp_wer_ipa$estimate)),
  p_ipa     = c(sp_per_ipa$p.value, sp_wer_ipa$p.value),
  stringsAsFactors = FALSE
)
rq4_mean_sp$p_delta_holm <- p.adjust(rq4_mean_sp$p_delta, method = "holm")
rq4_mean_sp$p_ipa_holm   <- p.adjust(rq4_mean_sp$p_ipa,   method = "holm")
cat("\n4D (Aggregate 6-Model Mean across 60 Shared Languages: G2P PER vs WER Coupling):\n")
print(rq4_mean_sp, digits = 4, row.names = FALSE)
write.csv(rq4_mean_sp, file.path(RES_DIR, "rq4/correlation_mean.csv"), row.names = FALSE)

# Also save 6-model language-level IPA-QA summary sorted by tier3 & delta for Fig 9
qa_mean_lang <- qa_mean_lang[order(qa_mean_lang$tier3, qa_mean_lang$delta_pp), ]
write.csv(qa_mean_lang, file.path(RES_DIR, "rq4/comprehension_by_language.csv"), row.names = FALSE)

cat("\n========================================================================\n")
cat("ALL STATISTICAL ANALYSES COMPLETE.\n")
cat("========================================================================\n")
sink()
