// Real Stim circuit-level DEM streaming benchmark (WINDOW_MODE=1, WIN_W=12, WIN_C=8)
// Measures exact cycles, conv, observable error rate, and streaming commit throughput (C=8)
// across sliding ring-buffer windows (win_base: 0 -> 8 -> 4 -> 0 -> ...).
//
// By default, samples ONLY real Stim DEM error mechanisms strictly inside rounds 0..11
// (excluding the 720 variables touching masked round 12) so the 12-round window syndrome
// is physically consistent. Pass --all13 as the 5th arg to include round-12 errors for
// diagnostic comparison only.
//
// Compile with:
//   -DTOP_HEADER='"Vorbit_core_s6.h"' -DTOP_CLASS=Vorbit_core_s6
// (or stream v1 equivalents).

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
#include TOP_HEADER
#include "verilated.h"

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
    std::string tok; in >> tok;
    if (tok == "V2") in >> d.M >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.num_patterns >> d.p_phys;
    else { d.M = std::stoi(tok); in >> d.N >> d.E >> d.num_layers >> d.k_obs >> d.rounds >> d.p_phys; }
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
    Verilated::commandArgs(argc, argv);
    if (argc < 4) {
        std::fprintf(stderr, "Usage: %s <n_pairs> <dem_path> <graph_144.txt> [seed] [--all13]\n", argv[0]);
        return 1;
    }
    int n_pairs = std::atoi(argv[1]);
    std::string dem_path = argv[2], graph_path = argv[3];
    uint32_t seed = 20261231u;
    bool all13 = false;
    for (int i = 4; i < argc; i++) {
        std::string a(argv[i]);
        if (a == "--all13") all13 = true;
        else if (a.rfind("+", 0) != 0) seed = static_cast<uint32_t>(std::strtoul(a.c_str(), nullptr, 10));
    }

    DemData dem;
    if (!load_dem(dem_path, dem) || dem.M != M_CHK || dem.N != N_VAR) {
        std::fprintf(stderr, "Failed to load valid DEM: %s\n", dem_path.c_str()); return 1;
    }
    std::ifstream gf(graph_path);
    if (!gf) { std::fprintf(stderr, "Failed to open graph: %s\n", graph_path.c_str()); return 1; }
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
    int n_pure = 0;
    for (int v = 0; v < N_VAR; v++) if (!touches_r12[v]) n_pure++;

    // Build exact unique 1-to-1 bijection g2d[v_graph] -> j_dem
    std::vector<std::vector<int>> g_cols(N_VAR), d_cols(N_VAR);
    for (int m = 0; m < M_CHK; m++) {
        for (int v : chk_vars[m]) g_cols[v].push_back(m);
        for (int e = dem.row_ptr[m]; e < dem.row_ptr[m + 1]; e++) d_cols[dem.col_idx[e]].push_back(m);
    }
    std::map<std::vector<int>, int> d_sig;
    for (int j = 0; j < N_VAR; j++) {
        std::sort(d_cols[j].begin(), d_cols[j].end());
        if (!d_sig.emplace(d_cols[j], j).second) { std::fprintf(stderr, "Non-unique DEM sig\n"); return 1; }
    }
    std::vector<double> probs_g(N_VAR);
    std::vector<uint64_t> obs_g(N_VAR);
    std::vector<int> lam0_g(N_VAR);
    for (int v = 0; v < N_VAR; v++) {
        std::sort(g_cols[v].begin(), g_cols[v].end());
        auto it = d_sig.find(g_cols[v]);
        if (it == d_sig.end()) { std::fprintf(stderr, "Missing graph sig\n"); return 1; }
        int j = it->second;
        probs_g[v] = dem.probs[j];
        obs_g[v] = dem.obs_mask[j];
        lam0_g[v] = to_fixed(dem.llr_init[j], 1);
    }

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

    long long sum_pair_cyc = 0;
    long long sum_it = 0;
    long long sum_errs = 0;
    int conv_cnt = 0, obs_err_cnt = 0, log_err_cnt = 0;
    std::vector<int> cyc_samples; cyc_samples.reserve(n_pairs);

    for (int pr = 0; pr < n_pairs; pr++) {
        int wb = (int)top->win_base_rnd;
        uint64_t true_obs[2] = {0, 0};
        for (int sl = 0; sl < 2; sl++) {
            std::vector<uint8_t> err(N_VAR, 0);
            for (int v = 0; v < N_VAR; v++) {
                if (!all13 && touches_r12[v]) continue;
                if (u01(rng) < probs_g[v]) { err[v] = 1; true_obs[sl] ^= obs_g[v]; sum_errs++; }
            }
            std::vector<int> syn(M_CHK, 0);
            for (int m = 0; m < M_CHK; m++) {
                int par = 0; for (int v : chk_vars[m]) par ^= err[v]; syn[m] = par;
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
            // Keep physical round 12 zero
            {
                uint32_t sw[3] = {0, 0, 0};
                top->syn_we = 1; top->syn_rnd_addr = 12;
                for (int w = 0; w < 3; w++) top->syn_wdata[w] = sw[w];
                tick(top);
            }
            top->syn_we = 0;
            // s5: on-chip 64-bit Galois LFSR generates per-lane 3-bit gamma (0 host cycles!)
            top->gamma_we = 0;
        }

        top->start = 1; tick(top); top->start = 0;
        int guard = 0;
        while (!top->done && guard < 20000000) { tick(top); guard++; }
        if (!top->done) { std::fprintf(stderr, "TIMEOUT on pair %d\n", pr); return 1; }

        int got_conv[2] = { top->converged_slot & 1, (top->converged_slot >> 1) & 1 };
        sum_it += (int)top->total_iters_s0 + (int)top->total_iters_s1;
        for (int sl = 0; sl < 2; sl++) {
            uint64_t pred_obs = 0;
            top->slot_sel = sl;
            for (int p = 0; p < NUM_PAT; p++) {
                top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
                for (int lane = 0; lane < LANES; lane++)
                    if ((top->hard_rdata[lane / 32] >> (lane % 32)) & 1) pred_obs ^= obs_g[p * LANES + lane];
            }
            conv_cnt += got_conv[sl];
            if (pred_obs != true_obs[sl]) obs_err_cnt++;
            if (!got_conv[sl] || (pred_obs != true_obs[sl])) log_err_cnt++;
        }
        sum_pair_cyc += top->cycle_count;
        cyc_samples.push_back((int)top->cycle_count);

        // Advance ring buffer by WIN_C=8 every pair!
        top->win_advance = 1; tick(top); top->win_advance = 0;
    }

    std::sort(cyc_samples.begin(), cyc_samples.end());
    int total_shots = n_pairs * 2;
    double mean_cyc_shot = (double)sum_pair_cyc / total_shots;
    double mean_it = (double)sum_it / total_shots;
    double mean_err = (double)sum_errs / total_shots;
    double p90 = cyc_samples[(int)(0.90 * (n_pairs - 1))] / 2.0;
    double p99 = cyc_samples[(int)(0.99 * (n_pairs - 1))] / 2.0;
    std::printf("DEM p=%.4f | mode=%s (%d/%d vars) | E[#err]=%.2f | N=%d shots | conv=%d/%d | obs_err=%d | log_err=%d | "
                "mean_it=%.3f | cyc/shot=%.1f (p90=%.1f, p99=%.1f)\n",
                dem.p_phys, all13 ? "all13_diag" : "win0_11_clean",
                all13 ? N_VAR : n_pure, N_VAR, mean_err, total_shots,
                conv_cnt, total_shots, obs_err_cnt, log_err_cnt,
                mean_it, mean_cyc_shot, p90, p99);
    delete top;
    return 0;
}
