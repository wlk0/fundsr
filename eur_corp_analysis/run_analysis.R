#!/usr/bin/env Rscript
# Euro Investment-Grade Corporate Bond ETF comparison with fundsr
# Run from repo root: Rscript eur_corp_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "eur_corp_analysis/data"
out_dir  <- "eur_corp_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

# Load official daily NAV / Total Return series & Bloomberg Euro Corporate Bond Index (LECPTREU)
store_timeseries("ieac", read_timeseries("IEAC_TR.csv", date_col = "date"),
                 fund_index_map = c(ieac = "LECPTREU"))
store_timeseries("veca", read_timeseries("VECA_NAV.csv", date_col = "date"),
                 fund_index_map = c(veca = "LECPTREU"))
store_timeseries("xblc", read_timeseries("XBLC_NAV.csv", date_col = "date"),
                 fund_index_map = c(xblc = "LECPTREU"))
store_timeseries("amundi", read_timeseries("AMUNDI_CORP_NAV.csv", date_col = "date"),
                 fund_index_map = c(amundi = "LECPTREU"))
store_timeseries("lecptreu", read_timeseries("LECPTREU.csv", date_col = "date"))

master <- build_all_series()
fmap <- get_fund_index_map()

# Use 364d (52 exact weeks) so t and t-364 fall on the same weekday (T+2 accrued interest alignment)
n_days <- 364L
rd <- roll_diffs(master, n_days, fmap, index_level = "net", messages = NULL)

funds <- c("veca", "ieac", "xblc", "amundi")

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

df_full   <- rd$cagr %>% filter(date >= as.Date("2021-01-15"))
df_recent <- rd$cagr %>% filter(date >= as.Date("2024-01-01"))

print_summary(df_recent, funds, "364d (52w) ROLLING CAGR DIFF vs LECPTREU (since 2024, bps/yr)")
print_summary(df_full,   funds, "364d (52w) ROLLING CAGR DIFF vs LECPTREU (common 4-ETF period since 2021, bps/yr)")

# Calendar year returns (%)
cat("\n=== CALENDAR YEAR RETURNS (%) ===\n")
cat(sprintf("%-6s | %8s | %8s | %8s | %8s | %8s\n", "Year", "LECPTREU", "VECA", "IEAC(TR)", "XBLC", "Amundi"))
for (yr in 2021:2026) {
    d_prev <- max(master$date[year(master$date) == yr - 1 & !is.na(master$LECPTREU)])
    d_end  <- max(master$date[year(master$date) == yr & !is.na(master$LECPTREU)])
    ret <- function(col) {
        v0 <- master[[col]][master$date == d_prev]
        v1 <- master[[col]][master$date == d_end]
        if (length(v0) == 1 && length(v1) == 1 && is.finite(v0) && is.finite(v1)) (v1 / v0 - 1) * 100 else NA_real_
    }
    cat(sprintf("%-6d | %+7.2f%% | %+7.2f%% | %+7.2f%% | %+7.2f%% | %+7.2f%%\n",
                yr, ret("LECPTREU"), ret("veca"), ret("ieac"), ret("xblc"), ret("amundi")))
}

gg_corp <- list(
    scale_color_manual(
        breaks = funds,
        labels = c(
            veca   = "Vanguard VECA (IE00BGYWT403, Acc, 0.07%)",
            ieac   = "iShares IEAC (IE00B3F81R35, Dist TR, 0.09%)",
            xblc   = "Xtrackers XBLC (LU0478205379, Acc, 0.09%)",
            amundi = "Amundi Core Corp (LU2089238625, Acc, 0.07%)"
        ),
        values = c(
            veca   = "#15803d",
            ieac   = "#ea8c1e",
            xblc   = "#a21caf",
            amundi = "#1d4ed8"
        )
    )
)

# 1. Recent period since Jan 2024
p_recent <- plot_roll_diffs(
    df_recent, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_corp
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Euro Corporate Bond Index (LECPTREU)",
    subtitle = "Since Jan 2024 (0 bps = LECPTREU index; IEAC in Total Return)"
)
ggsave(file.path(out_dir, "eur_corp_364d_vs_index_recent.png"), p_recent, width = 10.5, height = 6, dpi = 130)

# 2. Full common 4-ETF period since Jan 2021
p_full <- plot_roll_diffs(
    df_full, n_days = n_days, funds = funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_corp
) + labs(
    title = "364d (52w) rolling CAGR differences vs Bloomberg Euro Corporate Bond Index (LECPTREU)",
    subtitle = "Common 4-ETF period since Jan 2021 (0 bps = LECPTREU index; IEAC in Total Return)"
)
ggsave(file.path(out_dir, "eur_corp_364d_vs_index_full.png"), p_full, width = 10.5, height = 6, dpi = 130)

cat("\nPlots generated in:", out_dir, "\n")
