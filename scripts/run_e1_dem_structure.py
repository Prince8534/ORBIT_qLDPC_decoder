"""
E1: Bivariate Bicycle (BB) Code Stim DEM Structure & Orbit Verification
Uses Stim 1.16.0 with Bravyi et al. (Nature 2024) depth-8 syndrome extraction circuit.
Verifies:
  1. Exact [[n, k, d]] algebraic structure (H_X @ H_Z.T == 0, rank, k).
  2. Z-memory, X-memory, and correlated XYZ DEM dimensions, column orbits (patterns),
     and cyclic shift violations under Z_l x Z_m torus translations.
  3. Block-circulant grid structure for gross [[144,12,12]] and two-gross [[288,12,18]].
  4. Exact GF(2) linear dependency count of final-round detectors (explaining 936 vs 930).
"""

import json
import numpy as np
import stim
from collections import defaultdict


# ---------------------------------------------------------------------------
# GF(2) rank helper (fast bit-packed Gaussian elimination)
# ---------------------------------------------------------------------------
def gf2_rank(mat: np.ndarray) -> int:
    rows, cols = mat.shape
    M = np.zeros(rows, dtype=object)
    # Build Python big-int bitmask per row
    for r in range(rows):
        val = 0
        nz = np.flatnonzero(mat[r])
        for c in nz:
            val |= (1 << int(c))
        M[r] = val
    pivot_map = {}
    rank = 0
    for r in range(rows):
        val = M[r]
        while val:
            msb = val.bit_length() - 1
            if msb in pivot_map:
                val ^= pivot_map[msb]
            else:
                pivot_map[msb] = val
                rank += 1
                break
    return rank


# ---------------------------------------------------------------------------
# BB code polynomials from Bravyi et al. (Nature 2024)
# ---------------------------------------------------------------------------
CODES = [
    {
        "name": "[[72,12,6]]",
        "l": 6, "m": 6, "rounds": 6,
        "A": [("x", 3), ("y", 1), ("y", 2)],
        "B": [("y", 3), ("x", 1), ("x", 2)],
        "expected_k": 12,
    },
    {
        "name": "[[90,8,10]]",
        "l": 15, "m": 3, "rounds": 10,
        "A": [("x", 9), ("y", 1), ("y", 2)],
        "B": [("x", 0), ("x", 2), ("x", 7)],
        "expected_k": 8,
    },
    {
        "name": "[[108,8,10]]",
        "l": 9, "m": 6, "rounds": 10,
        "A": [("x", 3), ("y", 1), ("y", 2)],
        "B": [("y", 3), ("x", 1), ("x", 2)],
        "expected_k": 8,
    },
    {
        "name": "[[144,12,12]] gross",
        "l": 12, "m": 6, "rounds": 12,
        "A": [("x", 3), ("y", 1), ("y", 2)],
        "B": [("y", 3), ("x", 1), ("x", 2)],
        "expected_k": 12,
    },
    {
        "name": "[[288,12,18]] two-gross",
        "l": 12, "m": 12, "rounds": 18,
        "A": [("x", 3), ("y", 2), ("y", 7)],
        "B": [("y", 3), ("x", 1), ("x", 2)],
        "expected_k": 12,
    },
]


def shift_mat(l: int, m: int, var: str, power: int) -> np.ndarray:
    """Circulant shift matrix for x^p or y^p on Z_l x Z_m, index = a*m + b."""
    N = l * m
    M = np.zeros((N, N), dtype=np.uint8)
    for a in range(l):
        for b in range(m):
            r = a * m + b
            if var == "x":
                na, nb = (a + power) % l, b
            else:
                na, nb = a, (b + power) % m
            c = na * m + nb
            M[r, c] = 1
    return M


def build_bb_matrices(code):
    l, m = code["l"], code["m"]
    N = l * m
    A_terms = [shift_mat(l, m, v, p) for v, p in code["A"]]
    B_terms = [shift_mat(l, m, v, p) for v, p in code["B"]]
    A = (A_terms[0] + A_terms[1] + A_terms[2]) % 2
    B = (B_terms[0] + B_terms[1] + B_terms[2]) % 2
    HX = np.concatenate([A, B], axis=1)
    HZ = np.concatenate([B.T, A.T], axis=1)
    assert np.all((HX @ HZ.T) % 2 == 0), f"CSS commutation failed for {code['name']}"
    rank_x = gf2_rank(HX)
    rank_z = gf2_rank(HZ)
    k = 2 * N - rank_x - rank_z
    assert k == code["expected_k"], f"k mismatch for {code['name']}: got {k}, expected {code['expected_k']}"
    return {
        "N": N,
        "A_terms": A_terms,
        "B_terms": B_terms,
        "A": A,
        "B": B,
        "HX": HX,
        "HZ": HZ,
        "rank_x": rank_x,
        "rank_z": rank_z,
        "dep_x": N - rank_x,
        "dep_z": N - rank_z,
        "k": k,
    }


