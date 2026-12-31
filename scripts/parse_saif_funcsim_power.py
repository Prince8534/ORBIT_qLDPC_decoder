#!/usr/bin/env python3
"""Parse vectorless vs High-confidence post-route funcsim SAIF power reports."""
import os
import re

OUT_DIR = "zcu104_funcsim_saif"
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
        return m.group(1).strip() if m else "?"
    return {
        "total": grab(r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([0-9.]+)"),
        "dynamic": grab(r"\|\s*Dynamic \(W\)\s*\|\s*([0-9.]+)"),
        "static": grab(r"\|\s*Device Static \(W\)\s*\|\s*([0-9.]+)"),
        "confidence": grab(r"\|\s*Overall confidence level\s*\|\s*([^|]+?)\s*\|"),
        "matched": grab(r"\|\s*Design Nets Matched\s*\|\s*([^|]+?)\s*\|"),
    }

def main():
    print(f"{'Code (Lanes)':<26} {'Vec Dyn':>8} {'FS Dyn':>8} {'Vec Tot':>8} {'FS Tot':>8} {'Conf':>7}  {'Nets Matched'}")
    print("-" * 102)
    for label, prefix in CONFIGS:
        vec = parse_power_rpt(os.path.join(OUT_DIR, f"{prefix}_vectorless_power.rpt"))
        fs = parse_power_rpt(os.path.join(OUT_DIR, f"{prefix}_funcsim_saif_power.rpt"))
        if not vec or not fs:
            print(f"{label:<26} (missing report)")
            continue
        print(
            f"{label:<26} {vec['dynamic']:>7}W {fs['dynamic']:>7}W "
            f"{vec['total']:>7}W {fs['total']:>7}W {fs['confidence']:>7}  {fs['matched']}"
        )

if __name__ == "__main__":
    main()
