# ORBIT: Orbit-Folded, Layered Relay-BP Decoder for Bivariate Bicycle qLDPC Codes

Hardware-software co-design repository for **ORBIT**, a torus-symmetry-folded, layered Relay-BP decoder targeting IBM's bivariate bicycle (BB) qLDPC codes on AMD Zynq UltraScale+ (**ZCU104**, `xczu7ev-ffvc1156-2-e`) using **Vivado v2025.2**.

> **Start Here (Reviewer Guide):**  
> - **Full results, caveats & critical paths:** [`RESULTS_FRONTIER.md`](RESULTS_FRONTIER.md)  
> - **Exact reproduction commands (Vivado / Verilator / Stim):** [`REPRODUCE.md`](REPRODUCE.md)  
> - **Terminology:** `K_col` = color sub-layers per round (distinct from `C=2` 2-shot C-slow interleaving).  
> - **Current verification status (Dec 31, 2026):**  
>   - **RTL equivalence verified (Dec 31, 2026):** All three testbenches had stale `E3_ENT`/`E3_K`/`E3_VLD` ROM tables (`417/441`, `417/441`, `30/441` diffs vs. RTL). Syncing them from RTL yields **`660/660` shots exact (`conv=0, it=0, hard=0`)** on `orbit_core_v6_3b_m3_oms_fast` across `p = 0.001, 0.002, 0.003, 0.005` when `sp_both_quiet_c` is disabled. On **unmodified** RTL, `sp_both_quiet_c` (unmodeled in the C++ reference) causes `191/200` (`FAIL`, exit `1`) at `p = 0.001` with `200/200` convergence while saving `18.1%` cycles (`1,212.3` vs `1,481.0` cyc/shot).  
>   - Evaluated cores default to `WINDOW_MODE = 0` (sliding-window streaming mode is not enabled in these runs).  
>   - All `v6_3b` / dual-core timing runs are **out-of-context** (`250 MHz` constraint, no I/O delays) and reported at **achieved post-route `Fmax`**; only `v6_2_250` closes `250 MHz` (`WNS = +0.001 ns`, `0` failing EPs).  
>   - Power and energy numbers are **Vivado post-route vectorless estimates** (Medium confidence) until SAIF annotation and physical ZCU104 rail measurement.  
>   - **No dual-core Verilator testbench** is included yet; dual-core throughput is `2×` single-core scaled by achieved `Fmax`.

---

## Current Post-Route Frontier — BB144 (`[[144,12,12]]`, ZCU104 OOC)

All designs use `0` DSPs and `0` hold violations (`xczu7ev-ffvc1156-2-e`: `230,400` LUTs, `460,800` FFs, `312` BRAM36).

| Design | `Fmax` (`WNS` @ 250) | LUTs (%) | BRAM36 | Power (vec.) | Amort. Time / Energy* | Stim `p=1e-3` LER/r† |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| [`dual_v6_3b_m3_oms_fast`](rtl/orbit_dual_v6_3b_m3_oms_fast.sv) (2×) | **`236.18 MHz`** (`-0.234`) | `156,603` (`68.0%`) | `40` | `1.984 W` | **`0.197 µs`** / **`0.392 µJ`** (`5.07 M/s`) | `6.169e-05` (`oms_leg1`) |
| [`v6_3b_m3_oms_fast`](rtl/orbit_core_v6_3b_m3_oms_fast.sv) (1×) | `235.96 MHz` (`-0.238`) | `83,327` (`36.2%`) | **`20`** | **`1.304 W`** | `0.395 µs` / `0.515 µJ` (`2.53 M/s`) | `6.169e-05` (`-32.4%`) |
| [`v6_3b_m6_fast`](rtl/orbit_core_v6_3b_m6_fast.sv) (`M6`) | `223.61 MHz` (`-0.472`) | `88,998` (`38.6%`) | `22` | `1.417 W` | —‡ | **`5.794e-05`** (`p99.9=50`) |
| [`v6_3b_250`](rtl/orbit_core_v6_3b_250.sv) (`M3` base) | `241.78 MHz` (`-0.136`) | **`79,493`** (`34.5%`) | **`20`** | `1.389 W` | `0.395 µs` / `0.549 µJ` (`2.53 M/s`) | `9.130e-05` (`p99.9=120`) |
| [`v6_4_e6`](rtl/orbit_core_v6_4_e6.sv) (`E=6` ablat.) | `179.92 MHz` (`-1.558`) | `162,673` (`70.6%`) | `23` | `1.809 W` | `0.305 µs` / `0.551 µJ` (`3.28 M/s`) | — |

