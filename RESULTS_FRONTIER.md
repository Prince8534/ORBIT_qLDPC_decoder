# ORBIT qLDPC Decoder — Results Frontier & Known Caveats (BB144 / ZCU104)

**Target:** `[[144,12,12]]` (BB144, gross code), AMD Xilinx ZCU104 (`xczu7ev-ffvc1156-2-e`: `230,400` LUTs, `460,800` FFs, `312` BRAM36 tiles, `1,728` DSPs).  
**Tool:** Vivado `v2025.2` (out-of-context post-route, no I/O delays, `set_param general.maxThreads 8`), `0` DSPs, `0` hold violations across all designs.  
**Terminology:** `K_col` = color sub-layers per round (distinct from `C=2` 2-shot C-slow interleaving).  
**Timing-closure note:** All runs use a `250 MHz` (`4.000 ns`) OOC target clock constraint and are reported at **achieved post-route `Fmax = 1000 / (4.000 - WNS)`**. Only `v6_2_250` closes `250 MHz` (`WNS = +0.001 ns`, `0` failing endpoints).  
**Power note:** All power and energy values in Section 1 are **Vivado post-route vectorless estimates (Medium confidence)** until SAIF annotation and physical ZCU104 rail measurement.

## 1. ZCU104 Out-of-Context Post-Route Frontier

| Metric | `v6_m3` (Fallback) | `v6_2_250` | `v6_3b_250` (`M3` base) | `v6_3b_m3_oms_fast` (1×) | **`dual_v6_3b_m3_oms_fast` (2×)** | `v6_3b_m6_fast` (`M6`) | `v6_3c_250` (Discard) | `v6_4_e6` (Abandon) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Achieved `Fmax` (MHz)** | `224.27` | **`250.06`** | `241.78` | `235.96` | **`236.18`** | `223.61` | `228.05` | `179.92` |
| **`WNS` vs 250 MHz (ns)** | `-0.459` | **`+0.001`** | `-0.136` | `-0.238` | **`-0.234`** | `-0.472` | `-0.385` | `-1.558` |
| **TNS (ns)** | `-2,496.90` | **`0.000`** | `-36.80` | `-239.030` | **`-150.054`** | `-3,137.796` | `-615.187` | `-55,038.746` |
| **Failing / Total EPs** | `15,927` | **`0 / 115,080`** | `975 / 105,953` | `2,815 / 105,515` | `2,390 / 211,163` | `18,997 / 118,698` | `4,693 / 111,212` | `90,054 / 169,106` |
| **WHS Hold (ns)** | `+0.028` | `+0.016` | `+0.020` | `+0.019` | `+0.019` | `+0.020` | `+0.010` | `+0.010` |
| **CLB LUTs (% of 230.4K)** | `82,878` (`35.97%`) | `81,016` (`35.16%`) | **`79,493`** (`34.50%`) | `83,327` (`36.17%`) | **`156,603`** (`67.97%`) | `88,998` (`38.63%`) | `84,540` (`36.69%`) | `162,673` (`70.60%`) |
| **LUT Logic / LUTRAM** | `74,762 / 8,116` | `72,900 / 8,116` | `71,733 / 7,760` | `75,567 / 7,760` | `141,083 / 15,520` | `80,250 / 8,748` | `76,780 / 7,760` | `154,193 / 8,480` |
| **FFs (% of 460.8K)** | `28,612` (`6.21%`) | `29,852` (`6.48%`) | `27,413` (`5.95%`) | **`27,194`** (`5.90%`) | `54,440` (`11.81%`) | `30,350` (`6.59%`) | `29,565` (`6.42%`) | `43,325` (`9.40%`) |
| **RAMB36 / RAMB18** | `32 / 0` (`10.26%`) | `32 / 0` (`10.26%`) | **`20 / 0`** (`6.41%`) | **`20 / 0`** (`6.41%`) | **`40 / 0`** (`12.82%`) | `22 / 0` (`7.05%`) | `20 / 0` (`6.41%`) | `23 / 0` (`7.37%`) |
| **Power (vec., Dyn/Stat)** | `1.385 W` (`0.789/0.596`) | `1.372 W` (`0.776/0.596`) | `1.389 W` (`0.793/0.596`) | **`1.304 W`** (`0.708/0.596`) | **`1.984 W`** (`1.385/0.599`) | `1.417 W` (`0.821/0.596`) | `1.439 W` (`0.843/0.596`) | `1.809 W` (`1.211/0.598`) |
| **100-Pair cyc/shot (kernel only)** | `1,478.5` | `1,227.1` | `1,241.2` | `1,212.3` | `1,212.3` (projected/core) | —† | `1,241.2` | `712.8` |
| **Kernel Thr (`M rnd/s`)*** | `1.97` | `2.65` | `2.53` | `2.53` | **`5.07`** | —† | `2.39` | `3.28` |
| **Amort. Time / Energy (`/rnd`)*** | `0.507 µs` / `0.702 µJ` | `0.377 µs` / `0.518 µJ` | `0.395 µs` / `0.549 µJ` | `0.395 µs` / `0.515 µJ` | **`0.197 µs` / `0.392 µJ`** | —† | `0.419 µs` / `0.602 µJ` | `0.305 µs` / `0.551 µJ` |

