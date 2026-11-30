#!/usr/bin/env python3
"""Download latest official daily NAVs & benchmark for EUR Corporate Bond ETFs into eur_corp_analysis/data/."""

import csv
import datetime
import json
import os
import urllib.request
import xml.etree.ElementTree as ET

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

TODAY = datetime.date.today()
END_ISO = TODAY.strftime("%Y-%m-%d")
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_ishares_and_benchmark():
    # IE00B3F81R35 - iShares Core EUR Corp Bond UCITS ETF (Dist) [IEAC, pid=251726]
    # Contains both Fund Return Series (Total Return, dividends reinvested) and
    # Benchmark Return Series (Bloomberg Euro Corporate Bond Index, LECPTREU).
    pid = "251726"
    url = (
        f"https://www.ishares.com/ch/professionals/en/products/{pid}/fund/"
        f"1535604580403.ajax?fileType=xls&fileName=IEAC&dataType=fund"
    )
    dest = os.path.join(DATA_DIR, "IEAC_NAV.xls")
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=30) as r, open(dest, "wb") as f:
        f.write(r.read())
    print(f"iShares IEAC (IE00B3F81R35): {os.path.getsize(dest):,} bytes -> {dest}")

    raw = open(dest, "rb").read().decode("utf-8-sig")
    root = ET.fromstring(raw)
    ns = {"ss": "urn:schemas-microsoft-com:office:spreadsheet"}
    fund_tr = {}
    bmark = {}
    for ws in root.findall(".//ss:Worksheet", ns):
        if ws.attrib.get("{urn:schemas-microsoft-com:office:spreadsheet}Name") != "Historical":
            continue
        rows = ws.findall(".//ss:Row", ns)
        headers = [c.text for c in rows[0].findall(".//ss:Data", ns)]
        idx_date = headers.index("As Of")
        idx_fr = headers.index("Fund Return Series")
        idx_bm = headers.index("Benchmark Return Series")
        for r in rows[1:]:
            vals = [c.text for c in r.findall(".//ss:Data", ns)]
            if len(vals) <= max(idx_date, idx_fr, idx_bm):
                continue
            d_str = vals[idx_date]
            if not d_str:
                continue
            d_clean = d_str.strip().replace("/Sept/", "/Sep/")
            dt = datetime.datetime.strptime(d_clean, "%d/%b/%Y").strftime("%Y-%m-%d")
            if vals[idx_fr] and vals[idx_fr] != "--":
                fund_tr[dt] = float(vals[idx_fr])
            if vals[idx_bm] and vals[idx_bm] != "--":
                bmark[dt] = float(vals[idx_bm])

    dest_fr = os.path.join(DATA_DIR, "IEAC_TR.csv")
    with open(dest_fr, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "ieac"])
        for dt in sorted(fund_tr):
            w.writerow([dt, f"{fund_tr[dt]:.6f}"])
    print(f"iShares IEAC Total Return: {len(fund_tr)} rows ({min(fund_tr)} -> {max(fund_tr)}) -> {dest_fr}")

    dest_bm = os.path.join(DATA_DIR, "LECPTREU.csv")
    with open(dest_bm, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "LECPTREU"])
        for dt in sorted(bmark):
            w.writerow([dt, f"{bmark[dt]:.6f}"])
    print(f"Benchmark LECPTREU: {len(bmark)} rows ({min(bmark)} -> {max(bmark)}) -> {dest_bm}")


def download_vanguard():
    # IE00BGYWT403 - Vanguard EUR Corporate Bond UCITS ETF Acc [VECA, portId=9695]
    url = "https://www.fr.vanguard/gpx/graphql"
    query = {
        "query": f"""query {{
          funds(portIds: ["9695"]) {{
            pricingDetails {{
              navPrices(startDate: "2019-02-19", endDate: "{END_ISO}", limit: -1) {{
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
    dest = os.path.join(DATA_DIR, "VECA_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "veca"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Vanguard VECA (IE00BGYWT403): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


def download_amundi():
    # LU2089238625 - Amundi Core EUR Corporate Bond UCITS ETF Acc [PRAC]
    isin = "LU2089238625"
    url = "https://www.amundietf.fr/mapi/ProductAPI/getProductsData"
    payload = json.dumps({
        "productIds": [isin],
        "context": {"countryName": "France", "languageName": "French", "userProfileName": "RETAIL"},
        "historics": [{"indicator": "officialNav", "startDate": "2020-01-01", "endDate": END_ISO}],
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

    dest = os.path.join(DATA_DIR, "AMUNDI_CORP_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "amundi"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Amundi ({isin}): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


def download_xtrackers():
    # LU0478205379 - Xtrackers II EUR Corporate Bond UCITS ETF 1C [XBLC]
    url = (
        f"https://www.justetf.com/api/etfs/LU0478205379/performance-chart"
        f"?locale=en&currency=EUR&valuesType=MARKET_VALUE&reduceData=false"
        f"&includeDividends=true&dateFrom=2019-01-01&dateTo={END_ISO}"
    )
    req = urllib.request.Request(url, headers={**HEADERS, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=30) as r:
        d = json.loads(r.read().decode())

    clean = {}
    for pt in d.get("series", []):
        dt = pt.get("date")
        val = pt.get("value", {}).get("raw")
        if not dt or val is None:
            continue
        # Keep Mon-Fri only (JustETF forward-fills weekends)
        if datetime.date.fromisoformat(dt).weekday() < 5:
            clean[dt] = float(val)

    dest = os.path.join(DATA_DIR, "XBLC_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "xblc"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Xtrackers XBLC (LU0478205379): {len(clean)} rows ({min(clean)} -> {max(clean)}) -> {dest}")


if __name__ == "__main__":
    download_ishares_and_benchmark()
    download_vanguard()
    download_amundi()
    download_xtrackers()
    print("All data updated.")
