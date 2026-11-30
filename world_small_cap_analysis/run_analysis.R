#!/usr/bin/env Rscript
# iShares MSCI World Small Cap (IE00BF4RFH31 / WSML) vs MSCI World Small Cap Net & Gross TR
# Run from repo root: Rscript world_small_cap_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "world_small_cap_analysis/data"
out_dir  <- "world_small_cap_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

import_fund("wsml", file = "WSML_NAV.xls", benchmark = "MSCIWSC",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")

store_timeseries(
    "msciwsc_usd",
    full_join(read_timeseries("MSCIWSC_NET.csv", date_col = "date"),
              read_timeseries("MSCIWSC_GR.csv", date_col = "date"), by = "date"),
    fund_index_map = c(`MSCIWSC-GR` = "MSCIWSC")
)

master <- build_all_series()
fmap <- get_fund_index_map()

rd_net   <- roll_diffs(master, 365L, fmap, index_level = "net",   messages = NULL)
rd_gross <- roll_diffs(master, 365L, fmap, index_level = "gross", messages = NULL)

print_summary <- function(df, col, label) {
    ok <- is.finite(df[[col]])
    v <- df[[col]][ok] * 10000
    d <- df$date[ok]
    cat(sprintf("%-22s | n=%4d (%s -> %s) | latest=%+6.1f | mean=%+6.1f | median=%+6.1f | sd=%4.1f\n",
                label, length(v), min(d), max(d), tail(v, 1), mean(v), median(v), sd(v)))
}

cat("\n=== 365d ROLLING CAGR DIFF (bps/yr) — FULL HISTORY (since Mar 2019) ===\n")
print_summary(rd_net$cagr,   "wsml", "WSML vs MSCI Net TR")
print_summary(rd_gross$cagr, "wsml", "WSML vs MSCI Gross TR")

cat("\n=== 365d ROLLING CAGR DIFF (bps/yr) — SINCE 2023 ===\n")
print_summary(rd_net$cagr   %>% filter(date >= as.Date("2023-01-01")), "wsml", "WSML vs MSCI Net TR")
print_summary(rd_gross$cagr %>% filter(date >= as.Date("2023-01-01")), "wsml", "WSML vs MSCI Gross TR")

# Calendar year returns (%)
cat("\n=== CALENDAR YEAR RETURNS (USD, %) ===\n")
cat(sprintf("%-6s | %9s | %9s | %9s | %10s | %10s\n",
            "Year", "MSCI Net", "MSCI Gr", "WSML", "vs Net bp", "vs Gr bp"))
for (yr in 2019:2026) {
    d_prev <- max(master$date[year(master$date) == yr - 1 & !is.na(master$wsml) & !is.na(master$MSCIWSC)])
    d_end  <- max(master$date[year(master$date) == yr & !is.na(master$wsml) & !is.na(master$MSCIWSC)])
    ret <- function(col) (master[[col]][master$date == d_end] / master[[col]][master$date == d_prev] - 1) * 100
    rn <- ret("MSCIWSC"); rg <- ret("MSCIWSC-GR"); rw <- ret("wsml")
    cat(sprintf("%-6d | %+8.2f%% | %+8.2f%% | %+8.2f%% | %+10.1f | %+10.1f\n",
                yr, rn, rg, rw, (rw - rn) * 100, (rw - rg) * 100))
}

# Full inception-to-date summary
c_all <- master %>% filter(!is.na(wsml), !is.na(MSCIWSC), !is.na(`MSCIWSC-GR`))
yrs <- as.numeric(max(c_all$date) - min(c_all$date)) / 365.25
cat(sprintf("\n=== FULL PERIOD: %s -> %s (%.2f yrs, n=%d) ===\n", min(c_all$date), max(c_all$date), yrs, nrow(c_all)))
for (col in c("MSCIWSC-GR", "MSCIWSC", "wsml")) {
    tot <- tail(c_all[[col]], 1) / head(c_all[[col]], 1) - 1
    cagr <- (1 + tot)^(1 / yrs) - 1
    cat(sprintf("%-12s | Cum: %+7.2f%% | CAGR: %+6.2f%%/yr\n", col, tot * 100, cagr * 100))
}

# Plot 1: WSML vs Net TR and Gross TR on the same chart!
combined <- full_join(
    rd_net$cagr   %>% select(date, wsml_net = wsml),
    rd_gross$cagr %>% select(date, wsml_gross = wsml),
    by = "date"
) %>% filter(date >= as.Date("2019-03-27"))

gg_wsml <- list(
    scale_color_manual(
        breaks = c("wsml_net", "wsml_gross"),
        labels = c(
            wsml_net   = "WSML vs MSCI World Small Cap Net TR (benchmark officiel)",
            wsml_gross = "WSML vs MSCI World Small Cap Gross TR (avant retenues)"
        ),
        values = c(
            wsml_net   = "#ea8c1e",
            wsml_gross = "#1d4ed8"
        )
    )
)

p_full <- plot_roll_diffs(
    combined, n_days = 365L, funds = c("wsml_net", "wsml_gross"), use_log = FALSE,
    bmark_type = "net", gg_params = gg_wsml
) + labs(
    title = "365d rolling CAGR difference: iShares WSML (IE00BF4RFH31, TER 0.35%)",
    subtitle = "Full history since Mar 2019 vs MSCI World Small Cap Net TR & Gross TR (USD)"
)
ggsave(file.path(out_dir, "wsml_365d_vs_msci_full.png"), p_full, width = 10.5, height = 6, dpi = 130)

cat("\nPlot generated in:", out_dir, "\n")