<sup>*Kernel-only **amortized time per Z-check layer** (`cyc_per_shot / 13 / (Fmax_MHz × N_cores)`, where `936 / 72 = 13` layers), **excluding** I/O load cycles (`>= 135` write cycles/shot in the TB). Actual wall-clock latency for a 2-shot pair at `236 MHz` and `p = 0.001` is `~10.3 µs` (`2,424.6` cycles). Power/energy use Vivado vectorless Medium-confidence estimates.</sup>  
<sup>†LER values come from the standalone C++ OpenMP Stim model (`sim_stim/oms_ci_200k_p1e-03.csv`, `200,000` shots each), **not** yet cross-checked shot-for-shot against RTL on identical Stim shots.</sup>  
<sup>‡`graph_144.txt` stores `frac_bits=1` LLRs (matching `M3`, not `M6`), so `tb_profile_v6_3b_m6_fast.cpp` scales `lam0 × 2`.</sup>

**Key findings:**
- **Dual-core beats wide single-core:** `2× E=3` (`dual_v6_3b_m3_oms_fast`) beats widening one core to `E=6` (`v6_4_e6`) by **`+56.26 MHz` (`+31.3%`)** in **`6,070` fewer LUTs** (`156,603` vs `162,673`), with all top 3 critical paths contained inside `u_core0`.
- **Two-regime `oms_leg1` (C++ Stim model):** `α = 0.75` round-to-nearest on `leg 0` and offset min-sum `max(m - 1, 0)` on `leg ≥ 1` reduces BB144 `p = 0.001` LER by **`-32.4%`** (`M3`) and **`-27.2%`** (`M6`) with non-overlapping 95% Wilson CIs (`200,000` shots each), and cuts `p99.9` tail iterations by **`-45.8%`** (`M3`) and **`-51.5%`** (`M6`).

---

## Repository Layout

```text
ORBIT_qLDPC_decoder/
├── README.md               # Frontier summary, caveats & navigation
├── RESULTS_FRONTIER.md     # Verified post-route, critical-path, and Stim CI tables
├── REPRODUCE.md            # Working Vivado, Verilator, and Stim reproduction commands
├── graph_144.txt           # BB144 factor graph input used by Verilator TBs (frac_bits=1)
├── rtl/                    # Synthesizable SystemVerilog RTL (0 DSPs); orbit_core_v1..v6_4_e6,
│                           #   orbit_dual_v6_3b_m3_oms_fast.sv, orbit_sram_sdp.sv, & local *.svh ROMs
├── rom/                    # Auto-generated exact torus shift ROM tables (SVH)
├── vivado/                 # ZCU104 OOC synthesis, post-route P&R, and SAIF Tcl flows
├── tb/                     # Verilator C++ TBs (fixed to fail with exit code 1) & xsim SV TBs
├── sim_stim/               # Latest BB144 Stim OpenMP drivers & verified CSVs (paper/200K CI/gates)
├── sim/                    # Earlier E2/E3 C++17 OpenMP engine (orbit_e2_e3_omp.cpp)
├── scripts/                # E1 Stim verifier, DEM exporter, ROM compilers, SAIF parsers, plotters
├── results/                # Post-route .rpt summaries (40 v*/dual_* dirs) & earlier E1–E3 CSV/JSON
└── figures/                # Publication-grade PNG figures
```

---

## Quick Reproduce

```tcl
# 1. Vivado 2025.2 OOC post-route (ZCU104) — 2× throughput/energy champion
set_param general.maxThreads 8
source vivado/run_dual_v6_3b_m3_oms_fast.tcl
```

```bash
# 2. Verilator testbench (exits 1 while sp_both_quiet_c mismatches remain)
verilator --cc --exe --build -O2 -j 2 --Mdir obj_v6_3b_m3_oms_fast \
  -Wno-fatal -Irtl \
  --top-module orbit_core_v6_3b_m3_oms_fast \
  rtl/orbit_sram_sdp.sv rtl/orbit_core_v6_3b_m3_oms_fast.sv \
  tb/tb_profile_v6_3b_m3_oms_fast.cpp -o sim_v6_3b_m3_oms_fast
./obj_v6_3b_m3_oms_fast/sim_v6_3b_m3_oms_fast 100 0.001
```

See [`REPRODUCE.md`](REPRODUCE.md) for single-core Tcl scripts, DEM export (`stim==1.16.0`), and OpenMP `sim_stim/` commands.

---

## Earlier Micro-Architecture Exploration (`E1`–`E6`)

The tables below document the initial `orbit_top_mem_param.sv` kernel exploration (`E1`–`E6`) that preceded the full BB144 `v1`–`v6_3b` / `dual_v6_3b_m3_oms_fast` architecture above.

### E1 — Exact Stim 1.16.0 DEM Structure & Orbit Verification (`p = 1e-3`)

