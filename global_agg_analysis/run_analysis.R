#!/usr/bin/env Rscript
# Global Aggregate Bond EUR-Hedged ETF comparison with fundsr
# Run from repo root: Rscript global_agg_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "global_agg_analysis/data"
out_dir  <- "global_agg_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

# Load official daily NAVs & official Bloomberg Global Aggregate EUR-Hedged Index (LEGATREH)
import_fund("aggh", file = "AGGH_NAV.xls", benchmark = "LEGATREH",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")
store_timeseries("vagf", read_timeseries("VAGF_NAV.csv", date_col = "date"),
                 fund_index_map = c(vagf = "LEGATREH"))
store_timeseries("amundi", read_timeseries("AMUNDI_AGG_NAV.csv", date_col = "date"),
                 fund_index_map = c(amundi = "LEGATREH"))
store_timeseries("legatreh", read_timeseries("LEGATREH.csv", date_col = "date"))

master <- build_all_series()
fmap <- get_fund_index_map()

# Use 364d (52 exact weeks) so t and t-364 fall on the same weekday
n_days <- 364L
rd <- roll_diffs(master, n_days, fmap, index_level = "net", messages = NULL)

funds <- c("aggh", "amundi", "vagf")

print_summary <- function(df, cols, title) {
    cat(sprintf("\n=== %s ===\n", title))
    for (col in cols) {
        ok <- is.finite(df[[col]])
        v <- df[[col]][ok] * 10000
        d <- df$date[ok]
        cat(sprintf("%-8s - LEGATREH | n=%4d (%s -> %s) | latest=%+6.1f | mean=%+6.1f | median=%+6.1f | sd=%5.1f\n",
                    toupper(col), length(v), min(d), max(d), tail(v, 1), mean(v), median(v), sd(v)))
    }
}

df_full   <- rd$cagr %>% filter(date >= as.Date("2020-06-18"))
df_recent <- rd$cagr %>% filter(date >= as.Date("2024-01-01"))

print_summary(df_recent, funds, "364d (52w) ROLLING CAGR DIFF vs LEGATREH (since 2024, bps/yr)")
print_summary(df_full,   funds, "364d (52w) ROLLING CAGR DIFF vs LEGATREH (common 3-ETF period since 2020, bps/yr)")

# Calendar year returns (%)
cat("\n=== CALENDAR YEAR RETURNS (%) ===\n")
cat(sprintf("%-6s | %8s | %8s | %8s | %8s\n", "Year", "LEGATREH", "AGGH", "Amundi", "VAGF"))
for (yr in 2020:2026) {
    d_prev <- max(master$date[year(master$date) == yr - 1 & !is.na(master$LEGATREH)])
    d_end  <- max(master$date[year(master$date) == yr & !is.na(master$LEGATREH)])
    ret <- function(col) {
        v0 <- master[[col]][master$date == d_prev]
        v1 <- master[[col]][master$date == d_end]
        if (length(v0) == 1 && length(v1) == 1 && is.finite(v0) && is.finite(v1)) (v1 / v0 - 1) * 100 else NA_real_
    }
    cat(sprintf("%-6d | %+7.2f%% | %+7.2f%% | %+7.2f%% | %+7.2f%%\n",
                yr, ret("LEGATREH"), ret("aggh"), ret("amundi"), ret("vagf")))
}

gg_agg <- list(
    scale_color_manual(
        breaks = funds,
        labels = c(
            aggh   = "iShares AGGH/EUNA (IE00BDBRDM35, 0.10%)",
            amundi = "Amundi Global Agg (LU1708330318, 0.10%)",
            vagf   = "Vanguard VAGF (IE00BG47KH54, 0.08%, Float-Adj)"
        ),
        values = c(
            aggh   = "#ea8c1e",
            amundi = "#1d4ed8",
            vagf   = "#15803d"
        )
    )
)

# 1. Recent period since Jan 2024
p_recent <- plot_roll_diffs(
    df_recent, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_agg
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Global Aggregate EUR-Hedged (LEGATREH)",
    subtitle = "Since Jan 2024 (0 bps = LEGATREH index; VAGF tracks Float-Adjusted & Scaled variant)"
)
ggsave(file.path(out_dir, "global_agg_364d_vs_index_recent.png"), p_recent, width = 10.5, height = 6, dpi = 130)

# 2. Full common 3-ETF period since Jun 2020
p_full <- plot_roll_diffs(
    df_full, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_agg
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Global Aggregate EUR-Hedged (LEGATREH)",
    subtitle = "Full common period since Jun 2020 (0 bps = LEGATREH index; VAGF tracks Float-Adjusted & Scaled variant)"
)
ggsave(file.path(out_dir, "global_agg_364d_vs_index_full.png"), p_full, width = 10.5, height = 6, dpi = 130)

cat("\nPlots generated in:", out_dir, "\n")
