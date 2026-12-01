#!/usr/bin/env Rscript
# Comparison of 11 EUR money market OPCVMs vs ECB €STR Compounded Index using fundsr
# Run from repo root: Rscript money_market_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "money_market_analysis/data"
out_dir  <- "money_market_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 0)

pea_funds <- c("axa_pea", "sg_liq_pea", "bourso_pea", "am_ser_pea")
cto_funds <- c(
    "sg_mon_e", "am_liq_sel", "sg_mon_p", "am_liq_resp",
    "am_liq_st", "sg_am_isr", "am_govies_e", "am_cash_a2"
)
all_funds <- c(pea_funds, cto_funds)

for (fid in all_funds) {
    fmap_entry <- setNames("ESTR", fid)
    store_timeseries(fid, read_timeseries(paste0(fid, ".csv"), date_col = "date"),
                     fund_index_map = fmap_entry)
}
store_timeseries("estr", read_timeseries("ESTR_CAP.csv", date_col = "date"))

master <- build_all_series()
fmap <- get_fund_index_map()

# 364d (52 exact weeks) aligns weekday ACT/360 weekend accrual
n_days <- 364L
rd <- roll_diffs(master, n_days, fmap, index_level = "net", messages = NULL)

print_summary <- function(df, cols, title) {
    cat(sprintf("\n=== %s ===\n", title))
    cat(sprintf("%-13s | %4s | %-24s | %7s | %7s | %7s | %5s\n",
                "Fund", "n", "Date range", "latest", "mean", "median", "sd"))
    for (col in cols) {
        ok <- is.finite(df[[col]])
        if (!any(ok)) next
        v <- df[[col]][ok] * 10000
        d <- df$date[ok]
        cat(sprintf("%-13s | %4d | %s -> %s | %+7.1f | %+7.1f | %+7.1f | %5.1f\n",
                    col, length(v), min(d), max(d), tail(v, 1), mean(v), median(v), sd(v)))
    }
}

df_recent <- rd$cagr %>% filter(date >= as.Date("2025-05-01"))
df_2023   <- rd$cagr %>% filter(date >= as.Date("2023-01-01"))

print_summary(df_recent, all_funds, "364d (52w) ROLLING CAGR DIFF vs €STR CAPITALISÉ (since May 2025, bps/yr)")
print_summary(df_2023,   all_funds, "364d (52w) ROLLING CAGR DIFF vs €STR CAPITALISÉ (since Jan 2023, bps/yr)")

# Calendar year returns (%)
cat("\n=== CALENDAR YEAR RETURNS (%) ===\n")
cat(sprintf("%-13s | %8s | %8s | %8s | %8s\n", "Fund", "2023", "2024", "2025", "2026 YTD"))
for (col in c("ESTR", all_funds)) {
    vals <- sapply(2023:2026, function(yr) {
        d_prev <- max(master$date[year(master$date) == yr - 1 & !is.na(master[[col]])])
        d_end  <- max(master$date[year(master$date) == yr & !is.na(master[[col]])])
        if (!is.finite(d_prev) || !is.finite(d_end)) return(NA_real_)
        (master[[col]][master$date == d_end] / master[[col]][master$date == d_prev] - 1) * 100
    })
    fmt <- sapply(vals, function(x) if (is.na(x)) "    N/A " else sprintf("%+7.2f%%", x))
    cat(sprintf("%-13s | %8s | %8s | %8s | %8s\n", col, fmt[1], fmt[2], fmt[3], fmt[4]))
}

# Plot 1: PEA money market funds vs €STR (since Jan 2023)
gg_pea <- list(
    scale_color_manual(
        breaks = pea_funds,
        labels = c(
            axa_pea    = "AXA PEA Regularite C (FR0000447039, 0.23%)",
            sg_liq_pea = "SG Liquidite PEA C (FR0007010657, 0.49%)",
            bourso_pea = "Bourso Liquidite PEA (FR001400XM43, 0.35%)",
            am_ser_pea = "Amundi Serenite PEA P C (FR0011408350, 0.64%)"
        ),
        values = c(
            axa_pea    = "#1d4ed8",
            sg_liq_pea = "#15803d",
            bourso_pea = "#ea8c1e",
            am_ser_pea = "#dc2626"
        )
    )
)

p_pea <- plot_roll_diffs(
    df_2023, n_days = n_days, funds = pea_funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_pea
) + labs(
    title = "364d (52w) rolling CAGR differences vs €STR capitalisé — OPCVM Monétaires PEA",
    subtitle = "Since Jan 2023 (0 bps = ECB €STR compounded ACT/360)"
)
ggsave(file.path(out_dir, "mm_pea_364d_vs_estr.png"), p_pea, width = 10.5, height = 6, dpi = 130)

# Plot 2: All 12 money market funds (CTO + PEA) since Jan 2024
df_2024 <- rd$cagr %>% filter(date >= as.Date("2024-01-01"))
gg_all <- list(
    scale_color_manual(
        breaks = all_funds,
        labels = c(
            axa_pea     = "[PEA] AXA PEA Regularite C (0.23%)",
            sg_liq_pea  = "[PEA] SG Liquidite PEA C (0.49%)",
            bourso_pea  = "[PEA] Bourso Liquidite PEA (0.35%)",
            am_ser_pea  = "[PEA] Amundi Serenite PEA P C (0.64%)",
            sg_mon_e    = "SG Monetaire Plus E C (0.34%)",
            am_liq_sel  = "Amundi Euro Liq Select P C (0.33%)",
            sg_mon_p    = "SG Monetaire Plus P C (0.43%)",
            am_liq_resp = "Amundi Euro Liq-Rated Resp P (0.43%)",
            am_liq_st   = "Amundi Euro Liq ST SRI P C (0.33%)",
            sg_am_isr   = "SG Amundi Monetaire ISR P C (0.43%)",
            am_govies_e = "Amundi Euro Liq ST Govies E C (0.34%)",
            am_cash_a2  = "Amundi Fds Cash EUR A2 C (0.66%)"
        ),
        values = c(
            axa_pea     = "#000000",
            sg_liq_pea  = "#15803d",
            bourso_pea  = "#ea8c1e",
            am_ser_pea  = "#dc2626",
            sg_mon_e    = "#0284c7",
            am_liq_sel  = "#1d4ed8",
            sg_mon_p    = "#7c3aed",
            am_liq_resp = "#a21caf",
            am_liq_st   = "#0d9488",
            sg_am_isr   = "#65a30d",
            am_govies_e = "#78716c",
            am_cash_a2  = "#991b1b"
        )
    )
)

p_all <- plot_roll_diffs(
    df_2024, n_days = n_days, funds = all_funds, use_log = FALSE,
    bmark_type = "net", gg_params = gg_all
) + labs(
    title = "364d (52w) rolling CAGR differences vs €STR capitalisé — 12 OPCVM Monétaires",
    subtitle = "Since Jan 2024 (0 bps = ECB €STR compounded ACT/360)"
)
ggsave(file.path(out_dir, "mm_all_364d_vs_estr.png"), p_all, width = 11.5, height = 6.5, dpi = 130)

cat("\nPlots generated in:", out_dir, "\n")