def term_partner(a: int, b: int, l: int, m: int, var: str, power: int, transpose: bool = False) -> int:
    """Return target torus index for monomial (var^power) or its transpose."""
    sgn = -1 if transpose else 1
    if var == "x":
        return ((a + sgn * power) % l) * m + b
    else:
        return a * m + ((b + sgn * power) % m)


def build_bb_circuit(code, basis: str = "Z", p: float = 1e-3, rounds: int = None, add_both_detectors: bool = False) -> stim.Circuit:
    """
    Build Bravyi et al. (Nature 2024) depth-8 syndrome extraction circuit in Stim.
    Qubit layout (4*N total):
      L data qubits:    0 .. N-1
      R data qubits:    N .. 2N-1
      X ancilla qubits: 2N .. 3N-1
      Z ancilla qubits: 3N .. 4N-1
    Schedule (Bravyi et al. Fig. 3 / SM):
      t0: init X-anc (RX) / Z-anc (R), idle on L, R
      t1: CX(Z -> R via A1^T), idle on X, L
      t2: CX(X -> L via A2), CX(Z -> L via B2^T)
      t3: CX(X -> R via B2), CX(Z -> L via B1^T)
      t4: CX(X -> R via B1), CX(Z -> L via B3^T)
      t5: CX(X -> R via B3), CX(Z -> R via A3^T)
      t6: CX(X -> L via A1), CX(Z -> R via A2^T)
      t7: CX(X -> L via A3), MR(Z-anc), idle on R
      t8: MRX(X-anc), idle on L, R, Z-anc (Wait: exact depth-7/8 from Bravyi 2024)
    """
    l, m = code["l"], code["m"]
    N = l * m
    if rounds is None:
        rounds = code["rounds"]
    A = code["A"]
    B = code["B"]
    A1, A2, A3 = A
    B1, B2, B3 = B

    def qL(i): return i
    def qR(i): return N + i
    def qX(i): return 2 * N + i
    def qZ(i): return 3 * N + i

    def add_round_ops(c: stim.Circuit, noise: bool = True, first_round: bool = False):
        # 1. Reset ancillas
        x_anc = [qX(i) for i in range(N)]
        z_anc = [qZ(i) for i in range(N)]
        data_L = [qL(i) for i in range(N)]
        data_R = [qR(i) for i in range(N)]
        data = data_L + data_R

        c.append("RX", x_anc)
        c.append("R", z_anc)
        if noise:
            c.append("Z_ERROR", x_anc, p)
            c.append("X_ERROR", z_anc, p)
            if not first_round:
                c.append("DEPOLARIZE1", data, p)
        c.append("TICK")

        # Exact Bravyi et al. (Nature 2024) CNOT schedule:
        # 1. X idle; Z-R (A1)
        # 2. X-L (A2); Z-L (B2)
        # 3. X-R (B2); Z-L (B1)
        # 4. X-R (B1); Z-L (B3)
        # 5. X-R (B3); Z-R (A3)
        # 6. X-L (A1); Z-R (A2)
        # 7. X-L (A3); Z meas
        # 8. X meas; Z init (folded into next round reset)
        layers = [
            ("t1", [], [(qR, A1, True)]),
            ("t2", [(qL, A2, False)], [(qR, A3, True)]),
            ("t3", [(qR, B1, False)], [(qL, B1, True)]),
            ("t4", [(qR, B2, False)], [(qL, B2, True)]),
            ("t5", [(qR, B3, False)], [(qL, B3, True)]),
            ("t6", [(qL, A1, False)], [(qR, A2, True)]),
            ("t7", [(qL, A3, False)], []),
        ]

        for lname, x_ops, z_ops in layers:
            active = set()
            cx_pairs = []
            # X-check: control = X-anc, target = data
            for reg_fn, (var, pwr), tr in x_ops:
                for a in range(l):
                    for b in range(m):
                        idx = a * m + b
                        d = reg_fn(term_partner(a, b, l, m, var, pwr, transpose=tr))
                        cx_pairs.extend([qX(idx), d])
                        active.add(qX(idx))
                        active.add(d)
            # Z-check: control = data, target = Z-anc
            for reg_fn, (var, pwr), tr in z_ops:
                for a in range(l):
                    for b in range(m):
                        idx = a * m + b
                        d = reg_fn(term_partner(a, b, l, m, var, pwr, transpose=tr))
                        cx_pairs.extend([d, qZ(idx)])
                        active.add(d)
                        active.add(qZ(idx))
            c.append("CX", cx_pairs)
            if noise:
                c.append("DEPOLARIZE2", cx_pairs, p)
                idle = [q for q in range(4 * N) if q not in active]
                if idle:
                    c.append("DEPOLARIZE1", idle, p)
            c.append("TICK")

        # Measure Z-anc and X-anc
        if noise:
            c.append("X_ERROR", z_anc, p)
            c.append("Z_ERROR", x_anc, p)
        c.append("MR", z_anc)
        c.append("MRX", x_anc)
        if noise:
            c.append("DEPOLARIZE1", data, p)
        c.append("TICK")

    c = stim.Circuit()
    data = [qL(i) for i in range(N)] + [qR(i) for i in range(N)]
    # Initialize data qubits
    if basis == "Z":
        c.append("R", data)
        if p > 0:
            c.append("X_ERROR", data, p)
    else:
        c.append("RX", data)
        if p > 0:
            c.append("Z_ERROR", data, p)
    c.append("TICK")

    # Note: In each round MR(z_anc) adds N measurements, MRX(x_anc) adds N measurements.
    # Total measurements per round = 2*N (Z first, then X).
    for r in range(rounds):
        add_round_ops(c, noise=(p > 0), first_round=(r == 0))
        if r == 0:
            # First round detectors: deterministic checks in the initialized basis
            if basis == "Z" or add_both_detectors:
                for i in range(N):
                    # z_anc[i] is at offset -2*N + i
                    a, b = divmod(i, m)
                    c.append("DETECTOR", [stim.target_rec(-2 * N + i)], (b, a, r, 0))
            if basis == "X" and not add_both_detectors:
                for i in range(N):
                    a, b = divmod(i, m)
                    c.append("DETECTOR", [stim.target_rec(-N + i)], (b, a, r, 1))
        else:
            if basis == "Z" or add_both_detectors:
                for i in range(N):
                    a, b = divmod(i, m)
                    c.append(
                        "DETECTOR",
                        [stim.target_rec(-2 * N + i), stim.target_rec(-4 * N + i)],
                        (b, a, r, 0),
                    )
            if basis == "X" or add_both_detectors:
                for i in range(N):
                    a, b = divmod(i, m)
                    c.append(
                        "DETECTOR",
                        [stim.target_rec(-N + i), stim.target_rec(-3 * N + i)],
                        (b, a, r, 1),
                    )

    # Final transversal readout of data qubits
    if basis == "Z":
        if p > 0:
            c.append("X_ERROR", data, p)
        c.append("M", data)
        # Final Z-check detectors comparing data readout with last Z-ancilla measurement
        for i in range(N):
            a, b = divmod(i, m)
            targets = []
            # Last Z ancilla measurement is at -2*N (data) - 2*N (last round) + i = -4*N + i
            targets.append(stim.target_rec(-4 * N + i))
            # Support of Z_i on L (via B^T) and R (via A^T)
            for (var, pwr) in B:
                d_idx = term_partner(a, b, l, m, var, pwr, transpose=True)
                targets.append(stim.target_rec(-2 * N + d_idx))
            for (var, pwr) in A:
                d_idx = term_partner(a, b, l, m, var, pwr, transpose=True)
                targets.append(stim.target_rec(-N + d_idx))
            c.append("DETECTOR", targets, (b, a, rounds, 0))
    else:
        if p > 0:
            c.append("Z_ERROR", data, p)
        c.append("MX", data)
        for i in range(N):
            a, b = divmod(i, m)
            targets = []
            # Last X ancilla measurement is at -2*N (data) - N (last X round) + i = -3*N + i
            targets.append(stim.target_rec(-3 * N + i))
            for (var, pwr) in A:
                d_idx = term_partner(a, b, l, m, var, pwr, transpose=False)
                targets.append(stim.target_rec(-2 * N + d_idx))
            for (var, pwr) in B:
                d_idx = term_partner(a, b, l, m, var, pwr, transpose=False)
                targets.append(stim.target_rec(-N + d_idx))
            c.append("DETECTOR", targets, (b, a, rounds, 1))

    return c


