// Paired McNemar driver for orbit_core_s6:
// Uses two SEPARATE RNGs (rng_err for DEM errors, rng_gam for host gamma_we when USE_LFSR=0)
// so both USE_ONCHIP_LFSR=1 and USE_ONCHIP_LFSR=0 see the EXACT SAME shot-by-shot syndromes.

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

#ifndef TOP_HEADER
#define TOP_HEADER "Vorbit_core_s6.h"
#endif
#ifndef TOP_CLASS
#define TOP_CLASS Vorbit_core_s6
#endif
#ifndef USE_HOST_GAMMA
#define USE_HOST_GAMMA 0
#endif
#include TOP_HEADER
#include "verilated.h"

double sc_time_stamp() { return 0.0; }

static constexpr int LANES = 72, ROUNDS = 13, NUM_PAT = 122;
static constexpr int M_CHK = ROUNDS * LANES, N_VAR = NUM_PAT * LANES;
static constexpr int Q_ACC = 7;
static constexpr int ACC_MAX = (1 << (Q_ACC - 1)) - 1, ACC_MIN = -(1 << (Q_ACC - 1));
static constexpr int WIN_W = 12, WIN_C = 8;

static inline int clamp_acc(int v) { return std::max(ACC_MIN, std::min(ACC_MAX, v)); }
static inline int to_fixed(double x, int frac_bits) {
    return clamp_acc(static_cast<int>(std::llround(x * static_cast<double>(1 << frac_bits))));
}
static inline void tick(TOP_CLASS* top) { top->clk = 0; top->eval(); top->clk = 1; top->eval(); }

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
    std::string tok; if (!(in >> tok)) return false;
    if (tok == "V2") {
        if (!(in >> d.M >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.num_patterns >> d.p_phys)) return false;
    } else {
        d.M = std::stoi(tok);
        if (!(in >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.p_phys)) return false;
    }
    d.probs.resize(d.N); d.llr_init.resize(d.N); d.obs_mask.resize(d.N);
    for (int j = 0; j < d.N; j++) in >> d.probs[j];
    for (int j = 0; j < d.N; j++) in >> d.llr_init[j];
    for (int j = 0; j < d.N; j++) in >> d.obs_mask[j];
    int tmp; for (int j = 0; j < d.N; j++) in >> tmp;
    d.row_ptr.resize(d.M + 1); for (int m = 0; m <= d.M; m++) in >> d.row_ptr[m];
    d.col_idx.resize(d.E); for (int e = 0; e < d.E; e++) in >> d.col_idx[e];
    return !in.fail();
}

