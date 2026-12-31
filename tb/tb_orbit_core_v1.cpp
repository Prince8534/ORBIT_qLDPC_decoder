#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <random>
#include <vector>

#include "Vorbit_core_v1.h"
#include "verilated.h"

static constexpr int L_VAL = 6, M_VAL = 6, LANES = 36, ROUNDS = 7;
static constexpr int NUM_PAT = 62;
static constexpr int M_CHK = ROUNDS * LANES;       // 252
static constexpr int N_VAR = NUM_PAT * LANES;      // 2232
static constexpr int MSG_MAX = 15, MSG_MIN = -15;
static constexpr int ACC_MAX = 127, ACC_MIN = -128;
static constexpr int PRE_ITER = 20, LEG_ITER = 20, MAX_LEGS = 5;

static const int GRID_MID[36] = {
    6, 3, 5, 6, 3, 8,
    0, 4, 1, 0, 4, 7,
    1, 7, 2, 7, 1, 2,
    6, 3, 1, 6, 3, 7,
    0, 4, 5, 0, 4, 8,
    5, 8, 2, 8, 5, 2
};

static inline int clamp_msg(int v) { return std::max(MSG_MIN, std::min(MSG_MAX, v)); }
static inline int clamp_acc(int v) { return std::max(ACC_MIN, std::min(ACC_MAX, v)); }

static inline int apply_gamma_ref(int diff, int gsel) {
    switch (gsel) {
        case 0: return -(diff >> 2);
        case 1: return 0;
        case 2: return  (diff >> 3);
        case 3: return  (diff >> 2);
        case 4: return  (diff >> 2) + (diff >> 3);
        case 5: return  (diff >> 1);
        case 6: return  (diff >> 1) + (diff >> 3);
        case 7: return  (diff >> 1) + (diff >> 2);
        default: return (diff >> 3);
    }
}

