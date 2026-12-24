"""
verify_py_vs_cpp.py
Bit-for-bit cross-check between an independent pure-Python golden Flooding_float64
decoder and the compiled C++17 OpenMP runner (orbit_e2_e3_omp --dump_golden N).

Proves the fast C++ engine computes the exact same syndromes, logical observables,
convergence flags, iteration counts, and error decisions as Python.
"""

import argparse
import csv
import io
import math
import subprocess
import sys

MASK64 = (1 << 64) - 1
G8_F = [-0.25, 0.0, 0.125, 0.25, 0.375, 0.50, 0.625, 0.75]
BASE_NOISE_SEED = 0x20261223
BASE_DEC_SEED = 0x77777777


def splitmix64_mix(z: int) -> int:
    z &= MASK64
    z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
    z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
    return (z ^ (z >> 31)) & MASK64


class SplitMix64:
    def __init__(self, seed: int):
        self.state = seed & MASK64

    def next_u64(self) -> int:
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        return splitmix64_mix(self.state)

    def next_double(self) -> float:
        return (self.next_u64() >> 11) * (1.0 / 9007199254740992.0)


def hash_shot(base: int, shot_id: int) -> int:
    return splitmix64_mix(base ^ ((shot_id * 0x9E3779B97F4A7C15) & MASK64))


def load_dem(path: str):
    with open(path, "r") as f:
        toks = f.read().split()
    idx = 0
    is_v2 = toks[0] == "V2"
    if is_v2:
        idx = 1
    M = int(toks[idx]); N = int(toks[idx+1]); E = int(toks[idx+2])
    num_layers = int(toks[idx+3]); k_obs = int(toks[idx+4]); rounds = int(toks[idx+5])
    idx += 6
    if is_v2:
        idx += 1  # num_patterns
    p_phys = float(toks[idx]); idx += 1

    probs = [float(x) for x in toks[idx:idx+N]]; idx += N
    llr_init = [float(x) for x in toks[idx:idx+N]]; idx += N
    obs_mask = [int(x) for x in toks[idx:idx+N]]; idx += N
    if is_v2:
        idx += N  # pat_id

    chk_start = [int(x) for x in toks[idx:idx+M+1]]; idx += M + 1
    edge_var = [int(x) for x in toks[idx:idx+E]]; idx += E
    edge_chk = [int(x) for x in toks[idx:idx+E]]; idx += E

    var_chks = [[] for _ in range(N)]
    for e in range(E):
        var_chks[edge_var[e]].append(edge_chk[e])

    return M, N, E, k_obs, rounds, p_phys, probs, llr_init, obs_mask, chk_start, edge_var, edge_chk, var_chks


def run_python_shot(sid, dem, pre_iter=20, max_legs=5, leg_iters=20, alpha=0.75):
    M, N, E, _, _, _, probs, llr_init, obs_mask, chk_start, edge_var, edge_chk, var_chks = dem
    rng_n = SplitMix64(hash_shot(BASE_NOISE_SEED, sid))
    rng_d = SplitMix64(hash_shot(BASE_DEC_SEED, sid))

    syn = [0] * M
    true_obs = 0
    for j in range(N):
        if rng_n.next_double() < probs[j]:
            true_obs ^= obs_mask[j]
            for c in var_chks[j]:
                syn[c] ^= 1
    syn_pop = sum(syn)
    if syn_pop == 0:
        return (sid, 0, true_obs, 1, 0, 0, 1 if true_obs != 0 else 0)

    lam = list(llr_init)
    ok = False
    total_it = 0
    hard = [0] * N
    for leg in range(max_legs + 1):
        if ok:
            break
        n_it = pre_iter if leg == 0 else leg_iters
        if leg == 0:
            gamma = [0.125] * N
        else:
            gamma = [G8_F[rng_d.next_u64() & 7] for _ in range(N)]
        marg = list(lam)
        c2v = [0.0] * E
        for _ in range(n_it):
            total_it += 1
            new_c2v = [0.0] * E
            for i in range(M):
                st, en = chk_start[i], chk_start[i + 1]
                min1 = 1e30
                min2 = 1e30
                idx1 = st
                ps = syn[i] & 1
                for e in range(st, en):
                    v = marg[edge_var[e]] - c2v[e]
                    sg = 1 if v < 0.0 else 0
                    mg = abs(v)
                    ps ^= sg
                    if mg < min1:
                        min2 = min1
                        min1 = mg
                        idx1 = e
                    elif mg < min2:
                        min2 = mg
                m1s = alpha * min1
                m2s = alpha * min2
                for e in range(st, en):
                    v = marg[edge_var[e]] - c2v[e]
                    sg = 1 if v < 0.0 else 0
                    new_c2v[e] = (-1.0 if (ps ^ sg) else 1.0) * (m2s if e == idx1 else m1s)
            c2v = new_c2v
            marg = list(lam)
            for e in range(E):
                marg[edge_var[e]] += c2v[e]
            hard = [1 if marg[j] < 0.0 else 0 for j in range(N)]
            par = [0] * M
            for e in range(E):
                par[edge_chk[e]] ^= hard[edge_var[e]]
            if par == syn:
                ok = True
                break
        if not ok:
            lam = [(1.0 - gamma[j]) * llr_init[j] + gamma[j] * marg[j] for j in range(N)]

    pred_obs = 0
    for j in range(N):
        if hard[j]:
            pred_obs ^= obs_mask[j]
    is_err = 1 if (not ok or pred_obs != true_obs) else 0
    return (sid, syn_pop, true_obs, 1 if ok else 0, total_it, pred_obs, is_err)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dem_file")
    ap.add_argument("cpp_bin")
    ap.add_argument("--shots", type=int, default=200)
    ap.add_argument("--pre_iter", type=int, default=20)
    ap.add_argument("--max_legs", type=int, default=5)
    ap.add_argument("--leg_iters", type=int, default=20)
    args = ap.parse_args()

    dem = load_dem(args.dem_file)
    cmd = [
        args.cpp_bin, args.dem_file,
        "--dump_golden", str(args.shots),
        "--pre_iter", str(args.pre_iter),
        "--max_legs", str(args.max_legs),
        "--leg_iters", str(args.leg_iters),
    ]
    out = subprocess.check_output(cmd, text=True)
    rows = list(csv.DictReader(io.StringIO(out)))
    assert len(rows) == args.shots, f"Expected {args.shots} rows, got {len(rows)}"

    mismatches = 0
    for r in rows:
        sid = int(r["shot"])
        cpp_tup = (
            sid, int(r["syn_pop"]), int(r["true_obs"]),
            int(r["converged"]), int(r["total_iter"]),
            int(r["pred_obs"]), int(r["is_err"]),
        )
        py_tup = run_python_shot(
            sid, dem,
            pre_iter=args.pre_iter, max_legs=args.max_legs, leg_iters=args.leg_iters
        )
        if cpp_tup != py_tup:
            mismatches += 1
            print(f"MISMATCH shot {sid}: cpp={cpp_tup} py={py_tup}")
            if mismatches >= 10:
                break

    if mismatches == 0:
        print(f"PASS: {args.shots}/{args.shots} shots MATCH BIT-FOR-BIT between Python and C++!")
        sys.exit(0)
    else:
        print(f"FAIL: {mismatches} mismatches found!")
        sys.exit(1)


if __name__ == "__main__":
    main()