### Exact Throughput, Amortized-Time & Verification Caveats (`*`)
- **Kernel-only cycles (I/O excluded):** Cycle counts come from the single-core Verilator TB (`100` pairs, uniform `p = 0.001` per DEM column) and **exclude** loading syndromes and gammas (`>= 135` write cycles/shot). Dual-core throughput scales single-core by `2×` (no dual-core TB yet).
- **13-layer BB144 denominator:** BB144 has `M = 936` Z-check detectors across `72` checks per layer → **`13` Z-check layers** (`936 / 72 = 13`: `12` syndrome rounds + `1` final readout round).
- **Amortized time per layer/round** (NOT single-shot latency): `amort_us = (cyc_per_shot / 13) / (Fmax_MHz × N_cores)`, `thr_Mrnd_s = 1 / amort_us`, `energy_uJ = Total_Power_W × amort_us`. A single 2-shot pair takes `~10.3 µs` on average at `236 MHz` and `p = 0.001` (`2,424.6` cycles).
- **RTL vs reference-model status (NOT claimed bit-true):**
  - `v6_m3` passes `200/200` at `p = 0.001`.
  - **Stale TB ROM fix (Dec 31, 2026):** All three testbenches (`tb_profile_v6_3b_{250,m3_oms_fast,m6_fast}.cpp`) carried stale `E3_ENT`/`E3_K`/`E3_VLD` schedules (`417/441`, `417/441`, `30/441` diffs vs. RTL), which altered `Q_ACC=7` saturation order (especially under `oms_leg1` reaching `±14` vs `0.75×15 = ±11`). All three testbenches are now synced verbatim to the RTL ROMs.
  - **No-EE equivalence (`660/660` exact, zero RTL bugs):** With `|| sp_both_quiet_c` disabled in a temp copy of `orbit_core_v6_3b_m3_oms_fast.sv`, the synced TB passes **`200/200`** at `p = 0.001` (`1,481.0` cyc/shot), **`200/200`** at `p = 0.002` (`2,557.9` cyc/shot), **`200/200`** at `p = 0.003` (`5,697.0` cyc/shot, `197/200` conv), and **`60/60`** at `p = 0.005` (`22,585.9` cyc/shot, `47/60` conv) — **`conv=0, it=0, hard=0`**.
  - **Unmodified RTL (`sp_both_quiet_c` active):** `sp_both_quiet_c` (lines 493–495 & 3179) stops an iteration early once both slots hit zero syndrome at `sp_sl_r >= 1`, saving **`18.1%` cycles** at `p = 0.001` (`1,212.3` vs `1,481.0`), **`16.8%`** at `p = 0.002` (`2,129.1` vs `2,557.9`), and **`9.3%`** at `p = 0.003` (`5,166.0` vs `5,697.0`). Because the C++ reference does not model this mid-iteration stop, unmodified RTL reports `191/200` (`p=0.001`, `conv=200/200`), `182/200` (`p=0.002`, `conv=200/200`), and `185/200` (`p=0.003`, `conv=197/200`) with exit code `1`.
- **Window mode:** `WINDOW_MODE = 0` by default in the evaluated cores.
- `†` `graph_144.txt` stores `frac_bits=1` LLRs (matching `M3`, not `M6`), so `tb_profile_v6_3b_m6_fast.cpp` scales `lam0 × 2`; rely on the standalone C++ Stim sweep in `sim_stim/` for `M6` LER and tail latency.