def analyze_dem_orbits(dem: stim.DetectorErrorModel, l: int, m: int, label: str):
    """Extract DEM columns, group into torus shift orbits under Z_l x Z_m, check violations."""
    N = l * m
    # Build detector coordinate lookup
    coords = dem.get_detector_coordinates()
    # Map detector id -> (r, t_type, a, b)
    det_to_meta = {}
    meta_to_det = {}
    for did, co in coords.items():
        # (b, a, r, t_type)
        b, a, r, t_type = int(co[0]), int(co[1]), int(co[2]), int(co[3])
        det_to_meta[did] = (r, t_type, a, b)
        meta_to_det[(r, t_type, a, b)] = did

    num_dets = dem.num_detectors
    # Extract error columns (skipping pure-observable or empty-detector errors)
    cols = []
    probs = set()
    for inst in dem.flattened():
        if inst.type == "error":
            prob = round(float(inst.args_copy()[0]), 12)
            dets = frozenset(t.val for t in inst.targets_copy() if t.is_relative_detector_id())
            if dets:
                cols.append((dets, prob))
                probs.add(prob)

    # Canonicalize each column under Z_l x Z_m shift to find orbit representative
    # Two columns are in the same orbit iff shifting all (a, b) by (da, db) mod (l, m) maps one to the other.
    orbit_members = defaultdict(list)
    orbit_rep_to_probs = defaultdict(set)
    for dets, prob in cols:
        metas = [det_to_meta[d] for d in dets]
        # Canonical shift: pick minimum sorted tuple over all (da, db) in Z_l x Z_m
        # For speed, only anchor (da, db) from the detector(s) with minimum (r, t_type)
        min_rt = min((rt[0], rt[1]) for rt in metas)
        anchors = [mt for mt in metas if (mt[0], mt[1]) == min_rt]
        best = None
        for anc in anchors:
            da, db = (-anc[2]) % l, (-anc[3]) % m
            shifted = tuple(sorted((r, tt, (a + da) % l, (b + db) % m) for (r, tt, a, b) in metas))
            if best is None or shifted < best:
                best = shifted
        orbit_members[best].append(dets)
        orbit_rep_to_probs[best].add(prob)

    # Check exact shift violations:
    # Every orbit should have exact size N = l*m (no missing or broken shifts), and every shift of every rep exists in DEM.
    col_set = set(d for d, _ in cols)
    violations = 0
    bad_orbits = 0
    for rep, members in orbit_members.items():
        if len(members) != N:
            bad_orbits += 1
        for da in range(l):
            for db in range(m):
                shifted_ids = frozenset(
                    meta_to_det[(r, tt, (a + da) % l, (b + db) % m)]
                    for (r, tt, a, b) in rep
                )
                if shifted_ids not in col_set:
                    violations += 1

    # Block grid analysis (blocks of size N indexed by (r, t_type))
    rt_keys = sorted(set((r, tt) for (r, tt, a, b) in meta_to_det.keys()))
    nonzero_blocks = set()
    round_blocks = defaultdict(set)
    round_col_types = defaultdict(set)
    for rep in orbit_members.keys():
        rts_in_rep = set((r, tt) for (r, tt, a, b) in rep)
        for rt in rts_in_rep:
            nonzero_blocks.add(rt)
        r_min = min(r for r, _ in rts_in_rep)
        round_col_types[r_min].add(rep)
    # Count unique (block_row, orbit_rep) pairs -> number of non-zero N x N blocks
    total_nonzero_blocks = sum(len(set((r, tt) for (r, tt, a, b) in rep)) for rep in orbit_members.keys())

    # Middle-round analysis (choose a middle round r = 3 if enough rounds)
    r_mid = 3
    mid_block_count = 0
    mid_col_types = 0
    mid_check_inputs = 0
    if any(r == r_mid for r, _ in rt_keys):
        # Which orbits touch round r_mid (for t_type=0)?
        for rep in orbit_members.keys():
            touches = [mt for mt in rep if mt[0] == r_mid and mt[1] == 0]
            if touches:
                mid_block_count += 1
                # Count distinct shift contributions to a single check at (r_mid, 0, 0, 0)
                mid_check_inputs += len(touches)
                # Count orbits whose minimum round is r_mid
        mid_col_types = len([rep for rep in orbit_members.keys() if min(mt[0] for mt in rep) == r_mid])

    return {
        "label": label,
        "num_detectors": num_dets,
        "num_columns": len(cols),
        "num_unique_columns": len(col_set),
        "num_patterns": len(orbit_members),
        "bad_orbits": bad_orbits,
        "shift_violations": violations,
        "num_distinct_probs": len(probs),
        "num_block_rows": len(rt_keys),
        "total_nonzero_blocks": total_nonzero_blocks,
        "mid_round_r": r_mid,
        "mid_round_blocks": mid_block_count,
        "mid_round_col_types": mid_col_types,
        "mid_round_check_inputs": mid_check_inputs,
    }


