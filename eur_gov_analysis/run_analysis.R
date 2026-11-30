#!/usr/bin/env Rscript
# Eurozone Government Bond ETF comparison with fundsr
# Run from repo root: Rscript eur_gov_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "eur_gov_analysis/data"
out_dir  <- "eur_gov_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

# Load official daily NAVs & official Bloomberg Euro Treasury Bond Index (LEATTREU)
import_fund("iegs", file = "IEGS_NAV.xls", benchmark = "LEATTREU",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")
store_timeseries("vgea", read_timeseries("VGEA_NAV.csv", date_col = "date"),
                 fund_index_map = c(vgea = "LEATTREU"))
store_timeseries("amundi", read_timeseries("AMUNDI_NAV.csv", date_col = "date"),
                 fund_index_map = c(amundi = "LEATTREU"))
store_timeseries("leattreu", read_timeseries("LEATTREU.csv", date_col = "date"))

master <- build_all_series()
fmap <- get_fund_index_map()

# Use 364d (52 exact weeks) so t and t-364 fall on the same weekday,
# eliminating the T+2 weekend accrued-interest offset on iShares IEGS without smoothing.
n_days <- 364L
rd <- roll_diffs(master, n_days, fmap, index_level = "net", messages = NULL)

funds <- c("iegs", "vgea", "amundi")

print_summary <- function(df, cols, title) {
    cat(sprintf("\n=== %s ===\n", title))
    for (col in cols) {
        ok <- is.finite(df[[col]])
        v <- df[[col]][ok] * 10000
        d <- df$date[ok]
        cat(sprintf("%-8s | n=%4d (%s -> %s) | latest=%+6.1f | mean=%+6.1f | median=%+6.1f | sd=%4.1f\n",
                    toupper(col), length(v), min(d), max(d), tail(v, 1), mean(v), median(v), sd(v)))
    }
}

df_common <- rd$cagr %>% filter(date >= as.Date("2025-08-27"))
df_full   <- rd$cagr %>% filter(date >= as.Date("2020-02-18"))

print_summary(df_common, funds, "364d (52w) ROLLING CAGR DIFF vs LEATTREU (common 3-ETF period, bps/yr)")
print_summary(df_full,   funds, "364d (52w) ROLLING CAGR DIFF vs LEATTREU (full history since 2020, bps/yr)")

gg_gov <- list(
    scale_color_manual(
        breaks = funds,
        labels = c(
            iegs   = "iShares IEGS (IE0008U15456, 0.07%)",
            vgea   = "Vanguard VGEA (IE00BH04GL39, 0.07%)",
            amundi = "Amundi Gov Bond (LU1437018598, 0.09%)"
        ),
        values = c(
            iegs   = "#ea8c1e",
            vgea   = "#15803d",
            amundi = "#1d4ed8"
        )
    )
)

# 1. Common 3-ETF period (since IEGS first 52-week window: Aug 2025)
p_common <- plot_roll_diffs(
    df_common, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_gov
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Euro Treasury Bond Index (LEATTREU)",
    subtitle = "Common 3-ETF period (0 bps = LEATTREU index; 52w aligns weekdays for T+2 accrued interest)"
)
ggsave(file.path(out_dir, "eur_gov_365d_vs_index_common.png"), p_common, width = 10.5, height = 6, dpi = 130)

# 2. Full history since 2020
p_full <- plot_roll_diffs(
    df_full, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_gov
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Euro Treasury Bond Index (LEATTREU)",
    subtitle = "Full history since Feb 2020 (0 bps = LEATTREU index; 52w aligns weekdays for T+2 accrued interest)"
)
ggsave(file.path(out_dir, "eur_gov_365d_vs_index_full.png"), p_full, width = 10.5, height = 6, dpi = 130)

cat("\nPlots generated in:", out_dir, "\n")
