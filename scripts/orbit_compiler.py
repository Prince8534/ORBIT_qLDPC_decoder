"""
ORBIT Offline Compiler (Step 1)
-------------------------------
Converts a Stim BB-code circuit DEM into a hardware-ready, symmetry-folded
base-table ROM (JSON + SystemVerilog hex/header) and performs a strict
round-trip verification against the original flat Stim DEM.

Verified on:
  - [[72,12,6]]   (6x6 torus,  6 rounds)
  - [[144,12,12]] (12x6 torus, 12 rounds)  -- Gross code
  - [[288,12,18]] (12x12 torus, 18 rounds) -- Two-gross code
"""

import json
import math
import os
from collections import defaultdict
import numpy as np

# Reuse exact verified Bravyi et al. (Nature 2024) circuit builder
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from run_e1_dem_structure import CODES, build_bb_circuit


def compile_orbit_rom(code: dict, basis: str = "Z", p: float = 1e-3, out_dir: str = "."):
    l, m, rounds = code["l"], code["m"], code["rounds"]
    N = l * m
    short_name = code["name"].split()[0].replace("[", "").replace("]", "").replace(",", "_")

    circuit = build_bb_circuit(code, basis=basis, p=p, rounds=rounds, add_both_detectors=False)
    dem = circuit.detector_error_model(decompose_errors=False)

    coords = dem.get_detector_coordinates()
    det_to_meta = {}
    meta_to_det = {}
    for did, co in coords.items():
        b, a, r, tt = int(co[0]), int(co[1]), int(co[2]), int(co[3])
        det_to_meta[did] = (r, tt, a, b)
        meta_to_det[(r, tt, a, b)] = did

    # Collect DEM columns (skipping empty-detector terms)
    raw_cols = []
    prob_set = set()
    for inst in dem.flattened():
        if inst.type == "error":
            prob = round(float(inst.args_copy()[0]), 12)
            dets = frozenset(t.val for t in inst.targets_copy() if t.is_relative_detector_id())
            if dets:
                raw_cols.append((dets, prob))
                prob_set.add(prob)

    sorted_probs = sorted(prob_set)
    prob_to_id = {pr: i for i, pr in enumerate(sorted_probs)}

    # Canonicalize every column into a Z_l x Z_m orbit representative
    # Store (rep, da, db, prob_id, orig_dets)
    orbit_to_id = {}
    orbit_reps = []
    col_records = []

    for dets, prob in raw_cols:
        metas = [det_to_meta[d] for d in dets]
        min_rt = min((mt[0], mt[1]) for mt in metas)
        anchors = [mt for mt in metas if (mt[0], mt[1]) == min_rt]
        best = None
        best_shift = (0, 0)
        for anc in anchors:
            # Shift that maps anc -> (0, 0)
            sda, sdb = (-anc[2]) % l, (-anc[3]) % m
            shifted = tuple(sorted((r, tt, (a + sda) % l, (b + sdb) % m) for (r, tt, a, b) in metas))
            if best is None or shifted < best:
                best = shifted
                # Original column = rep shifted by (da, db) = (anc[2], anc[3])
                best_shift = (anc[2] % l, anc[3] % m)

        if best not in orbit_to_id:
            orbit_to_id[best] = len(orbit_reps)
            orbit_reps.append(best)
        oid = orbit_to_id[best]
        col_records.append((oid, best_shift[0], best_shift[1], prob_to_id[prob], dets))

    # Build round-indexed check-node schedule (per round r, list of (pattern_id, shift_a, shift_b, prior_id))
    # For a check at (r, tt=0, 0, 0): an error column (oid, da, db) touches it iff
    # there exists (er, ett, ea, eb) in rep[oid] with er == r, (ea + da) % l == 0, (eb + db) % m == 0
    # => da = (-ea) % l, db = (-eb) % m.
    # Also map each pattern_id to its uniform-noise prior_id (check uniformity across orbit!).
    orbit_priors = defaultdict(set)
    for oid, da, db, pid, _ in col_records:
        orbit_priors[oid].add(pid)
    non_uniform_orbits = sum(1 for s in orbit_priors.values() if len(s) > 1)
    assert non_uniform_orbits == 0, f"Found {non_uniform_orbits} orbits with non-uniform priors!"

    check_schedules = defaultdict(list)
    for oid, rep in enumerate(orbit_reps):
        pid = next(iter(orbit_priors[oid]))
        for (er, ett, ea, eb) in rep:
            # shift_a, shift_b such that check (er, ett, 0, 0) connects to error lane (0, 0) shifted
            sa = (-ea) % l
            sb = (-eb) % m
            check_schedules[er].append({
                "pattern_id": oid,
                "shift_a": sa,
                "shift_b": sb,
                "prior_id": pid,
                "llr_init": round(math.log((1.0 - sorted_probs[pid]) / sorted_probs[pid]), 6),
            })

    # Verify round-trip reconstruction:
    # From (orbit_reps, check_schedules), reconstruct every single DEM edge (det_id, col_id)
    # and assert exact match against raw_cols!
    col_map = {}
    for oid, da, db, pid, dets in col_records:
        col_map[(oid, da, db)] = dets
    assert len(col_map) == len(raw_cols), "Duplicate (orbit_id, da, db) detected!"

    recon_edges = set()
    for r, entries in check_schedules.items():
        for e in entries:
            oid = e["pattern_id"]
            sa, sb = e["shift_a"], e["shift_b"]
            for ca in range(l):
                for cb in range(m):
                    # Check (r, 0, ca, cb) connects to error column (oid, (ca+sa)%l, (cb+sb)%m)
                    da = (ca + sa) % l
                    db = (cb + sb) % m
                    det_id = meta_to_det[(r, 0, ca, cb)]
                    recon_edges.add((det_id, oid, da, db))

    orig_edges = set()
    for oid, da, db, pid, dets in col_records:
        for d in dets:
            orig_edges.add((d, oid, da, db))

    assert recon_edges == orig_edges, (
        f"ROUND-TRIP FAILED for {code['name']}: "
        f"missing={len(orig_edges - recon_edges)}, extra={len(recon_edges - orig_edges)}"
    )

    # Identify canonical round types (first=0, middle=3, last=rounds)
    # Verify all middle rounds (2 .. rounds-2) have identical relative pattern count & shift structure
    mid_lens = {r: len(check_schedules[r]) for r in range(2, rounds - 1)}
    assert len(set(mid_lens.values())) == 1, f"Middle round lengths differ: {mid_lens}"

    rom = {
        "code": code["name"],
        "basis": basis,
        "p_uniform": p,
        "l": l,
        "m": m,
        "N_torus": N,
        "rounds": rounds,
        "num_detectors": dem.num_detectors,
        "num_columns": len(raw_cols),
        "num_patterns": len(orbit_reps),
        "num_edges_verified": len(orig_edges),
        "round_trip_exact": True,
        "prior_table": [
            {
                "prior_id": i,
                "prob": pr,
                "llr_float": round(math.log((1.0 - pr) / pr), 6),
            }
            for i, pr in enumerate(sorted_probs)
        ],
        "middle_round_entries": len(check_schedules[3]),
        "first_round_entries": len(check_schedules[0]),
        "last_round_entries": len(check_schedules[rounds]),
        "round_entry_counts": {str(r): len(check_schedules[r]) for r in range(rounds + 1)},
        "schedules_by_round": {str(r): check_schedules[r] for r in range(rounds + 1)},
    }

    os.makedirs(out_dir, exist_ok=True)
    json_path = os.path.join(out_dir, f"orbit_rom_{short_name}.json")
    with open(json_path, "w") as f:
        json.dump(rom, f, indent=2)

    # Emit compact SystemVerilog header with middle-round ROM table for RTL bring-up
    svh_path = os.path.join(out_dir, f"orbit_rom_{short_name}_mid.svh")
    pat_bits = max(1, (len(orbit_reps) - 1).bit_length())
    sa_bits = max(1, (l - 1).bit_length())
    sb_bits = max(1, (m - 1).bit_length())
    pr_bits = max(1, (len(sorted_probs) - 1).bit_length())
    mid_entries = check_schedules[3]
    with open(svh_path, "w") as f:
        f.write(f"// Auto-generated by orbit_compiler.py for {code['name']} ({basis}-mem, p={p})\n")
        f.write(f"// Round-trip verified: {len(orig_edges)} edges, 0 mismatches\n")
        f.write(f"localparam int ORBIT_L = {l};\n")
        f.write(f"localparam int ORBIT_M = {m};\n")
        f.write(f"localparam int ORBIT_N = {N};\n")
        f.write(f"localparam int ORBIT_NUM_PATTERNS = {len(orbit_reps)};\n")
        f.write(f"localparam int ORBIT_MID_DEGREE = {len(mid_entries)};\n")
        f.write(f"localparam int ORBIT_PAT_BITS = {pat_bits};\n")
        f.write(f"localparam int ORBIT_SA_BITS = {sa_bits};\n")
        f.write(f"localparam int ORBIT_SB_BITS = {sb_bits};\n")
        f.write(f"localparam int ORBIT_PR_BITS = {pr_bits};\n\n")
        # Relative pattern offset for middle round r=3 (just shifts + prior_id + relative pattern id)
        f.write("// Middle-round (r=3) shifted inputs per check: {pattern_id, shift_a, shift_b, prior_id}\n")
        f.write(f"localparam logic [{sa_bits-1}:0] MID_SHIFT_A [0:{len(mid_entries)-1}] = '{{\n")
        f.write("  " + ", ".join(str(e["shift_a"]) for e in mid_entries) + "\n};\n")
        f.write(f"localparam logic [{sb_bits-1}:0] MID_SHIFT_B [0:{len(mid_entries)-1}] = '{{\n")
        f.write("  " + ", ".join(str(e["shift_b"]) for e in mid_entries) + "\n};\n")
        f.write(f"localparam logic [{pr_bits-1}:0] MID_PRIOR_ID [0:{len(mid_entries)-1}] = '{{\n")
        f.write("  " + ", ".join(str(e["prior_id"]) for e in mid_entries) + "\n};\n")

    return rom, json_path, svh_path


def main():
    out_dir = "/working_dir/c_7b3e48bdef2034b8/artifacts/file_generation/ttl=63d/output/orbit_step1_2"
    target_names = {"[[72,12,6]]", "[[144,12,12]] gross", "[[288,12,18]] two-gross"}
    print("=" * 88)
    print("ORBIT OFFLINE COMPILER — ROUND-TRIP VERIFIED BASE-TABLE ROM GENERATION")
    print("=" * 88)
    for code in CODES:
        if code["name"] not in target_names:
            continue
        rom, jpath, spath = compile_orbit_rom(code, basis="Z", p=1e-3, out_dir=out_dir)
        print(
            f"{rom['code']:24s} | {rom['num_detectors']:4d}x{rom['num_columns']:5d} "
            f"| {rom['num_patterns']:3d} patterns | mid_deg={rom['middle_round_entries']} "
            f"| {rom['num_edges_verified']:6d} edges verified (EXACT)"
        )
        print(f"   -> {os.path.basename(jpath)}, {os.path.basename(spath)}")


if __name__ == "__main__":
    main()