def main():
    results = []
    print("=" * 95)
    print("E1: BIVARIATE BICYCLE (BB) CODE STIM DEM STRUCTURE & ORBIT VERIFICATION (Stim", stim.__version__, ")")
    print("=" * 95)

    for code in CODES:
        mat_info = build_bb_matrices(code)
        l, m, N, rounds = code["l"], code["m"], mat_info["N"], code["rounds"]

        # 1. Z-type memory DEM (primary benchmark, matches PDF p. 8-9 table)
        cz = build_bb_circuit(code, basis="Z", p=1e-3, rounds=rounds, add_both_detectors=False)
        dem_z = cz.detector_error_model(decompose_errors=False)
        res_z = analyze_dem_orbits(dem_z, l, m, f"{code['name']} (Z-mem)")

        # 2. X-type memory DEM
        cx = build_bb_circuit(code, basis="X", p=1e-3, rounds=rounds, add_both_detectors=False)
        dem_x = cx.detector_error_model(decompose_errors=False)
        res_x = analyze_dem_orbits(dem_x, l, m, f"{code['name']} (X-mem)")

        # 3. Correlated XYZ DEM (both X and Z detectors active in Z-memory circuit)
        cxyz = build_bb_circuit(code, basis="Z", p=1e-3, rounds=rounds, add_both_detectors=True)
        dem_xyz = cxyz.detector_error_model(decompose_errors=False)
        res_xyz = analyze_dem_orbits(dem_xyz, l, m, f"{code['name']} (XYZ-corr)")

        row = {
            "code": code["name"],
            "l": l, "m": m, "N_torus": N, "rounds": rounds,
            "k": mat_info["k"],
            "rank_x": mat_info["rank_x"], "dep_x": mat_info["dep_x"],
            "rank_z": mat_info["rank_z"], "dep_z": mat_info["dep_z"],
            "independent_final_detectors": mat_info["rank_z"],
            "total_detectors_minus_dep": res_z["num_detectors"] - mat_info["dep_z"],
            "Z_mem": res_z,
            "X_mem": res_x,
            "XYZ_corr": res_xyz,
        }
        results.append(row)

        print(f"\n{code['name']}  |  Torus {l}x{m}={N}, {rounds} rounds, k={mat_info['k']} (rank H_Z={mat_info['rank_z']}/{N}, dep={mat_info['dep_z']})")
        print(f"  Z-mem    : {res_z['num_detectors']:4d} x {res_z['num_columns']:5d} | {res_z['num_patterns']:3d} patterns | {res_z['shift_violations']} violations | {res_z['total_nonzero_blocks']:3d} nz blocks | {res_z['num_distinct_probs']} probs")
        print(f"             reduced final dets (dropping {mat_info['dep_z']} GF(2)-dependent): {res_z['num_detectors'] - mat_info['dep_z']}")
        print(f"             mid-round (r={res_z['mid_round_r']}): {res_z['mid_round_blocks']} touching patterns, {res_z['mid_round_col_types']} col types, {res_z['mid_round_check_inputs']} shifted inputs/check")
        print(f"  X-mem    : {res_x['num_detectors']:4d} x {res_x['num_columns']:5d} | {res_x['num_patterns']:3d} patterns | {res_x['shift_violations']} violations | {res_x['num_distinct_probs']} probs")
        print(f"  XYZ-corr : {res_xyz['num_detectors']:4d} x {res_xyz['num_columns']:5d} | {res_xyz['num_patterns']:3d} patterns | {res_xyz['shift_violations']} violations | {res_xyz['num_distinct_probs']} probs")

    out_path = "/working_dir/c_7b3e48bdef2034b8/e1_dem_structure_results.json"
    with open(out_path, "w") as f:
        json.dump(results, f, indent=2)
    print("\nSaved full JSON results to:", out_path)


if __name__ == "__main__":
    main()
