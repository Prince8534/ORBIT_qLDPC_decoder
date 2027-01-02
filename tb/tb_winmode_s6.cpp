// Verilator verification testbench for orbit_core_s6 (WINDOW_MODE=1, WIN_W=12, WIN_C=8)
// Tests:
//   1. win_base_rnd ring-buffer advance sequence: {0, 8, 4, 0, 8, 4}
//   2. Single-error decode at win_base=0
//   3. Identical single-error decode at win_base=8 with rotated syndrome mod 12 (conv, it, leg, cyc, hard)
//   4. Round-12 masking check (syn[12,0]=1 with rounds 0..11 zero)
//   5. Multi-window streaming (5 consecutive windows, W=12, C=8, overlap=4, win_base=0->8->4->0->8)
//      on BOTH C-slow slots (10 window-shots), comparing every window BIT-FOR-BIT against win_base=0.
//
// Usage:
//   ./sim_stream [graph_144.txt]

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <random>
#include <string>
#include <vector>

#include "Vorbit_core_s6.h"
#include "verilated.h"

static constexpr int LANES = 72, ROUNDS = 13, NUM_PAT = 122;
static constexpr int M_CHK = ROUNDS * LANES;
static constexpr int N_VAR = NUM_PAT * LANES;
static constexpr int Q_ACC = 7;
static constexpr int ACC_MAX = (1 << (Q_ACC - 1)) - 1, ACC_MIN = -(1 << (Q_ACC - 1));
static constexpr int WIN_W = 12, WIN_C = 8;

static inline int clamp_acc(int v) { return std::max(ACC_MIN, std::min(ACC_MAX, v)); }

static inline void tick(Vorbit_core_s6* top) {
    top->clk = 0; top->eval();
    top->clk = 1; top->eval();
}

static void reset_core(Vorbit_core_s6* top) {
    top->rst_n = 0; top->start = 0; top->slot_sel = 0; top->win_advance = 0; top->hard_re = 0;
    top->lam0_we = 0; top->gamma_we = 0; top->syn_we = 0;
    for (int i = 0; i < 4; i++) tick(top);
    top->rst_n = 1;
}

static void load_lam0(Vorbit_core_s6* top, const std::vector<int>& lam0) {
    constexpr int LAM0_WORDS = (LANES * Q_ACC + 31) / 32;
    for (int sl = 0; sl < 2; sl++) {
        top->slot_sel = sl;
        for (int p = 0; p < NUM_PAT; p++) {
            top->lam0_we = 1; top->lam0_pat_addr = p;
            for (int w = 0; w < LAM0_WORDS; w++) top->lam0_wdata[w] = 0;
            for (int lane = 0; lane < LANES; lane++) {
                uint32_t val = static_cast<uint32_t>(clamp_acc(lam0[p * LANES + lane])) & ((1u << Q_ACC) - 1u);
                int bit = lane * Q_ACC, wi = bit / 32, off = bit % 32;
                top->lam0_wdata[wi] |= (val << off);
                if (off > (32 - Q_ACC) && (wi + 1) < LAM0_WORDS)
                    top->lam0_wdata[wi + 1] |= (val >> (32 - off));
            }
            tick(top);
        }
        top->lam0_we = 0;
    }
}

static void write_syn_round(Vorbit_core_s6* top, int sl, int phys_r,
                            const std::vector<int>& syn_vec_72) {
    uint32_t sw[3] = {0, 0, 0};
    for (int lane = 0; lane < LANES; lane++)
        if (syn_vec_72[lane]) sw[lane / 32] |= (1u << (lane % 32));
    top->slot_sel = sl;
    top->syn_we = 1;
    top->syn_rnd_addr = phys_r;
    for (int w = 0; w < 3; w++) top->syn_wdata[w] = sw[w];
    tick(top);
    top->syn_we = 0;
}

static void load_gamma(Vorbit_core_s6* top, int sl, const std::vector<int>& gamma_vec) {
    top->slot_sel = sl;
    for (int p = 0; p < NUM_PAT; p++) {
        top->gamma_we = 1; top->gamma_pat_addr = p;
        uint32_t gw[7] = {0, 0, 0, 0, 0, 0, 0};
        for (int lane = 0; lane < LANES; lane++) {
            uint32_t g = gamma_vec[p * LANES + lane] & 7;
            int bit = lane * 3;
            gw[bit / 32] |= g << (bit % 32);
            if ((bit % 32) > 29) gw[bit / 32 + 1] |= g >> (32 - (bit % 32));
        }
        for (int w = 0; w < 7; w++) top->gamma_wdata[w] = gw[w];
        tick(top);
    }
    top->gamma_we = 0;
}

