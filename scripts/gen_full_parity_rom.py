#!/usr/bin/env python3
"""Generate exact full-round ORBIT parity-check SVH ROMs for all 3 BB codes."""
import json
import math
import os

SPECS = [
    ("orbit_repo/rom/orbit_rom_72_12_6.json",   "full_parity_pack/orbit_full_rom_72.svh",  "FULL_72"),
    ("orbit_repo/rom/orbit_rom_144_12_12.json", "full_parity_pack/orbit_full_rom_144.svh", "FULL_144"),
    ("orbit_repo/rom/orbit_rom_288_12_18.json", "full_parity_pack/orbit_full_rom_288.svh", "FULL_288"),
]

def emit_svh(json_path, out_path, tag):
    d = json.load(open(json_path, "r", encoding="utf-8"))
    l = d["l"]
    m = d["m"]
    N = d["N_torus"]
    num_pat = d["num_patterns"]
    num_det = d["num_detectors"]
    sbr = d["schedules_by_round"]
    num_rounds = len(sbr)

    # Flatten edges in exact round order
    round_start = []
    round_len = []
    pat_list, sa_list, sb_list = [], [], []
    for r in range(num_rounds):
        entries = sbr[str(r)]
        round_start.append(len(pat_list))
        round_len.append(len(entries))
        for e in entries:
            pat_list.append(e["pattern_id"])
            sa_list.append(e["shift_a"])
            sb_list.append(e["shift_b"])

    total_entries = len(pat_list)
    total_edges = total_entries * N
    assert total_edges == d["num_edges_verified"], f"Edge mismatch: {total_edges} != {d['num_edges_verified']}"
    assert num_rounds * N == num_det, f"Detector mismatch: {num_rounds*N} != {num_det}"

    pat_w = max(1, math.ceil(math.log2(num_pat)))
    sa_w = max(1, math.ceil(math.log2(l)))
    sb_w = max(1, math.ceil(math.log2(m)))
    ent_w = max(1, math.ceil(math.log2(total_entries + 1)))
    max_deg = max(round_len)
    deg_w = max(1, math.ceil(math.log2(max_deg + 1)))

    lines = [
        f"// Auto-generated exact full-round ORBIT parity-check ROM for {d['code']} ({tag})",
        f"// Exact Stim 1.16.0 DEM edges: {total_edges} ({total_entries} orbit entries x {N} lanes)",
        f"localparam int FULL_L             = {l};",
        f"localparam int FULL_M             = {m};",
        f"localparam int FULL_LANES         = {N};",
        f"localparam int FULL_ROUNDS        = {num_rounds};",
        f"localparam int FULL_NUM_PATTERNS  = {num_pat};",
        f"localparam int FULL_NUM_DETECTORS = {num_det};",
        f"localparam int FULL_TOTAL_ENTRIES = {total_entries};",
        f"localparam int FULL_PAT_W         = {pat_w};",
        f"localparam int FULL_SA_W          = {sa_w};",
        f"localparam int FULL_SB_W          = {sb_w};",
        f"localparam int FULL_ENT_W         = {ent_w};",
        f"localparam int FULL_DEG_W         = {deg_w};",
        "",
        f"localparam logic [{ent_w-1}:0] ROUND_START [0:{num_rounds-1}] = '{{",
        "    " + ", ".join(f"{ent_w}'d{x}" for x in round_start),
        "};",
        "",
        f"localparam logic [{deg_w-1}:0] ROUND_LEN [0:{num_rounds-1}] = '{{",
        "    " + ", ".join(f"{deg_w}'d{x}" for x in round_len),
        "};",
        "",
        f"localparam logic [{pat_w-1}:0] FULL_PAT_ID [0:{total_entries-1}] = '{{",
    ]
    for i in range(0, total_entries, 16):
        chunk = ", ".join(f"{pat_w}'d{x}" for x in pat_list[i:i+16])
        comma = "," if i + 16 < total_entries else ""
        lines.append(f"    {chunk}{comma}")
    lines.append("};")
    lines.append("")
    lines.append(f"localparam logic [{sa_w-1}:0] FULL_SHIFT_A [0:{total_entries-1}] = '{{")
    for i in range(0, total_entries, 16):
        chunk = ", ".join(f"{sa_w}'d{x}" for x in sa_list[i:i+16])
        comma = "," if i + 16 < total_entries else ""
        lines.append(f"    {chunk}{comma}")
    lines.append("};")
    lines.append("")
    lines.append(f"localparam logic [{sb_w-1}:0] FULL_SHIFT_B [0:{total_entries-1}] = '{{")
    for i in range(0, total_entries, 16):
        chunk = ", ".join(f"{sb_w}'d{x}" for x in sb_list[i:i+16])
        comma = "," if i + 16 < total_entries else ""
        lines.append(f"    {chunk}{comma}")
    lines.append("};")

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"Generated {out_path}: {num_rounds} rounds, {total_entries} entries, {total_edges} exact edges")

def main():
    for jp, op, tag in SPECS:
        emit_svh(jp, op, tag)

if __name__ == "__main__":
    main()
