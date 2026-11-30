#!/usr/bin/env Rscript
# Amundi PEA MSCI Europe (FR0013412038 / PCEU) vs MSCI Europe Net & Gross TR (EUR)
# Run from repo root: Rscript msci_europe_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "msci_europe_analysis/data"
out_dir  <- "msci_europe_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

store_timeseries("pceu", read_timeseries("PCEU_NAV.csv", date_col = "date"),
                 fund_index_map = c(pceu = "MSCIEU"))

store_timeseries(
    "mscieu_eur",
    full_join(read_timeseries("MSCIEU_NET.csv", date_col = "date"),
              read_timeseries("MSCIEU_GR.csv", date_col = "date"), by = "date"),
    fund_index_map = c(`MSCIEU-GR` = "MSCIEU")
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

cat("\n=== 365d ROLLING CAGR DIFF (bps/yr) — FULL HISTORY (since Apr 2020) ===\n")
print_summary(rd_net$cagr,   "pceu", "PCEU vs MSCI Net TR")
print_summary(rd_gross$cagr, "pceu", "PCEU vs MSCI Gross TR")

cat("\n=== 365d ROLLING CAGR DIFF (bps/yr) — SINCE 2023 ===\n")
print_summary(rd_net$cagr   %>% filter(date >= as.Date("2023-01-01")), "pceu", "PCEU vs MSCI Net TR")
print_summary(rd_gross$cagr %>% filter(date >= as.Date("2023-01-01")), "pceu", "PCEU vs MSCI Gross TR")

# Calendar year returns (%)
cat("\n=== CALENDAR YEAR RETURNS (EUR, %) ===\n")
cat(sprintf("%-6s | %9s | %9s | %9s | %10s | %10s\n",
            "Year", "MSCI Net", "MSCI Gr", "PCEU", "vs Net bp", "vs Gr bp"))
for (yr in 2020:2026) {
    d_prev <- max(master$date[year(master$date) == yr - 1 & !is.na(master$pceu) & !is.na(master$MSCIEU)])
    d_end  <- max(master$date[year(master$date) == yr & !is.na(master$pceu) & !is.na(master$MSCIEU)])
    ret <- function(col) (master[[col]][master$date == d_end] / master[[col]][master$date == d_prev] - 1) * 100
    rn <- ret("MSCIEU"); rg <- ret("MSCIEU-GR"); rp <- ret("pceu")
    cat(sprintf("%-6d | %+8.2f%% | %+8.2f%% | %+8.2f%% | %+10.1f | %+10.1f\n",
                yr, rn, rg, rp, (rp - rn) * 100, (rp - rg) * 100))
}

# Full inception-to-date summary
c_all <- master %>% filter(!is.na(pceu), !is.na(MSCIEU), !is.na(`MSCIEU-GR`))
yrs <- as.numeric(max(c_all$date) - min(c_all$date)) / 365.25
cat(sprintf("\n=== FULL PERIOD: %s -> %s (%.2f yrs, n=%d) ===\n", min(c_all$date), max(c_all$date), yrs, nrow(c_all)))
for (col in c("MSCIEU-GR", "MSCIEU", "pceu")) {
    tot <- tail(c_all[[col]], 1) / head(c_all[[col]], 1) - 1
    cagr <- (1 + tot)^(1 / yrs) - 1
    cat(sprintf("%-12s | Cum: %+7.2f%% | CAGR: %+6.2f%%/yr\n", col, tot * 100, cagr * 100))
}

# Combined plot: PCEU vs Net TR and Gross TR
combined <- full_join(
    rd_net$cagr   %>% select(date, pceu_net = pceu),
    rd_gross$cagr %>% select(date, pceu_gross = pceu),
    by = "date"
) %>% filter(date >= as.Date("2020-04-25"))

gg_pceu <- list(
    scale_color_manual(
        breaks = c("pceu_net", "pceu_gross"),
        labels = c(
            pceu_net   = "PCEU vs MSCI Europe Net TR (benchmark officiel)",
            pceu_gross = "PCEU vs MSCI Europe Gross TR (avant retenues)"
        ),
        values = c(
            pceu_net   = "#ea8c1e",
            pceu_gross = "#1d4ed8"
        )
    )
)

p_full <- plot_roll_diffs(
    combined, n_days = 365L, funds = c("pceu_net", "pceu_gross"), use_log = FALSE,
    bmark_type = "net", gg_params = gg_pceu
) + labs(
    title = "365d rolling CAGR difference: Amundi PEA MSCI Europe (PCEU / FR0013412038, TER 0.15%)",
    subtitle = "Full history since Apr 2020 vs MSCI Europe Net TR & Gross TR (EUR)"
)
ggsave(file.path(out_dir, "pceu_365d_vs_msci_full.png"), p_full, width = 10.5, height = 6, dpi = 130)

cat("\nPlot generated in:", out_dir, "\n")
