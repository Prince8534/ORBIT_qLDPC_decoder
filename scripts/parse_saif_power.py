#!/usr/bin/env python3
"""Parse Vivado vectorless vs SAIF-annotated power reports into a summary table."""
import os
import re

OUT_DIR = "zcu104_saif_reports"
CONFIGS = [
    ("[[72,12,6]] (36 lanes)", "72_12_6_36lane"),
    ("[[144,12,12]] (72 lanes)", "144_12_12_72lane"),
    ("[[288,12,18]] (144 lanes)", "288_12_18_144lane"),
]

def parse_power_rpt(path):
    if not os.path.exists(path):
        return None
    txt = open(path, "r", encoding="utf-8", errors="ignore").read()
    def grab(pattern):
        m = re.search(pattern, txt)
        return m.group(1) if m else "?"
    return {
        "total": grab(r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)"),
        "dynamic": grab(r"\|\s*Dynamic \(W\)\s*\|\s*([0-9.]+)"),
        "static": grab(r"\|\s*Device Static \(W\)\s*\|\s*([0-9.]+)"),
        "confidence": grab(r"\|\s*Confidence Level\s*\|\s*([^|]+?)\s*\|"),
    }

def main():
    print(f"{'Code (Lanes)':<28} {'Vec Dyn':>8} {'SAIF Dyn':>9} {'Vec Tot':>8} {'SAIF Tot':>9} {'SAIF Conf':>10}")
    print("-" * 78)
    for label, prefix in CONFIGS:
        vec = parse_power_rpt(os.path.join(OUT_DIR, f"{prefix}_vectorless_power.rpt"))
        saif = parse_power_rpt(os.path.join(OUT_DIR, f"{prefix}_saif_power.rpt"))
        if not vec or not saif:
            print(f"{label:<28} (missing report)")
            continue
        print(
            f"{label:<28} {vec['dynamic']:>7}W {saif['dynamic']:>8}W "
            f"{vec['total']:>7}W {saif['total']:>8}W {saif['confidence']:>10}"
        )

if __name__ == "__main__":
    main()
