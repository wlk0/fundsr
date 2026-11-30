#!/usr/bin/env python3
"""Download latest official daily NAVs for Eurozone Government Bond ETFs into eur_gov_analysis/data/."""

import xml.etree.ElementTree as ET
import csv
import datetime
import json
import os
import urllib.request

DATA_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "data")
os.makedirs(DATA_DIR, exist_ok=True)

TODAY = datetime.date.today()
END_ISO = TODAY.strftime("%Y-%m-%d")
HEADERS = {"User-Agent": "Mozilla/5.0"}


def download_ishares():
    funds = {
        "IEGS": "338581",  # IE0008U15456 - iShares Core EUR Govt Bond UCITS ETF EUR (Acc)
        "IEGA": "251740",  # IE00B4WXJJ64 - Distributing share class (since 2009), for full LEATTREU benchmark series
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
        print(f"iShares {name} (pid={pid}): {os.path.getsize(dest):,} bytes -> {dest}")

    # Extract official daily Bloomberg Euro Treasury Bond Index (LEATTREU) from IEGA Historical sheet
    raw = open(os.path.join(DATA_DIR, "IEGA_NAV.xls"), "rb").read().decode("utf-8-sig")
    root = ET.fromstring(raw)
    ns = {"ss": "urn:schemas-microsoft-com:office:spreadsheet"}
    bmark = {}
    for ws in root.findall(".//ss:Worksheet", ns):
        if ws.attrib.get("{urn:schemas-microsoft-com:office:spreadsheet}Name") != "Historical":
            continue
        rows = ws.findall(".//ss:Row", ns)
        headers = [c.text for c in rows[0].findall(".//ss:Data", ns)]
        idx_date = headers.index("As Of")
        idx_bm = headers.index("Benchmark Return Series")
        for r in rows[1:]:
            vals = [c.text for c in r.findall(".//ss:Data", ns)]
            if len(vals) <= max(idx_date, idx_bm):
                continue
            d_str, v_str = vals[idx_date], vals[idx_bm]
            if not d_str or not v_str or v_str == "--":
                continue
            d_clean = d_str.strip().replace("/Sept/", "/Sep/")
            dt = datetime.datetime.strptime(d_clean, "%d/%b/%Y").strftime("%Y-%m-%d")
            bmark[dt] = float(v_str)
    dest_bm = os.path.join(DATA_DIR, "LEATTREU.csv")
    with open(dest_bm, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "LEATTREU"])
        for dt in sorted(bmark):
            w.writerow([dt, f"{bmark[dt]:.6f}"])
    print(f"Benchmark LEATTREU: {len(bmark)} rows ({min(bmark)} -> {max(bmark)}) -> {dest_bm}")


def download_amundi():
    # LU1437018598 - Amundi Core Euro Government Bond UCITS ETF Acc
    isin = "LU1437018598"
    url = "https://www.amundietf.fr/mapi/ProductAPI/getProductsData"
    payload = json.dumps({
        "productIds": [isin],
        "context": {"countryName": "France", "languageName": "French", "userProfileName": "RETAIL"},
        "historics": [{"indicator": "officialNav", "startDate": "2019-01-01", "endDate": END_ISO}],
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

    dest = os.path.join(DATA_DIR, "AMUNDI_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "amundi"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Amundi ({isin}): {len(clean)} rows -> {dest}")


def download_vanguard():
    # IE00BH04GL39 - Vanguard EUR Eurozone Government Bond UCITS ETF Acc [VGEA, portId=9591]
    url = "https://www.fr.vanguard/gpx/graphql"
    query = {
        "query": f"""query {{
          funds(portIds: ["9591"]) {{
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
    dest = os.path.join(DATA_DIR, "VGEA_NAV.csv")
    with open(dest, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["date", "vgea"])
        for dt in sorted(clean):
            w.writerow([dt, f"{clean[dt]:.6f}"])
    print(f"Vanguard VGEA (IE00BH04GL39): {len(clean)} rows -> {dest}")


if __name__ == "__main__":
    download_ishares()
    download_amundi()
    download_vanguard()
    print("All data updated.")
