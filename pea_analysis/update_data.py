#!/usr/bin/env python3
"""Download latest official daily NAVs and benchmark indices into pea_analysis/data/."""

import csv
import datetime
import json
import os
import urllib.request

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

TODAY = datetime.date.today()
END_YYYYMMDD = TODAY.strftime("%Y%m%d")
END_ISO = TODAY.strftime("%Y-%m-%d")
END_EPOCH = int(datetime.datetime(TODAY.year, TODAY.month, TODAY.day, 23, 59, tzinfo=datetime.timezone.utc).timestamp())
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_ishares():
    funds = {
        "IWDA": "251882",  # IE00B4L5Y983 - iShares Core MSCI World (USD, physical)
        "IWDS": "335184",  # IE000F9IDGB5 - iShares MSCI World Swap (USD)
        "WPEA": "335178",  # IE0002XZSHO1 - iShares MSCI World Swap PEA (EUR)
        "SPEA": "342916",  # IE000DQLYVB9 - iShares S&P 500 Swap PEA (EUR)
    }
    for name, pid in funds.items():
        url = (
            f"https://www.ishares.com/ch/professionals/en/products/{pid}/fund/"
            f"1535604580403.ajax?fileType=xls&fileName={name}&dataType=fund"
        )
        dest = os.path.join(DATA_DIR, f"{name}_NAV.xls")
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=30) as r, open(dest, "wb") as f:
            f.write(r.read())
        print(f"iShares {name}: {os.path.getsize(dest):,} bytes -> {dest}")


def download_amundi():
    mapping = {
        "LU1681043599": ("cw8", "CW8_NAV.csv"),
        "FR001400U5Q4": ("dcam", "DCAM_NAV.csv"),
        "FR0011871128": ("psp5", "PSP5_NAV.csv"),
        "IE000BI8OT95": ("mwrd", "MWRD_NAV.csv"),
    }
    url = "https://www.amundietf.fr/mapi/ProductAPI/getProductsData"
    payload = json.dumps({
        "productIds": list(mapping.keys()),
        "context": {"countryName": "France", "languageName": "French", "userProfileName": "RETAIL"},
        "historics": [{"indicator": "officialNav", "startDate": "2022-01-01", "endDate": END_ISO}],
    }).encode()
    req = urllib.request.Request(url, data=payload, headers={**HEADERS, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        res = json.loads(r.read().decode())

    for prod in res.get("products", []):
        pid = prod["productId"]
        col, fname = mapping[pid]
        rows = prod.get("historics", [{}])[0].get("historicalData", [])
        clean = {}
        for pt in rows:
            raw_d = pt.get("date")
            val = pt.get("data")
            if raw_d is None or val is None:
                continue
            dt = (
                datetime.datetime.fromtimestamp(raw_d / 1000.0, datetime.timezone.utc).strftime("%Y-%m-%d")
                if isinstance(raw_d, (int, float))
                else str(raw_d)[:10]
            )
            clean[dt] = float(val)
        dest = os.path.join(DATA_DIR, fname)
        with open(dest, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["date", col])
            for dt in sorted(clean):
                w.writerow([dt, f"{clean[dt]:.6f}"])
        print(f"Amundi {col.upper()} ({pid}): {len(clean)} rows -> {dest}")


def download_bnp_ese():
    url = "https://api.bnpparibas-am.com/push-raw/navs/fast?currency=EUR&product_gids=FR0011550185"
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r:
        d = json.loads(r.read().decode())
    clean = {
        pt["date"][:10]: float(pt["value"])
        for pt in d.get("FR0011550185", [])
        if pt.get("date") and pt.get("value") is not None
    }
    dest = os.path.join(DATA_DIR, "ESE_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "ese"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"BNP ESE (FR0011550185): {len(clean)} rows -> {dest}")


def download_benchmarks():
    msci_specs = [
        ("USD", "NETR", "MSCIW", "MSCIW_NET.csv"),
        ("USD", "GRTR", "MSCIW-GR", "MSCIW_GR.csv"),
        ("EUR", "NETR", "MSCIW-EUR", "MSCIW_EUR_NET.csv"),
        ("EUR", "GRTR", "MSCIW-EUR-GR", "MSCIW_EUR_GR.csv"),
    ]
    msci_series = {}
    for cur, var, col, fname in msci_specs:
        url = (
            "https://app2.msci.com/products/service/index/indexmaster/getLevelDataForGraph"
            f"?index_codes=990100&currency_symbol={cur}&index_variant={var}"
            f"&data_frequency=DAILY&start_date=20220101&end_date={END_YYYYMMDD}"
        )
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=30) as r:
            d = json.loads(r.read().decode())
        pts = {}
        for pt in d["indexes"]["INDEX_LEVELS"]:
            s = str(pt["calc_date"])
            pts[f"{s[:4]}-{s[4:6]}-{s[6:8]}"] = float(pt["level_eod"])
        msci_series[col] = pts
        dest = os.path.join(DATA_DIR, fname)
        with open(dest, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["date", col])
            for dt in sorted(pts):
                w.writerow([dt, f"{pts[dt]:.6f}"])
        print(f"MSCI {col}: {len(pts)} rows -> {dest}")

    # S&P 500 Gross TR (USD from Yahoo ^SP500TR, EUR via exact MSCI WM/Refinitiv EUR/USD rate)
    url_sp = (
        f"https://query1.finance.yahoo.com/v8/finance/chart/%5ESP500TR"
        f"?period1=1640995200&period2={END_EPOCH}&interval=1d"
    )
    req_sp = urllib.request.Request(url_sp, headers=HEADERS)
    with urllib.request.urlopen(req_sp, timeout=30) as r:
        d_sp = json.loads(r.read().decode())
    ts = d_sp["chart"]["result"][0]["timestamp"]
    cl = d_sp["chart"]["result"][0]["indicators"]["quote"][0]["close"]
    sp_usd = {
        datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%Y-%m-%d"): float(c)
        for t, c in zip(ts, cl)
        if c is not None
    }
    m_u = msci_series["MSCIW"]
    m_e = msci_series["MSCIW-EUR"]
    dest_sp = os.path.join(DATA_DIR, "SP500_GR.csv")
    with open(dest_sp, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "SP500-GR", "SP500-EUR-GR"])
        for dt in sorted(sp_usd):
            u = sp_usd[dt]
            e = u * (m_e[dt] / m_u[dt]) if (dt in m_u and dt in m_e) else None
            w.writerow([dt, f"{u:.6f}", f"{e:.6f}" if e is not None else ""])
    print(f"S&P 500 Gross TR: {len(sp_usd)} rows -> {dest_sp}")


if __name__ == "__main__":
    download_ishares()
    download_amundi()
    download_bnp_ese()
    download_benchmarks()
    print("All data updated.")
