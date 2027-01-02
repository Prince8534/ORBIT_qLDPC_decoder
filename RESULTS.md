# ORBIT v1 — Verified Results Ledger

All figures below are verified directly from **Vivado post-route ZCU104 reports** (`xczu7ev-ffvc1156-2-e`, `250 MHz` / `4.000 ns` target, `0` DSPs, `0` hold fails), **exact Verilator RTL simulation** on real Stim circuit-level DEM BB144 data (`orbit_e2_e3_v2`, `win0_11_clean`, `8,064 / 8,784` vars), or **Experiment #1 fixed-point sweep**.

---

## 1. ZCU104 Post-Route Optimization Frontier (`[[144,12,12]]`, `250 MHz` Target)

| Build | Key Change | `F_max` (MHz) | `WNS` / `TNS` (ns) | Fail / Total EPs | CLB LUTs (% ZCU104) | FFs (% ZCU104) | RAMB36 | Power (Tot / Dyn / Stat) | DEM `p=0.001` cyc/shot | `C=8` Lat / Rate / Energy |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `s3` | `25` SL, `even_odd`, `fo=16` | **`250.00`** | `0.000` / `0.000` | `0 / 106,557` | `82,391` (`35.76%`) | `27,721` (`6.02%`) | `20` | `1.436` / `0.840` / `0.596 W` | `1,756.0` | `0.878 µs` / `1.14 M/s` / `1.261 µJ` |
| `s4` | `275 MHz` target | `244.80` | `-0.449` / `-1,407.487` | `8,525 / 107,095` | `83,911` (`36.42%`) | `28,277` (`6.14%`) | `20` | `1.764` / `1.166` / `0.598 W` | `1,756.0` | — |
| `s5` | On-chip 64b Galois LFSR (`ExtraTimingOpt`) | `228.05` | `-0.385` / — | — | `82,465` *(def.)* | `27,908` *(def.)* | **`17`** | `1.468 W` *(def.)* | `1,585.8` | `0.869 µs` / `1.15 M/s` / `1.276 µJ` |
| `s6` | `s5` + `s3b` register cut | `237.14` | `-0.217` / `-350.431` | `4,734 / 117,555` | `84,714` (`36.77%`) | `33,244` (`7.21%`) | **`17`** | `1.469` / `0.873` / `0.596 W` | `1,578.5` | `0.832 µs` / `1.20 M/s` / `1.222 µJ` |
| `s6_routed_opt` | Post-route `phys_opt_design` | `239.58` | `-0.174` / — | — | — | — | **`17`** | — | `1,578.5` | — |
| **`s6b` (CHAMP)** | **`s6` + `(* max_fanout = 8 *)`** | **`245.04`** | **`-0.081` / `-20.582`** | **`649 / 119,599`** | **`84,023` (`36.47%`)** | **`34,719` (`7.53%`)** | **`17`** | **`1.352` / `0.757` / `0.596 W`** | **`1,578.5`** *(2K)* / **`1,590.6`** *(1M)* | **`0.811 µs` / `1.23 M/s` / `1.097 µJ`** *(1M)* |
| `s7` *(shelved)* | `s6b` + `576`b/slot `syn_shadow_r` | `238.04` | `-0.201` / `-191.708` | `2,804 / 121,665` | `84,641` (`36.74%`) | `34,882` (`7.57%`) | `17` | `1.613` / `1.016` / `0.597 W` | `1,578.5` | `0.829 µs` / `1.21 M/s` / `1.337 µJ` |

### `s6b` Top 5 Critical Setup Paths (`WHS = +0.019 ns`, `0` Hold Fails)

| # | Slack (ns) | Levels | Route % | Startpoint → Endpoint |
| :---: | ---: | ---: | ---: | :--- |
| 1 | `-0.081` | `4` | `87.0%` | `s4_flip_r_reg[1][58]/C` → `s4_sh_r_reg[1][0][10]/D` |
| 2 | `-0.080` | `7` | `85.0%` | `state_r_reg[0]_rep__247/C` → `s4_sh_r_reg[0][0][1]/D` |
| 3 | `-0.080` | `5` | `86.9%` | `s1b_marg_row_r[2][244]` → `g_mval_r[2][14][6]` |
| 4 | `-0.079` | `13` | `65.2%` | `s2_t_r[3]` → `c2v_meta_wdata_r[105]` |
| 5 | `-0.079` | `4` | `86.7%` | `s4_flip_r_reg[1][58]/C` → `s4_sh_r_reg[1][0][6]/D` |

---

## 2. `s6b` Post-Route Hierarchical LUT Breakdown (`s6b_util_hier.rpt`)

