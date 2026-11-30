#!/usr/bin/env python3
"""Download official daily NAV for Amundi PCEU (FR0013412038) and MSCI Europe (Net & Gross TR, EUR)."""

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
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_amundi_pceu():
    # FR0013412038 - Amundi PEA MSCI Europe UCITS ETF Acc [PCEU]
    isin = "FR0013412038"
    url = "https://www.amundietf.fr/mapi/ProductAPI/getProductsData"
    payload = json.dumps({
        "productIds": [isin],
        "context": {"countryName": "France", "languageName": "French", "userProfileName": "RETAIL"},
        "historics": [{"indicator": "officialNav", "startDate": "2019-04-01", "endDate": END_ISO}],
    }).encode()
    req = urllib.request.Request(url, data=payload, headers={**HEADERS, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        res = json.loads(r.read().decode())

    rows = res["products"][0]["historics"][0]["historicalData"]
    clean = {}
    for pt in rows:
        raw_d, val = pt.get("date"), pt.get("data")
        if raw_d is None or val is None:
            continue
        dt = (
            datetime.datetime.fromtimestamp(raw_d / 1000.0, datetime.timezone.utc).strftime("%Y-%m-%d")
            if isinstance(raw_d, (int, float))
            else str(raw_d)[:10]
        )
        clean[dt] = float(val)

    dest = os.path.join(DATA_DIR, "PCEU_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "pceu"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Amundi PCEU ({isin}): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


def download_msci_europe():
    # MSCI Europe Index (code 990500) in EUR: NETR and GRTR
    specs = [
        ("NETR", "MSCIEU", "MSCIEU_NET.csv"),
        ("GRTR", "MSCIEU-GR", "MSCIEU_GR.csv"),
    ]
    for var, col, fname in specs:
        url = (
            "https://app2.msci.com/products/service/index/indexmaster/getLevelDataForGraph"
            f"?index_codes=990500&currency_symbol=EUR&index_variant={var}"
            f"&data_frequency=DAILY&start_date=20190401&end_date={END_YYYYMMDD}"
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
    download_amundi_pceu()
    download_msci_europe()
    print("All data updated.")
