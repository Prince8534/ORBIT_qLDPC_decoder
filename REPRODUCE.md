# Reproducing ORBIT Results

This guide lets a reviewer verify the ZCU104 out-of-context post-route reports, Verilator RTL simulation, and standalone C++ Stim LER/tail-latency sweeps.

## 1. Vivado Post-Route Synthesis & Implementation (ZCU104 OOC)

**Requirements:** AMD Xilinx Vivado `2025.2` (or compatible UltraScale+ release), part `xczu7ev-ffvc1156-2-e`.

From the repository root in the Vivado Tcl Shell:

```tcl
set_param general.maxThreads 8
source vivado/run_dual_v6_3b_m3_oms_fast.tcl
```

Outputs are written to `results/dual_v6_3b_m3_oms_fast_bb144/`:
- `timing_route_144.rpt` — `WNS = -0.234 ns` vs `250 MHz` OOC constraint (**achieved `Fmax = 236.18 MHz`**), `WHS = +0.019 ns` (`0` hold fails)
- `util_route_144.rpt` — `156,603` CLB LUTs (`67.97%`), `54,440` FFs (`11.81%`), `40` RAMB36 (`12.82%`), `0` DSPs
- `power_route_144.rpt` — `1.984 W` total (`1.385 W` dynamic / `0.599 W` static, **vectorless Medium confidence**)
- `top3_paths_144.rpt` — top 3 critical paths (all inside `u_core0`)

Single-core runs:
```tcl
source vivado/run_v6_3b_m3_oms_fast.tcl   ;# 235.96 MHz, 83,327 LUTs, 20 BRAM, 1.304 W (vec.)
source vivado/run_v6_3b_m6_fast.tcl       ;# 223.61 MHz, 88,998 LUTs, 22 BRAM, 1.417 W (vec.)
source vivado/run_v6_3b_250.tcl           ;# 241.78 MHz, 79,493 LUTs, 20 BRAM, 1.389 W (vec.)
```

## 2. Verilator RTL Verification

**Requirements:** Linux/WSL with `verilator` and `g++` (C++17). Run from the **repository root** (where `graph_144.txt` lives).

```bash
verilator --cc --exe --build -O2 -j 2 --Mdir obj_v6_3b_m3_oms_fast \
  -Wno-fatal -Irtl \
  --top-module orbit_core_v6_3b_m3_oms_fast \
  rtl/orbit_sram_sdp.sv rtl/orbit_core_v6_3b_m3_oms_fast.sv \
  tb/tb_profile_v6_3b_m3_oms_fast.cpp \
  -o sim_v6_3b_m3_oms_fast

# Usage: ./sim <n_pairs> [p_err] [graph_144.txt]
./obj_v6_3b_m3_oms_fast/sim_v6_3b_m3_oms_fast 100 0.001
```

**Expected current result (unmodified RTL, `sp_both_quiet_c` active):** Prints `FAIL | MM(conv=0,it=9,hard=15) | orbit_core_v6_3b_m3_oms_fast ... 191/200 SHOTS EXACT | p=0.0010 | conv=200/200 | ... 9 mismatched shots` and exits with **status `1`** (`p = 0.002`: `182/200`, `conv=200/200`; `p = 0.003`: `185/200`, `conv=197/200`). Convergence matches 100%; all diffs are due solely to the unmodeled `sp_both_quiet_c` sub-layer early exit.

**Algorithmic equivalence check (disabling `|| sp_both_quiet_c` in a temp copy):** With the synced `E3_ENT`/`E3_K`/`E3_VLD` ROM tables in `tb/tb_profile_v6_3b_*.cpp`, `orbit_core_v6_3b_m3_oms_fast` passes **`660/660` shots exact (`conv=0, it=0, hard=0`)** across `p = 0.001` (`200/200`), `p = 0.002` (`200/200`), `p = 0.003` (`200/200`), and `p = 0.005` (`60/60`).

**Note on `M6`:** `graph_144.txt` stores `frac_bits=1` LLRs (matching `M3`), so `tb/tb_profile_v6_3b_m6_fast.cpp` scales `lam0 × 2` inside the testbench.

**Note on error model:** The Verilator TB draws errors with a single uniform `p_err` per DEM column (not circuit-level Stim probabilities). Use Section 3 for the Stim circuit-level sweeps.

## 3. Standalone C++ Stim Circuit-Level LER & Tail-Latency Sweeps

Pre-computed CSV outputs are included in `sim_stim/` (`paper_ler_bb144.csv`, `paper_hist_bb144.csv`, `oms_ci_200k_p1e-03.csv`, `gate_5gnr_bb144.csv`, `dirty_skip_bb144.csv`).

### 3a. Regenerate BB144 DEM Input Files
```bash
pip install stim==1.16.0 numpy scipy
python scripts/export_e2_e3_dems.py
```

### 3b. Compile & Run the C++ OpenMP Drivers (Linux / MSYS2)
```bash
cd sim_stim
g++ -O3 -std=c++17 -fopenmp -march=native orbit_oms_ci_omp.cpp -o orbit_oms_ci_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_paper_ler_omp.cpp -o orbit_paper_ler_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_5gnr_gate_omp.cpp -o orbit_5gnr_gate_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_dirty_skip_omp.cpp -o orbit_dirty_skip_omp

# Example: reproduce 200K-shot p=0.001 CI confirmation (base vs oms_leg1)
./orbit_oms_ci_omp <path_to>/dem_144_12_12_p1e-03.txt --shots 200000 --csv oms_ci_200k_p1e-03.csv

# Example: multi-p paper LER sweep
./orbit_paper_ler_omp <path_to>/dem_144_12_12_p1e-03.txt --code bb144 --pre_iter 20 --max_legs 5 --leg_iters 20
```

See `RESULTS_FRONTIER.md` for the exact tables, caveats, and 13-layer (`936 / 72 = 13`) amortized-time formula.
