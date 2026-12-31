# Reproducing ORBIT Results

This guide lets a reviewer verify the ZCU104 post-route hardware numbers, bit-true Verilator simulation, and Stim circuit-level LER/tail-latency sweeps.

## 1. Vivado Post-Route Synthesis & Implementation (ZCU104)

**Requirements:** AMD Xilinx Vivado `2025.2` (or compatible UltraScale+ release), part `xczu7ev-ffvc1156-2-e`.

From the repository root in the Vivado Tcl Shell:

```tcl
set_param general.maxThreads 8
source vivado/run_dual_v6_3b_m3_oms_fast.tcl
```

Outputs are written to `results/dual_v6_3b_m3_oms_fast_bb144/`:
- `timing_route_144.rpt` — expected `WNS = -0.234 ns` vs `250 MHz` constraint (**achieved `Fmax = 236.18 MHz`**), `WHS = +0.019 ns` (`0` hold fails)
- `util_route_144.rpt` — expected `156,603` CLB LUTs (`67.97%`), `54,440` FFs (`11.81%`), `40` RAMB36 (`12.82%`), `0` DSPs
- `power_route_144.rpt` — expected `1.984 W` total (`1.385 W` dynamic / `0.599 W` static, vectorless Medium confidence)
- `top3_paths_144.rpt` — top 3 critical paths (all inside `u_core0`)

Single-core champions run identically:
```tcl
source vivado/run_v6_3b_m3_oms_fast.tcl   ;# 235.96 MHz, 83,327 LUTs, 20 BRAM, 1.304 W
source vivado/run_v6_3b_m6_fast.tcl       ;# 223.61 MHz, 88,998 LUTs, 22 BRAM, 1.417 W
source vivado/run_v6_3b_250.tcl           ;# 241.78 MHz, 79,493 LUTs, 20 BRAM, 1.389 W
```

## 2. Verilator Bit-True RTL Verification

**Requirements:** Linux/WSL with `verilator` and `g++` (C++17). `graph_144.txt` is located at the repository root.

```bash
verilator --cc --exe --build -O2 -j 2 --Mdir obj_v6_3b_m3_oms_fast \
  -Wno-fatal -Irom \
  rtl/orbit_sram_sdp.sv rtl/orbit_core_v6_3b_m3_oms_fast.sv \
  tb/tb_profile_v6_3b_m3_oms_fast.cpp \
  -o sim_v6_3b_m3_oms_fast

./obj_v6_3b_m3_oms_fast/sim_v6_3b_m3_oms_fast graph_144.txt
```

**Note on `M6`:** `graph_144.txt` stores `frac_bits=1` LLRs (matching `M3`), so `tb/tb_profile_v6_3b_m6_fast.cpp` scales `lam0 × 2` inside the testbench. Use the Stim C++ sweep below for full BB144 `M6` LER and tail latency.

## 3. Stim Circuit-Level LER & Tail-Latency Sweeps

Pre-computed CSV outputs are already included in `sim_stim/` (`paper_ler_bb144.csv`, `paper_hist_bb144.csv`, `oms_ci_200k_p1e-03.csv`, `gate_5gnr_bb144.csv`, `dirty_skip_bb144.csv`).

### 3a. Regenerate BB144 DEM Input Files
```bash
pip install stim==1.16.0 numpy scipy
python scripts/export_e2_e3_dems.py
```
This exports the Stim circuit-level BB144 DEM text files (e.g., `dem_144_12_12_p1e-03.txt`, `p2e-03`, `p3e-03`) passed as `argv[1]` to the C++ binaries below.

### 3b. Compile & Run the C++ OpenMP Drivers (Linux / MSYS2)
```bash
cd sim_stim
g++ -O3 -std=c++17 -fopenmp -march=native orbit_oms_ci_omp.cpp -o orbit_oms_ci_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_paper_ler_omp.cpp -o orbit_paper_ler_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_5gnr_gate_omp.cpp -o orbit_5gnr_gate_omp
g++ -O3 -std=c++17 -fopenmp -march=native orbit_dirty_skip_omp.cpp -o orbit_dirty_skip_omp

# Example: reproduce 200K-shot p=0.001 CI confirmation (base vs oms_leg1)
./orbit_oms_ci_omp <path_to>/dem_144_12_12_p1e-03.txt --shots 200000 --csv oms_ci_200k_p1e-03.csv

# Example: run multi-p paper LER sweep (use --code, --max_shots, --pre_iter, --max_legs, --leg_iters)
./orbit_paper_ler_omp <path_to>/dem_144_12_12_p1e-03.txt --code bb144 --pre_iter 20 --max_legs 5 --leg_iters 20
```

See `RESULTS_FRONTIER.md` for the exact headline tables and the 13-layer (`936 / 72 = 13`) throughput formula.
