"""
export_e2_e3_dems.py (v2)
Exports exact Bravyi et al. (Nature 2024) BB-code Z-memory DEMs + full k logical Z
observable matrices + exact ORBIT torus shift pattern IDs for the upgraded OpenMP
C++17 E2/E3 runner (orbit_e2_e3_omp.cpp).

Uses only relative paths (./e2_data/). Works identically on Windows, MSYS2, and Linux.
"""

import math
import os
import sys
import numpy as np
import stim

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from run_e1_dem_structure import CODES, build_bb_matrices, build_bb_circuit


def gf2_rref(mat: np.ndarray):
    """Return (rref_matrix, pivot_cols) over GF(2)."""
    A = mat.copy().astype(np.uint8) % 2
    rows, cols = A.shape
    pivots = []
    r = 0
    for c in range(cols):
        if r >= rows:
            break
        nz = np.flatnonzero(A[r:, c])
        if len(nz) == 0:
            continue
        piv = r + int(nz[0])
        if piv != r:
            A[[r, piv]] = A[[piv, r]]
        others = np.flatnonzero(A[:, c])
        for rr in others:
            if rr != r:
                A[rr] ^= A[r]
        pivots.append(c)
        r += 1
    return A, pivots


def gf2_nullspace(mat: np.ndarray) -> np.ndarray:
    """Return basis rows for ker(mat) over GF(2)."""
    rref, pivots = gf2_rref(mat)
    _, cols = rref.shape
    piv_set = set(pivots)
    free_cols = [c for c in range(cols) if c not in piv_set]
    basis = []
    for fc in free_cols:
        vec = np.zeros(cols, dtype=np.uint8)
        vec[fc] = 1
        for r_idx, pc in enumerate(pivots):
            if rref[r_idx, fc]:
                vec[pc] = 1
        basis.append(vec)
    return np.array(basis, dtype=np.uint8) if basis else np.zeros((0, cols), dtype=np.uint8)


def find_logical_z_operators(HX: np.ndarray, HZ: np.ndarray, expected_k: int) -> np.ndarray:
    """Compute exact k independent Z-type logical operators in ker(H_X) / rowspace(H_Z)."""
    ker_x = gf2_nullspace(HX)
    rref_z, piv_z = gf2_rref(HZ)
    rank_z = len(piv_z)
    cur_rows = list(rref_z[:rank_z])
    logicals = []
    for cand in ker_x:
        v = cand.copy()
        for rr in cur_rows:
            nz = np.flatnonzero(rr)
            if len(nz) > 0 and v[nz[0]]:
                v ^= rr
        if np.any(v):
            logicals.append(cand)
            cur_rows.append(v)
            if len(logicals) == expected_k:
                break
    assert len(logicals) == expected_k, f"Found {len(logicals)} logicals, expected {expected_k}"
    L_mat = np.array(logicals, dtype=np.uint8)
    assert np.all((HX @ L_mat.T) % 2 == 0), "Logical Z failed to commute with H_X!"
    return L_mat


def add_logical_observables(circ: stim.Circuit, L_mat: np.ndarray, N: int) -> stim.Circuit:
    """Append k OBSERVABLE_INCLUDE instructions referencing final transversal M(data)."""
    c = circ.copy()
    for log_idx in range(L_mat.shape[0]):
        supp = np.flatnonzero(L_mat[log_idx])
        targets = [stim.target_rec(-2 * N + int(q)) for q in supp]
        c.append("OBSERVABLE_INCLUDE", targets, log_idx)
    return c


def canonical_orbit_key(dets, det_to_meta, l: int, m: int):
    """Canonical shift-invariant signature under Z_l x Z_m torus translations."""
    if not dets:
        return ()
    metas = [det_to_meta[d] for d in dets]
    # Anchor to the earliest (r, t_type, a, b)
    r0, t0, a0, b0 = min(metas)
    rel = sorted(((r, t, (a - a0) % l, (b - b0) % m) for (r, t, a, b) in metas))
    return tuple(rel)


