#!/usr/bin/env python3
"""Download official ECB €STR compounded index and daily NAVs for 11 EUR money market OPCVMs."""

import csv
import datetime
import io
import json
import os
import urllib.request

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

HEADERS = {"User-Agent": "Mozilla/5.0"}

FUNDS = [
    # (short_id, isin, yahoo_symbol, name, pea)
    ("am_liq_sel",   "FR0011630557", "0P00011S3F.F", "Amundi Euro Liquidity Select P C", False),
    ("am_liq_resp",  "FR0011408764", "0P0000YFJY.F", "Amundi Euro Liquidity-Rated Resp P", False),
    ("am_liq_st",    "FR0011176627", "0P0000V8HZ.F", "Amundi Euro Liquid Short Term SRI P C", False),
    ("sg_mon_e",     "FR0011047513", "0P0000TKOH.F", "SG Monetaire Plus E C", False),
    ("sg_mon_p",     "FR0011362094", "0P0000XRQV.F", "SG Monetaire Plus P C", False),
    ("am_cash_a2",   "LU0568620560", "0P0000TJCO.F", "Amundi Fds Cash EUR A2 EUR C", False),
    ("sg_am_isr",    "FR0011360684", "0P0000XUOG.F", "SG Amundi Monetaire ISR P C", False),
    ("am_ser_pea",   "FR0011408350", "0P0000YNF8.F", "Amundi Serenite PEA P C", True),
    ("am_govies_e",  "FR0011399633", "0P0000YA35.F", "Amundi Euro Liquid ST Govies E C", False),
    ("sg_liq_pea",   "FR0007010657", "0P00000PO5.F", "SG Liquidite PEA C", True),
    ("bourso_pea",   "FR001400XM43", "0P0001V4PR.F", "Bourso Liquidite PEA", True),
    ("axa_pea",      "FR0000447039", "0P00000T0T.F", "AXA PEA Regularite C", True),
]


def download_ecb_estr():
    """Download official daily €STR rate from ECB and build the exact ACT/360 compounded €STR index."""
    url = "https://data-api.ecb.europa.eu/service/data/EST/B.EU000A2X2A25.WT?startPeriod=2021-10-01&format=csvdata"
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r:
        text = r.read().decode("utf-8")

    rates = []
    for row in csv.DictReader(io.StringIO(text)):
        dt_str = row.get("TIME_PERIOD")
        val_str = row.get("OBS_VALUE")
        if dt_str and val_str:
            rates.append((datetime.date.fromisoformat(dt_str), float(val_str) / 100.0))
    rates.sort(key=lambda x: x[0])

    # ECB official compounding convention: I(t_i) = I(t_{i-1}) * (1 + r(t_{i-1}) * d_i / 360)
    idx_val = 100.0
    series = [(rates[0][0].isoformat(), idx_val)]
    for i in range(1, len(rates)):
        d_prev, r_prev = rates[i - 1]
        d_curr, _ = rates[i]
        days = (d_curr - d_prev).days
        idx_val *= 1.0 + r_prev * days / 360.0
        series.append((d_curr.isoformat(), idx_val))

    dest = os.path.join(DATA_DIR, "ESTR_CAP.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "ESTR"])
        for dt, val in series:
            w.writerow([dt, f"{val:.8f}"])
    print(f"ECB €STR Compounded: {len(series)} rows ({series[0][0]} -> {series[-1][0]}) -> {dest}")


def download_funds():
    for fid, isin, sym, name, _ in FUNDS:
        url = f"https://query1.finance.yahoo.com/v8/finance/chart/{sym}?range=5y&interval=1d"
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=20) as r:
            res = json.loads(r.read().decode())["chart"]["result"][0]
        ts = res.get("timestamp", [])
        cl = res["indicators"]["quote"][0].get("close", [])
        clean = {}
        for t, c in zip(ts, cl):
            if c is None:
                continue
            dt = datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%d")
            clean[dt] = float(c)
        dest = os.path.join(DATA_DIR, f"{fid}.csv")
        with open(dest, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["date", fid])
            for dt in sorted(clean):
                w.writerow([dt, f"{clean[dt]:.6f}"])
        print(f"{fid:12s} ({isin} / {sym}): {len(clean):4d} rows ({min(clean)} -> {max(clean)})")


if __name__ == "__main__":
    download_ecb_estr()
    download_funds()
    print("All data updated.")
