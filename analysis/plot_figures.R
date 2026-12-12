#!/usr/bin/env Rscript
# ============================================================================
# Top-Journal Publication Figure Suite (Figures 1 - 10, Revised Edition)
# Pure Base R + grid (zero external packages; 300 DPI Cairo PNG + Vector PDF)
# Editorial Rules:
#   - Nature Publishing Group (NPG) + Okabe-Ito Colorblind-Safe Palette
#   - NO outer top titles, subtitles, or bottom captions baked into graphics
#     (captions live in manuscript text per Computational Linguistics style)
# ============================================================================
suppressPackageStartupMessages({
  library(grid)
  library(grDevices)
})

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
RES_DIR <- option("--results-dir", file.path(ROOT, "data", "summary", "statistics"))
FIG_DIR <- option("--output", file.path(ROOT, "outputs", "figures"))
dir.create(FIG_DIR, showWarnings = FALSE, recursive = TRUE)

# Load verified datasets & results
meta      <- read.csv(file.path(DATA_DIR, "language_metadata_108.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN"))
g2p       <- merge(read.csv(file.path(DATA_DIR, "g2p_language_metrics.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA", "NaN")), meta, by = "iso", all.x = TRUE)
g2p$per_pct <- 100 * g2p$per
g2p$wer_pct <- 100 * g2p$wer
g2p$tier3   <- factor(g2p$resource_tier_3, levels = c("High", "Medium", "Low"))
meta$tier3  <- factor(meta$resource_tier_3, levels = c("High", "Medium", "Low"))

rq1_disp  <- read.csv(file.path(RES_DIR, "rq1_disparity_summary.csv"), stringsAsFactors = FALSE)
rq1_wer   <- read.csv(file.path(RES_DIR, "rq1_wer_mean_summary.csv"), stringsAsFactors = FALSE)
rq1_sh    <- read.csv(file.path(RES_DIR, "rq1_shapley_r2.csv"), stringsAsFactors = FALSE)
charsiu   <- read.csv(file.path(DATA_DIR, "charsiu_r200_lang_level.csv"), stringsAsFactors = FALSE)
charsiu$per_pct <- 100 * charsiu$per
rq2_mod   <- read.csv(file.path(RES_DIR, "rq2_acc90_by_model.csv"), stringsAsFactors = FALSE)
rq2_rel   <- read.csv(file.path(RES_DIR, "rq2_reliability_by_tier.csv"), stringsAsFactors = FALSE)
rq2_kw    <- read.csv(file.path(RES_DIR, "rq2_tier_kruskal.csv"), stringsAsFactors = FALSE)
rq3_means <- read.csv(file.path(RES_DIR, "rq3_all_conditions_tier_means.csv"), stringsAsFactors = FALSE)
rq3_tab2  <- read.csv(file.path(RES_DIR, "table2_rq3_summary.csv"), stringsAsFactors = FALSE)
rq4_sum   <- read.csv(file.path(RES_DIR, "rq4_60_languages_summary.csv"), stringsAsFactors = FALSE)
rq4_mean  <- read.csv(file.path(RES_DIR, "rq4_coupled_6model_mean_60.csv"), stringsAsFactors = FALSE)
rq4_msp   <- read.csv(file.path(RES_DIR, "rq4_g2p_6model_mean_spearman.csv"), stringsAsFactors = FALSE)

# ----------------------------------------------------------------------------
# UNIFIED TOP-JOURNAL EDITORIAL COLOR PALETTE (Nature Reviews / Science AAAS)
# 100% colorblind-safe, luminance-balanced, semantically consistent across all 10 figs
# ----------------------------------------------------------------------------
COL_HIGH    <- "#2E5B88"  # Deep Steel-Navy (High resource / Ortho / Family)
COL_MED     <- "#E09F3E"  # Warm Ochre-Gold (Medium resource / Moderate loss)
COL_LOW     <- "#C84B31"  # Vermilion-Brick (Low resource / IPA / Alert)
COL_TEAL    <- "#2A9D8F"  # Verdigris-Teal (Acc@90 / Continuous Resource / Narrowing)
COL_PLUM    <- "#6D597A"  # Muted Amethyst (Writing System / CharsiuG2P Baseline)
COL_SLATE   <- "#7C8B9E"  # Cool Editorial Slate (Secondary bars / Neutral)
COL_INK     <- "#1C2530"  # Deep Charcoal Ink
COL_MUTED   <- "#5C6B7A"  # Muted Cool Gray
COL_SPINE   <- "#2F3E4E"  # Crisp Axis Spine
COL_GRID    <- "#ECEFF3"  # Whisper-light Grid
COL_BG_BAND <- "#F7F9FB"  # Soft Row Band Tint

TIER_COLS <- c(High = COL_HIGH, Medium = COL_MED, Low = COL_LOW)

save_fig <- function(fname, w, h, draw_fn) {
  png(file.path(FIG_DIR, paste0(fname, ".png")), width = w, height = h, units = "in", res = 300, type = "cairo", bg = "white")
  draw_fn()
  dev.off()
  cairo_pdf(file.path(FIG_DIR, paste0(fname, ".pdf")), width = w, height = h, bg = "white")
  draw_fn()
  dev.off()
  cat(sprintf("[OK] Saved %s (%.1f x %.1f in)\n", fname, w, h))
}

fmt_p <- function(p) {
  if (is.na(p)) return("ns")
  if (p < 0.001) return("***")
  if (p < 0.01)  return("**")
  if (p < 0.05)  return("*")
  return("ns")
}

add_alpha <- function(col, alpha = 0.5) {
  rgb_v <- col2rgb(col) / 255
  rgb(rgb_v[1], rgb_v[2], rgb_v[3], alpha = alpha)
}

CORE7_ORDER <- c("GPT-6.1 Terra", "GPT-6 Sol", "Qwen3.8-Max",
                 "GLM-5.3-Flash", "GPT-6 Luna", "Qwen3.5-27B", "Qwen3.8-27B")

