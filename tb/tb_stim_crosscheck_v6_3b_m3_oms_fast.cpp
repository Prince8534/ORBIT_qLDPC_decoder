// Stim circuit-level cross-check testbench for orbit_core_v6_3b_m3_oms_fast
// Verifies exact shot-by-shot equivalence (conv, iters, leg, hard, obs_mask, LER)
// between Verilator RTL and the C++ reference model on identical DEM-sampled shots.
//
// Usage:
//   ./sim_stim_xcheck <n_pairs> <dem_path> <graph_144.txt> [seed]
//
// Note: Maps DEM columns (e2_data/dem_144_12_12_p*.txt) to graph_144.txt orbit-ordered
// variable indices via unique sorted check-index signatures (8,784/8,784 exact bijection).
// Uses exact quantized DEM priors lam0 = clamp_acc(llround(llr_j * 2.0)) (frac_bits=1, M3_m15_q7).

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <random>
#include <string>
#include <vector>

#include "Vorbit_core_v6_3b_m3_oms_fast.h"
#include "verilated.h"

static constexpr int LANES = 72, ROUNDS = 13;
static constexpr int NUM_PAT = 122;
static constexpr int M_CHK = ROUNDS * LANES;
static constexpr int N_VAR = NUM_PAT * LANES;
static constexpr int MSG_MAX = 15, MSG_MIN = -15;
static constexpr int Q_ACC = 7;
static constexpr int ACC_MAX = (1 << (Q_ACC - 1)) - 1, ACC_MIN = -(1 << (Q_ACC - 1));
static constexpr int PRE_ITER = 20, LEG_ITER = 20, MAX_LEGS = 5;
static constexpr int K_OBS = 12;

