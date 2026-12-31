// ============================================================================
// orbit_dirty_skip_omp.cpp
// Feasibility gate for Dirty-Aware Quiet-Round Skipping (5G NR family)
// on exact ORBIT v6_3b_250 arithmetic (M3_rndboth_m15_q7) and BB144 Stim DEMs.
//
// Modes:
//   0 = baseline         : full-pass (0% skip, matches paper_ler_bb144.csv)
//   1 = round_dirty_prop : 13-bit mask; init syn_pop[r]>0; prop on marg change
//   2 = round_dirty_pm1  : 13-bit mask; init syn_pop[r]>0 + r+/-1; prop on marg change
//   3 = chk_dirty_prop   : 936-bit mask; init syn[i]!=0; prop on c2v change
//
// Reports exact LER/round (95% Wilson CI), mean/p50/p90/p99 iters, AND
// skip rates over NON-ZERO-SYNDROME shots (zero-syn shots already exit at it=0):
//   - chk_skip%    : % of individual check updates skipped
//   - rnd_skip%    : % of round-passes skipped (all 72 checks in round clean)
//   - e3_skip%     : % of E=3 packed groups skipped (all 3 checks in group clean)
//
// Compile:
//   g++ -O3 -std=c++17 -fopenmp -march=native orbit_dirty_skip_omp.cpp -o orbit_dirty_skip_omp
// ============================================================================
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <string>
#include <vector>

#ifdef _OPENMP
#include <omp.h>
#endif

struct Rng {
    uint64_t state;
    explicit Rng(uint64_t seed) : state(seed) {}
    inline uint64_t next_u64() {
        uint64_t z = (state += 0x9E3779B97F4A7C15ULL);
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
        return z ^ (z >> 31);
    }
    inline double next_double() {
        return (next_u64() >> 11) * (1.0 / 9007199254740992.0);
    }
};

