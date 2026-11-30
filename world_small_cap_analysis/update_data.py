#!/usr/bin/env python3
"""Download official daily NAV for iShares WSML (IE00BF4RFH31) and MSCI World Small Cap (Net & Gross TR)."""

import csv
import datetime
import json
import os
import urllib.request

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

TODAY = datetime.date.today()
END_YYYYMMDD = TODAY.strftime("%Y%m%d")
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_ishares_wsml():
    # IE00BF4RFH31 - iShares MSCI World Small Cap UCITS ETF USD (Acc) [WSML/IUSN, pid=296576]
    pid = "296576"
    url = (
        f"https://www.ishares.com/ch/professionals/en/products/{pid}/fund/"
        f"1535604580403.ajax?fileType=xls&fileName=WSML&dataType=fund"
    )
    dest = os.path.join(DATA_DIR, "WSML_NAV.xls")
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r, open(dest, "wb") as f:
        f.write(r.read())
    print(f"iShares WSML (IE00BF4RFH31): {os.path.getsize(dest):,} bytes -> {dest}")


def download_msci_world_small_cap():
    # MSCI World Small Cap Index (code 106230) in USD: NETR and GRTR
    specs = [
        ("NETR", "MSCIWSC", "MSCIWSC_NET.csv"),
        ("GRTR", "MSCIWSC-GR", "MSCIWSC_GR.csv"),
    ]
    for var, col, fname in specs:
        url = (
            "https://app2.msci.com/products/service/index/indexmaster/getLevelDataForGraph"
            f"?index_codes=106230&currency_symbol=USD&index_variant={var}"
            f"&data_frequency=DAILY&start_date=20180301&end_date={END_YYYYMMDD}"
        )
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=30) as r:
            d = json.loads(r.read().decode())
        pts = {}
        for pt in d["indexes"]["INDEX_LEVELS"]:
            s = str(pt["calc_date"])
            pts[f"{s[:4]}-{s[4:6]}-{s[6:8]}"] = float(pt["level_eod"])
        dest = os.path.join(DATA_DIR, fname)
        with open(dest, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["date", col])
            for dt in sorted(pts):
                w.writerow([dt, f"{pts[dt]:.6f}"])
        print(f"MSCI {col} ({var}): {len(pts)} rows ({min(pts)} -> {max(pts)}) -> {dest}")


if __name__ == "__main__":
    download_ishares_wsml()
    download_msci_world_small_cap()
    print("All data updated.")