static const int P2_ORD[426] = {0,5,3,8,10,12,13,14,15,1,6,4,9,11,2,7,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,18,7,13,24,1,5,11,16,27,29,0,3,4,31,32,33,34,19,8,14,25,2,6,12,17,28,30,20,9,15,26,21,10,22,23,16,7,13,22,1,5,11,0,3,4,17,8,14,23,2,6,12,18,9,15,24,19,10,20,21};
static const int K2_R0_LANE[160] = {0,3,8,11,13,16,18,21,26,29,31,34,36,39,44,47,49,52,54,57,62,65,67,70,2,5,7,10,12,15,20,23,25,28,30,33,38,41,43,46,48,51,56,59,61,64,66,69,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,4,6,9,14,17,19,22,24,27,32,35,37,40,42,45,50,53,55,58,60,63,68,71,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
static const int K2_R0_VLD[160]  = {1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};
static const int K2_MID_LANE[80] = {6,9,24,27,42,45,60,63,14,17,32,35,50,53,68,71,7,10,25,28,43,46,61,64,0,3,18,21,36,39,54,57,5,29,31,33,41,65,67,69,8,12,16,20,44,48,52,56,1,4,19,22,37,40,55,58,2,26,30,34,38,62,66,70,11,13,15,23,47,49,51,59,0,0,0,0,0,0,0,0};
static const int K2_MID_VLD[80]  = {1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,0,0,0,0,0};
static const int E3_R_START[13] = {0,6,18,30,42,54,66,78,90,102,114,126,138};
static const int E3_R_LEN[13] = {6,12,12,12,12,12,12,12,12,12,12,12,9};
static const int E3_ENT[441] = {2,4,7,9,10,12,0,5,3,15,0,0,11,13,14,1,6,8,37,40,31,16,23,17,32,38,41,21,24,18,43,33,39,22,19,25,35,29,20,42,44,45,49,50,0,36,28,30,46,47,48,34,26,27,78,68,74,56,58,52,67,73,76,57,59,53,72,75,66,84,85,0,62,64,71,77,79,80,69,54,60,81,82,83,55,63,65,70,51,61,107,110,101,91,93,87,113,103,109,116,117,118,119,120,0,97,99,106,92,94,88,102,108,111,90,98,100,104,89,95,112,114,115,105,86,96,139,124,130,125,133,135,147,149,150,140,121,131,154,155,0,148,138,144,127,129,123,137,143,146,151,152,153,132,134,141,126,128,122,142,145,136,183,173,179,161,163,157,167,169,176,186,187,188,162,164,158,177,180,171,189,190,0,175,156,166,182,184,185,174,159,165,160,168,170,172,178,181,218,208,214,224,225,0,196,198,192,202,204,211,217,219,220,209,194,200,195,203,205,210,191,201,221,222,223,212,215,206,197,199,193,207,213,216,244,229,235,252,254,255,245,226,236,230,238,240,253,243,249,232,234,228,237,239,246,259,260,0,256,257,258,242,248,251,231,233,227,247,250,241,272,274,281,291,292,293,279,264,270,287,289,290,265,273,275,280,261,271,294,295,0,282,285,276,266,268,262,277,283,286,267,269,263,288,278,284,317,320,311,301,303,297,307,309,316,302,304,298,312,318,321,300,308,310,329,330,0,323,313,319,326,327,328,314,299,305,322,324,325,315,296,306,342,344,351,357,359,360,349,334,340,335,343,345,350,331,341,361,362,363,347,353,356,337,339,333,364,365,0,352,355,346,336,338,332,358,348,354,387,390,381,371,373,367,382,388,391,370,378,380,384,369,375,396,397,398,393,383,389,372,374,368,399,400,0,377,379,386,392,394,395,385,366,376,419,423,410,401,406,402,420,412,415,425,0,0,413,416,422,405,404,407,417,408,403,418,409,414,421,424,411};
static const int E3_K[441] = {2,4,7,9,10,12,0,5,3,15,0,0,11,13,14,1,6,8,21,24,15,0,7,1,16,22,25,5,8,2,27,17,23,6,3,9,19,13,4,26,28,29,33,34,0,20,12,14,30,31,32,18,10,11,27,17,23,5,7,1,16,22,25,6,8,2,21,24,15,33,34,0,11,13,20,26,28,29,18,3,9,30,31,32,4,12,14,19,0,10,21,24,15,5,7,1,27,17,23,30,31,32,33,34,0,11,13,20,6,8,2,16,22,25,4,12,14,18,3,9,26,28,29,19,0,10,18,3,9,4,12,14,26,28,29,19,0,10,33,34,0,27,17,23,6,8,2,16,22,25,30,31,32,11,13,20,5,7,1,21,24,15,27,17,23,5,7,1,11,13,20,30,31,32,6,8,2,21,24,15,33,34,0,19,0,10,26,28,29,18,3,9,4,12,14,16,22,25,27,17,23,33,34,0,5,7,1,11,13,20,26,28,29,18,3,9,4,12,14,19,0,10,30,31,32,21,24,15,6,8,2,16,22,25,18,3,9,26,28,29,19,0,10,4,12,14,27,17,23,6,8,2,11,13,20,33,34,0,30,31,32,16,22,25,5,7,1,21,24,15,11,13,20,30,31,32,18,3,9,26,28,29,4,12,14,19,0,10,33,34,0,21,24,15,5,7,1,16,22,25,6,8,2,27,17,23,21,24,15,5,7,1,11,13,20,6,8,2,16,22,25,4,12,14,33,34,0,27,17,23,30,31,32,18,3,9,26,28,29,19,0,10,11,13,20,26,28,29,18,3,9,4,12,14,19,0,10,30,31,32,16,22,25,6,8,2,33,34,0,21,24,15,5,7,1,27,17,23,21,24,15,5,7,1,16,22,25,4,12,14,18,3,9,30,31,32,27,17,23,6,8,2,33,34,0,11,13,20,26,28,29,19,0,10,18,22,9,0,5,1,19,11,14,24,0,0,12,15,21,4,3,6,16,7,2,17,8,13,20,23,10};
static const int E3_VLD[441] = {1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1};

static inline int clamp_msg(int v) { return std::max(MSG_MIN, std::min(MSG_MAX, v)); }
static inline int clamp_acc(int v) { return std::max(ACC_MIN, std::min(ACC_MAX, v)); }

static inline int to_fixed(double x, int frac_bits) {
    double scale = static_cast<double>(1 << frac_bits);
    return clamp_acc(static_cast<int>(std::llround(x * scale)));
}

static inline int apply_gamma_ref(int diff, int gsel) {
    int s = (diff < 0) ? 1 : 0;
    int mag = s ? -diff : diff;
    int prod = (mag * gsel + 4) >> 3;
    return s ? -prod : prod;
}

static inline void tick(Vorbit_core_v6_3b_m3_oms_fast* top) {
    top->clk = 0; top->eval();
    top->clk = 1; top->eval();
}

struct DemData {
    int M = 0, N = 0, E = 0, num_layers = 0, k_obs = 0, rounds = 0, num_patterns = 0;
    double p_phys = 0.0;
    std::vector<double> probs, llr_init;
    std::vector<uint64_t> obs_mask;
    std::vector<int> row_ptr, col_idx;
};

static bool load_dem(const std::string& path, DemData& d) {
    std::ifstream in(path);
    if (!in) return false;
    std::string tok;
    in >> tok;
    if (tok == "V2") in >> d.M >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.num_patterns >> d.p_phys;
    else { d.M = std::stoi(tok); in >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.p_phys; }
    d.probs.resize(d.N);
    d.llr_init.resize(d.N);
    d.obs_mask.resize(d.N);
    for (int j = 0; j < d.N; j++) in >> d.probs[j];
    for (int j = 0; j < d.N; j++) in >> d.llr_init[j];
    for (int j = 0; j < d.N; j++) in >> d.obs_mask[j];
    // Line 4: metadata per variable (skip N ints)
    int tmp;
    for (int j = 0; j < d.N; j++) in >> tmp;
    d.row_ptr.resize(d.M + 1);
    for (int m = 0; m <= d.M; m++) in >> d.row_ptr[m];
    d.col_idx.resize(d.E);
    for (int e = 0; e < d.E; e++) in >> d.col_idx[e];
    return !in.fail();
}

struct RefOut {
    int conv, tot_it, leg;
    uint64_t true_obs, ref_pred_obs;
    int ref_log_err;
    std::vector<int> syn, gamma_vec, hard_ref;
};

static RefOut run_ref(const std::vector<std::vector<int>>& chk_vars,
                      const std::vector<double>& probs_g,
                      const std::vector<uint64_t>& obs_g,
                      const std::vector<int>& lam0_g,
                      int tot_ent,
                      std::mt19937& rng,
                      std::uniform_real_distribution<double>& u01,
                      std::uniform_int_distribution<int>& ug) {
    RefOut out;
    out.syn.assign(M_CHK, 0);
    out.gamma_vec.assign(N_VAR, 0);
    out.hard_ref.assign(N_VAR, 0);
    out.true_obs = 0;
    std::vector<uint8_t> err(N_VAR, 0);
    for (int j = 0; j < N_VAR; j++) {
        if (u01(rng) < probs_g[j]) {
            err[j] = 1;
            out.true_obs ^= obs_g[j];
        }
    }
    for (int i = 0; i < M_CHK; i++) {
        int par = 0;
        for (int v : chk_vars[i]) par ^= err[v];
        out.syn[i] = par;
    }
    for (int j = 0; j < N_VAR; j++) out.gamma_vec[j] = ug(rng);

    static const int SP_RND[27] = {
        0,2,4,6,8,10,12,1,3,5,7,9,11,
        0,2,4,6,8,10,12,1,3,5,7,9,11,
        0
    };
    static const int SP_COL[27] = {
        0,0,0,0,0,0,0,0,0,0,0,0,0,
        1,1,1,1,1,1,1,1,1,1,1,1,1,
        0
    };
    static const int SP_GRP[27] = {
        0,0,0,0,0,0,0,0,0,0,0,0,0,
        0,0,0,0,0,0,0,0,0,0,0,0,0,
        1
    };

    std::vector<int> lam = lam0_g, marg(N_VAR), c2v(tot_ent * LANES, 0);
    std::vector<int> marg_snap(N_VAR);
    int ref_conv = 0, ref_tot_it = 0, ref_leg = 0;
    for (int leg = 0; leg <= MAX_LEGS && !ref_conv; leg++) {
        ref_leg = leg;
        int n_it = (leg == 0) ? PRE_ITER : LEG_ITER;
        for (int j = 0; j < N_VAR; j++) marg[j] = lam[j];
        std::fill(c2v.begin(), c2v.end(), 0);
        for (int it = 0; it < n_it; it++) {
            ref_tot_it++;
            for (int sl = 0; sl < 27; sl++) {
                int r = SP_RND[sl], col = SP_COL[sl], grp = SP_GRP[sl];
                marg_snap = marg;
                int min1[LANES], min2[LANES], idx1[LANES], ps[LANES];
                for (int lane = 0; lane < LANES; lane++) {
                    min1[lane] = MSG_MAX; min2[lane] = MSG_MAX; idx1[lane] = 0;
                    ps[lane] = out.syn[r * LANES + lane];
                }
                for (int tt = 0; tt < E3_R_LEN[r]; tt++) {
                    for (int ee = 0; ee < 3; ee++) {
                        int sidx = (E3_R_START[r] + tt) * 3 + ee;
                        if (!E3_VLD[sidx]) continue;
                        int k = E3_K[sidx], ent = E3_ENT[sidx];
                        for (int p = 0; p < 40; p++) {
                            int vld = (r == 0) ? K2_R0_VLD[(col*2+grp)*40+p] : K2_MID_VLD[col*40+p];
                            if (!vld) continue;
                            int lane = (r == 0) ? K2_R0_LANE[(col*2+grp)*40+p] : K2_MID_LANE[col*40+p];
                            int vidx = chk_vars[r * LANES + lane][k];
                            int v = clamp_msg(marg_snap[vidx] - c2v[ent * LANES + lane]);
                            int sg = (v < 0) ? 1 : 0;
                            int mg = sg ? -v : v;
                            if (mg > MSG_MAX) mg = MSG_MAX;
                            ps[lane] ^= sg;
                            if (mg < min1[lane]) { min2[lane] = min1[lane]; min1[lane] = mg; idx1[lane] = k; }
                            else if (mg < min2[lane]) min2[lane] = mg;
                        }
                    }
                }
                for (int tt = 0; tt < E3_R_LEN[r]; tt++) {
                    for (int ee = 0; ee < 3; ee++) {
                        int sidx = (E3_R_START[r] + tt) * 3 + ee;
                        if (!E3_VLD[sidx]) continue;
                        int k = E3_K[sidx], ent = E3_ENT[sidx];
                        for (int p = 0; p < 40; p++) {
                            int vld = (r == 0) ? K2_R0_VLD[(col*2+grp)*40+p] : K2_MID_VLD[col*40+p];
                            if (!vld) continue;
                            int lane = (r == 0) ? K2_R0_LANE[(col*2+grp)*40+p] : K2_MID_LANE[col*40+p];
                            int vidx = chk_vars[r * LANES + lane][k];
                            int old_c = c2v[ent * LANES + lane];
                            int v = clamp_msg(marg_snap[vidx] - old_c);
                            int sg = (v < 0) ? 1 : 0;
                            int m1s = (leg == 0) ? ((3 * min1[lane] + 2) >> 2) : (min1[lane] > 0 ? min1[lane] - 1 : 0);
                            int m2s = (leg == 0) ? ((3 * min2[lane] + 2) >> 2) : (min2[lane] > 0 ? min2[lane] - 1 : 0);
                            int mag = (k == idx1[lane]) ? m2s : m1s;
                            int nc = clamp_msg((ps[lane] ^ sg) ? -mag : mag);
                            c2v[ent * LANES + lane] = nc;
                            marg[vidx] = clamp_acc(marg[vidx] + (nc - old_c));
                        }
                    }
                }
            }
            int ok = 1;
            for (int i = 0; i < M_CHK; i++) {
                int par = 0;
                for (int v : chk_vars[i]) par ^= (marg[v] < 0) ? 1 : 0;
                if (par != out.syn[i]) { ok = 0; break; }
            }
            if (ok) { ref_conv = 1; break; }
        }
        if (!ref_conv && leg < MAX_LEGS) {
            for (int j = 0; j < N_VAR; j++) {
                int diff = marg[j] - lam0_g[j];
                int gd = apply_gamma_ref(diff, (leg == 0) ? 8 : out.gamma_vec[j]);
                lam[j] = clamp_acc(lam0_g[j] + gd);
            }
        }
    }
    out.ref_pred_obs = 0;
    for (int j = 0; j < N_VAR; j++) {
        out.hard_ref[j] = (marg[j] < 0) ? 1 : 0;
        if (out.hard_ref[j]) out.ref_pred_obs ^= obs_g[j];
    }
    out.conv = ref_conv;
    out.tot_it = ref_tot_it;
    out.leg = ref_leg;
    out.ref_log_err = (!ref_conv || (out.ref_pred_obs != out.true_obs)) ? 1 : 0;
    return out;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    if (argc < 4) {
        std::fprintf(stderr, "Usage: %s <n_pairs> <dem_path> <graph_144.txt> [seed]\n", argv[0]);
        return 1;
    }
    int n_pairs = std::atoi(argv[1]);
    std::string dem_path = argv[2];
    std::string graph_path = argv[3];
    uint32_t seed = (argc > 4) ? static_cast<uint32_t>(std::strtoul(argv[4], nullptr, 10)) : 20261231u;
    if (n_pairs <= 0) {
        std::fprintf(stderr, "n_pairs must be > 0\n");
        return 1;
    }

    DemData dem;
    if (!load_dem(dem_path, dem)) {
        std::fprintf(stderr, "Failed to load DEM: %s\n", dem_path.c_str());
        return 1;
    }
    if (dem.M != M_CHK || dem.N != N_VAR) {
        std::fprintf(stderr, "DEM size mismatch: got M=%d N=%d, expected %d %d\n", dem.M, dem.N, M_CHK, N_VAR);
        return 1;
    }

    std::ifstream gf(graph_path);
    if (!gf) {
        std::fprintf(stderr, "Failed to open graph: %s\n", graph_path.c_str());
        return 1;
    }
    std::vector<std::vector<int>> chk_vars(M_CHK);
    int tot_ent = 0;
    for (int r = 0; r < ROUNDS; r++) {
        for (int lane = 0; lane < LANES; lane++) {
            int ci = r * LANES + lane, deg = 0;
            gf >> deg;
            if (lane == 0) tot_ent += deg;
            chk_vars[ci].resize(deg);
            for (int k = 0; k < deg; k++) gf >> chk_vars[ci][k];
        }
    }
    // Skip synthetic lam0 in graph_144.txt; we use exact quantized DEM priors instead.

    // Build exact unique 1-to-1 bijection g2d[v_graph] -> j_dem via check-index signatures.
    std::vector<std::vector<int>> g_cols(N_VAR), d_cols(N_VAR);
    for (int m = 0; m < M_CHK; m++) {
        for (int v : chk_vars[m]) g_cols[v].push_back(m);
        for (int e = dem.row_ptr[m]; e < dem.row_ptr[m + 1]; e++) d_cols[dem.col_idx[e]].push_back(m);
    }
    std::map<std::vector<int>, int> d_sig;
    for (int j = 0; j < N_VAR; j++) {
        std::sort(d_cols[j].begin(), d_cols[j].end());
        auto [it, inserted] = d_sig.emplace(d_cols[j], j);
        if (!inserted) {
            std::fprintf(stderr, "Non-unique DEM column signature at j=%d\n", j);
            return 1;
        }
    }
    std::vector<int> g2d(N_VAR, -1);
    for (int v = 0; v < N_VAR; v++) {
        std::sort(g_cols[v].begin(), g_cols[v].end());
        auto it = d_sig.find(g_cols[v]);
        if (it == d_sig.end()) {
            std::fprintf(stderr, "Unmatched graph variable signature at v=%d\n", v);
            return 1;
        }
        g2d[v] = it->second;
    }

    // Reorder DEM probabilities, obs masks, and quantized priors (frac_bits=1) into graph_144 order.
    std::vector<double> probs_g(N_VAR);
    std::vector<uint64_t> obs_g(N_VAR);
    std::vector<int> lam0_g(N_VAR);
    for (int v = 0; v < N_VAR; v++) {
        int j = g2d[v];
        probs_g[v] = dem.probs[j];
        obs_g[v] = dem.obs_mask[j];
        lam0_g[v] = to_fixed(dem.llr_init[j], 1);
    }

    auto* top = new Vorbit_core_v6_3b_m3_oms_fast;
    top->rst_n = 0; top->start = 0; top->slot_sel = 0; top->win_advance = 0; top->hard_re = 0;
    top->lam0_we = 0; top->gamma_we = 0; top->syn_we = 0;
    for (int i = 0; i < 4; i++) tick(top);
    top->rst_n = 1;

    constexpr int LAM0_WORDS = (LANES * Q_ACC + 31) / 32;
    for (int sl = 0; sl < 2; sl++) {
        top->slot_sel = sl;
        for (int p = 0; p < NUM_PAT; p++) {
            top->lam0_we = 1; top->lam0_pat_addr = p;
            for (int w = 0; w < LAM0_WORDS; w++) top->lam0_wdata[w] = 0;
            for (int lane = 0; lane < LANES; lane++) {
                uint32_t val = static_cast<uint32_t>(clamp_acc(lam0_g[p * LANES + lane])) & ((1u << Q_ACC) - 1u);
                int bit = lane * Q_ACC, wi = bit / 32, off = bit % 32;
                top->lam0_wdata[wi] |= (val << off);
                if (off > (32 - Q_ACC) && (wi + 1) < LAM0_WORDS)
                    top->lam0_wdata[wi + 1] |= (val >> (32 - off));
            }
            tick(top);
        }
        top->lam0_we = 0;
    }

    std::mt19937 rng(seed);
    std::uniform_real_distribution<double> u01(0.0, 1.0);
    std::uniform_int_distribution<int> ug(0, 7);

    int matched_shots = 0;
    int ref_conv_cnt = 0, rtl_conv_cnt = 0;
    int ref_log_err_cnt = 0, rtl_log_err_cnt = 0;
    int ref_unconv_cnt = 0, rtl_unconv_cnt = 0;
    int mm_conv = 0, mm_it = 0, mm_hard = 0, mm_obs = 0, mm_log = 0;
    long long sum_pair_cyc = 0;

    for (int pr = 0; pr < n_pairs; pr++) {
        RefOut ref[2];
        ref[0] = run_ref(chk_vars, probs_g, obs_g, lam0_g, tot_ent, rng, u01, ug);
        ref[1] = run_ref(chk_vars, probs_g, obs_g, lam0_g, tot_ent, rng, u01, ug);

        for (int sl = 0; sl < 2; sl++) {
            top->slot_sel = sl;
            for (int r = 0; r < ROUNDS; r++) {
                uint32_t sw[3] = {0, 0, 0};
                for (int lane = 0; lane < LANES; lane++)
                    if (ref[sl].syn[r * LANES + lane]) sw[lane / 32] |= (1u << (lane % 32));
                top->syn_we = 1; top->syn_rnd_addr = r;
                for (int w = 0; w < 3; w++) top->syn_wdata[w] = sw[w];
                tick(top);
            }
            top->syn_we = 0;
            for (int p = 0; p < NUM_PAT; p++) {
                top->gamma_we = 1; top->gamma_pat_addr = p;
                uint32_t gw[7] = {0, 0, 0, 0, 0, 0, 0};
                for (int lane = 0; lane < LANES; lane++) {
                    uint32_t g = ref[sl].gamma_vec[p * LANES + lane] & 7;
                    int bit = lane * 3;
                    gw[bit / 32] |= g << (bit % 32);
                    if ((bit % 32) > 29) gw[bit / 32 + 1] |= g >> (32 - (bit % 32));
                }
                for (int w = 0; w < 7; w++) top->gamma_wdata[w] = gw[w];
                tick(top);
            }
            top->gamma_we = 0;
        }

        top->start = 1; tick(top); top->start = 0;
        int guard = 0;
        while (!top->done && guard < 20000000) { tick(top); guard++; }
        if (!top->done) { std::fprintf(stderr, "FAIL: RTL timeout on pair %d\n", pr); return 1; }

        int got_conv[2] = { top->converged_slot & 1, (top->converged_slot >> 1) & 1 };
        int got_it[2]   = { (int)top->total_iters_s0, (int)top->total_iters_s1 };
        int got_leg[2]  = { (int)top->final_leg_s0, (int)top->final_leg_s1 };
        for (int sl = 0; sl < 2; sl++) {
            bool slot_ok = true;
            if (got_conv[sl] != ref[sl].conv) { mm_conv++; slot_ok = false; }
            if (got_it[sl] != ref[sl].tot_it || got_leg[sl] != ref[sl].leg) { mm_it++; slot_ok = false; }
            uint64_t rtl_pred_obs = 0;
            top->slot_sel = sl;
            for (int p = 0; p < NUM_PAT; p++) {
                top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
                for (int lane = 0; lane < LANES; lane++) {
                    int v = p * LANES + lane;
                    int got_b = (top->hard_rdata[lane / 32] >> (lane % 32)) & 1;
                    if (got_b) rtl_pred_obs ^= obs_g[v];
                    if (got_b != ref[sl].hard_ref[v]) { mm_hard++; slot_ok = false; }
                }
            }
            int rtl_log_err = (!got_conv[sl] || (rtl_pred_obs != ref[sl].true_obs)) ? 1 : 0;
            if (rtl_pred_obs != ref[sl].ref_pred_obs) { mm_obs++; slot_ok = false; }
            if (rtl_log_err != ref[sl].ref_log_err) { mm_log++; slot_ok = false; }
            if (slot_ok) matched_shots++;
            ref_conv_cnt += ref[sl].conv;
            rtl_conv_cnt += got_conv[sl];
            if (!ref[sl].conv) ref_unconv_cnt++;
            if (!got_conv[sl]) rtl_unconv_cnt++;
            ref_log_err_cnt += ref[sl].ref_log_err;
            rtl_log_err_cnt += rtl_log_err;
        }
        sum_pair_cyc += top->cycle_count;
    }

    int total_shots = n_pairs * 2;
    int mismatched_shots = total_shots - matched_shots;
    double ref_ler = 1.0 - std::pow(1.0 - (double)ref_log_err_cnt / total_shots, 1.0 / (dem.rounds));
    double rtl_ler = 1.0 - std::pow(1.0 - (double)rtl_log_err_cnt / total_shots, 1.0 / (dem.rounds));
    double mean_pair_cyc = (double)sum_pair_cyc / n_pairs;
    double amort_shot = mean_pair_cyc / 2.0;
    const char* status = (mismatched_shots == 0) ? "PASS" : "FAIL";
    std::printf("%s | p=%.4f | %d/%d EXACT | MM(conv=%d,it=%d,hard=%d,obs=%d,log_err=%d) | "
                "REF(conv=%d/%d, log_err=%d, unconv=%d, ler/rnd=%.3e) | "
                "RTL(conv=%d/%d, log_err=%d, unconv=%d, ler/rnd=%.3e) | "
                "cyc/shot=%.1f\n",
                status, dem.p_phys, matched_shots, total_shots,
                mm_conv, mm_it, mm_hard, mm_obs, mm_log,
                ref_conv_cnt, total_shots, ref_log_err_cnt, ref_unconv_cnt, ref_ler,
                rtl_conv_cnt, total_shots, rtl_log_err_cnt, rtl_unconv_cnt, rtl_ler,
                amort_shot);
    return (mismatched_shots == 0) ? 0 : 1;
}