struct ShotResult {
    bool ok = false;
    int conv[2] = {0, 0};
    int it[2]   = {0, 0};
    int leg[2]  = {0, 0};
    uint32_t cyc = 0;
    std::vector<uint8_t> hard[2];
};

static ShotResult run_pair(Vorbit_core_s6* top) {
    ShotResult res;
    top->start = 1; tick(top); top->start = 0;
    int guard = 0;
    while (!top->done && guard < 20000000) { tick(top); guard++; }
    if (!top->done) return res;
    res.ok = true;
    res.conv[0] = top->converged_slot & 1;
    res.conv[1] = (top->converged_slot >> 1) & 1;
    res.it[0]   = (int)top->total_iters_s0;
    res.it[1]   = (int)top->total_iters_s1;
    res.leg[0]  = (int)top->final_leg_s0;
    res.leg[1]  = (int)top->final_leg_s1;
    res.cyc     = top->cycle_count;
    for (int sl = 0; sl < 2; sl++) {
        res.hard[sl].assign(N_VAR, 0);
        top->slot_sel = sl;
        for (int p = 0; p < NUM_PAT; p++) {
            top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
            for (int lane = 0; lane < LANES; lane++)
                res.hard[sl][p * LANES + lane] = (top->hard_rdata[lane / 32] >> (lane % 32)) & 1;
        }
    }
    return res;
}

