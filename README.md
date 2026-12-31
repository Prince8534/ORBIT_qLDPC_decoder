# ORBIT: Orbit-Folded, Layered, Streaming Relay-BP Decoder for Bivariate Bicycle qLDPC Codes

Hardware-software co-design repository for **ORBIT**, a torus-symmetry-folded, layered, streaming Relay-BP decoder targeting IBM's bivariate bicycle (BB) qLDPC codes on AMD Zynq UltraScale+ (`ZCU104`, `xczu7ev-ffvc1156-2-e`) and future ASIC implementation.

## Repository Layout

```
orbit_qldpc_decoder/
├── scripts/        # E1 Stim verifier, ORBIT ROM compiler, SAIF power parser, plotters
├── sim/            # Multi-core C++17 OpenMP E2/E3 Monte Carlo engine (orbit_e2_e3_omp.cpp)
├── rtl/            # Synthesizable SystemVerilog RTL (Verilator lint-clean, 0 DSPs)
│   ├── cyclic_shifter_2d.sv
│   ├── check_node_unit_pipe.sv
│   ├── error_node_lane.sv
│   ├── orbit_top_mem_param.sv   # Code-parameterized core (36 / 72 / 144 lanes)
│   └── orbit_top_mem_wrap.sv    # Packed-port wrapper for post-route funcsim SAIF
├── rom/            # Auto-generated exact torus shift ROM tables (JSON + SVH)
├── vivado/         # ZCU104 micro-synth, E4/E6 P&R, and High-conf funcsim SAIF Tcl flows
├── tb/             # Verilator C++ & Vivado xsim SystemVerilog testbenches
├── results/        # Verified E1 JSON & E2/E3 CSV outputs
└── figures/        # Publication-grade PNG figures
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

### E4 — ZCU104 Vivado `E` Sweep (`[[144,12,12]]` gross, 5 BRAM, 0 DSPs, 250 MHz Target)

| `E` | Stage | CLB LUTs | % ZCU104 | FFs | BRAM / DSP | WNS (ns) | `F_max` | Mean µs/r | 20-iter µs/r |
| :---: | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `1` | Synth | `3,868` | `1.7%` | `2,805` | `5` / `0` | `+1.007` | \~334 MHz | `0.577` | `3.040` |
| `3` | Synth | `8,463` | `3.7%` | `4,261` | `5` / `0` | `+1.239` | \~362 MHz | `0.228` | `1.200` |
| **`5`** | **Post-Route** | **`11,395`** | **`4.95%`** | **`5,715`** | **`5` / `0`** | **`+0.583`** | **`292.7 MHz`** | **`0.130`** | **`0.683`** |
| `7` | Synth | `14,544` | `6.3%` | `7,176` | `5` / `0` | `+1.247` | \~363 MHz | `0.121` | `0.640` |
| **`12`** | **Post-Route** | **`18,379`** | **`8.0%`** | **`10,817`** | **`5` / `0`** | **`+0.139`** | **`259.0 MHz`** | **`0.088`** | **`0.463`** |
| `35` | Synth | `30,419` | `13.2%` | `12,243` | `5` / `0` | `-3.719` | \~129.6 MHz | `0.117` | `0.617` |

### E6 — Post-Route Lane Scaling & High-Confidence `funcsim` SAIF Power (`E = 5`, ZCU104, 0 DSPs)

| Code (Lanes) | CLB LUTs (%) | FFs (%) | BRAM (%) | WNS (ns) | `F_max` | Vec Dyn / Tot | **SAIF Dyn / Tot** | Confidence (Matched) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `[[72,12,6]]` (36) | `5,246` (`2.28%`) | `2,884` (`0.63%`) | `2.5` (`0.80%`) | `+0.973` | `330.4 MHz` | `0.231 / 0.823 W` | **`0.176 / 0.769 W`** | **High** (`50%`, 4,971/10,029) |
| `[[144,12,12]]` (72) | `11,395` (`4.95%`) | `5,715` (`1.24%`) | `5.0` (`1.60%`) | `+0.583` | `292.7 MHz` | `0.497 / 1.092 W` | **`0.428 / 1.022 W`** | **High** (`46%`, 9,572/20,798) |
| `[[288,12,18]]` (144) | `28,944` (`12.56%`) | `11,373` (`2.47%`) | `20.0` (`6.41%`) | `+0.106` | `256.8 MHz` | `1.555 / 2.155 W` | **`1.145 / 1.743 W`** | **High** (`49%`, 23,835/48,746) |

* **Two-gross `[[288,12,18]]` latency:** `180` cyc/it at `256.8 MHz` (`mean_iter = 8.024` at `p = 1e-3`, `int5.1.8`) → **`0.312 µs/round` mean** / **`0.779 µs/round` at 20 iterations**.
* **Power savings vs. published baselines:** IBM Relay-BP (`XCVU19P`) = `2.1M LUTs`, `58 W`, `0.040 µs/r`; GARI 8-FPGA real-time = `3.1M LUTs`, `0.596 µs/r`. On `funcsim` SAIF, ORBIT uses **`56.8×` less total power** on gross (`1.022 W`) and **`33.3×` less** on two-gross (`1.743 W`).
* **Disclosure:** Power numbers above are **post-route Vivado `funcsim` SAIF estimates (`High` confidence, `46–50%` matched nets)**; physical on-board ZCU104 rail measurement is scheduled once the board arrives.

## Quick Reproduce

```powershell
# 1. Structure verification (Stim 1.16.0)
python scripts/run_e1_dem_structure.py

# 2. High-confidence post-route funcsim SAIF power (Vivado Tcl Shell)
source vivado/run_zcu104_e6_funcsim_saif.tcl

# 3. Parse vectorless vs SAIF power table
python scripts/parse_saif_funcsim_power.py
```