| Code | Z-mem (`M × N`) | Patterns | Reduced `M` | Dep | Middle-round inputs/check |
| --- | --- | ---: | ---: | ---: | ---: |
| `[[72,12,6]]` | `252 × 2,232` | 62 | 246 | 6 | 35 |
| `[[90,8,10]]` | `495 × 4,590` | 102 | 491 | 4 | 35 |
| `[[108,8,10]]` | `594 × 5,508` | 102 | 590 | 4 | 35 |
| `[[144,12,12]]` gross | `936 × 8,784` | 122 | 930 | 6 | 35 |
| `[[288,12,18]]` two-gross | `2,736 × 26,208` | 182 | 2,730 | 6 | 35 |

### E2 / E3 — Earlier 200,704-Shot Sweep (`p = 1e-3`, `legs = 5 × 20`)

| Config | `[[144,12,12]]` LER/r (95% CI) | Mean iter | `[[288,12,18]]` LER/r (95% CI) | Mean iter |
| --- | --- | ---: | --- | ---: |
| `Flooding_float64` | `5.102e-03` (`5.012e-03`–`5.195e-03`) | 14.21 | `1.173e-02` (`1.162e-02`–`1.185e-02`) | 33.80 |
| `Layered_float64` | `3.119e-04` (`2.904e-04`–`3.351e-04`) | 2.71 | `6.807e-04` (`6.543e-04`–`7.082e-04`) | 4.72 |
| `Layered_int6.2.8_raw` | `1.766e-04` (`1.606e-04`–`1.942e-04`) | 3.24 | `6.082e-04` (`5.833e-04`–`6.343e-04`) | 6.46 |
| `Layered_int5.1.8_raw` | `3.290e-04` (`3.069e-04`–`3.528e-04`) | 3.79 | `9.268e-04` (`8.958e-04`–`9.588e-04`) | 8.02 |
| `Layered_int4.1.8_norm` | `2.952e-03` (`2.884e-03`–`3.022e-03`) | 10.27 | `9.523e-03` (`9.419e-03`–`9.628e-03`) | 27.76 |

### E4 — Early Micro-Kernel `E` Sweep (`[[144,12,12]]`, `5` BRAM, `0` DSPs)

| `E` | Stage | CLB LUTs | % ZCU104 | FFs | BRAM / DSP | `WNS` (ns) | `F_max` | Mean `µs/r` | 20-iter `µs/r` |
| --- | --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |
| 1 | Synth | 3,868 | 1.7% | 2,805 | 5 / 0 | +1.007 | ~334 MHz | 0.577 | 3.040 |
| 3 | Synth | 8,463 | 3.7% | 4,261 | 5 / 0 | +1.239 | ~362 MHz | 0.228 | 1.200 |
| 5 | Post-Route | 11,395 | 4.95% | 5,715 | 5 / 0 | +0.583 | 292.7 MHz | 0.130 | 0.683 |
| 7 | Synth | 14,544 | 6.3% | 7,176 | 5 / 0 | +1.247 | ~363 MHz | 0.121 | 0.640 |
| 12 | Post-Route | 18,379 | 8.0% | 10,817 | 5 / 0 | +0.139 | 259.0 MHz | 0.088 | 0.463 |
| 35 | Synth | 30,419 | 13.2% | 12,243 | 5 / 0 | -3.719 | ~129.6 MHz | 0.117 | 0.617 |

### E6 — Early Micro-Kernel Lane Scaling & `funcsim` SAIF Power (`E = 5`)

| Code (Lanes) | CLB LUTs (%) | FFs (%) | BRAM (%) | `WNS` (ns) | `F_max` | Vec Dyn / Tot | SAIF Dyn / Tot | Confidence (Matched) |
| --- | ---: | ---: | ---: | ---: | ---: | --- | --- | --- |
| `[[72,12,6]]` (36) | 5,246 (2.28%) | 2,884 (0.63%) | 2.5 (0.80%) | +0.973 | 330.4 MHz | 0.231 / 0.823 W | 0.176 / 0.769 W | High (50%, 4,971/10,029) |
| `[[144,12,12]]` (72) | 11,395 (4.95%) | 5,715 (1.24%) | 5.0 (1.60%) | +0.583 | 292.7 MHz | 0.497 / 1.092 W | 0.428 / 1.022 W | High (46%, 9,572/20,798) |
| `[[288,12,18]]` (144) | 28,944 (12.56%) | 11,373 (2.47%) | 20.0 (6.41%) | +0.106 | 256.8 MHz | 1.555 / 2.155 W | 1.145 / 1.743 W | High (49%, 23,835/48,746) |

*(Disclosure: all power numbers above are Vivado `funcsim` SAIF or vectorless estimates, not physical on-board ZCU104 rail measurements.)*