static inline uint64_t hash_shot(uint64_t base, uint64_t shot_id) {
    uint64_t z = base ^ (shot_id * 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

static inline int32_t clamp_signed(int32_t v, int bits) {
    int32_t qmax = (1 << (bits - 1)) - 1;
    int32_t qmin = -(1 << (bits - 1));
    if (v > qmax) return qmax;
    if (v < qmin) return qmin;
    return v;
}

static inline int32_t to_fixed(double x, int frac_bits, int bits) {
    double scale = static_cast<double>(1 << frac_bits);
    return clamp_signed(static_cast<int32_t>(std::llround(x * scale)), bits);
}

static inline int32_t scale_075_rnd(int32_t m) {
    return (3 * m + 2) >> 2;
}

static inline int32_t apply_gamma_rtl(int32_t diff, int gs) {
    bool s = (diff < 0);
    int32_t mag = s ? -diff : diff;
    int32_t prod = (mag * gs + 4) >> 3;
    return s ? -prod : prod;
}

static void wilson_ci95(uint64_t k, uint64_t n, double& lo, double& hi) {
    if (n == 0) { lo = 0.0; hi = 1.0; return; }
    const double z = 1.959963984540054;
    double p = static_cast<double>(k) / static_cast<double>(n);
    double z2 = z * z;
    double denom = 1.0 + z2 / n;
    double center = (p + z2 / (2.0 * n)) / denom;
    double half = (z / denom) * std::sqrt((p * (1.0 - p) + z2 / (4.0 * n)) / n);
    lo = std::max(0.0, center - half);
    hi = std::min(1.0, center + half);
}

int main(int argc, char** argv) {
    if (argc < 2) {
        std::cerr << "Usage: orbit_dirty_skip_omp <dem_file> [--shots N] [--csv path]\n";
        return 1;
    }
    std::string dem_file = argv[1];
    uint64_t total_shots_cfg = 40960ULL;
    std::string csv_out = "dirty_skip_bb144.csv";
    for (int i = 2; i < argc; i++) {
        std::string a = argv[i];
        if (a == "--shots" && i + 1 < argc) total_shots_cfg = std::stoull(argv[++i]);
        else if (a == "--csv" && i + 1 < argc) csv_out = argv[++i];
    }

    std::ifstream in(dem_file);
    if (!in) { std::cerr << "Cannot open " << dem_file << "\n"; return 1; }
    std::string tok; in >> tok;
    int M, N, E, num_layers, k_obs, rounds, num_patterns = 0;
    double p_phys;
    if (tok == "V2") in >> M >> N >> E >> num_layers >> k_obs >> rounds >> num_patterns >> p_phys;
    else { M = std::stoi(tok); in >> N >> E >> num_layers >> k_obs >> rounds >> p_phys; }

    std::vector<double> probs(N), llr_init(N);
    std::vector<uint64_t> obs_mask(N);
    std::vector<int> pat_id(N, 0);
    for (int j = 0; j < N; j++) in >> probs[j];
    for (int j = 0; j < N; j++) in >> llr_init[j];
    for (int j = 0; j < N; j++) in >> obs_mask[j];
    if (tok == "V2") for (int j = 0; j < N; j++) in >> pat_id[j];

    std::vector<int> chk_start(M + 1), edge_var(E), edge_chk(E);
    for (int i = 0; i <= M; i++) in >> chk_start[i];
    for (int e = 0; e < E; e++) in >> edge_var[e];
    for (int e = 0; e < E; e++) in >> edge_chk[e];

    std::vector<std::vector<int>> layers(num_layers);
    std::vector<int> chk_round(M, 0);
    for (int l = 0; l < num_layers; l++) {
        int sz; in >> sz;
        layers[l].resize(sz);
        for (int k = 0; k < sz; k++) {
            in >> layers[l][k];
            chk_round[layers[l][k]] = l;
        }
    }

    // Flat CSC var -> checks (and var -> round bitmask)
    std::vector<int> var_deg(N, 0);
    for (int e = 0; e < E; e++) var_deg[edge_var[e]]++;
    std::vector<int> var_start(N + 1, 0);
    for (int j = 0; j < N; j++) var_start[j + 1] = var_start[j] + var_deg[j];
    std::vector<int> var_chks(E, 0);
    std::vector<uint32_t> var_rmask(N, 0);
    std::vector<int> cur = var_start;
    for (int e = 0; e < E; e++) {
        int v = edge_var[e], c = edge_chk[e];
        var_chks[cur[v]++] = c;
        var_rmask[v] |= (1u << chk_round[c]);
    }

    // Exact M3_rndboth_m15_q7 parameters
    const int Q_MSG = 5, FRAC = 1, Q_ACC = 7;
    const int32_t MSG_MAX = (1 << (Q_MSG - 1)) - 1;
    const int PRE_ITER = 20, MAX_LEGS = 5, LEG_ITER = 20;
    const int MAX_IT = PRE_ITER + MAX_LEGS * LEG_ITER;
    std::vector<int32_t> lam0_int(N);
    for (int j = 0; j < N; j++) lam0_int[j] = to_fixed(llr_init[j], FRAC, Q_ACC);

    const uint64_t BASE_NOISE_SEED = 0x20261223ULL;
    const uint64_t BASE_DEC_SEED   = 0x77777777ULL;
    const char* MODE_NAMES[4] = {"baseline", "round_dirty_prop", "round_dirty_pm1", "chk_dirty_prop"};

    bool write_hdr = false;
    { std::ifstream cf(csv_out); write_hdr = !cf.good(); }
    std::ofstream csv(csv_out, std::ios::app);
    if (write_hdr) {
        csv << "p,mode,shots,nonzero_shots,logical_errors,LER_round,CI95_low,CI95_high,"
            << "mean_iter,p50_iter,p90_iter,p99_iter,chk_skip_pct,rnd_skip_pct,e3_skip_pct,elapsed_s\n";
    }

    std::cout << "=== ORBIT Dirty-Aware Quiet-Round Skipping Gate (M3_rndboth_m15_q7) | p=" << p_phys
              << " | N=" << total_shots_cfg << " ===\n";

    for (int mode = 0; mode < 4; mode++) {
        auto t0 = std::chrono::steady_clock::now();
        uint64_t total_err = 0, nz_shots = 0, sum_iter = 0;
        uint64_t chk_total = 0, chk_skipped = 0;
        uint64_t rnd_total = 0, rnd_skipped = 0;
        uint64_t e3_total = 0, e3_skipped = 0;
        std::vector<uint64_t> iter_hist(MAX_IT + 1, 0);

        #pragma omp parallel reduction(+:total_err,nz_shots,sum_iter,chk_total,chk_skipped,rnd_total,rnd_skipped,e3_total,e3_skipped)
        {
            std::vector<uint8_t> syn(M), par(M), hard(N);
            std::vector<uint8_t> dirty_c(M), dirty_c_next(M);
            std::vector<int32_t> lam_i(N), marg_i(N), c2v_i(E);
            std::vector<int> gamma_lvl(N);
            std::vector<uint64_t> local_hist(MAX_IT + 1, 0);

            #pragma omp for schedule(dynamic, 32)
            for (uint64_t sid = 0; sid < total_shots_cfg; sid++) {
                Rng rng_n(hash_shot(BASE_NOISE_SEED, sid));
                Rng rng_d(hash_shot(BASE_DEC_SEED, sid));

                std::fill(syn.begin(), syn.end(), 0);
                uint64_t true_obs = 0;
                for (int j = 0; j < N; j++) {
                    if (rng_n.next_double() < probs[j]) {
                        true_obs ^= obs_mask[j];
                        for (int c = var_start[j]; c < var_start[j + 1]; c++) syn[var_chks[c]] ^= 1;
                    }
                }
                uint32_t syn_rmask = 0;
                for (int l = 0; l < num_layers; l++) {
                    for (int i : layers[l]) {
                        if (syn[i]) { syn_rmask |= (1u << l); break; }
                    }
                }
                if (syn_rmask == 0) {
                    if (true_obs != 0) total_err++;
                    local_hist[0]++;
                    continue;
                }
                nz_shots++;

                bool ok = false;
                int total_it = 0;
                lam_i = lam0_int;

                for (int leg = 0; leg <= MAX_LEGS && !ok; leg++) {
                    int n_it = (leg == 0) ? PRE_ITER : LEG_ITER;
                    if (leg == 0) std::fill(gamma_lvl.begin(), gamma_lvl.end(), 8);
                    else for (int j = 0; j < N; j++) gamma_lvl[j] = static_cast<int>(rng_d.next_u64() & 7);

                    marg_i = lam_i;
                    std::fill(c2v_i.begin(), c2v_i.end(), 0);

                    uint32_t dirty_rmask = (1u << num_layers) - 1u;
                    if (mode == 1 || mode == 2) {
                        // Start with rounds that have defects; if leg>0 also include rounds where lam != lam0
                        dirty_rmask = syn_rmask;
                        if (mode == 2) {
                            uint32_t expanded = dirty_rmask;
                            for (int l = 0; l < num_layers; l++) {
                                if (dirty_rmask & (1u << l)) {
                                    if (l > 0) expanded |= (1u << (l - 1));
                                    if (l + 1 < num_layers) expanded |= (1u << (l + 1));
                                }
                            }
                            dirty_rmask = expanded;
                        }
                        if (leg > 0) {
                            for (int j = 0; j < N; j++) {
                                if (lam_i[j] != lam0_int[j]) dirty_rmask |= var_rmask[j];
                            }
                        }
                    } else if (mode == 3) {
                        for (int i = 0; i < M; i++) dirty_c[i] = syn[i];
                        if (leg > 0) {
                            for (int j = 0; j < N; j++) {
                                if (lam_i[j] != lam0_int[j]) {
                                    for (int c = var_start[j]; c < var_start[j + 1]; c++) dirty_c[var_chks[c]] = 1;
                                }
                            }
                        }
                    }

                    for (int it = 0; it < n_it; it++) {
                        total_it++;
                        uint32_t next_rmask = 0;
                        if (mode == 3) std::fill(dirty_c_next.begin(), dirty_c_next.end(), 0);

                        for (int l = 0; l < num_layers; l++) {
                            bool rnd_dirty = (mode == 0) || (mode == 3) || ((dirty_rmask & (1u << l)) != 0);
                            rnd_total++;
                            if (!rnd_dirty) {
                                rnd_skipped++;
                                chk_total += layers[l].size();
                                chk_skipped += layers[l].size();
                                e3_total += layers[l].size() / 3;
                                e3_skipped += layers[l].size() / 3;
                                continue;
                            }

                            int sz = static_cast<int>(layers[l].size());
                            int grp_dirty = 0;
                            bool any_in_rnd_executed = false;
                            for (int idx = 0; idx < sz; idx++) {
                                int i = layers[l][idx];
                                bool do_chk = (mode != 3) || (dirty_c[i] != 0);
                                chk_total++;
                                if (!do_chk) {
                                    chk_skipped++;
                                } else {
                                    any_in_rnd_executed = true;
                                    grp_dirty = 1;
                                    int st = chk_start[i], en = chk_start[i + 1];
                                    int32_t min1 = MSG_MAX, min2 = MSG_MAX; int idx1 = st; int ps = syn[i] & 1;
                                    for (int e = st; e < en; e++) {
                                        int32_t v = clamp_signed(marg_i[edge_var[e]] - c2v_i[e], Q_MSG);
                                        int sg = (v < 0) ? 1 : 0;
                                        int32_t mg = (v < 0) ? -v : v;
                                        if (mg > MSG_MAX) mg = MSG_MAX;
                                        ps ^= sg;
                                        if (mg < min1) { min2 = min1; min1 = mg; idx1 = e; }
                                        else if (mg < min2) min2 = mg;
                                    }
                                    int32_t m1s = scale_075_rnd(min1);
                                    int32_t m2s = scale_075_rnd(min2);
                                    for (int e = st; e < en; e++) {
                                        int vidx = edge_var[e];
                                        int32_t old_c = c2v_i[e];
                                        int32_t old_m = marg_i[vidx];
                                        int32_t v = clamp_signed(old_m - old_c, Q_MSG);
                                        int sg = (v < 0) ? 1 : 0;
                                        int32_t mag = (e == idx1) ? m2s : m1s;
                                        int32_t nc = clamp_signed((ps ^ sg) ? -mag : mag, Q_MSG);
                                        c2v_i[e] = nc;
                                        int32_t nm = clamp_signed(old_m - old_c + nc, Q_ACC);
                                        marg_i[vidx] = nm;
                                        if (mode == 1 || mode == 2) {
                                            if (nm != old_m) next_rmask |= var_rmask[vidx];
                                        } else if (mode == 3) {
                                            if (nc != old_c) {
                                                for (int c = var_start[vidx]; c < var_start[vidx + 1]; c++) {
                                                    dirty_c_next[var_chks[c]] = 1;
                                                }
                                            }
                                        }
                                    }
                                }
                                if ((idx % 3) == 2) {
                                    e3_total++;
                                    if (!grp_dirty) e3_skipped++;
                                    grp_dirty = 0;
                                }
                            }
                            if (mode == 3 && !any_in_rnd_executed) rnd_skipped++;
                        }

                        if (mode == 1 || mode == 2) dirty_rmask = next_rmask;
                        else if (mode == 3) dirty_c.swap(dirty_c_next);

                        std::fill(par.begin(), par.end(), 0);
                        for (int j = 0; j < N; j++) hard[j] = (marg_i[j] < 0) ? 1 : 0;
                        for (int e = 0; e < E; e++) par[edge_chk[e]] ^= hard[edge_var[e]];
                        bool match = true;
                        for (int i = 0; i < M; i++) if (par[i] != syn[i]) { match = false; break; }
                        if (match) { ok = true; break; }

                        // If nothing is dirty next iter and we haven't converged, fall back to full scan
                        if ((mode == 1 || mode == 2) && dirty_rmask == 0) dirty_rmask = (1u << num_layers) - 1u;
                        else if (mode == 3) {
                            bool any_d = false;
                            for (int i = 0; i < M; i++) if (dirty_c[i]) { any_d = true; break; }
                            if (!any_d) break;
                        }
                    }

                    if (!ok && leg < MAX_LEGS) {
                        for (int j = 0; j < N; j++) {
                            int32_t diff = marg_i[j] - lam0_int[j];
                            int32_t gd = apply_gamma_rtl(diff, gamma_lvl[j]);
                            lam_i[j] = clamp_signed(lam0_int[j] + gd, Q_ACC);
                        }
                    }
                }

                uint64_t pred_obs = 0;
                for (int j = 0; j < N; j++) if (hard[j]) pred_obs ^= obs_mask[j];
                if (!ok || (pred_obs != true_obs)) total_err++;
                sum_iter += total_it;
                local_hist[total_it]++;
            }

            #pragma omp critical
            {
                for (int i = 0; i <= MAX_IT; i++) iter_hist[i] += local_hist[i];
            }
        }

        auto pct = [&](double q) -> int {
            uint64_t target = static_cast<uint64_t>(std::ceil(q * static_cast<double>(total_shots_cfg)));
            uint64_t acc = 0;
            for (int i = 0; i <= MAX_IT; i++) {
                acc += iter_hist[i];
                if (acc >= target) return i;
            }
            return MAX_IT;
        };

        double pl = static_cast<double>(total_err) / static_cast<double>(total_shots_cfg);
        double lo, hi; wilson_ci95(total_err, total_shots_cfg, lo, hi);
        double ler_r = 1.0 - std::pow(1.0 - pl, 1.0 / rounds);
        double ler_lo = 1.0 - std::pow(1.0 - lo, 1.0 / rounds);
        double ler_hi = 1.0 - std::pow(1.0 - hi, 1.0 / rounds);
        double mean_it = static_cast<double>(sum_iter) / static_cast<double>(total_shots_cfg);
        double c_sk = chk_total ? (100.0 * chk_skipped / chk_total) : 0.0;
        double r_sk = rnd_total ? (100.0 * rnd_skipped / rnd_total) : 0.0;
        double e_sk = e3_total  ? (100.0 * e3_skipped  / e3_total)  : 0.0;
        double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();

        std::cout << std::left << std::setw(18) << MODE_NAMES[mode]
                  << " | err=" << std::setw(4) << total_err
                  << " | LER/r=" << std::scientific << std::setprecision(3) << ler_r
                  << " | mean=" << std::fixed << std::setprecision(2) << std::setw(5) << mean_it
                  << " p99=" << std::setw(3) << pct(0.99)
                  << " | chk_skip=" << std::setw(5) << c_sk << "%"
                  << " rnd_skip=" << std::setw(5) << r_sk << "%"
                  << " e3_skip=" << std::setw(5) << e_sk << "%"
                  << " | " << elapsed << "s\n";

        csv << std::defaultfloat << p_phys << "," << MODE_NAMES[mode] << ","
            << total_shots_cfg << "," << nz_shots << "," << total_err << ","
            << std::scientific << std::setprecision(6) << ler_r << "," << ler_lo << "," << ler_hi << ","
            << std::fixed << std::setprecision(3) << mean_it << ","
            << pct(0.50) << "," << pct(0.90) << "," << pct(0.99) << ","
            << std::setprecision(2) << c_sk << "," << r_sk << "," << e_sk << ","
            << elapsed << "\n";
        csv.flush();
    }
    return 0;
}