### Key Scaling Finding (`dual_v6_3b_m3_oms_fast` vs `v6_4_e6`)
- Replicating **2× `E=3`** cores achieves **`+56.26 MHz` (`+31.3%`)** higher `Fmax`, **`6,070` fewer LUTs**, and **`-1.324 ns` better WNS** than widening a single core to `E=6` (`v6_4_e6`).
- Compared to `2×` single-core `v6_3b_m3_oms_fast`: **`-10,051` LUTs (`-6.03%`)**, **`+0.22 MHz`**, **`1.52×` total vectorless power** for **`2.00×` projected throughput** (`-24.0%` energy/round).
- All top 3 critical paths of `dual_v6_3b_m3_oms_fast` remain strictly inside `u_core0` (zero cross-core paths):
  1. `u_core0/u_sp_meta/rdata_reg[31]/C -> u_core0/gen_mbanks[0].u_marg_b2/rdata_reg[196]/D` (`-0.234 ns`)
  2. `u_core0/gen_pipe_e[0].gen_pipe_p[24].g_cval_r_reg[0][24][2]/C -> u_core0/c2v_meta_wdata_r_reg[341]/D` (`-0.215 ns`)
  3. `u_core0/gen_pipe_e[0].gen_pipe_p[34].g_mval_r_reg[0][34][0]/C -> u_core0/c2v_meta_wdata_r_reg[480]/D` (`-0.213 ns`)

## 2. Standalone C++ Stim Circuit-Level BB144 LER & Tail Latency (`M=936, N=8,784, E=30,672, rounds=12, k=12`)

*(Measured in the C++ OpenMP Stim model — not yet cross-checked against RTL on identical Stim shots.)*

### Focused 200K-Shot `p = 0.001` Confirmation (`sim_stim/oms_ci_200k_p1e-03.csv`)
| Precision / Algo | Shots | Errors | `LER / round` | 95% Wilson CI | Mean Iter | Mean Legs | `p50 / p90 / p99 / p99.9` |
| --- | ---: | ---: | ---: | --- | ---: | ---: | --- |
| `M3_m15_q7` `base` | `200,000` | `219` | `9.130e-05` | `[7.998e-05, 1.042e-04]` | `2.821` | `0.031` | `2 / 4 / 21 / 120` |
| **`M3_m15_q7` `oms_leg1`** | **`200,000`** | **`148` (`-32.4%`)** | **`6.169e-05`** | **`[5.252e-05, 7.246e-05]`** | **`2.794`** | `0.030` | **`2 / 4 / 21 / 65` (`-45.8%`)** |
| `M6_m31_q8` `base` | `200,000` | `191` | `7.962e-05` | `[6.910e-05, 9.174e-05]` | `2.547` | `0.017` | `2 / 3 / 21 / 103` |
| **`M6_m31_q8` `oms_leg1`** | **`200,000`** | **`139` (`-27.2%`)** | **`5.794e-05`** | **`[4.907e-05, 6.840e-05]`** | **`2.499`** | `0.015` | **`2 / 3 / 21 / 50` (`-51.5%`)** |

**`oms_leg1`:** `leg 0` uses `α = 0.75` (round-to-nearest); `leg ≥ 1` uses offset min-sum `max(m - 1, 0)`. Both `M3` and `M6` show completely non-overlapping 95% Wilson CIs vs `base`.

### Apples-to-Apples Multi-`p` Sweep (`sim_stim/paper_ler_bb144.csv`, `pre=20, legs=5×20`)
- **`p = 0.001`:** `Flooding_f64` (`100K`) `8.004e-05`, `Layered_f64` (`100K`) `6.085e-05`, `M0_base` (`77,824`) `1.082e-04`, `M3_rndboth` (`98,304`) `8.651e-05`, `M6_rndboth` (`100K`) `6.836e-05`.
- **`p = 0.002` (`24,576`):** `Layered_f64` `1.061e-03`, `M6` `1.140e-03`, `M3` `1.370e-03`, `Flooding_f64` `1.429e-03`, `M0` `1.829e-03`.
- **`p = 0.003` (`16,384`):** `M3` `7.576e-03`, `Layered_f64` `7.615e-03`, `M6` `7.714e-03`, `Flooding_f64` `8.913e-03`, `M0` `9.634e-03`.