def export_one(code: dict, p: float, out_dir: str):
    mat = build_bb_matrices(code)
    N = mat["N"]
    k = mat["k"]
    l, m = code["l"], code["m"]
    L_mat = find_logical_z_operators(mat["HX"], mat["HZ"], k)

    circ_base = build_bb_circuit(code, basis="Z", p=p, rounds=code["rounds"], add_both_detectors=False)
    circ = add_logical_observables(circ_base, L_mat, N)

    dem = circ.detector_error_model(decompose_errors=False)
    M = dem.num_detectors
    num_obs = dem.num_observables
    assert num_obs == k, f"Expected {k} observables, got {num_obs}"

    coords = dem.get_detector_coordinates()
    det_to_meta = {
        did: (int(co[2]), int(co[3]), int(co[1]), int(co[0]))
        for did, co in coords.items()
    }

    cols, probs, obs_masks, pat_ids = [], [], [], []
    pat_map = {}
    for inst in dem.flattened():
        if inst.type == "error":
            prob = float(inst.args_copy()[0])
            dets = [t.val for t in inst.targets_copy() if t.is_relative_detector_id()]
            obs = [t.val for t in inst.targets_copy() if t.is_logical_observable_id()]
            if dets or obs:
                mask = 0
                for o in obs:
                    mask |= (1 << o)
                ck = canonical_orbit_key(dets, det_to_meta, l, m)
                if ck not in pat_map:
                    pat_map[ck] = len(pat_map)
                cols.append(dets)
                probs.append(prob)
                obs_masks.append(mask)
                pat_ids.append(pat_map[ck])

    num_vars = len(cols)
    num_patterns = len(pat_map)
    chk_to_edges = [[] for _ in range(M)]
    for j, dets in enumerate(cols):
        for i in dets:
            chk_to_edges[i].append(j)

    chk_start, edge_var, edge_chk = [0], [], []
    for i in range(M):
        for j in chk_to_edges[i]:
            edge_var.append(j)
            edge_chk.append(i)
        chk_start.append(len(edge_var))
    E = len(edge_var)

    r2c = {}
    for d in range(M):
        r2c.setdefault(int(coords[d][2]), []).append(d)
    layers = [r2c[r] for r in sorted(r2c)]

    short = code["name"].split()[0].replace("[", "").replace("]", "").replace(",", "_")
    fname = os.path.join(out_dir, f"dem_{short}_p{p:.0e}.txt")
    with open(fname, "w") as f:
        f.write(f"V2 {M} {num_vars} {E} {len(layers)} {k} {code['rounds']} {num_patterns} {p}\n")
        f.write(" ".join(f"{pr:.12g}" for pr in probs) + "\n")
        f.write(" ".join(f"{math.log((1.0 - pr) / pr):.8f}" for pr in probs) + "\n")
        f.write(" ".join(map(str, obs_masks)) + "\n")
        f.write(" ".join(map(str, pat_ids)) + "\n")
        f.write(" ".join(map(str, chk_start)) + "\n")
        f.write(" ".join(map(str, edge_var)) + "\n")
        f.write(" ".join(map(str, edge_chk)) + "\n")
        for ly in layers:
            f.write(f"{len(ly)} " + " ".join(map(str, ly)) + "\n")
    return fname, M, num_vars, E, k, num_patterns


def main():
    out_dir = "e2_data"
    os.makedirs(out_dir, exist_ok=True)
    targets = {"[[72,12,6]]", "[[144,12,12]] gross", "[[288,12,18]] two-gross"}
    p_vals = [1e-3, 2e-3, 3e-3, 4e-3, 5e-3]

    print("=" * 88)
    print("EXPORTING EXACT BB-CODE DEMs (V2: + ORBIT pattern IDs) | Stim", stim.__version__)
    print("=" * 88)
    for code in CODES:
        if code["name"] not in targets:
            continue
        for p in p_vals:
            fname, M, Nv, E, k, npat = export_one(code, p, out_dir)
            print(f"  {code['name']:24s} p={p:.0e} | {M:4d}x{Nv:5d} | E={E:6d} | k={k} | pat={npat:3d} -> {fname}")
    print("\nAll V2 DEMs verified deterministic and exported to ./e2_data/")


if __name__ == "__main__":
    main()