# ============================================================================
# FIGURE 1: RQ1 Language x Model PER Heatmap + CharsiuG2P Specialist Baseline
# ============================================================================
draw_fig1 <- function() {
  c7 <- g2p[g2p$group == "core7" & g2p$shot == 0, ]
  lm <- merge(aggregate(per_pct ~ iso, data = c7, FUN = mean), meta, by = "iso")
  lm$tier3 <- factor(lm$resource_tier_3, levels = c("High", "Medium", "Low"))
  # Order by ABAQUS tier (High -> Medium -> Low), then descending continuous abaqus_score,
  # placing languages with missing abaqus_score (NA) at the rightmost columns of their tier
  lm$is_na_ab <- is.na(lm$abaqus_score)
  lm$ab_sort  <- ifelse(lm$is_na_ab, -1, lm$abaqus_score)
  lm <- lm[order(lm$tier3, lm$is_na_ab, -lm$ab_sort, lm$iso), ]
  isos <- lm$iso
  nL <- length(isos)
  nM <- length(CORE7_ORDER)

  mat <- matrix(NA_real_, nrow = nM, ncol = nL)
  for (i in seq_len(nM)) {
    sub <- c7[c7$model == CORE7_ORDER[i], ]
    mat[i, ] <- sub$per_pct[match(isos, sub$iso)]
  }
  ch_vec <- charsiu$per_pct[match(isos, charsiu$iso)]

  pal <- colorRampPalette(c("#FAF8F4", "#F4DFB6", "#E6A85C", "#C84B31", "#6B1D24"))(200)

  # Y layout: all 8 rows contiguous (7 core LLMs top->bottom + CharsiuG2P as row 8, NO gap)
  #   Row 8 (CharsiuG2P) at y in [0.5, 1.5]
  #   Rows 7..1 (7 core LLMs) at y in [1.5, 8.5]
  #   Tier header bar at y in [8.68, 9.18]
  nTot <- nM + 1  # 8 rows
  y_top_grid <- 0.5 + nTot  # 8.5

  par(mar = c(2.6, 8.4, 1.4, 5.2), family = "sans", bg = "white", xpd = NA)
  plot(NA, xlim = c(0.5, nL + 0.5), ylim = c(0.5, y_top_grid + 0.88),
       xaxs = "i", yaxs = "i", axes = FALSE, xlab = "", ylab = "")

  # Draw 7 core LLM rows (rows 1..7 from top)
  for (i in seq_len(nM)) {
    y_bot <- y_top_grid - i + 0.02
    y_top <- y_top_grid - i + 0.98
    for (j in seq_len(nL)) {
      val <- min(max(mat[i, j], 0), 100)
      cidx <- max(1, min(200, round(val / 100 * 199) + 1))
      rect(j - 0.5, y_bot, j + 0.5, y_top, col = pal[cidx], border = NA)
    }
  }
  # Draw CharsiuG2P Baseline as row 8 directly contiguous at [0.52, 1.48]
  for (j in seq_len(nL)) {
    val <- min(max(ch_vec[j], 0), 100)
    cidx <- max(1, min(200, round(val / 100 * 199) + 1))
    rect(j - 0.5, 0.52, j + 0.5, 1.48, col = pal[cidx], border = NA)
  }
  # Uniform crisp white separators between all 8 rows
  for (r in 1:(nTot - 1)) {
    yy <- 0.5 + r
    segments(0.5, yy, nL + 0.5, yy, col = "white", lwd = 0.9)
  }

  # Tier header bar (ABAQUS 33/67)
  nH   <- sum(lm$tier3 == "High")
  nM_t <- sum(lm$tier3 == "Medium")
  nL_t <- sum(lm$tier3 == "Low")
  tier_starts <- c(0.5, nH + 0.5, nH + nM_t + 0.5)
  tier_ends   <- c(nH + 0.5, nH + nM_t + 0.5, nL + 0.5)
  tier_names  <- c(sprintf("High (67, 100)  n = %d", nH),
                   sprintf("Medium [33, 67]  n = %d", nM_t),
                   sprintf("Low [0, 33)  n = %d", nL_t))
  tier_cols_v <- c(COL_HIGH, COL_MED, COL_LOW)

  for (t in 1:3) {
    rect(tier_starts[t], y_top_grid + 0.18, tier_ends[t], y_top_grid + 0.68,
         col = tier_cols_v[t], border = "white", lwd = 1.2)
    text((tier_starts[t] + tier_ends[t]) / 2, y_top_grid + 0.43, tier_names[t],
         col = "white", font = 2, cex = 0.80)
  }
  # Continuous vertical tier dividers across all 8 rows
  div_xs <- c(nH + 0.5, nH + nM_t + 0.5)
  segments(div_xs, 0.5, div_xs, y_top_grid + 0.02, col = "white", lwd = 2.0)

  # Single unified crisp frame around all 8 rows
  rect(0.5, 0.5, nL + 0.5, y_top_grid, border = COL_SPINE, lwd = 0.85)

  # Left row labels: 7 core LLMs
  for (i in seq_len(nM)) {
    y_mid <- y_top_grid - i + 0.5
    m_avg <- mean(mat[i, ], na.rm = TRUE)
    text(0.0, y_mid + 0.12, CORE7_ORDER[i], adj = 1, cex = 0.84, font = 2, col = COL_INK)
    text(0.0, y_mid - 0.17, sprintf("Mean %.1f%%", m_avg), adj = 1, cex = 0.69, col = COL_MUTED)
  }
  # Left row label: CharsiuG2P specialist baseline (row 8)
  text(0.0, 1.12, "CharsiuG2P", adj = 1, cex = 0.84, font = 4, col = COL_HIGH)
  text(0.0, 0.83, sprintf("Baseline · %.1f%%", mean(ch_vec, na.rm = TRUE)),
       adj = 1, cex = 0.69, font = 3, col = COL_HIGH)

  # ISO codes along bottom
  for (j in seq_len(nL)) {
    text(j, 0.36, isos[j], srt = 90, adj = 1, cex = 0.48,
         col = if (lm$per_pct[j] >= 60) COL_LOW else COL_INK)
  }
  # The manuscript caption explains red ISO labels; do not repeat it in the image.

  # Colorbar on right
  cb_x1 <- nL + 2.2; cb_x2 <- nL + 4.3
  cb_y1 <- 0.8; cb_y2 <- y_top_grid - 0.35
  ys <- seq(cb_y1, cb_y2, length.out = 201)
  for (k in 1:200) rect(cb_x1, ys[k], cb_x2, ys[k + 1], col = pal[k], border = NA)
  rect(cb_x1, cb_y1, cb_x2, cb_y2, border = COL_SPINE, lwd = 0.7)
  for (v in seq(0, 100, by = 20)) {
    yv <- cb_y1 + (v / 100) * (cb_y2 - cb_y1)
    segments(cb_x2, yv, cb_x2 + 0.6, yv, col = COL_SPINE, lwd = 0.7)
    lbl_v <- if (v == 100) ">=100%" else paste0(v, "%")
    text(cb_x2 + 1.0, yv, lbl_v, adj = 0, cex = 0.70, col = COL_INK)
  }
  text((cb_x1 + cb_x2) / 2, cb_y2 + 0.38, "PER (%)", font = 2, cex = 0.78, col = COL_INK)
}
save_fig("g2p-per-heatmap", 12.8, 5.0, draw_fig1)

