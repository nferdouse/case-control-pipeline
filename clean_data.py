#!/usr/bin/env python3
"""Validate and clean a case-control CSV.

AI-assisted code: reviewed by the author. Inputs, outputs, and checks are in README.md.
"""
import sys
from pathlib import Path
import csv

def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit("Usage: clean_data.py INPUT.csv OUTPUT.csv REPORT.txt")
    source, output, report = map(Path, sys.argv[1:])
    with source.open(newline="", encoding="utf-8-sig") as handle: data = list(csv.DictReader(handle))
    if not data: raise ValueError("Input contains no rows")
    data = [{str(k).strip().lower().replace(" ", "_"): (v or "").strip() for k,v in row.items()} for row in data]
    fields = list(data[0])
    if "status" not in fields and "group" not in fields: raise ValueError("Input must contain either 'status' or 'group'")
    if "status" not in fields:
        for row in data: row["status"] = row.pop("group")
        fields = ["status" if f == "group" else f for f in fields]
    before = len(data); unique=[]; seen=set()
    for row in data:
        key=tuple(row.get(f,"") for f in fields)
        if key not in seen: seen.add(key); unique.append(row)
    data=unique; status_map={"case":"1","1":"1","yes":"1","control":"0","0":"0","no":"0"}
    for row in data:
        value=status_map.get(row["status"].lower())
        if value is None: raise ValueError("Unrecognised status values")
        row["status"]=value
    if {row["status"] for row in data} != {"0","1"}: raise ValueError("status needs cases and controls")
    if "id" in fields: fields.remove("id")
    for row in data:
        row.pop("id",None)
        for col in fields:
            if col != "status" and row[col].lower() in {"na","n/a","nan","inf","-inf"}: row[col]=""
    output.parent.mkdir(parents=True, exist_ok=True); report.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", newline="", encoding="utf-8") as handle:
        writer=csv.DictWriter(handle, fieldnames=fields); writer.writeheader(); writer.writerows(data)
    missing={col:sum(row[col]=="" for row in data) for col in fields}
    lines = ["Case-control data quality report", "", f"Rows before duplicate removal: {before}", f"Rows after duplicate removal: {len(data)}", f"Columns analysed: {len(fields)}", f"Cases: {sum(row['status']=='1' for row in data)}", f"Controls: {sum(row['status']=='0' for row in data)}", "", "Missing values by column:"]
    lines += [f"  {name}: {count}" for name, count in missing.items()]
    report.write_text("\n".join(lines) + "\n", encoding="utf-8")

if __name__ == "__main__": main()
