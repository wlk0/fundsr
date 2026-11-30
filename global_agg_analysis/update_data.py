#!/usr/bin/env python3
"""Download latest official daily NAVs & benchmark for Global Aggregate Bond EUR-Hedged ETFs."""

import csv
import datetime
import json
import os
import re
import urllib.request

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

TODAY = datetime.date.today()
END_ISO = TODAY.strftime("%Y-%m-%d")
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_ishares():
    # IE00BDBRDM35 - iShares Core Global Aggregate Bond UCITS ETF EUR Hedged (Acc) [AGGH/EUNA, pid=291770]
    pid = "291770"
    url = (
        f"https://www.ishares.com/ch/professionals/en/products/{pid}/fund/"
        f"1535604580403.ajax?fileType=xls&fileName=AGGH&dataType=fund"
    )
    dest = os.path.join(DATA_DIR, "AGGH_NAV.xls")
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r, open(dest, "wb") as f:
        f.write(r.read())
    print(f"iShares AGGH (IE00BDBRDM35): {os.path.getsize(dest):,} bytes -> {dest}")


def download_vanguard():
    # IE00BG47KH54 - Vanguard Global Aggregate Bond UCITS ETF EUR Hedged Acc [VAGF, portId=9443]
    url = "https://www.fr.vanguard/gpx/graphql"
    query = {
        "query": f"""query {{
          funds(portIds: ["9443"]) {{
            pricingDetails {{
              navPrices(startDate: "2019-06-18", endDate: "{END_ISO}", limit: -1) {{
                items {{ asOfDate price currencyCode }}
              }}
            }}
          }}
        }}"""
    }
    headers = {
        **HEADERS,
        "Accept": "application/json",
        "Content-Type": "application/json",
        "x-consumer-id": "fr-vanguard",
    }
    req = urllib.request.Request(url, data=json.dumps(query).encode(), headers=headers)
    with urllib.request.urlopen(req, timeout=30) as r:
        data = json.loads(r.read().decode())

    items = data["data"]["funds"][0]["pricingDetails"]["navPrices"]["items"]
    clean = {
        it["asOfDate"][:10]: float(it["price"])
        for it in items
        if it.get("asOfDate") and it.get("price") is not None
    }
    dest = os.path.join(DATA_DIR, "VAGF_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "vagf"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Vanguard VAGF (IE00BG47KH54): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


def download_amundi_and_benchmark():
    # LU1708330318 - Amundi Core Global Aggregate Bond UCITS ETF EUR Hedged Acc
    # Also downloads official daily LEGATREH (Bloomberg Global Aggregate EUR Hedged) via adjustedBenchPrice
    isin = "LU1708330318"
    url = "https://www.amundietf.fr/mapi/ProductAPI/getProductsData"
    payload = json.dumps({
        "productIds": [isin],
        "context": {"countryName": "France", "languageName": "French", "userProfileName": "RETAIL"},
        "historics": [
            {"indicator": "officialNav", "startDate": "2019-01-01", "endDate": END_ISO},
            {"indicator": "adjustedBenchPrice", "startDate": "2019-01-01", "endDate": END_ISO},
        ],
    }).encode()
    req = urllib.request.Request(url, data=payload, headers={**HEADERS, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        res = json.loads(r.read().decode())

    for h in res["products"][0].get("historics", []):
        ind = h.get("indicator")
        rows = h.get("historicalData") or []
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
        if ind == "officialNav":
            dest = os.path.join(DATA_DIR, "AMUNDI_AGG_NAV.csv")
            col = "amundi"
        else:
            dest = os.path.join(DATA_DIR, "LEGATREH.csv")
            col = "LEGATREH"
        with open(dest, "w", newline="") as f:
            w = csv.writer(f)
            w.writerow(["date", col])
            for dt in sorted(clean):
                w.writerow([dt, f"{clean[dt]:.6f}"])
        print(f"Amundi {ind} ({col}): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


if __name__ == "__main__":
    download_ishares()
    download_vanguard()
    download_amundi_and_benchmark()
    print("All data updated.")