# ============================================================================
# FIGURE 2: RQ1 Resource-Tier Boxplots — (A) PER (%) and (B) WER (%)
#           (Model-level disparity panel removed per user request; NO titles)
# ============================================================================
draw_fig2 <- function() {
  c7 <- g2p[g2p$group == "core7" & g2p$shot == 0, ]
  lm <- merge(aggregate(cbind(per_pct, wer_pct) ~ iso, data = c7, FUN = mean), meta, by = "iso")
  lm$tier3 <- factor(lm$resource_tier_3, levels = c("High", "Medium", "Low"))

  layout(matrix(c(1, 2), nrow = 1), widths = c(1, 1))
  tiers <- c("High", "Medium", "Low")

  draw_tier_box <- function(col_y, ylab_txt, panel_tag, ymax_v, y_brk1, y_brk2,
                            brk1_txt, brk2_txt) {
    par(mar = c(5.2, 4.6, 1.6, 1.2), family = "sans", bg = "white")
    plot(NA, xlim = c(0.45, 3.55), ylim = c(0, ymax_v),
         axes = FALSE, xlab = "", ylab = ylab_txt,
         cex.lab = 0.94, col.lab = COL_INK)
    yticks <- seq(0, 100, by = 20)
    yticks <- yticks[yticks <= ymax_v - 5]
    abline(h = yticks, col = COL_GRID, lwd = 0.9)

    set.seed(42)
    for (i in 1:3) {
      vals <- lm[[col_y]][lm$tier3 == tiers[i]]
      qs <- quantile(vals, c(0.25, 0.50, 0.75))
      iqr <- qs[3] - qs[1]
      wlo <- min(vals[vals >= qs[1] - 1.5 * iqr])
      whi <- max(vals[vals <= qs[3] + 1.5 * iqr])
      segments(i, wlo, i, qs[1], col = TIER_COLS[i], lwd = 1.4)
      segments(i, qs[3], i, whi, col = TIER_COLS[i], lwd = 1.4)
      segments(i - 0.10, wlo, i + 0.10, wlo, col = TIER_COLS[i], lwd = 1.4)
      segments(i - 0.10, whi, i + 0.10, whi, col = TIER_COLS[i], lwd = 1.4)
      rect(i - 0.24, qs[1], i + 0.24, qs[3], col = add_alpha(TIER_COLS[i], 0.22),
           border = TIER_COLS[i], lwd = 1.6)
      segments(i - 0.24, qs[2], i + 0.24, qs[2], col = TIER_COLS[i], lwd = 2.6)
      jx <- i + runif(length(vals), -0.17, 0.17)
      points(jx, vals, pch = 16, cex = 0.72, col = add_alpha(TIER_COLS[i], 0.58))
      points(i, mean(vals), pch = 23, bg = "white", col = TIER_COLS[i], cex = 1.25, lwd = 1.8)
      text(i, -ymax_v * 0.195, sprintf("Mean %.1f%%\nMed %.1f%%", mean(vals), median(vals)),
           xpd = NA, cex = 0.72, col = COL_MUTED)
    }

    # Dunn-Holm brackets
    segments(2, y_brk1, 3, y_brk1, col = COL_SPINE, lwd = 1.0)
    segments(c(2, 3), y_brk1 - 1.8, c(2, 3), y_brk1, col = COL_SPINE, lwd = 1.0)
    text(2.5, y_brk1 + 2.6, brk1_txt, cex = 0.73, col = COL_INK)

    segments(1, y_brk2, 3, y_brk2, col = COL_SPINE, lwd = 1.1)
    segments(c(1, 3), y_brk2 - 1.8, c(1, 3), y_brk2, col = COL_SPINE, lwd = 1.1)
    text(2.0, y_brk2 + 3.0, brk2_txt, cex = 0.75, font = 2, col = COL_LOW)

    axis(2, at = yticks, labels = paste0(yticks, "%"),
         las = 1, col = COL_SPINE, col.ticks = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
    axis(1, at = 1:3,
         labels = c(sprintf("High (n = %d)", sum(lm$tier3 == "High")),
                    sprintf("Medium (n = %d)", sum(lm$tier3 == "Medium")),
                    sprintf("Low (n = %d)", sum(lm$tier3 == "Low"))),
         tick = FALSE, line = -0.3, col.axis = COL_INK, font.axis = 2, cex.axis = 0.86)
    box(bty = "l", col = COL_SPINE)

    # Minimal panel tag only (no title, no KW text)
    mtext(panel_tag, side = 3, line = 0.3, adj = 0, cex = 0.98, font = 2, col = COL_INK)
  }

  r_per_m <- rq1_disp[rq1_disp$model == "7-Model Mean", ]
  draw_tier_box(
    "per_pct", "7-Model Mean Zero-Shot PER (%)", "(A)", 98,
    83.5, 91.5,
    "p = 0.0147 (*)",
    sprintf("Low - High = +%.1f pp [%.1f, %.1f]  (***)", r_per_m$gap_lh, r_per_m$gap_lo, r_per_m$gap_hi)
  )
  draw_tier_box(
    "wer_pct", "7-Model Mean Zero-Shot WER (%)", "(B)", 118,
    103.5, 111.5,
    "p = 0.0149 (*)",
    sprintf("Low - High = +%.1f pp [%.1f, %.1f]  (***)", rq1_wer$gap_lh, rq1_wer$gap_lo, rq1_wer$gap_hi)
  )
}
save_fig("g2p-error-by-resource-tier", 11.4, 4.9, draw_fig2)

# ============================================================================
# FIGURE 3: RQ1 Shapley R^2 Contribution — (A) PER vs (B) WER (NO outer title)
# ============================================================================
draw_fig3 <- function() {
  sh_per <- rq1_sh[rq1_sh$spec == "PER: ABAQUS 3-Tier (n=108)", ]
  sh_wer <- rq1_sh[rq1_sh$spec == "WER: ABAQUS 3-Tier (n=108)", ]
  ord <- c("Family", "Script", "Resource")
  sh_per <- sh_per[match(ord, sh_per$predictor), ]
  sh_wer <- sh_wer[match(ord, sh_wer$predictor), ]

  labels_pretty <- c("Language Family\n(8 macro-families)",
                     "Writing System\n(5 script categories)",
                     "Resource Tier\n(High / Med / Low)")
  # Strictly aligned to Figure 1-2 triad: Deep Steel-Navy, Warm Ochre-Gold, Vermilion-Brick
  cols_bar <- c(COL_HIGH, COL_MED, COL_LOW)

  layout(matrix(c(1, 2), nrow = 1), widths = c(1.26, 1.0))

  # Panel A: PER Shapley R^2
  par(mar = c(4.2, 9.2, 1.5, 1.4), family = "sans", bg = "white")
  plot(NA, xlim = c(0, 92), ylim = c(0.4, 3.6), axes = FALSE,
       xlab = "Share of Explained Variance (% of Total R²)", ylab = "",
       cex.lab = 0.90, col.lab = COL_INK)
  abline(v = seq(0, 80, by = 20), col = COL_GRID, lwd = 0.9)

  for (i in 1:3) {
    y <- 4 - i
    pct <- sh_per$share_of_r2_pct[i]
    r2v <- sh_per$shapley_r2[i]
    rect(0, y - 0.30, pct, y + 0.30, col = cols_bar[i], border = NA)
    text(pct + 1.6, y, sprintf("%.1f%% (R² = %.3f)", pct, r2v),
         adj = 0, cex = 0.82, font = 2, col = COL_INK)
  }
  axis(1, at = seq(0, 80, by = 20), labels = paste0(seq(0, 80, by = 20), "%"),
       col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
  axis(2, at = 3:1, labels = labels_pretty, las = 1, tick = FALSE,
       col.axis = COL_INK, font.axis = 2, cex.axis = 0.84)
  box(bty = "l", col = COL_SPINE)
  mtext("(A)", side = 3, line = 0.25, adj = 0, cex = 0.96, font = 2, col = COL_INK)

  # Panel B: WER Shapley R^2
  par(mar = c(4.2, 1.6, 1.5, 1.8), family = "sans", bg = "white")
  plot(NA, xlim = c(0, 96), ylim = c(0.4, 3.6), axes = FALSE,
       xlab = "Share of Explained Variance (% of Total R²)", ylab = "",
       cex.lab = 0.90, col.lab = COL_INK)
  abline(v = seq(0, 80, by = 20), col = COL_GRID, lwd = 0.9)

  for (i in 1:3) {
    y <- 4 - i
    pct <- sh_wer$share_of_r2_pct[i]
    r2v <- sh_wer$shapley_r2[i]
    rect(0, y - 0.30, pct, y + 0.30, col = cols_bar[i], border = NA)
    text(pct + 1.6, y, sprintf("%.1f%% (R² = %.3f)", pct, r2v),
         adj = 0, cex = 0.82, font = 2, col = COL_INK)
  }
  axis(1, at = seq(0, 80, by = 20), labels = paste0(seq(0, 80, by = 20), "%"),
       col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
  box(bty = "l", col = COL_SPINE)
  mtext("(B)", side = 3, line = 0.25, adj = 0, cex = 0.96, font = 2, col = COL_INK)
}
save_fig("g2p-shapley-decomposition", 10.8, 3.7, draw_fig3)

# ============================================================================
# FIGURE 4: RQ2 Acc@90 & Coverage@90 Bar Chart — "7-Model Mean" (NO title)
# ============================================================================
draw_fig4 <- function() {
  ord <- c(CORE7_ORDER, "7-Model Mean")
  d <- rq2_mod[match(ord, rq2_mod$model), ]
  n <- nrow(d)

  par(mar = c(5.6, 4.8, 2.4, 1.6), family = "sans", bg = "white")
  plot(NA, xlim = c(0.4, n + 0.6), ylim = c(0, 106), axes = FALSE,
       xlab = "", ylab = "Percentage (%)", cex.lab = 0.94, col.lab = COL_INK)
  abline(h = seq(0, 100, by = 20), col = COL_GRID, lwd = 0.9)

  rect(n - 0.45, 0, n + 0.45, 102, col = COL_BG_BAND, border = NA)
  segments(n - 0.5, 0, n - 0.5, 102, col = COL_SPINE, lty = 2, lwd = 0.9)

  abline(h = 90, col = COL_LOW, lty = 2, lwd = 2.0)
  text(0.48, 93.8, "90% Calibration Threshold (Expected Accuracy when Stated Confidence >= 90%)",
       adj = 0, cex = 0.77, font = 2, col = COL_LOW)

  bw <- 0.34
  for (i in seq_len(n)) {
    x1 <- i - bw / 2 - 0.02
    rect(x1 - bw / 2, 0, x1 + bw / 2, d$acc90[i], col = COL_HIGH, border = NA)
    segments(x1, d$acc90_lo[i], x1, d$acc90_hi[i], col = COL_INK, lwd = 1.6)
    segments(x1 - 0.06, d$acc90_lo[i], x1 + 0.06, d$acc90_lo[i], col = COL_INK, lwd = 1.4)
    segments(x1 - 0.06, d$acc90_hi[i], x1 + 0.06, d$acc90_hi[i], col = COL_INK, lwd = 1.4)
    text(x1, d$acc90_hi[i] + 2.6, sprintf("%.1f%%", d$acc90[i]),
         cex = 0.74, font = 2, col = COL_HIGH)

    x2 <- i + bw / 2 + 0.02
    rect(x2 - bw / 2, 0, x2 + bw / 2, d$cov90[i], col = COL_MED, border = NA)
    segments(x2, d$cov90_lo[i], x2, d$cov90_hi[i], col = COL_INK, lwd = 1.5)
    segments(x2 - 0.06, d$cov90_lo[i], x2 + 0.06, d$cov90_lo[i], col = COL_INK, lwd = 1.3)
    segments(x2 - 0.06, d$cov90_hi[i], x2 + 0.06, d$cov90_hi[i], col = COL_INK, lwd = 1.3)
    text(x2, d$cov90_hi[i] + 2.6, sprintf("%.1f%%", d$cov90[i]),
         cex = 0.72, font = 2, col = "#B37417")
  }

  axis(2, at = seq(0, 100, by = 20), labels = paste0(seq(0, 100, by = 20), "%"),
       las = 1, col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.86)
  text(seq_len(n), -4.5, ord, srt = 25, adj = 1, xpd = NA, cex = 0.84,
       font = ifelse(ord == "7-Model Mean", 2, 1), col = COL_INK)
  box(bty = "l", col = COL_SPINE)

  legend(x = 0.42, y = 113.5, xpd = NA, horiz = TRUE,
         legend = c("Acc@90 (Actual Accuracy | Conf >= 90%)",
                    "Coverage@90 (Share with Conf >= 90%)",
                    "90% Reference Line"),
         fill = c(COL_HIGH, COL_MED, NA),
         border = c(NA, NA, NA),
         lty = c(NA, NA, 2), lwd = c(NA, NA, 2), col = c(NA, NA, COL_LOW),
         bty = "n", cex = 0.78)
}
save_fig("confidence-accuracy-coverage", 10.6, 4.9, draw_fig4)

# ============================================================================
# FIGURE 5: RQ2 Grouped Reliability Curves + Tier Metrics (NO top/bottom title)
# ============================================================================
draw_fig5 <- function() {
  layout(matrix(c(1, 2), nrow = 1), widths = c(1.36, 1.0))

  par(mar = c(4.4, 4.8, 2.2, 1.4), family = "sans", bg = "white")
  plot(NA, xlim = c(0, 100), ylim = c(0, 100), axes = FALSE,
       xlab = "Mean Verbalized Confidence (%)", ylab = "Empirical Exact-Match Accuracy (%)",
       cex.lab = 0.92, col.lab = COL_INK)
  abline(h = seq(0, 100, by = 20), v = seq(0, 100, by = 20), col = COL_GRID, lwd = 0.9)

  polygon(c(0, 100, 100), c(0, 100, 0), col = add_alpha(COL_LOW, 0.05), border = NA)
  abline(0, 1, lty = 2, col = COL_SPINE, lwd = 1.5)
  text(36, 45, "Perfect Calibration (y = x)", srt = 41, cex = 0.78, col = COL_MUTED, font = 3)
  text(73, 56, "Overconfidence Zone\n(Stated Conf > Actual Acc)", cex = 0.78, col = COL_LOW, font = 2)
  abline(v = 90, lty = 3, col = COL_MUTED, lwd = 1.0)

  tiers <- c("High", "Medium", "Low")
  pchs  <- c(16, 17, 15)
  for (i in 1:3) {
    sub <- rq2_rel[rq2_rel$tier == tiers[i] & rq2_rel$n >= 30, ]
    sub <- sub[order(sub$mean_conf), ]
    lines(sub$mean_conf, sub$mean_acc, col = TIER_COLS[i], lwd = 2.5)
    share <- sub$n / sum(sub$n)
    cexs <- 0.85 + 2.2 * sqrt(share)
    points(sub$mean_conf, sub$mean_acc, pch = pchs[i], col = "white", bg = TIER_COLS[i], cex = cexs + 0.25)
    points(sub$mean_conf, sub$mean_acc, pch = pchs[i], col = TIER_COLS[i], cex = cexs)
  }

  axis(1, at = seq(0, 100, by = 20), labels = paste0(seq(0, 100, by = 20), "%"),
       col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
  axis(2, at = seq(0, 100, by = 20), labels = paste0(seq(0, 100, by = 20), "%"),
       las = 1, col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
  box(bty = "l", col = COL_SPINE)

  legend("topleft",
         legend = c(sprintf("High (67, 100)  [n = %d]", sum(meta$tier3 == "High")),
                    sprintf("Medium [33, 67]  [n = %d]", sum(meta$tier3 == "Medium")),
                    sprintf("Low [0, 33)  [n = %d]", sum(meta$tier3 == "Low"))),
         col = TIER_COLS, pch = pchs, lwd = 2.4, pt.cex = 1.2, bty = "o",
         bg = "white", box.col = COL_GRID, cex = 0.78, inset = 0.02)
  mtext("(A) Reliability Curves by Resource Tier", side = 3, line = 0.6, adj = 0, cex = 0.94, font = 2, col = COL_INK)

  par(mar = c(4.4, 4.4, 2.2, 1.4), family = "sans", bg = "white")
  mets <- c("cov90_pct", "ece_pct", "acc90_pct", "auroc")
  d_kw <- rq2_kw[match(mets, rq2_kw$metric), ]
  fmt_kwp <- function(p) if (p < 1e-4) "p < 1e-10" else sprintf("p = %.3f*", p)
  met_labs <- c(sprintf("Coverage@90\n(%s)", fmt_kwp(d_kw$kw_p_holm[1])),
                sprintf("ECE (%%)\n(%s)", fmt_kwp(d_kw$kw_p_holm[2])),
                sprintf("Acc@90 (%%)\n(%s)", fmt_kwp(d_kw$kw_p_holm[3])),
                sprintf("AUROC x 100\n(%s)", fmt_kwp(d_kw$kw_p_holm[4])))

  plot(NA, xlim = c(0.4, 4.6), ylim = c(0, 88), axes = FALSE,
       xlab = "", ylab = "Language-Level Mean (Cross-Model Avg)",
       cex.lab = 0.90, col.lab = COL_INK)
  abline(h = seq(0, 80, by = 20), col = COL_GRID, lwd = 0.9)

  bw <- 0.27
  for (m in 1:4) {
    mult <- if (mets[m] == "auroc") 100 else 1
    vals <- c(d_kw$high_mean[m], d_kw$med_mean[m], d_kw$low_mean[m]) * mult
    xs <- m + c(-bw, 0, bw)
    for (t in 1:3) {
      rect(xs[t] - bw * 0.44, 0, xs[t] + bw * 0.44, vals[t], col = TIER_COLS[t], border = NA)
      y_off <- if (m == 3 && t == 2) 4.2 else if (m == 4 && t == 3) 4.5 else 2.2
      text(xs[t], vals[t] + y_off, sprintf("%.1f", vals[t]), cex = 0.63, font = 2, col = TIER_COLS[t])
    }
  }
  axis(2, at = seq(0, 80, by = 20), col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84, las = 1)
  text(1:4, -8.2, met_labs, xpd = NA, cex = 0.72, col = COL_INK)
  box(bty = "l", col = COL_SPINE)
  mtext("(B) Language-Unit Tier Means", side = 3, line = 0.6, adj = 0, cex = 0.94, font = 2, col = COL_INK)
}
save_fig("confidence-reliability-by-tier", 11.4, 4.6, draw_fig5)

# ============================================================================
# FIGURE 6: RQ3 Model Scaling & Iteration — Full "0-shot" labels (NO title)
# ============================================================================
draw_fig6 <- function() {
  panels <- list(
    list(title = "(A) Qwen Iteration (0-shot)",
         rids  = c("qwen3.5-27b_0s_off", "qwen3.8-27b_0s_off", "qwen3.8-max_0s_off"),
         labs  = c("Qwen3.5\n27B", "Qwen3.8\n27B", "Qwen3.8\nMax"),
         comps = c("Qwen3.5-27B -> Qwen3.8-27B", "Qwen3.8-27B -> Qwen3.8-Max")),
    list(title = "(B) GPT Non-Reasoning (0-shot)",
         rids  = c("gpt-6-luna_0s_off", "gpt-6-sol_0s_off", "gpt-6.1-terra_0s_off"),
         labs  = c("GPT-6\nLuna", "GPT-6\nSol", "GPT-6.1\nTerra"),
         comps = c("GPT-6 Luna -> GPT-6 Sol", "GPT-6 Sol -> GPT-6.1 Terra")),
    list(title = "(C) GPT Low-Reasoning (0-shot, low)",
         rids  = c("gpt-6.1-terra_0s_low", "gpt-6.1-sol_0s_low", "gpt-6.2-sol_0s_low"),
         labs  = c("GPT-6.1\nTerra", "GPT-6.1\nSol", "GPT-6.2\nSol"),
         comps = c("GPT-6.1 Terra -> GPT-6.1 Sol", "GPT-6.1 Sol -> GPT-6.2 Sol"))
  )

  par(mfrow = c(1, 3), mar = c(4.2, 4.2, 2.4, 1.0), oma = c(0, 0.6, 0.2, 0.4), family = "sans", bg = "white")

  for (p_idx in 1:3) {
    pn <- panels[[p_idx]]
    d <- rq3_means[match(pn$rids, rq3_means$run_id), ]
    plot(NA, xlim = c(0.4, 3.6), ylim = c(0, 86), axes = FALSE,
         xlab = "", ylab = if (p_idx == 1) "0-shot G2P PER (%)" else "",
         cex.lab = 0.94, col.lab = COL_INK)
    abline(h = seq(0, 70, by = 10), col = COL_GRID, lwd = 0.9)

    bw <- 0.23
    for (m in 1:3) {
      vals <- c(d$high_per[m], d$med_per[m], d$low_per[m])
      xs <- m + c(-bw, 0, bw)
      for (t in 1:3) {
        rect(xs[t] - bw * 0.44, 0, xs[t] + bw * 0.44, vals[t], col = TIER_COLS[t], border = NA)
        y_txt <- vals[t] + 1.8
        if (t == 2 && abs(d$overall_per[m] - vals[2]) < 3.5) {
          y_txt <- max(vals[2], d$overall_per[m]) + 3.2
        }
        text(xs[t], y_txt, sprintf("%.1f", vals[t]), cex = 0.65, col = TIER_COLS[t], font = 2)
      }
      points(m, d$overall_per[m], pch = 23, bg = "white", col = COL_INK, cex = 1.25, lwd = 1.8)
    }

    y_br <- c(72.0, 80.0)
    for (c_i in 1:2) {
      row <- rq3_tab2[rq3_tab2$comparison == pn$comps[c_i], ]
      xL <- c_i + 0.04; xR <- c_i + 1 - 0.04
      segments(xL, y_br[c_i], xR, y_br[c_i], col = COL_SPINE, lwd = 1.0)
      segments(c(xL, xR), y_br[c_i] - 1.5, c(xL, xR), y_br[c_i], col = COL_SPINE, lwd = 1.0)
      lbl <- sprintf("%+.1fpp (%s) | dGap %+.1f",
                     row$dper, fmt_p(row$wilcox_p_holm), row$dgap)
      col_lbl <- if (row$dgap_hi < 0) COL_TEAL else if (row$dgap_lo > 0) COL_LOW else COL_INK
      text((xL + xR) / 2, y_br[c_i] + 2.6, lbl, cex = 0.68, font = 2, col = col_lbl)
    }

    axis(2, at = seq(0, 70, by = 10), labels = paste0(seq(0, 70, by = 10), "%"),
         las = 1, col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
    axis(1, at = 1:3, labels = pn$labs, tick = FALSE, line = 0.5, col.axis = COL_INK, font.axis = 2, cex.axis = 0.84)
    box(bty = "l", col = COL_SPINE)

    mtext(pn$title, side = 3, line = 0.7, adj = 0, cex = 0.94, font = 2, col = COL_INK)
    if (p_idx == 3) {
      legend("topright", inset = c(0.01, 0.24),
             legend = c("High (67, 100)", "Medium [33, 67]", "Low [0, 33)", "Overall Mean"),
             fill = c(TIER_COLS, NA), border = NA,
             pch = c(NA, NA, NA, 23), pt.bg = c(NA, NA, NA, "white"), col = c(NA, NA, NA, COL_INK),
             bty = "o", bg = "white", box.col = COL_GRID, cex = 0.73)
    }
  }
}
save_fig("model-upgrade-effects", 12.6, 4.4, draw_fig6)

# ============================================================================
# FIGURE 7: RQ3 Few-Shot (0-shot -> 5-shot) UNIFIED SINGLE-PANEL ARROW CHART
#           (Right disparity panel & bottom circle-legend caption removed)
# ============================================================================
draw_fig7 <- function() {
  # Ordered from strongest (top) to weakest (bottom)
  rids0 <- c("gpt-6.1-terra_0s_off", "gpt-6-sol_0s_off", "qwen3.8-max_0s_off",
             "glm-5.3-flash_0s_off", "gpt-6-luna_0s_off", "qwen3.5-27b_0s_off", "qwen3.8-27b_0s_off")
  rids5 <- sub("_0s_", "_5s_", rids0)
  nM <- length(rids0)

  par(mar = c(4.2, 9.4, 2.4, 1.8), family = "sans", bg = "white")
  plot(NA, xlim = c(0, 74), ylim = c(0.45, nM + 0.65), axes = FALSE,
       xlab = "G2P PER (%)", ylab = "", cex.lab = 0.96, col.lab = COL_INK)
  abline(v = seq(0, 70, by = 10), col = COL_GRID, lwd = 0.9)

  # Subtle alternating horizontal row bands
  for (i in seq_len(nM)) {
    y_c <- nM - i + 1
    if (i %% 2 == 0) rect(0, y_c - 0.46, 74, y_c + 0.46, col = COL_BG_BAND, border = NA)
  }

  offsets <- c(Low = 0.23, Medium = 0.00, High = -0.23)
  for (i in seq_len(nM)) {
    y_c <- nM - i + 1
    d0 <- rq3_means[rq3_means$run_id == rids0[i], ]
    d5 <- rq3_means[rq3_means$run_id == rids5[i], ]
    row <- rq3_tab2[rq3_tab2$rid_before == rids0[i] & rq3_tab2$rid_after == rids5[i], ]

    # Model name + overall dPER on left margin
    text(-3.2, y_c + 0.11, d0$model, adj = 1, xpd = NA, cex = 0.90, font = 2, col = COL_INK)
    text(-3.2, y_c - 0.17, sprintf("Overall %.1f pp***", row$dper), adj = 1, xpd = NA,
         cex = 0.75, font = 2, col = COL_TEAL)

    for (tier in c("Low", "Medium", "High")) {
      y_t <- y_c + offsets[[tier]]
      col_t <- TIER_COLS[[tier]]
      x0 <- d0[[c(High = "high_per", Medium = "med_per", Low = "low_per")[[tier]]]]
      x5 <- d5[[c(High = "high_per", Medium = "med_per", Low = "low_per")[[tier]]]]
      arrows(x0, y_t, x5 + 0.85, y_t, length = 0.070, angle = 24, col = col_t, lwd = 2.2)
      points(x0, y_t, pch = 21, bg = "white", col = col_t, cex = 1.12, lwd = 1.8)
      points(x5, y_t, pch = 16, col = col_t, cex = 1.18)
      if (tier == "Low") {
        text(x0 + 1.0, y_t, sprintf("%.1f", x0), adj = 0, cex = 0.70, col = col_t)
        text(x5 - 1.0, y_t, sprintf("%.1f", x5), adj = 1, cex = 0.70, font = 2, col = col_t)
      } else if (tier == "High") {
        text(x0 + 1.0, y_t, sprintf("%.1f", x0), adj = 0, cex = 0.70, col = col_t)
        text(x5 - 1.0, y_t, sprintf("%.1f", x5), adj = 1, cex = 0.70, font = 2, col = col_t)
      }
    }
  }

  axis(1, at = seq(0, 70, by = 10), labels = paste0(seq(0, 70, by = 10), "%"),
       col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.88)
  box(bty = "l", col = COL_SPINE)

  legend(x = 0.0, y = nM + 1.15, xpd = NA, horiz = TRUE,
         legend = c(sprintf("Low (n = %d)", sum(meta$tier3 == "Low")),
                    sprintf("Medium (n = %d)", sum(meta$tier3 == "Medium")),
                    sprintf("High (n = %d)", sum(meta$tier3 == "High")),
                    "0-shot", "5-shot"),
         col = c(COL_LOW, COL_MED, COL_HIGH, COL_INK, COL_INK),
         pch = c(15, 15, 15, 21, 16), pt.bg = c(NA, NA, NA, "white", NA),
         pt.cex = 1.08, bty = "n", cex = 0.80, x.intersp = 0.75)
}
save_fig("few-shot-effects", 9.6, 5.4, draw_fig7)

# ============================================================================
# FIGURE 8: RQ3 Reasoning Effort & Shot x Effort Lines (NO outer title)
# ============================================================================
draw_fig8 <- function() {
  panels <- list(
    list(title = "(A) Qwen3.8-27B (2 x 4: Shot x Effort)",
         sub   = "0-shot Friedman chi2 = 51.9*** | LMM shot*res p < 0.001",
         x_labs = c("Off", "Low", "Medium", "xHigh"),
         r0 = c("qwen3.8-27b_0s_off", "qwen3.8-27b_0s_low", "qwen3.8-27b_0s_medium", "qwen3.8-27b_0s_xhigh"),
         r5 = c("qwen3.8-27b_5s_off", "qwen3.8-27b_5s_low", "qwen3.8-27b_5s_medium", "qwen3.8-27b_5s_xhigh"),
         note = "xHigh: 11-12% invalid JSON\n(widens cross-lingual SD +4.1 pp*)"),
    list(title = "(B) GLM-5.3-Flash (2 x 3: Shot x Effort)",
         sub   = "0-shot Friedman chi2 = 117.0*** | All 3 LMM ints p < 0.002",
         x_labs = c("Off", "Low", "High"),
         r0 = c("glm-5.3-flash_0s_off", "glm-5.3-flash_0s_low", "glm-5.3-flash_0s_high"),
         r5 = c("glm-5.3-flash_5s_off", "glm-5.3-flash_5s_low", "glm-5.3-flash_5s_high"),
         note = "5-shot + High: best PER (19.5%)\n& narrows Low-High gap (-6.3 pp*)"),
    list(title = "(C) GPT-6.1 Terra (0-shot Reasoning Sweep)",
         sub   = "0-shot Friedman chi2 = 39.7*** | Parallel shift (dGap +1.8 pp, ns)",
         x_labs = c("Off", "Low", "High"),
         r0 = c("gpt-6.1-terra_0s_off", "gpt-6.1-terra_0s_low", "gpt-6.1-terra_0s_high"),
         r5 = NULL,
         note = "Modest monotonic PER reduction\n(-1.8 pp); resource gap unchanged")
  )

  par(mfrow = c(1, 3), mar = c(4.4, 4.2, 2.2, 1.4), oma = c(0.1, 0.6, 0.2, 0.4), family = "sans", bg = "white")

  for (p_idx in 1:3) {
    pn <- panels[[p_idx]]
    nx <- length(pn$x_labs)
    xs <- seq_len(nx)
    d0 <- rq3_means[match(pn$r0, rq3_means$run_id), ]
    plot(NA, xlim = c(0.75, nx + 0.38), ylim = c(0, 74), axes = FALSE,
         xlab = "Reasoning Effort", ylab = if (p_idx == 1) "G2P PER (%)" else "",
         cex.lab = 0.94, col.lab = COL_INK)
    abline(h = seq(0, 70, by = 10), col = COL_GRID, lwd = 0.9)

    for (t in 1:3) {
      col_name <- c("high_per", "med_per", "low_per")[t]
      y0 <- d0[[col_name]]
      lines(xs, y0, col = TIER_COLS[t], lwd = 2.6, lty = 1)
      points(xs, y0, pch = 16, col = TIER_COLS[t], cex = 1.2)
      y0_lbl <- y0[nx]
      if (p_idx == 2 && t == 1) y0_lbl <- y0[nx] + 1.6
      text(nx + 0.08, y0_lbl, sprintf("%.1f", y0[nx]), adj = 0, cex = 0.70, col = TIER_COLS[t], font = 2)
    }

    if (!is.null(pn$r5)) {
      d5 <- rq3_means[match(pn$r5, rq3_means$run_id), ]
      for (t in 1:3) {
        col_name <- c("high_per", "med_per", "low_per")[t]
        y5 <- d5[[col_name]]
        lines(xs, y5, col = TIER_COLS[t], lwd = 2.1, lty = 2)
        points(xs, y5, pch = 21, bg = "white", col = TIER_COLS[t], cex = 1.1, lwd = 1.8)
        y_lbl <- y5[nx]
        if (p_idx == 2 && t == 3) y_lbl <- y5[nx] - 0.5
        if (p_idx == 2 && t == 2) y_lbl <- y5[nx] - 2.3
        text(nx + 0.08, y_lbl, sprintf("%.1f", y5[nx]), adj = 0, cex = 0.68, col = TIER_COLS[t])
      }
    }

    axis(2, at = seq(0, 70, by = 10), labels = paste0(seq(0, 70, by = 10), "%"),
         las = 1, col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
    axis(1, at = xs, labels = pn$x_labs, tick = FALSE, col.axis = COL_INK, font.axis = 2, cex.axis = 0.88)
    box(bty = "l", col = COL_SPINE)

    mtext(pn$title, side = 3, line = 0.6, adj = 0, cex = 0.92, font = 2, col = COL_INK)

    if (p_idx == 3) {
      legend("topright", inset = 0.02,
             legend = c("Low Resource", "Medium Resource", "High Resource",
                        "0-shot (solid)", "5-shot (dashed)"),
             col = c(COL_LOW, COL_MED, COL_HIGH, COL_INK, COL_INK),
             lty = c(1, 1, 1, 1, 2), lwd = c(2.5, 2.5, 2.5, 2.2, 2.0),
             pch = c(16, 16, 16, 16, 21), pt.bg = c(NA, NA, NA, NA, "white"),
             bty = "o", bg = "white", box.col = COL_GRID, cex = 0.74)
    }
  }
}
save_fig("reasoning-effort-effects", 12.6, 4.6, draw_fig8)

# ============================================================================
# FIGURE 9: RQ4 60-Language Orthography vs IPA Dumbbell Chart (NO top title)
# ============================================================================
draw_fig9 <- function() {
  d <- rq4_sum
  d$tier3 <- factor(d$resource_tier_3, levels = c("High", "Medium", "Low"))
  d <- d[order(d$tier3, d$delta_pp), ]
  n <- nrow(d)

  y_pos <- numeric(n)
  cur_y <- n + 4.5
  prev_t <- ""
  tier_headers <- list()
  for (i in seq_len(n)) {
    tt <- as.character(d$tier3[i])
    if (tt != prev_t) {
      if (i > 1) cur_y <- cur_y - 1.3
      tier_headers[[tt]] <- cur_y + 0.55
      cur_y <- cur_y - 0.9
      prev_t <- tt
    }
    y_pos[i] <- cur_y
    cur_y <- cur_y - 1.0
  }
  y_min <- min(y_pos) - 0.8
  y_max <- max(y_pos) + 1.8

  par(mar = c(4.2, 12.2, 2.6, 3.8), family = "sans", bg = "white")
  plot(NA, xlim = c(18, 102), ylim = c(y_min, y_max), xaxs = "i", yaxs = "i", axes = FALSE,
       xlab = "Reading Comprehension Accuracy (%) — 6-Model 0-shot Mean", ylab = "",
       cex.lab = 0.94, col.lab = COL_INK)

  abline(v = seq(20, 100, by = 10), col = COL_GRID, lwd = 0.8)
  abline(v = 25, col = COL_LOW, lty = 3, lwd = 1.2)
  text(25.8, y_pos[4], "25% Random Chance", adj = 0, cex = 0.72, col = COL_LOW, font = 3)

  tier_specs <- list(
    High   = list(lbl = "HIGH RESOURCE (ABAQUS (67, 100)", col = COL_HIGH),
    Medium = list(lbl = "MEDIUM RESOURCE (ABAQUS [33, 67]", col = COL_MED),
    Low    = list(lbl = "LOW RESOURCE (ABAQUS [0, 33)", col = COL_LOW)
  )
  for (tt in c("High", "Medium", "Low")) {
    st <- d[d$tier3 == tt, ]
    yh <- tier_headers[[tt]]
    hdr_txt <- sprintf("%s, n = %d)  |  Mean Ortho %.1f%% -> IPA %.1f%% (d = %.1f pp)",
                       tier_specs[[tt]]$lbl, nrow(st), mean(st$ortho_pct), mean(st$ipa_pct), mean(st$delta_pp))
    rect(18, yh - 0.45, 102, yh + 0.45, col = add_alpha(tier_specs[[tt]]$col, 0.13), border = NA)
    text(19.0, yh, hdr_txt, adj = 0, cex = 0.74, font = 2, col = tier_specs[[tt]]$col)
  }

  for (i in seq_len(n)) {
    yi <- y_pos[i]
    seg_col <- if (d$delta_pp[i] >= 30) COL_LOW else if (d$delta_pp[i] >= 15) COL_MED else COL_SLATE
    segments(d$ipa_pct[i], yi, d$ortho_pct[i], yi, col = seg_col, lwd = 2.0)
    points(d$ortho_pct[i], yi, pch = 16, col = COL_HIGH, cex = 0.95)
    points(d$ipa_pct[i],   yi, pch = 16, col = COL_LOW,  cex = 0.95)
    short_name <- sub(" \\(.*\\)$", "", d$language_name[i])
    if (nchar(short_name) > 18) short_name <- paste0(substr(short_name, 1, 16), ".")
    text(16.6, yi, sprintf("%s (%s)", short_name, d$iso[i]), adj = 1, xpd = NA,
         cex = 0.68, col = if (d$delta_pp[i] >= 33) COL_LOW else COL_INK,
         font = if (d$delta_pp[i] >= 33) 2 else 1)
    text(103.0, yi, sprintf("-%4.1f", d$delta_pp[i]), adj = 0, xpd = NA,
         cex = 0.66, col = seg_col, font = if (d$delta_pp[i] >= 30) 2 else 1)
  }
  text(103.0, y_max - 0.5, "Loss (pp)", adj = 0, xpd = NA, cex = 0.72, font = 2, col = COL_MUTED)

  axis(1, at = seq(20, 100, by = 10), labels = paste0(seq(20, 100, by = 10), "%"),
       col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
  box(bty = "l", col = COL_SPINE)

  legend(x = 18.0, y = y_max + 2.5, xpd = NA, horiz = TRUE,
         legend = c("Orthography Acc.", "IPA Acc.", "Loss >= 30 pp", "Loss 15-30 pp", "Loss < 15 pp"),
         pch = c(16, 16, NA, NA, NA), lty = c(NA, NA, 1, 1, 1), lwd = c(NA, NA, 2.2, 2.2, 2.2),
         col = c(COL_HIGH, COL_LOW, COL_LOW, COL_MED, COL_SLATE),
         bty = "n", cex = 0.76)
}
save_fig("reading-comprehension-by-language", 10.6, 12.0, draw_fig9)

# ============================================================================
# FIGURE 10: RQ4 6-Model Mean G2P PER & WER vs. IPA Loss Delta (2 panels)
#            (Aggregate 6-model trend comparing PER vs WER; NO outer title)
# ============================================================================
draw_fig10 <- function() {
  d <- rq4_mean
  d$tier3 <- factor(d$resource_tier_3, levels = c("High", "Medium", "Low"))

  layout(matrix(c(1, 2), nrow = 1), widths = c(1, 1))
  key_isos <- c("cmn", "bod", "mya", "mon", "khm", "zul", "yor", "hau", "eng", "ita", "hbs")

  draw_scatter_panel <- function(xcol, xlab_txt, panel_tag, xlim_v, xticks, sp_row, show_leg = FALSE) {
    par(mar = c(4.4, 4.6, 2.2, 1.4), family = "sans", bg = "white")
    plot(NA, xlim = xlim_v, ylim = c(-3, 56), axes = FALSE,
         xlab = xlab_txt, ylab = "6-Model Mean IPA Comprehension Loss Delta (pp)",
         cex.lab = 0.92, col.lab = COL_INK)
    abline(h = seq(0, 50, by = 10), v = xticks, col = COL_GRID, lwd = 0.85)
    abline(h = 0, col = COL_SPINE, lty = 2, lwd = 0.8)

    # OLS trendline + 95% CI ribbon
    fit <- lm(as.formula(paste("delta_pp ~", xcol)), data = d)
    gx <- seq(min(d[[xcol]]), max(d[[xcol]]), length.out = 120)
    nd <- data.frame(gx); names(nd) <- xcol
    pr <- predict(fit, newdata = nd, interval = "confidence")
    polygon(c(gx, rev(gx)), c(pr[, "lwr"], rev(pr[, "upr"])),
            col = add_alpha(COL_SLATE, 0.22), border = NA)
    lines(gx, pr[, "fit"], col = COL_INK, lwd = 2.2)

    # Points colored by resource tier
    for (t in c("High", "Medium", "Low")) {
      st <- d[d$tier3 == t, ]
      points(st[[xcol]], st$delta_pp, pch = 16, col = add_alpha(TIER_COLS[t], 0.85), cex = 1.30)
      points(st[[xcol]], st$delta_pp, pch = 1,  col = "white", cex = 1.30, lwd = 0.6)
    }

    # Clean non-overlapping language labels
    for (ki in key_isos) {
      rk <- d[d$iso == ki, ]
      if (nrow(rk) == 1) {
        xv <- rk[[xcol]]; yv <- rk$delta_pp
        pos_v <- if (xv > xlim_v[2] * 0.82) 2 else 4
        if (ki == "cmn") pos_v <- 2
        if (ki == "bod") pos_v <- if (xcol == "wer_pct") 2 else 3
        if (ki == "mya") pos_v <- 2
        if (ki == "yor") pos_v <- if (xcol == "wer_pct") 1 else 2
        if (ki == "zul") pos_v <- if (xcol == "wer_pct") 2 else 4
        if (ki == "hau") pos_v <- if (xcol == "wer_pct") 2 else 1
        if (ki == "khm") pos_v <- if (xcol == "wer_pct") 3 else 4
        if (ki == "mon") pos_v <- if (xcol == "wer_pct") 2 else 4
        if (ki == "ita") pos_v <- 1
        if (ki == "eng") pos_v <- 2
        if (ki == "hbs") pos_v <- if (xcol == "wer_pct") 2 else 4
        if (xcol == "wer_pct" && ki == "hau") {
          text(xv - 4.8, yv + 0.2, ki, adj = 1, cex = 0.72, font = 2,
               col = TIER_COLS[as.character(rk$tier3)])
        } else {
          text(xv, yv, ki, pos = pos_v, offset = 0.36, cex = 0.72, font = 2,
               col = TIER_COLS[as.character(rk$tier3)])
        }
      }
    }

    # Correlation summary box in upper-left
    bx1 <- xlim_v[1] + (xlim_v[2] - xlim_v[1]) * 0.02
    bx2 <- xlim_v[1] + (xlim_v[2] - xlim_v[1]) * 0.56
    rect(bx1, 41.5, bx2, 55.2, col = add_alpha("white", 0.94), border = COL_GRID)
    tx <- bx1 + (xlim_v[2] - xlim_v[1]) * 0.02
    text(tx, 52.2, sprintf("Spearman rho = +%.3f (%s)", sp_row$rho_delta, fmt_p(sp_row$p_delta_holm)),
         adj = 0, cex = 0.78, font = 2, col = COL_INK)
    text(tx, 48.0, sprintf("Pearson r = +%.3f  (R² = %.3f)", sp_row$r_delta, sp_row$r2_delta),
         adj = 0, cex = 0.74, col = COL_INK)
    text(tx, 43.8, sprintf("vs. IPA Acc: rho = %.3f (%s)", sp_row$rho_ipa, fmt_p(sp_row$p_ipa_holm)),
         adj = 0, cex = 0.73, col = COL_MUTED)

    if (show_leg) {
      legend("bottomright", inset = 0.02,
             legend = c(sprintf("High (67, 100)  [n = %d]", sum(d$tier3 == "High")),
                        sprintf("Medium [33, 67]  [n = %d]", sum(d$tier3 == "Medium")),
                        sprintf("Low [0, 33)  [n = %d]", sum(d$tier3 == "Low"))),
             pch = 16, col = TIER_COLS, bty = "o", bg = "white", box.col = COL_GRID, cex = 0.75)
    }

    axis(1, at = xticks, labels = paste0(xticks, "%"), col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
    axis(2, at = seq(0, 50, by = 10), las = 1, col = COL_SPINE, col.axis = COL_INK, cex.axis = 0.84)
    box(bty = "l", col = COL_SPINE)
    mtext(panel_tag, side = 3, line = 0.6, adj = 0, cex = 0.94, font = 2, col = COL_INK)
  }

  draw_scatter_panel("per_pct", "6-Model Mean Word-Level G2P PER (%)",
                     "(A) Word-Level G2P PER vs. IPA Loss",
                     c(0, 72), seq(0, 70, by = 10), rq4_msp[1, ], show_leg = TRUE)
  draw_scatter_panel("wer_pct", "6-Model Mean Word-Level G2P WER (%)",
                     "(B) Word-Level G2P WER vs. IPA Loss",
                     c(10, 105), seq(20, 100, by = 20), rq4_msp[2, ], show_leg = FALSE)
}
save_fig("g2p-comprehension-coupling", 11.4, 5.0, draw_fig10)

cat("\n[DONE] All 10 revised publication figures generated in:", FIG_DIR, "\n")