static inline void tick(Vorbit_core_v1* top) {
    top->clk = 0; top->eval();
    top->clk = 1; top->eval();
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    int n_shots = (argc > 1) ? std::atoi(argv[1]) : 1000;
    double p_err = (argc > 2) ? std::atof(argv[2]) : 0.005;

    std::ifstream gf("e2e_rtl_pack/graph_72.txt");
    if (!gf) { std::fprintf(stderr, "Missing e2e_rtl_pack/graph_72.txt\n"); return 1; }
    std::vector<int> r_start(ROUNDS + 1, 0), r_len(ROUNDS, 0);
    std::vector<std::vector<int>> chk_vars(M_CHK);
    int tot_ent = 0;
    for (int r = 0; r < ROUNDS; r++) {
        for (int lane = 0; lane < LANES; lane++) {
            int deg = 0; gf >> deg;
            if (lane == 0) { r_start[r] = tot_ent; r_len[r] = deg; tot_ent += deg; }
            int ci = r * LANES + lane;
            chk_vars[ci].resize(deg);
            for (int k = 0; k < deg; k++) gf >> chk_vars[ci][k];
        }
    }
    r_start[ROUNDS] = tot_ent;

    std::vector<int8_t> lam0(N_VAR, 0);
    for (int j = 0; j < N_VAR; j++) { int x; gf >> x; lam0[j] = static_cast<int8_t>(clamp_acc(x)); }

    auto* top = new Vorbit_core_v1;
    top->rst_n = 0; top->start = 0; top->win_advance = 0; top->hard_re = 0; top->lam0_we = 0; top->gamma_we = 0; top->syn_we = 0;
    for (int i = 0; i < 4; i++) tick(top);
    top->rst_n = 1;

    for (int p = 0; p < NUM_PAT; p++) {
        top->lam0_we = 1;
        top->lam0_pat_addr = p;
        for (int w = 0; w < 9; w++) {
            uint32_t word = 0;
            for (int b = 0; b < 4; b++) {
                uint8_t byte_val = static_cast<uint8_t>(lam0[p * LANES + w * 4 + b]);
                word |= static_cast<uint32_t>(byte_val) << (b * 8);
            }
            top->lam0_wdata[w] = word;
        }
        tick(top);
    }
    top->lam0_we = 0;

    std::mt19937 rng(20261225);
    std::uniform_real_distribution<double> u01(0.0, 1.0);
    std::uniform_int_distribution<int> ug(0, 7);

    std::vector<int> syn(M_CHK), lam(N_VAR), marg(N_VAR), hard_ref(N_VAR), gamma_vec(N_VAR);
    std::vector<int> c2v(tot_ent * LANES, 0);

    int matched = 0, conv_cnt = 0, leg_restarts = 0, sum_it = 0, max_it_seen = 0;
    long long sum_cyc = 0;

    for (int s = 0; s < n_shots; s++) {
        std::vector<uint8_t> err(N_VAR, 0);
        for (int j = 0; j < N_VAR; j++) if (u01(rng) < p_err) err[j] = 1;
        for (int i = 0; i < M_CHK; i++) {
            int par = 0;
            for (int v : chk_vars[i]) par ^= err[v];
            syn[i] = par;
        }
        for (int j = 0; j < N_VAR; j++) gamma_vec[j] = ug(rng);

        // ---- 1. Reference C++ conflict-free colored sub-layer GS int5.1.8 Relay-BP ----
        for (int j = 0; j < N_VAR; j++) lam[j] = lam0[j];
        int ref_conv = 0, ref_tot_it = 0, ref_leg = 0;
        for (int leg = 0; leg <= MAX_LEGS && !ref_conv; leg++) {
            ref_leg = leg;
            int n_it = (leg == 0) ? PRE_ITER : LEG_ITER;
            for (int j = 0; j < N_VAR; j++) marg[j] = lam[j];
            std::fill(c2v.begin(), c2v.end(), 0);
            for (int it = 0; it < n_it; it++) {
                ref_tot_it++;
                for (int r = 0; r < ROUNDS; r++) {
                    int deg = r_len[r];
                    int n_col = (r == 0) ? 3 : 9;
                    for (int col = 0; col < n_col; col++) {
                        std::vector<int> min1(LANES, MSG_MAX), min2(LANES, MSG_MAX), idx1(LANES, 0), ps(LANES, 0);
                        for (int lane = 0; lane < LANES; lane++) ps[lane] = syn[r * LANES + lane];
                        // Pass 1
                        for (int k = 0; k < deg; k++) {
                            int ent = r_start[r] + k;
                            for (int lane = 0; lane < LANES; lane++) {
                                int vidx = chk_vars[r * LANES + lane][k];
                                int v = clamp_msg(marg[vidx] - c2v[ent * LANES + lane]);
                                int sg = (v < 0) ? 1 : 0;
                                int mg = sg ? -v : v;
                                if (mg > MSG_MAX) mg = MSG_MAX;
                                ps[lane] ^= sg;
                                if (mg < min1[lane]) { min2[lane] = min1[lane]; min1[lane] = mg; idx1[lane] = k; }
                                else if (mg < min2[lane]) min2[lane] = mg;
                            }
                        }
                        // Pass 2 (ONLY active color lanes write back!)
                        for (int k = 0; k < deg; k++) {
                            int ent = r_start[r] + k;
                            for (int lane = 0; lane < LANES; lane++) {
                                int ca = lane / M_VAL, cb = lane % M_VAL;
                                int lane_col = (r == 0) ? ((ca + cb) % 3) : GRID_MID[lane];
                                if (lane_col != col) continue;
                                int vidx = chk_vars[r * LANES + lane][k];
                                int old_c = c2v[ent * LANES + lane];
                                int v = clamp_msg(marg[vidx] - old_c);
                                int sg = (v < 0) ? 1 : 0;
                                int m1s = (min1[lane] >> 1) + (min1[lane] >> 2);
                                int m2s = (min2[lane] >> 1) + (min2[lane] >> 2);
                                int mag = (k == idx1[lane]) ? m2s : m1s;
                                int nc = clamp_msg((ps[lane] ^ sg) ? -mag : mag);
                                c2v[ent * LANES + lane] = nc;
                                marg[vidx] = clamp_acc(marg[vidx] - old_c + nc);
                            }
                        }
                    }
                }
                bool ok = true;
                for (int i = 0; i < M_CHK; i++) {
                    int par = 0;
                    for (int v : chk_vars[i]) par ^= (marg[v] < 0) ? 1 : 0;
                    if (par != syn[i]) { ok = false; break; }
                }
                if (ok) { ref_conv = 1; break; }
            }
            if (!ref_conv && leg < MAX_LEGS) {
                for (int j = 0; j < N_VAR; j++) {
                    int diff = marg[j] - lam0[j];
                    int gd = apply_gamma_ref(diff, (leg == 0) ? 8 : gamma_vec[j]);
                    lam[j] = clamp_acc(lam0[j] + gd);
                }
            }
        }
        for (int j = 0; j < N_VAR; j++) hard_ref[j] = (marg[j] < 0) ? 1 : 0;

        // ---- 2. Load syn_mem & gamma_mem into RTL ----
        for (int r = 0; r < ROUNDS; r++) {
            uint64_t sbits = 0;
            for (int lane = 0; lane < LANES; lane++) if (syn[r * LANES + lane]) sbits |= (1ULL << lane);
            top->syn_we = 1; top->syn_rnd_addr = r; top->syn_wdata = sbits;
            tick(top);
        }
        top->syn_we = 0;
        for (int p = 0; p < NUM_PAT; p++) {
            top->gamma_we = 1; top->gamma_pat_addr = p;
            uint32_t gw[4] = {0, 0, 0, 0};
            for (int lane = 0; lane < LANES; lane++) {
                uint32_t g = gamma_vec[p * LANES + lane] & 7;
                int bit = lane * 3;
                gw[bit / 32] |= g << (bit % 32);
                if ((bit % 32) > 29) gw[bit / 32 + 1] |= g >> (32 - (bit % 32));
            }
            for (int w = 0; w < 4; w++) top->gamma_wdata[w] = gw[w];
            tick(top);
        }
        top->gamma_we = 0;

        // ---- 3. Run colored unified parallel RTL core ----
        top->start = 1; tick(top); top->start = 0;
        int guard = 0;
        while (!top->done && guard < 10000000) { tick(top); guard++; }
        if (!top->done) {
            std::fprintf(stderr, "FAIL: RTL timeout on shot %d\n", s);
            return 1;
        }
        if ((int)top->converged != ref_conv || (int)top->total_iters != ref_tot_it || (int)top->final_leg != ref_leg) {
            std::fprintf(stderr, "FAIL shot %d: got=(conv=%d it=%d leg=%d) ref=(conv=%d it=%d leg=%d)\n",
                         s, (int)top->converged, (int)top->total_iters, (int)top->final_leg,
                         ref_conv, ref_tot_it, ref_leg);
            return 1;
        }
        for (int p = 0; p < NUM_PAT; p++) {
            top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
            uint64_t got_bits = top->hard_rdata;
            for (int lane = 0; lane < LANES; lane++) {
                int got_b = (got_bits >> lane) & 1;
                if (got_b != hard_ref[p * LANES + lane]) {
                    std::fprintf(stderr, "FAIL shot %d pat=%d lane=%d: got=%d ref=%d\n",
                                 s, p, lane, got_b, hard_ref[p * LANES + lane]);
                    return 1;
                }
            }
        }
        matched++;
        conv_cnt += ref_conv;
        if (ref_leg > 0) leg_restarts++;
        sum_it += ref_tot_it;
        if (ref_tot_it > max_it_seen) max_it_seen = ref_tot_it;
        sum_cyc += top->cycle_count;
    }

    std::printf("PASS: orbit_core_v1 (SDP SRAM + P_C=4 FOLD) [[72,12,6]] (C=3/9 GS) %d/%d EXACT BIT-TRUE | "
                "p=%.4f | conv=%d/%d (%.1f%%) | leg_restarts=%d | mean_it=%.2f max_it=%d | REAL mean_cyc=%.1f | 0 mismatches\n",
                matched, n_shots, p_err, conv_cnt, n_shots, 100.0 * conv_cnt / n_shots, leg_restarts,
                static_cast<double>(sum_it) / n_shots, max_it_seen,
                static_cast<double>(sum_cyc) / n_shots);
    delete top;
    return 0;
}
