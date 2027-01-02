# ORBIT v1: Orbit-Folded, Layered, Streaming Relay-BP Decoder for BB144 qLDPC Codes

**Status:** **v1 Frozen (`s6b` Champion)** — all single-core RTL, post-route ZCU104 timing/power/utilization, `10⁶`-shot Verilator RTL latency/deadline characterization, and paired McNemar LFSR verification are complete. Active next-generation work moves to **ORBIT v2** (`II = 1` degree-6 BRAM-banked engine targeting `~24–36 cyc/iter` + Day-1 min-syndrome-weight fallback).

ORBIT is a torus-symmetry-folded, layered (`K_col = 2`), sliding-window (`WIN_W = 12, WIN_C = 8`) Relay-BP decoder targeting IBM's **`[[144,12,12]]` gross bivariate bicycle (BB144) qLDPC code** on AMD Zynq UltraScale+ (**ZCU104**, `xczu7ev-ffvc1156-2-e`).

---

## Headline Verified Results (`orbit_core_s6b`, ZCU104 Post-Route + `10⁶` RTL Shots)

| Metric | Value | Notes |
| :--- | :--- | :--- |
| **Post-Route `F_max`** | **`245.04 MHz`** | `WNS = -0.081 ns`, `TNS = -20.582 ns` (`649 / 119,599` fail = `0.54%`, `0` hold fails) |
| **Utilization** | **`84,023` LUTs (`36.47%`)** | `76,263` Logic LUTs (`90.8%`) + `7,760` LUTRAMs (`9.2%`), `34,719` FFs (`7.53%`), **`17` RAMB36 (`5.45%`)**, **`0` DSPs** |
| **On-Chip Power** | **`1.352 W`** | `0.757 W` dynamic + `0.596 W` static (`43×` lower than Maurer et al. XCVU19P baseline) |
| **`10⁶`-Shot RTL Accuracy** | **`99.8923%` conv** | `p = 0.0010`, `win0_11_clean`, `obs_err = 1,166`, `LER/rnd = 9.717e-05` *(no min-syn-weight fallback)* |
| **Exact RTL Latency (`245.04 MHz`)** | **`6.491 µs` mean / `37.767 µs` p99** | `1,590.6` cyc/shot (`3.528` mean iters, `p99 = 22`, `max = 120` iters / `167.499 µs`) |
| **Streaming Rate (`C = 8`)** | **`0.811 µs/rnd` (`1.23 M/s`)** | `1.097 µJ/rnd` @ `1.352 W` *(single-core `ρ = 0.811` at `T_rnd = 1.0 µs`)* |
| **On-Chip 64-bit Galois LFSR** | **McNemar `p = 0.3323` PASS** | `N = 3,000` paired RTL shots (`p = 0.0020`), `-3` RAMB36 (`20 → 17`), `0` host `gamma_we` cycles |
| **Min-Syn-Weight Fallback (Exp. #1)** | **`4.43–7.00×` LER reduction** | Zero extra iterations (`p = 0.001`: `31 → 7` errors @ `R=5`, `7 → 1` @ `R=40`) |

Full experimental tables, hierarchical LUT breakdowns, top-5 critical timing paths, Table IV deadline/buffer matrix, and RingBP comparison context are in **[`RESULTS.md`](RESULTS.md)**.

---

## Repository Structure

```text
ORBIT_qLDPC_decoder/
├── README.md                 # Project overview & v1 closeout summary
├── RESULTS.md                # Single-source-of-truth verified metrics (ZCU104, 1M RTL, Exp #1 & #3)
├── rtl/
│   ├── orbit_core_s6.sv      # Final v1 champion RTL (s6b: s3b cut, LFSR=1, max_fanout=8)
│   ├── orbit_sram_sdp.sv     # Parameterized SDP SRAM wrapper (BRAM / LUTRAM)
│   ├── orbit_full_rom_144.svh# Exact BB144 torus shift ROM
│   └── orbit_color_k2_144.svh# K_col = 2 layered coloring schedule
├── tb/
│   ├── tb_s6b_1m_deadline.cpp# Multi-threaded Verilator 1M-shot + Table IV deadline/buffer runner
│   ├── tb_mcnemar_shot.cpp   # Paired McNemar RTL testbench (LFSR=1 vs BRAM gamma_we)
│   ├── tb_stim_s6_bench.cpp  # Real Stim DEM streaming benchmark (C = 8)
│   └── tb_winmode_s6.cpp     # Sliding-window functional regression testbench
└── vivado/
    └── run_zcu104_s6.tcl     # ZCU104 post-route synthesis, P&R, timing & power script
```

---

## Key v1 Takeaways → ORBIT v2

1. **Why v1 is frozen:** `s6b` is structurally bounded by serial `24` sub-layer execution (`~446 cyc/iter` including overhead), giving `ρ = 0.811` and `6.35%` deadline truncations at `D = 32 µs` on a single core. Micro-optimizing `s6b` further (e.g., `s7` ping-pong syndrome shadow) hit P&R routing noise (`238.04 MHz`, `1.613 W`) and was shelved.
2. **Where the `84,023` LUTs actually sit:** Hierarchical post-route analysis showed **`90.8%` (`76,263`) are Logic LUTs** (with `57,364` in top-level datapath/barrel-shifter logic) and only **`9.2%` (`7,760`) are LUTRAMs** — while **`295 / 312` BRAM36 tiles sit idle**.
3. **What v2 targets:** Replace the serial FSM with an **`II = 1` degree-6 BRAM-banked layered engine** (`~28–36 cyc/iter`, `~12–15×` fewer cycles/iter), reuse the verified `USE_ONCHIP_LFSR = 1` generator, and bake in **best-so-far minimum-syndrome-weight fallback** from Day 1.
4. **Relationship to RingBP (`arXiv:2611.38841v1`):** RingBP explores *flooding*, base-in-space rotating FF tori on `22 nm / 7 nm` ASIC logic synthesis (`1.00–1.05 ns` clk, no P&R). ORBIT v1 provides the orthogonal *layered*, group-in-space, SRAM/BRAM-banked, post-routed FPGA counterpart (`1.352 W`, `0` DSPs).