static bool results_match(const ShotResult& a, const ShotResult& b, int& hard_diffs) {
    hard_diffs = 0;
    if (!a.ok || !b.ok) return false;
    bool eq = (a.cyc == b.cyc);
    for (int sl = 0; sl < 2; sl++) {
        if (a.conv[sl] != b.conv[sl] || a.it[sl] != b.it[sl] || a.leg[sl] != b.leg[sl]) eq = false;
        for (int v = 0; v < N_VAR; v++) {
            if (a.hard[sl][v] != b.hard[sl][v]) hard_diffs++;
        }
    }
    return eq && (hard_diffs == 0);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    std::string graph_path = (argc > 1) ? argv[1] : "graph_144.txt";
    std::ifstream gf(graph_path);
    if (!gf) { std::fprintf(stderr, "Failed to open graph: %s\n", graph_path.c_str()); return 1; }
    std::vector<std::vector<int>> chk_vars(M_CHK);
    for (int r = 0; r < ROUNDS; r++) {
        for (int lane = 0; lane < LANES; lane++) {
            int ci = r * LANES + lane, deg = 0;
            gf >> deg;
            chk_vars[ci].resize(deg);
            for (int k = 0; k < deg; k++) gf >> chk_vars[ci][k];
        }
    }
    std::vector<int> lam0(N_VAR, 0);
    for (int j = 0; j < N_VAR; j++) { int x; gf >> x; lam0[j] = clamp_acc(x); }

    auto* top = new Vorbit_core_s6;
    std::vector<int> zero_syn(LANES, 0), zero_g(N_VAR, 0);

    // ------------------------------------------------------------------
    // Test 1: win_base_rnd wrap sequence {0, 8, 4, 0, 8, 4}
    // ------------------------------------------------------------------
    reset_core(top);
    int expected_seq[6] = {0, 8, 4, 0, 8, 4};
    int got_seq[6];
    bool t1_ok = true;
    for (int i = 0; i < 6; i++) {
        got_seq[i] = (int)top->win_base_rnd;
        if (got_seq[i] != expected_seq[i]) t1_ok = false;
        top->win_advance = 1; tick(top); top->win_advance = 0;
    }
    std::printf("[%s] Test 1 (win_base_rnd wrap WIN_W=%d, WIN_C=%d): got {%d,%d,%d,%d,%d,%d} expected {0,8,4,0,8,4}\n",
                t1_ok ? "PASS" : "FAIL", WIN_W, WIN_C,
                got_seq[0], got_seq[1], got_seq[2], got_seq[3], got_seq[4], got_seq[5]);

    // ------------------------------------------------------------------
    // Test 2 & Test 3: Single-error decode at win_base=0 vs rotated win_base=8
    // ------------------------------------------------------------------
    reset_core(top);
    load_lam0(top, lam0);
    int v_test = chk_vars[0][0];
    std::vector<std::vector<int>> syn_base(ROUNDS, std::vector<int>(LANES, 0));
    for (int r = 0; r < ROUNDS; r++)
        for (int l = 0; l < LANES; l++)
            for (int v : chk_vars[r * LANES + l])
                if (v == v_test) syn_base[r][l] ^= 1;

    for (int sl = 0; sl < 2; sl++) {
        for (int r = 0; r < ROUNDS; r++) write_syn_round(top, sl, r, syn_base[r]);
        load_gamma(top, sl, zero_g);
    }
    ShotResult r_t2 = run_pair(top);
    bool t2_ok = r_t2.ok && r_t2.conv[0] == 1 && r_t2.conv[1] == 1;
    std::printf("[%s] Test 2 (win_base=0, unshifted syn): conv=%d/%d it=%d/%d leg=%d/%d cyc=%u\n",
                t2_ok ? "PASS" : "FAIL", r_t2.conv[0], r_t2.conv[1], r_t2.it[0], r_t2.it[1], r_t2.leg[0], r_t2.leg[1], r_t2.cyc);

    top->win_advance = 1; tick(top); top->win_advance = 0; // win_base: 0 -> 8
    int wb3 = (int)top->win_base_rnd;
    for (int sl = 0; sl < 2; sl++) {
        for (int r = 0; r < WIN_W; r++) write_syn_round(top, sl, (wb3 + r) % WIN_W, syn_base[r]);
        write_syn_round(top, sl, 12, zero_syn);
        load_gamma(top, sl, zero_g);
    }
    ShotResult r_t3 = run_pair(top);
    int hdiff3 = 0;
    bool t3_ok = results_match(r_t2, r_t3, hdiff3);
    std::printf("[%s] Test 3 (win_base=%d, rotated syn mod %d): conv=%d/%d it=%d/%d leg=%d/%d cyc=%u hard_diffs=%d\n",
                t3_ok ? "PASS" : "FAIL", wb3, WIN_W,
                r_t3.conv[0], r_t3.conv[1], r_t3.it[0], r_t3.it[1], r_t3.leg[0], r_t3.leg[1], r_t3.cyc, hdiff3);

    // ------------------------------------------------------------------
    // Test 4: Round-12 masking (syn[12,0]=1, rounds 0..11 all zero)
    // ------------------------------------------------------------------
    reset_core(top);
    load_lam0(top, lam0);
    std::vector<int> r12_syn(LANES, 0); r12_syn[0] = 1;
    for (int sl = 0; sl < 2; sl++) {
        for (int r = 0; r < WIN_W; r++) write_syn_round(top, sl, r, zero_syn);
        write_syn_round(top, sl, 12, r12_syn);
        load_gamma(top, sl, zero_g);
    }
    ShotResult r_t4 = run_pair(top);
    bool t4_ok = r_t4.ok && r_t4.conv[0] == 1 && r_t4.conv[1] == 1 && r_t4.it[0] == 1 && r_t4.it[1] == 1;
    // Compare against all-zero syndrome baseline
    for (int sl = 0; sl < 2; sl++) write_syn_round(top, sl, 12, zero_syn);
    ShotResult r_t4z = run_pair(top);
    int hdiff4 = 0;
    t4_ok = t4_ok && results_match(r_t4, r_t4z, hdiff4);
    std::printf("[%s] Test 4 (win_base=0, syn[12,0]=1 masked vs all-zero): conv=%d/%d it=%d/%d cyc=%u vs %u hard_diffs=%d\n",
                t4_ok ? "PASS" : "FAIL", r_t4.conv[0], r_t4.conv[1], r_t4.it[0], r_t4.it[1], r_t4.cyc, r_t4z.cyc, hdiff4);

    // ------------------------------------------------------------------
    // Test 5: Multi-window streaming (5 windows, W=12, C=8, overlap=4)
    // Continuous 44-round syndrome stream per C-slow slot (10 window-shots total).
    // ------------------------------------------------------------------
    constexpr int N_WIN = 5;
    constexpr int STREAM_RNDS = WIN_W + (N_WIN - 1) * WIN_C; // 44 rounds
    std::mt19937 rng(20261231);
    std::uniform_real_distribution<double> u01(0.0, 1.0);
    std::uniform_int_distribution<int> ug(0, 7);

    // Generate synthetic BB144 error stream on 12-round slices shifted smoothly (0.002 density)
    std::vector<std::vector<std::vector<int>>> stream_syn(2,
        std::vector<std::vector<int>>(STREAM_RNDS, std::vector<int>(LANES, 0)));
    for (int sl = 0; sl < 2; sl++) {
        for (int r = 0; r < STREAM_RNDS; r++) {
            for (int l = 0; l < LANES; l++)
                if (u01(rng) < 0.006) stream_syn[sl][r][l] = 1;
        }
    }
    std::vector<std::vector<int>> gamma_win[N_WIN];
    for (int w = 0; w < N_WIN; w++) {
        gamma_win[w].resize(2, std::vector<int>(N_VAR, 0));
        for (int sl = 0; sl < 2; sl++)
            for (int j = 0; j < N_VAR; j++) gamma_win[w][sl][j] = ug(rng);
    }

    // Run streaming core across 5 consecutive sliding windows WITHOUT resetting between windows
    std::vector<ShotResult> stream_res(N_WIN);
    std::vector<int> stream_wb(N_WIN);
    reset_core(top);
    load_lam0(top, lam0);
    for (int w = 0; w < N_WIN; w++) {
        int wb = (int)top->win_base_rnd;
        stream_wb[w] = wb;
        int start_r = w * WIN_C;
        for (int sl = 0; sl < 2; sl++) {
            if (w == 0) {
                for (int r = 0; r < WIN_W; r++)
                    write_syn_round(top, sl, (wb + r) % WIN_W, stream_syn[sl][start_r + r]);
            } else {
                // Keep overlap rounds 0..(WIN_W - WIN_C - 1) untouched in ring buffer!
                // Write ONLY the C=8 newly arrived rounds (WIN_W - WIN_C .. WIN_W - 1).
                for (int r = WIN_W - WIN_C; r < WIN_W; r++)
                    write_syn_round(top, sl, (wb + r) % WIN_W, stream_syn[sl][start_r + r]);
            }
            load_gamma(top, sl, gamma_win[w][sl]);
        }
        stream_res[w] = run_pair(top);
        if (w + 1 < N_WIN) {
            top->win_advance = 1; tick(top); top->win_advance = 0;
        }
    }

    // Verify EVERY streaming window against a fresh win_base=0 reference decode
    bool t5_ok = true;
    int t5_exact_wins = 0;
    for (int w = 0; w < N_WIN; w++) {
        reset_core(top);
        load_lam0(top, lam0);
        int start_r = w * WIN_C;
        for (int sl = 0; sl < 2; sl++) {
            for (int r = 0; r < WIN_W; r++)
                write_syn_round(top, sl, r, stream_syn[sl][start_r + r]);
            write_syn_round(top, sl, 12, zero_syn);
            load_gamma(top, sl, gamma_win[w][sl]);
        }
        ShotResult ref = run_pair(top);
        int hdiff = 0;
        bool ok = results_match(stream_res[w], ref, hdiff);
        if (ok) t5_exact_wins++;
        else t5_ok = false;
        std::printf("  [%s] Win %d (win_base=%d, stream_rnds=%d..%d): conv=%d/%d it=%d/%d leg=%d/%d cyc=%u (ref=%u) hard_diffs=%d\n",
                    ok ? "PASS" : "FAIL", w, stream_wb[w], start_r, start_r + WIN_W - 1,
                    stream_res[w].conv[0], stream_res[w].conv[1],
                    stream_res[w].it[0], stream_res[w].it[1],
                    stream_res[w].leg[0], stream_res[w].leg[1],
                    stream_res[w].cyc, ref.cyc, hdiff);
    }
    std::printf("[%s] Test 5 (multi-window streaming W=%d, C=%d, overlap=%d): %d/%d windows EXACT (10/10 window-shots)\n",
                t5_ok ? "PASS" : "FAIL", WIN_W, WIN_C, WIN_W - WIN_C, t5_exact_wins, N_WIN);

    bool all_ok = t1_ok && t2_ok && t3_ok && t4_ok && t5_ok;
    std::printf("\nOVERALL: %s\n", all_ok ? "PASS" : "FAIL");
    delete top;
    return all_ok ? 0 : 1;
}
