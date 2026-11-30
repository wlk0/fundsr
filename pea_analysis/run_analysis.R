#!/usr/bin/env Rscript
# Reproduce MSCI World & S&P 500 PEA tracking-difference charts with fundsr
# Run from repo root: Rscript pea_analysis/run_analysis.R

pkgload::load_all(".", quiet = TRUE)
library(dplyr)
library(ggplot2)
library(lubridate)

data_dir <- "pea_analysis/data"
out_dir  <- "pea_analysis/output"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

reset_state()
fundsr_options(data_dir = data_dir, out_dir = out_dir, verbosity = 1)

# --- 1. Load MSCI World ETFs & Benchmarks ---
import_fund("iwda", file = "IWDA_NAV.xls", benchmark = "MSCIW",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")
import_fund("iwds", file = "IWDS_NAV.xls", benchmark = "MSCIW",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")
import_fund("wpea", file = "WPEA_NAV.xls", benchmark = "MSCIW-EUR",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")

store_timeseries("dcam", read_timeseries("DCAM_NAV.csv", date_col = "date"),
                 fund_index_map = c(dcam = "MSCIW-EUR"))
store_timeseries("cw8", read_timeseries("CW8_NAV.csv", date_col = "date"),
                 fund_index_map = c(cw8 = "MSCIW-EUR"))
store_timeseries("mwrd", read_timeseries("MWRD_NAV.csv", date_col = "date"),
                 fund_index_map = c(mwrd = "MSCIW"))

store_timeseries(
    "msciw_usd",
    full_join(read_timeseries("MSCIW_NET.csv", date_col = "date"),
              read_timeseries("MSCIW_GR.csv", date_col = "date"), by = "date"),
    fund_index_map = c(`MSCIW-GR` = "MSCIW")
)
store_timeseries(
    "msciw_eur",
    full_join(read_timeseries("MSCIW_EUR_NET.csv", date_col = "date"),
              read_timeseries("MSCIW_EUR_GR.csv", date_col = "date"), by = "date"),
    fund_index_map = c(`MSCIW-EUR-GR` = "MSCIW-EUR")
)

# --- 2. Load S&P 500 PEA ETFs & Benchmark ---
import_fund("spea", file = "SPEA_NAV.xls", benchmark = "SP500-EUR",
            sheet = "Historical", date_col = "^As Of", nav_col = "^NAV per Share", date_order = "dmy")
store_timeseries("psp5", read_timeseries("PSP5_NAV.csv", date_col = "date"),
                 fund_index_map = c(psp5 = "SP500-EUR"))
store_timeseries("ese", read_timeseries("ESE_NAV.csv", date_col = "date"),
                 fund_index_map = c(ese = "SP500-EUR"))
store_timeseries("sp500", read_timeseries("SP500_GR.csv", date_col = "date"))

master <- build_all_series()
fmap <- get_fund_index_map()

rd_gross <- roll_diffs(master, 365L, fmap, index_level = "gross", messages = NULL)
rd_net   <- roll_diffs(master, 365L, fmap, index_level = "net", messages = NULL)

df_gr_2024  <- rd_gross$cagr %>% filter(date >= as.Date("2024-01-01"))
df_net_2024 <- rd_net$cagr   %>% filter(date >= as.Date("2024-01-01"))

print_summary <- function(df, cols, title) {
    cat(sprintf("\n=== %s ===\n", title))
    for (col in cols) {
        ok <- is.finite(df[[col]])
        v <- df[[col]][ok] * 10000
        d <- df$date[ok]
        cat(sprintf("%-6s | n=%3d (%s -> %s) | latest=%+6.1f | mean=%+6.1f | median=%+6.1f | sd=%4.1f\n",
                    toupper(col), length(v), min(d), max(d), tail(v, 1), mean(v), median(v), sd(v)))
    }
}

world_funds <- c("iwds", "iwda", "mwrd", "dcam", "wpea", "cw8")
sp500_funds <- c("spea", "psp5", "ese")

print_summary(df_gr_2024,  world_funds, "MSCI WORLD — 365d ROLLING CAGR DIFF vs GROSS (since 2024, bps/yr)")
print_summary(df_net_2024, world_funds, "MSCI WORLD — 365d ROLLING CAGR DIFF vs NET (since 2024, bps/yr)")
print_summary(df_gr_2024,  sp500_funds, "S&P 500 PEA — 365d ROLLING CAGR DIFF vs GROSS (since 2024, bps/yr)")

# --- 3. Plots ---
gg_world <- scale_color_manual(
    breaks = world_funds,
    labels = c(
        iwds = "IWDS (iShares, swap, USD)",
        iwda = "IWDA (iShares, physical, USD)",
        mwrd = "MWRD (Amundi Core, physical, USD, 0.12%)",
        dcam = "DCAM (Amundi PEA, EUR)",
        wpea = "WPEA (iShares PEA, EUR)",
        cw8  = "CW8 (Amundi, swap, EUR)"
    ),
    values = c(
        iwds = "#1d4ed8",
        iwda = "#56b4e9",
        mwrd = "#dc2626",
        dcam = "#a21caf",
        wpea = "#ea8c1e",
        cw8  = "#15803d"
    )
)

p_world_gr <- plot_roll_diffs(
    df_gr_2024, n_days = 365L, funds = world_funds, use_log = FALSE,
    bmark_type = "gross", title_add = "MSCI World ETFs since 2024", gg_params = gg_world
)
ggsave(file.path(out_dir, "msci_world_365d_vs_gross_since2024.png"), p_world_gr, width = 10.5, height = 6, dpi = 130)

p_world_net <- plot_roll_diffs(
    df_net_2024, n_days = 365L, funds = world_funds, use_log = FALSE,
    bmark_type = "net", title_add = "MSCI World ETFs since 2024", gg_params = gg_world
)
ggsave(file.path(out_dir, "msci_world_365d_vs_net_since2024.png"), p_world_net, width = 10.5, height = 6, dpi = 130)

gg_sp500 <- scale_color_manual(
    breaks = sp500_funds,
    labels = c(
        spea = "SPEA (iShares PEA, EUR, 0.12%)",
        psp5 = "PSP5 (Amundi PEA, EUR, 0.12%)",
        ese  = "ESE (BNP Paribas PEA, EUR, 0.15%)"
    ),
    values = c(
        spea = "#ea8c1e",
        psp5 = "#66bb6a",
        ese  = "#e6c229"
    )
)

p_sp500_gr <- plot_roll_diffs(
    df_gr_2024, n_days = 365L, funds = sp500_funds, use_log = FALSE,
    bmark_type = "gross", title_add = "S&P 500 PEA ETFs since 2024", gg_params = gg_sp500
)
ggsave(file.path(out_dir, "sp500_pea_365d_vs_gross_since2024.png"), p_sp500_gr, width = 10.5, height = 6, dpi = 130)

cat("\nPlots generated in:", out_dir, "\n")