int main(int argc, char** argv) {
    if (argc < 6) {
        std::fprintf(stderr, "Usage: %s <n_pairs> <dem_path> <graph_144.txt> <seed> <out_txt>\n", argv[0]);
        return 1;
    }
    int n_pairs = std::atoi(argv[1]);
    std::string dem_path = argv[2], graph_path = argv[3], out_path = argv[5];
    uint64_t seed = std::strtoull(argv[4], nullptr, 10);

    DemData dem;
    if (!load_dem(dem_path, dem) || dem.M != M_CHK || dem.N != N_VAR) return 1;
    std::ifstream gf(graph_path);
    if (!gf) return 1;
    std::vector<std::vector<int>> chk_vars(M_CHK);
    std::vector<uint8_t> touches_r12(N_VAR, 0);
    for (int r = 0; r < ROUNDS; r++)
        for (int lane = 0; lane < LANES; lane++) {
            int ci = r * LANES + lane, deg = 0; gf >> deg;
            chk_vars[ci].resize(deg);
            for (int k = 0; k < deg; k++) {
                gf >> chk_vars[ci][k];
                if (r == 12) touches_r12[chk_vars[ci][k]] = 1;
            }
        }
    std::vector<std::vector<int>> g_cols(N_VAR), d_cols(N_VAR);
    for (int m = 0; m < M_CHK; m++) {
        for (int v : chk_vars[m]) g_cols[v].push_back(m);
        for (int e = dem.row_ptr[m]; e < dem.row_ptr[m + 1]; e++) d_cols[dem.col_idx[e]].push_back(m);
    }
    std::map<std::vector<int>, int> d_sig;
    for (int j = 0; j < N_VAR; j++) { std::sort(d_cols[j].begin(), d_cols[j].end()); d_sig[d_cols[j]] = j; }
    std::vector<double> probs_g(N_VAR);
    std::vector<uint64_t> obs_g(N_VAR);
    std::vector<int> lam0_g(N_VAR);
    std::vector<int> active_vars;
    for (int v = 0; v < N_VAR; v++) {
        std::sort(g_cols[v].begin(), g_cols[v].end());
        int j = d_sig[g_cols[v]];
        probs_g[v] = dem.probs[j]; obs_g[v] = dem.obs_mask[j]; lam0_g[v] = to_fixed(dem.llr_init[j], 1);
        if (!touches_r12[v]) active_vars.push_back(v);
    }
    std::vector<std::vector<int>> v2c(N_VAR);
    for (int m = 0; m < M_CHK; m++) for (int v : chk_vars[m]) v2c[v].push_back(m);

    auto* top = new TOP_CLASS;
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
                if (off > (32 - Q_ACC) && (wi + 1) < LAM0_WORDS) top->lam0_wdata[wi + 1] |= (val >> (32 - off));
            }
            tick(top);
        }
        top->lam0_we = 0;
    }

    std::mt19937_64 rng_err(seed);
    std::mt19937_64 rng_gam(seed ^ 0x9E3779B97F4A7C15ULL);
    std::uniform_real_distribution<double> u01(0.0, 1.0);
    std::uniform_int_distribution<int> ug(0, 7);

    std::ofstream out(out_path);
    uint8_t syn[M_CHK];
    int conv_cnt = 0, obs_err_cnt = 0;
    long long sum_cyc = 0;

    for (int pr = 0; pr < n_pairs; pr++) {
        int wb = static_cast<int>(top->win_base_rnd);
        uint64_t true_obs[2] = {0, 0};
        for (int sl = 0; sl < 2; sl++) {
            std::fill(syn, syn + M_CHK, 0);
            for (int v : active_vars) {
                if (u01(rng_err) < probs_g[v]) {
                    true_obs[sl] ^= obs_g[v];
                    for (int m : v2c[v]) syn[m] ^= 1;
                }
            }
            top->slot_sel = sl;
            for (int r = 0; r < WIN_W; r++) {
                int phys = (wb + r) % WIN_W;
                uint32_t sw[3] = {0, 0, 0};
                for (int lane = 0; lane < LANES; lane++)
                    if (syn[r * LANES + lane]) sw[lane / 32] |= (1u << (lane % 32));
                top->syn_we = 1; top->syn_rnd_addr = phys;
                for (int w = 0; w < 3; w++) top->syn_wdata[w] = sw[w];
                tick(top);
            }
            top->syn_we = 1; top->syn_rnd_addr = 12;
            for (int w = 0; w < 3; w++) top->syn_wdata[w] = 0;
            tick(top);
            top->syn_we = 0;

#if USE_HOST_GAMMA
            // Reference BRAM gamma_we (3-bit/lane packed into 216b words)
            for (int p = 0; p < NUM_PAT; p++) {
                top->gamma_we = 1; top->gamma_pat_addr = p;
                for (int w = 0; w < 7; w++) top->gamma_wdata[w] = 0;
                for (int lane = 0; lane < LANES; lane++) {
                    uint32_t gv = static_cast<uint32_t>(ug(rng_gam)) & 7u;
                    int bit = lane * 3, wi = bit / 32, off = bit % 32;
                    top->gamma_wdata[wi] |= (gv << off);
                    if (off > 29 && (wi + 1) < 7) top->gamma_wdata[wi + 1] |= (gv >> (32 - off));
                }
                tick(top);
            }
            top->gamma_we = 0;
#else
            top->gamma_we = 0;
#endif
        }

        top->start = 1; tick(top); top->start = 0;
        int guard = 0;
        while (!top->done && guard < 20000000) { tick(top); guard++; }
        if (!top->done) return 2;

        int got_conv[2] = { top->converged_slot & 1, (top->converged_slot >> 1) & 1 };
        sum_cyc += top->cycle_count;
        for (int sl = 0; sl < 2; sl++) {
            uint64_t pred_obs = 0;
            top->slot_sel = sl;
            for (int p = 0; p < NUM_PAT; p++) {
                top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
                for (int lane = 0; lane < LANES; lane++)
                    if ((top->hard_rdata[lane / 32] >> (lane % 32)) & 1) pred_obs ^= obs_g[p * LANES + lane];
            }
            int oe = (pred_obs != true_obs[sl]) ? 1 : 0;
            conv_cnt += got_conv[sl];
            obs_err_cnt += oe;
            out << (pr * 2 + sl) << " " << got_conv[sl] << " " << oe << "\n";
        }
        top->win_advance = 1; tick(top); top->win_advance = 0;
    }
    std::printf("host_gamma=%d | p=%.4f | shots=%d | conv=%d | obs_err=%d | cyc/shot=%.1f\n",
                USE_HOST_GAMMA, dem.p_phys, n_pairs * 2, conv_cnt, obs_err_cnt,
                static_cast<double>(sum_cyc) / (n_pairs * 2));
    delete top;
    return 0;
}