| Instance | Total LUTs | Logic LUTs | LUTRAMs | FFs | RAMB36 |
| :--- | ---: | ---: | ---: | ---: | ---: |
| **`orbit_core_s6` (total)** | **`84,023`** | **`76,263` (`90.8%`)** | **`7,760` (`9.2%`)** | **`34,719`** | **`17`** |
| `(orbit_core_s6)` top-level logic | `57,364` | `57,364` | `0` | `28,040` | `0` |
| `gen_mbanks[0..4].u_marg_b` + `u_marg_b2` | `16,190` | `10,430` | `5,760` | `5,040` | `0` |
| `u_lam0_sram` | `1,939` | `1,939` | `0` | `0` | `7` |
| `u_lam_sram` | `2,337` | `2,337` | `0` | `0` | `7` |
| `u_sp_meta` | `2,131` | `2,019` | `112` | `103` | `0` |
| `gen_sp_buf[0..2].u_sp_vn` | `2,979` | `2,043` | `936` | `720` | `0` |
| `gen_sp_buf[0..2].u_sp_c2v_sign` | `287` | `23` | `264` | `216` | `0` |
| `u_c2v_meta` | `640` | `0` | `640` | `560` | `0` |
| `u_sp_gvld` | `94` | `46` | `48` | `40` | `0` |

*Notes:* `0` SRLs, `0` URAM, `0` DSPs. Child sums slightly exceed parent due to cross-hierarchy LUT combining. `295 / 312` RAMB36 tiles remain unused (`94.55%` spare BRAM capacity).

---

## 3. `1,000,000`-Shot Exact Verilator RTL Benchmark (`orbit_core_s6b`)

- **Setup:** MSYS2 Verilator `5.054`, `16` threads, `2,078.62 s` wall (`481.1 shots/s`), `DEM p = 0.0010`, `win0_11_clean` (`8,064 / 8,784` vars), `F_max = 245.04 MHz`, `T_rnd = 1,000 ns`.
- **Accuracy (no min-syndrome-weight fallback):** `N = 1,000,000` shots (`500,000` pairs), `E[#err] = 12.72`, `conv = 998,923 / 1,000,000 (99.8923%)`, `obs_err = 1,166`, `log_err = 1,500`, **`LER/rnd = 9.717e-05`**.
- **Cycles / shot:** `mean = 1,590.6` | `p50 = 1,001.5` | `p90 = 2,113.5` | `p95 = 7,130.5` | **`p99 = 9,254.5`** | `p99.9 = 41,044.0` | `max = 41,044.0`.
- **Latency (µs @ `245.04 MHz`):** `mean = 6.491` | `p50 = 4.087` | `p90 = 8.625` | `p95 = 29.099` | **`p99 = 37.767`** | `p99.9 = 167.499` | `max = 167.499`.
- **Iterations / shot:** `mean = 3.528` | `p50 = 3` | **`p99 = 22`** | `p99.9 = 120` | `max = 120`.

### Single-Core RingBP-Style Table IV Deadline / Buffer Matrix (`1` win / `8.0 µs`, `2` win/pair, `ρ = 0.811`)

| `D` (µs) | `B` (windows) | Truncated Shots (`%`) | Overflow Shots (`%`) | Worst-Case `LER/rnd` | `mean_q` (µs) | `p99_q` (µs) |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `16` | `1..16` | `114,754` (`11.4754%`) | `0` (`0.0000%`) | `9.592e-03` | `9.08` | `16` |
| `32` | `1` | `63,492` (`6.3492%`) | `105,784` (`10.5784%`) | `5.322e-03` | `12.04` | `32` |
| `32` | `2..16` | `63,492` (`6.3492%`) | `0` (`0.0000%`) | `5.322e-03` | `12.04` | `32` |
| `64` | `1` | `32,214` (`3.2214%`) | `299,246` (`29.9246%`) | `2.717e-03` | `20.47` | `64` |
| `64` | `2` | `32,214` (`3.2214%`) | `240,502` (`24.0502%`) | `2.717e-03` | `20.47` | `64` |
| `64` | `4` | `32,214` (`3.2214%`) | `132,698` (`13.2698%`) | `2.717e-03` | `20.47` | `64` |
| `64` | `8..16` | `32,214` (`3.2214%`) | `0` (`0.0000%`) | `2.717e-03` | `20.47` | `64` |
| `∞` | `1` | `0` (`0.0000%`) | `541,478` (`54.1478%`) | `9.717e-05` | `89.12` | `574` |
| `∞` | `8` | `0` (`0.0000%`) | `316,914` (`31.6914%`) | `9.717e-05` | `89.12` | `574` |
| `∞` | `16` | `0` (`0.0000%`) | `207,224` (`20.7224%`) | `9.717e-05` | `89.12` | `574` |

---

## 4. Experiment #1 — `S × R` Multi-Solution & Fallback Sweep (`35,000` Real Stim DEM Shots)

Fixed-point layered `K_col = 2`, `Q_MSG = 5 / Q_ACC = 7`, `PRE_ITER = LEG_ITER = 20`, `oms_leg1`, disordered `γ ∈ {-2..+5}/8`, `win0_11_clean`:

| `p` (shots) | `R` (`MAX_LEGS`) | `conv%` | `obs_best` (`LER/rnd`) | `obs_naiv` (`LER/rnd`) | Fallback Gain | `mean_it` | `p99` / `p99.9` / `max` |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `0.001` (`20,000`) | `5` | `99.805%` | `7` (`2.92e-5`) | `31` (`1.29e-4`) | **`4.43×`** | `3.01` | `21` / `120` / `120` |
| `0.001` (`20,000`) | `10` | `99.850%` | `3` (`1.25e-5`) | `16` (`6.67e-5`) | **`5.33×`** | `3.17` | `21` / `220` / `220` |
| `0.001` (`20,000`) | `20` | `99.890%` | `2` (`8.33e-6`) | `13` (`5.42e-5`) | **`6.50×`** | `3.42` | `21` / `420` / `420` |
| `0.001` (`20,000`) | `40` | **`99.945%`** | **`1` (`4.17e-6`)** | `7` (`2.92e-5`) | **`7.00×`** | `3.68` | `21` / `425` / `820` |
| `0.002` (`10,000`) | `5` | `96.580%` | `167` (`1.39e-3`) | `317` (`2.64e-3`) | `1.90×` | `9.13` | `120` / `120` / `120` |
| `0.002` (`10,000`) | `40` | `98.420%` | `60` (`5.00e-4`) | `145` (`1.21e-3`) | `2.42×` | `24.53` | `820` / `820` / `820` |
| `0.003` (`5,000`) | `5` | `83.440%` | `566` (`9.43e-3`) | `802` (`1.34e-2`) | `1.42×` | `27.06` | `120` / `120` / `120` |
| `0.003` (`5,000`) | `40` | `88.460%` | `361` (`6.02e-3`) | `565` (`9.42e-3`) | `1.57×` | `122.63` | `820` / `820` / `820` |

- **`S > 1` result:** Every `(S=2, R)` and `(S=3, R)` point produced **identical** `conv%`, `obs_best`, and `obs_naiv` to `S=1`, while inflating `mean_it` by `1.7×` (`S=2`) to `5.8×` (`S=3`, `3.01 → 17.60` at `p = 0.001, R = 5`).

---

## 5. Experiment #3 — Paired McNemar LFSR Verification (`N = 3,000` Exact RTL Shots)

`orbit_core_s6` (`p = 0.0020`, `win0_11_clean`, two independent RNGs for identical error vectors & syndromes):

| Metric | `USE_ONCHIP_LFSR=1` (`17` BRAM36) | `USE_ONCHIP_LFSR=0` (`20` BRAM36) | `both_ok` | `LFSR1` only (`b`) | `LFSR0` only (`c`) | `both_err` | Exact Two-Sided `p` (`χ²_cc`) |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `obs_err` | **`28`** | `33` | `2,961` | `6` | `11` | `22` | **`0.3323`** (`0.9412`) |
| `unconv` | **`39`** (`conv=2,961`) | `45` (`conv=2,955`) | `2,947` | `8` | `14` | `31` | **`0.2863`** (`1.1364`) |

Cycle rate matched within noise (`4,516.4` vs. `4,583.2` cyc/shot). **CLEARED** for both `s6b` and `ORBIT v2`.

---

## 6. Published Reference Context

- **Maurer et al. (`arXiv:2510.21600`, XCVU19P FPGA):** `2.11 M` LUTs (`25.1×` ORBIT `s6b`), `0.54 M` FFs (`15.6×`), `58.0 W` (`42.9×`), `12 ns` clk, `2 cyc/it` (`24 ns/it`), `1.39 µJ/it`.
- **RingBP (`arXiv:2611.38841v1`, `22 nm / 7 nm` ASIC logic synthesis, NO P&R, NO FPGA):**
  - Flooding (`OLD` + `NEW` rotating FF tori), `int4.2.8`, `80/60` iters/leg, `R = 60`, `S = 3`, `1.05 ns` (`22 nm`) / `1.00 ns` (`7 nm`) clk.
  - `P=1` (`22 nm`): `73 cyc/it`, `128K` FFs, `0.364 mm²`, `174 mW`, `1.02 / 3.38 µs` (`mean / p99`, `12.2` mean iters).
  - `P=4` (`22 nm`): `19 cyc/it`, `143K` FFs, `0.556 mm²`, `279 mW`, `0.27 / 0.89 µs`.
  - `P=12` (`22 nm`): `7 cyc/it`, `182K` FFs, `1.019 mm²`, `497 mW`, `0.11 / 0.33 µs` (`7 nm`: `0.168 mm²`, `282 mW`); `41–49%` of `22 nm` power is clock network switching tori.
  - Streaming LER (no deadline, 75 rounds): `1.9×10⁻⁷` / `6.3×10⁻⁶` / `1.1×10⁻⁴` per round at `p = 1, 2, 3×10⁻³`.
