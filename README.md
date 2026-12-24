# ORBIT: Orbit-Folded, Layered, Streaming Relay-BP Decoder for Bivariate Bicycle qLDPC Codes

Hardware-software co-design repository for **ORBIT**, a torus-symmetry-folded, layered, streaming Relay-BP decoder targeting IBM's bivariate bicycle (BB) qLDPC codes on AMD Zynq UltraScale+ (`ZCU104`, `xczu7ev-ffvc1156-2-e`) and future ASIC implementation.

## Repository Layout

```
orbit_qldpc_decoder/
├── scripts/        # E1 Stim verifier, ORBIT ROM compiler, V2 DEM exporter, golden checker, plotter
├── sim/            # Multi-core C++17 OpenMP E2/E3 Monte Carlo engine (orbit_e2_e3_omp.cpp)
├── rtl/            # Synthesizable SystemVerilog RTL (Verilator lint-clean, 0 DSPs)
├── rom/            # Auto-generated exact torus shift ROM tables (JSON + SVH)
├── vivado/         # ZCU104 micro-synth, E4 structural P&R, and full E={1,3,5,7,12,35} sweep Tcl
├── tb/             # Verilator C++ self-checking testbenches
├── results/        # Verified E1 JSON & E2/E3 CSV outputs
└── figures/        # Generated publication-grade PNG figures
```

## Verified Results Summary

### E1 — Exact Stim 1.16.0 DEM Structure & Orbit Verification (`p = 1e-3`)
All 5 Bravyi et al. (Nature 2024) BB codes verified with **0 cyclic shift violations** and exact GF(2) rank proof (`rank(H_Z) = l·m − k/2`, explaining `k/2` dependent final-round detectors):

| Code | Z-mem (`M × N`) | Patterns | Reduced `M` | Dep | Middle-round inputs/check |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `[[72,12,6]]` | `252 × 2,232` | `62` | `246` | `6` | `35` |
| `[[90,8,10]]` | `495 × 4,590` | `102` | `491` | `4` | `35` |
| `[[108,8,10]]` | `594 × 5,508` | `102` | `590` | `4` | `35` |
| `[[144,12,12]]` gross | `936 × 8,784` | `122` | `930` | `6` | `35` |
| `[[288,12,18]]` two-gross | `2,736 × 26,208` | `182` | `2,730` | `6` | `35` |

### E2 / E3 — 200,704 Shots/Config (`p = 1e-3`, `legs = 5 × 20`, Bit-Exact Py↔C++ Verified 200/200)

| Config | `[[144,12,12]]` LER/r (95% CI) | Mean iter | `[[288,12,18]]` LER/r (95% CI) | Mean iter |
| :--- | :--- | :---: | :--- | :---: |
| `Flooding_float64` | `5.102e-03` (`5.012e-03`–`5.195e-03`) | `14.21` | `1.173e-02` (`1.162e-02`–`1.185e-02`) | `33.80` |
| `Layered_float64` | `3.119e-04` (`2.904e-04`–`3.351e-04`) | `2.71` | `6.807e-04` (`6.543e-04`–`7.082e-04`) | `4.72` |
| `Layered_int6.2.8_raw` | **`1.766e-04`** (`1.606e-04`–`1.942e-04`) | `3.24` | **`6.082e-04`** (`5.833e-04`–`6.343e-04`) | `6.46` |
| `Layered_int5.1.8_raw` | `3.290e-04` (`3.069e-04`–`3.528e-04`) | `3.79` | `9.268e-04` (`8.958e-04`–`9.588e-04`) | `8.02` |
| `Layered_int4.1.8_norm` | `2.952e-03` (`2.884e-03`–`3.022e-03`) | `10.27` | `9.523e-03` (`9.419e-03`–`9.628e-03`) | `27.76` |

### E4 — ZCU104 Vivado Sweep (`orbit_top_mem`, Exact Gross ROM + 5 BRAM + 0 DSPs, 250 MHz Target)

| `E` | Stage | CLB LUTs | % ZCU104 | FFs | BRAM / DSP | WNS (ns) | `F_max` | Mean µs/r | 20-iter µs/r |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `1` | Synth | `3,868` | `1.7%` | `2,805` | `5` / `0` | `+1.007` | ~334 MHz | `0.577` | `3.040` |
| `3` | Synth | `8,463` | `3.7%` | `4,261` | `5` / `0` | `+1.239` | ~362 MHz | `0.228` | `1.200` |
| **`5`** | **Post-Route** | **`11,395`** | **`4.9%`** | **`5,715`** | **`5` / `0`** | **`+0.583`** | **`292.7 MHz`** | **`0.130`** | **`0.683`** |
| `7` | Synth | `14,544` | `6.3%` | `7,176` | `5` / `0` | `+1.247` | ~363 MHz | `0.121` | `0.640` |
| **`12`** | **Post-Route** | **`18,379`** | **`8.0%`** | **`10,817`** | **`5` / `0`** | **`+0.139`** | **`259.0 MHz`** | **`0.088`** | **`0.463`** |
| `35` | Synth | `30,419` | `13.2%` | `12,243` | `5` / `0` | `-3.719` | ~129.6 MHz | `0.117` | `0.617` |

*(Published baselines: IBM Relay-BP XCVU19P = `2.1M LUTs`, `0.040 µs/r`; GARI 1 core = `122K LUTs`, `1.200 µs/r`; GARI 8-FPGA real-time = `3.1M LUTs`, `0.596 µs/r`.)*

## Quick Reproduce

```bash
# 1. Structure check (Stim 1.16.0)
python3 scripts/run_e1_dem_structure.py

# 2. Export V2 DEMs + compile OpenMP C++17 runner
python3 scripts/export_e2_e3_dems.py
g++ -O3 -std=c++17 -fopenmp -Wall -Wextra sim/orbit_e2_e3_omp.cpp -o orbit_e2_e3_omp
python3 scripts/verify_py_vs_cpp.py e2_data/dem_72_12_6_p3e-03.txt ./orbit_e2_e3_omp --shots 200

# 3. Vivado ZCU104 full E={1,3,5,7,12,35} sweep (in Vivado Tcl Shell)
#    (copy rom/orbit_rom_144_12_12_mid.svh + rtl/*.sv into working dir)
source vivado/run_zcu104_e4_full_sweep.tcl
```

## Current Scope & Next Milestones
- Complete: **E1**, **E2** (200,704 shots/pt on `144` & `288`), **E3** (fair quantization, `gamma` width & sharing, legs ON/OFF), **Step 1 ROM compiler**, **E4 ZCU104 `E={1,3,5,7,12,35}` sweep + post-route `E=5` & `E=12`**.
- Remaining: Full `10^5`-window bit-true RTL↔Python verification, ZCU104 on-board ILA + SAIF power, Stage A/B reconciliation (Lab PC), GPDK045 ASIC (Genus/Innovus, E5), and hardware lane scaling (`36 → 72 → 144`, E6).
