// ============================================================================
// orbit_e2_e3_omp.cpp (v2 — Publication-Grade E2 & E3 Suite)
// Multi-core OpenMP C++17 Monte Carlo Driver for ORBIT
//
// Fills all E2/E3 methodology gaps:
//   1. Fair normalized quantization sweep: int4, int5, int6 + Q_acc (6/7/8)
//      (compares raw vs. LLR-normalized fixed-point so int4 is never unfairly clipped)
//   2. Missing E3 knobs:
//      - gamma bit width: g8 (3b), g4 (2b), g2 (1b)
//      - gamma sharing:   per_lane vs. per_pattern (exact DEM orbit pattern IDs)
//      - shift legs:      legs ON vs. legs OFF (single-leg BP baseline)
//   3. Configurable leg budget (--pre_iter, --max_legs, --leg_iters)
//      (default 20 + 5x20 = 120; pass --max_legs 60 --leg_iters 30 to match Stage A)
//   4. High-shot tail rigor: default min_shots=200000 for meaningful p99.99 latency
//   5. Full iteration histogram CSV (--hist_out) for paper Figure 2
//   6. Bit-exact Python cross-check mode (--dump_golden <N>)
//
// Compile (MSYS2 UCRT64 / Linux):
//   g++ -O3 -std=c++17 -fopenmp orbit_e2_e3_omp.cpp -o orbit_e2_e3_omp.exe
//
// Example runs:
//   ./orbit_e2_e3_omp.exe e2_data/dem_144_12_12_p1e-03.txt --code 144_12_12 --suite all --max_shots 1000000 --min_shots 200000 --min_errors 100 --csv e2_e3_v2_144.csv --hist_out hist_144_p1e-03.csv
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

struct Config {
    std::string name;
    std::string suite_tag;
    bool layered;
    bool is_float;
    int q_msg;
    int frac_bits;
    int q_acc;
    bool normalize_llr;   // true: scale priors so max|llr| fits cleanly in q_msg/2-style headroom
    double norm_target;   // target max prior magnitude when normalize_llr == true
    int gamma_levels;     // 8, 4, or 2
    bool per_pattern;     // true: share gamma draw across all cols in same ORBIT pattern
    bool use_legs;        // false: legs OFF (max_legs = 0)
};

// Fast deterministic SplitMix64 PRNG (thread-safe, zero shared state)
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

static inline int32_t apply_gamma_int(int32_t diff, int level, int gamma_levels) {
    int sel = level;
    if (gamma_levels == 2) sel = (level == 0) ? 0 : 5;
    else if (gamma_levels == 4) sel = level * 2;
    switch (sel) {
        case 0: return -(diff >> 2);
        case 1: return 0;
        case 2: return (diff >> 3);
        case 3: return (diff >> 2);
        case 4: return (diff >> 2) + (diff >> 3);
        case 5: return (diff >> 1);
        case 6: return (diff >> 1) + (diff >> 3);
        case 7: return (diff >> 1) + (diff >> 2);
        default: return 0;
    }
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

static void print_usage() {
    std::cerr
        << "Usage: orbit_e2_e3_omp <dem_file> [options]\n"
        << "Options:\n"
        << "  --code <label>       Code label for CSV (default: bb_code)\n"
        << "  --suite <name>       e2 | e3_quant | e3_gamma | e3_legs | all (default: all)\n"
        << "  --max_shots <N>      Maximum shots per config (default: 1000000)\n"
        << "  --min_errors <E>     Stop early once errors >= E AND shots >= min_shots (default: 100)\n"
        << "  --min_shots <S>      Minimum shots per config (default: 200000)\n"
        << "  --pre_iter <P>       Pre-leg BP iterations (default: 20)\n"
        << "  --max_legs <L>       Number of Relay legs (default: 5; Stage A uses 60)\n"
        << "  --leg_iters <I>      Iterations per Relay leg (default: 20; Stage A uses 30)\n"
        << "  --csv <path>         Output summary CSV path (default: e2_e3_v2_results.csv)\n"
        << "  --hist_out <path>    Optional CSV path for full per-iteration histogram\n"
        << "  --dump_golden <N>    Print first N shots for Python<->C++ cross-check and exit\n";
}

static std::vector<Config> build_configs(const std::string& suite) {
    // Format: name, suite_tag, layered, is_float, q_msg, frac_bits, q_acc, norm, norm_target, gamma_levels, per_pattern, use_legs
    const std::vector<Config> all_cfgs = {
        // E2 core baselines & headline quantized decoders
        {"Flooding_float64",        "e2",       false, true,  0, 0, 0, false, 0.0, 8, false, true},
        {"Layered_float64",         "e2",       true,  true,  0, 0, 0, false, 0.0, 8, false, true},
        {"Layered_int6.2.8_raw",    "e2",       true,  false, 6, 2, 8, false, 0.0, 8, false, true},
        {"Layered_int5.1.8_raw",    "e2",       true,  false, 5, 1, 8, false, 0.0, 8, false, true},
        {"Layered_int4.1.8_norm",   "e2",       true,  false, 4, 1, 8, true,  3.5, 8, false, true},
        {"Layered_int4.2.8_norm",   "e2",       true,  false, 4, 2, 8, true,  1.75,8, false, true},

        // E3 quantization sweep (fair comparison: raw vs. normalized, Q_acc 6/7/8)
        {"Q_int4.2.8_raw",          "e3_quant", true,  false, 4, 2, 8, false, 0.0, 8, false, true},
        {"Q_int4.2.8_norm",         "e3_quant", true,  false, 4, 2, 8, true,  1.75,8, false, true},
        {"Q_int4.1.8_norm",         "e3_quant", true,  false, 4, 1, 8, true,  3.5, 8, false, true},
        {"Q_int5.1.8_norm",         "e3_quant", true,  false, 5, 1, 8, true,  7.5, 8, false, true},
        {"Q_int5.2.8_norm",         "e3_quant", true,  false, 5, 2, 8, true,  3.75,8, false, true},
        {"Q_int5.1.7_norm",         "e3_quant", true,  false, 5, 1, 7, true,  7.5, 8, false, true},
        {"Q_int5.1.6_norm",         "e3_quant", true,  false, 5, 1, 6, true,  7.5, 8, false, true},
        {"Q_int6.2.8_norm",         "e3_quant", true,  false, 6, 2, 8, true,  7.75,8, false, true},

        // E3 gamma bit-width & per-lane vs. per-pattern randomness sharing
        {"G_int5.1.8_g8_lane",      "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 8, false, true},
        {"G_int5.1.8_g4_lane",      "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 4, false, true},
        {"G_int5.1.8_g2_lane",      "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 2, false, true},
        {"G_int5.1.8_g8_pat",       "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 8, true,  true},
        {"G_int5.1.8_g4_pat",       "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 4, true,  true},
        {"G_int5.1.8_g2_pat",       "e3_gamma", true,  false, 5, 1, 8, false, 0.0, 2, true,  true},

        // E3 shift legs ON vs. OFF
        {"L_float64_legs_off",      "e3_legs",  true,  true,  0, 0, 0, false, 0.0, 8, false, false},
        {"L_int6.2.8_legs_off",     "e3_legs",  true,  false, 6, 2, 8, false, 0.0, 8, false, false},
        {"L_int5.1.8_legs_off",     "e3_legs",  true,  false, 5, 1, 8, false, 0.0, 8, false, false},
        {"L_int4.1.8_norm_legs_off","e3_legs",  true,  false, 4, 1, 8, true,  3.5, 8, false, false},
    };

    if (suite == "all") return all_cfgs;
    std::vector<Config> out;
    for (const auto& c : all_cfgs) {
        if (c.suite_tag == suite) out.push_back(c);
    }
    return out;
}

int main(int argc, char** argv) {
    if (argc < 2) { print_usage(); return 1; }

    std::string dem_file = argv[1];
    std::string code_label = "bb_code";
    std::string suite = "all";
    uint64_t max_shots = 1000000ULL;
    uint64_t min_errors = 100ULL;
    uint64_t min_shots = 200000ULL;
    int pre_iter = 20;
    int max_legs = 5;
    int leg_iters = 20;
    std::string csv_out = "e2_e3_v2_results.csv";
    std::string hist_out = "";
    int dump_golden = 0;

    for (int i = 2; i < argc; i++) {
        std::string a = argv[i];
        if (a == "--code" && i + 1 < argc) code_label = argv[++i];
        else if (a == "--suite" && i + 1 < argc) suite = argv[++i];
        else if (a == "--max_shots" && i + 1 < argc) max_shots = std::stoull(argv[++i]);
        else if (a == "--min_errors" && i + 1 < argc) min_errors = std::stoull(argv[++i]);
        else if (a == "--min_shots" && i + 1 < argc) min_shots = std::stoull(argv[++i]);
        else if (a == "--pre_iter" && i + 1 < argc) pre_iter = std::stoi(argv[++i]);
        else if (a == "--max_legs" && i + 1 < argc) max_legs = std::stoi(argv[++i]);
        else if (a == "--leg_iters" && i + 1 < argc) leg_iters = std::stoi(argv[++i]);
        else if (a == "--csv" && i + 1 < argc) csv_out = argv[++i];
        else if (a == "--hist_out" && i + 1 < argc) hist_out = argv[++i];
        else if (a == "--dump_golden" && i + 1 < argc) dump_golden = std::stoi(argv[++i]);
        else { std::cerr << "Unknown option: " << a << "\n"; print_usage(); return 1; }
    }
    if (min_shots > max_shots) min_shots = max_shots;

    std::ifstream in(dem_file);
    if (!in) {
        std::cerr << "Error opening DEM file: " << dem_file << "\n";
        return 1;
    }

    // Read V2 or legacy V1 DEM format
    std::string first_tok;
    in >> first_tok;
    int M, N, E, num_layers, k_obs, rounds, num_patterns = 0;
    double p_phys;
    bool is_v2 = (first_tok == "V2");
    if (is_v2) {
        in >> M >> N >> E >> num_layers >> k_obs >> rounds >> num_patterns >> p_phys;
    } else {
        M = std::stoi(first_tok);
        in >> N >> E >> num_layers >> k_obs >> rounds >> p_phys;
    }

    std::vector<double> probs(N), llr_init(N);
    std::vector<uint64_t> obs_mask(N);
    std::vector<int> pat_id(N, 0);
    for (int j = 0; j < N; j++) in >> probs[j];
    for (int j = 0; j < N; j++) in >> llr_init[j];
    for (int j = 0; j < N; j++) in >> obs_mask[j];
    if (is_v2) {
        for (int j = 0; j < N; j++) in >> pat_id[j];
    } else {
        num_patterns = N;
        for (int j = 0; j < N; j++) pat_id[j] = j;
    }

    std::vector<int> chk_start(M + 1), edge_var(E), edge_chk(E);
    for (int i = 0; i <= M; i++) in >> chk_start[i];
    for (int e = 0; e < E; e++) in >> edge_var[e];
    for (int e = 0; e < E; e++) in >> edge_chk[e];

    std::vector<std::vector<int>> layers(num_layers);
    for (int l = 0; l < num_layers; l++) {
        int sz; in >> sz;
        layers[l].resize(sz);
        for (int k = 0; k < sz; k++) in >> layers[l][k];
    }

    double max_abs_llr = 0.0;
    for (int j = 0; j < N; j++) max_abs_llr = std::max(max_abs_llr, std::fabs(llr_init[j]));

    // Build variable -> check list for exact syndrome generation
    std::vector<std::vector<int>> var_chks(N);
    for (int e = 0; e < E; e++) var_chks[edge_var[e]].push_back(edge_chk[e]);

    const double g8_f[8] = {-0.25, 0.0, 0.125, 0.25, 0.375, 0.50, 0.625, 0.75};
    const double alpha = 0.75;
    const uint64_t BASE_NOISE_SEED = 0x20261223ULL;
    const uint64_t BASE_DEC_SEED   = 0x77777777ULL;
    const uint64_t BATCH = 2048;

    // Bit-exact Python <-> C++ golden cross-check mode
    if (dump_golden > 0) {
        std::vector<uint8_t> syn(M), par(M), hard(N);
        std::vector<double> lam_f(N), marg_f(N), c2v_f(E), new_c2v_f(E), gamma_f(N);
        std::cout << "shot,syn_pop,true_obs,converged,total_iter,pred_obs,is_err\n";
        for (int sid = 0; sid < dump_golden; sid++) {
            Rng rng_n(hash_shot(BASE_NOISE_SEED, static_cast<uint64_t>(sid)));
            Rng rng_d(hash_shot(BASE_DEC_SEED, static_cast<uint64_t>(sid)));
            std::fill(syn.begin(), syn.end(), 0);
            uint64_t true_obs = 0;
            int syn_pop = 0;
            for (int j = 0; j < N; j++) {
                if (rng_n.next_double() < probs[j]) {
                    true_obs ^= obs_mask[j];
                    for (int c : var_chks[j]) syn[c] ^= 1;
                }
            }
            for (int i = 0; i < M; i++) syn_pop += syn[i];
            if (syn_pop == 0) {
                std::cout << sid << ",0," << true_obs << ",1,0,0," << (true_obs != 0 ? 1 : 0) << "\n";
                continue;
            }
            bool ok = false;
            int total_it = 0;
            lam_f = llr_init;
            for (int leg = 0; leg <= max_legs && !ok; leg++) {
                int n_it = (leg == 0) ? pre_iter : leg_iters;
                if (leg == 0) std::fill(gamma_f.begin(), gamma_f.end(), 0.125);
                else for (int j = 0; j < N; j++) gamma_f[j] = g8_f[rng_d.next_u64() & 7];
                marg_f = lam_f;
                std::fill(c2v_f.begin(), c2v_f.end(), 0.0);
                for (int it = 0; it < n_it; it++) {
                    total_it++;
                    for (int i = 0; i < M; i++) {
                        int st = chk_start[i], en = chk_start[i + 1];
                        double min1 = 1e30, min2 = 1e30; int idx1 = st; int ps = syn[i] & 1;
                        for (int e = st; e < en; e++) {
                            double v = marg_f[edge_var[e]] - c2v_f[e];
                            int sg = (v < 0.0) ? 1 : 0; double mg = std::fabs(v);
                            ps ^= sg;
                            if (mg < min1) { min2 = min1; min1 = mg; idx1 = e; }
                            else if (mg < min2) min2 = mg;
                        }
                        double m1s = alpha * min1, m2s = alpha * min2;
                        for (int e = st; e < en; e++) {
                            double v = marg_f[edge_var[e]] - c2v_f[e];
                            int sg = (v < 0.0) ? 1 : 0;
                            new_c2v_f[e] = ((ps ^ sg) ? -1.0 : 1.0) * ((e == idx1) ? m2s : m1s);
                        }
                    }
                    c2v_f.swap(new_c2v_f);
                    marg_f = lam_f;
                    for (int e = 0; e < E; e++) marg_f[edge_var[e]] += c2v_f[e];
                    std::fill(par.begin(), par.end(), 0);
                    for (int j = 0; j < N; j++) hard[j] = (marg_f[j] < 0.0) ? 1 : 0;
                    for (int e = 0; e < E; e++) par[edge_chk[e]] ^= hard[edge_var[e]];
                    bool match = true;
                    for (int i = 0; i < M; i++) if (par[i] != syn[i]) { match = false; break; }
                    if (match) { ok = true; break; }
                }
                if (!ok) {
                    for (int j = 0; j < N; j++)
                        lam_f[j] = (1.0 - gamma_f[j]) * llr_init[j] + gamma_f[j] * marg_f[j];
                }
            }
            uint64_t pred_obs = 0;
            for (int j = 0; j < N; j++) if (hard[j]) pred_obs ^= obs_mask[j];
            int is_err = (!ok || (pred_obs != true_obs)) ? 1 : 0;
            std::cout << sid << "," << syn_pop << "," << true_obs << ","
                      << (ok ? 1 : 0) << "," << total_it << "," << pred_obs << "," << is_err << "\n";
        }
        return 0;
    }

    auto cfgs = build_configs(suite);
    if (cfgs.empty()) {
        std::cerr << "Unknown suite: " << suite << "\n";
        return 1;
    }

    bool write_header = false;
    { std::ifstream chk_f(csv_out); write_header = !chk_f.good(); }
    std::ofstream csv(csv_out, std::ios::app);
    if (write_header) {
        csv << "code,p,suite,config,shots,logical_errors,converged,PL,LER_round,CI95_low,CI95_high,"
            << "mean_iter,p50_iter,p90_iter,p99_iter,p9999_iter,llr_scale,gamma_bits,gamma_mode,legs_on,elapsed_s\n";
    }

    std::ofstream hist_f;
    bool write_hist_header = false;
    if (!hist_out.empty()) {
        { std::ifstream chk_h(hist_out); write_hist_header = !chk_h.good(); }
        hist_f.open(hist_out, std::ios::app);
        if (write_hist_header) hist_f << "code,p,config,iter,count\n";
    }

    int nthreads = 1;
#ifdef _OPENMP
    nthreads = omp_get_max_threads();
#endif
    std::cout << "=== ORBIT E2/E3 v2 OpenMP | " << code_label << " | p=" << p_phys
              << " | M=" << M << " N=" << N << " k=" << k_obs << " pat=" << num_patterns
              << " | max_llr=" << std::fixed << std::setprecision(2) << max_abs_llr
              << " | suite=" << suite << " | threads=" << nthreads
              << " | legs=" << max_legs << "x" << leg_iters
              << " | min_shots=" << min_shots << " max_shots=" << max_shots << " ===\n";

    for (const auto& cfg : cfgs) {
        auto t0 = std::chrono::steady_clock::now();
        int cfg_legs = cfg.use_legs ? max_legs : 0;
        int cfg_max_it = pre_iter + cfg_legs * leg_iters;

        double llr_scale = 1.0;
        if (!cfg.is_float && cfg.normalize_llr && max_abs_llr > 0.0) {
            llr_scale = cfg.norm_target / max_abs_llr;
        }

        std::vector<int32_t> lam0_int(N, 0);
        int32_t msg_max = 0;
        if (!cfg.is_float) {
            for (int j = 0; j < N; j++) {
                lam0_int[j] = to_fixed(llr_init[j] * llr_scale, cfg.frac_bits, cfg.q_acc);
            }
            msg_max = (1 << (cfg.q_msg - 1)) - 1;
        }

        uint64_t total_shots = 0, total_err = 0, total_conv = 0, sum_iter = 0;
        std::vector<uint64_t> iter_hist(cfg_max_it + 1, 0);

        while (total_shots < max_shots) {
            uint64_t this_batch = std::min(BATCH, max_shots - total_shots);
            uint64_t batch_err = 0, batch_conv = 0, batch_sum_it = 0;
            std::vector<uint64_t> batch_hist(cfg_max_it + 1, 0);

            #pragma omp parallel reduction(+:batch_err,batch_conv,batch_sum_it)
            {
                std::vector<uint8_t> syn(M), par(M), hard(N);
                std::vector<uint64_t> local_hist(cfg_max_it + 1, 0);

                std::vector<double> lam_f(N), marg_f(N), c2v_f(E), new_c2v_f(E), gamma_f(N);
                std::vector<int32_t> lam_i(N), marg_i(N), c2v_i(E);
                std::vector<int> gamma_lvl(N);
                std::vector<int> pat_draw(num_patterns);

                #pragma omp for schedule(dynamic, 16)
                for (uint64_t b = 0; b < this_batch; b++) {
                    uint64_t sid = total_shots + b;
                    Rng rng_n(hash_shot(BASE_NOISE_SEED, sid));
                    Rng rng_d(hash_shot(BASE_DEC_SEED, sid));

                    std::fill(syn.begin(), syn.end(), 0);
                    uint64_t true_obs = 0;
                    bool any_syn = false;
                    for (int j = 0; j < N; j++) {
                        if (rng_n.next_double() < probs[j]) {
                            true_obs ^= obs_mask[j];
                            for (int c : var_chks[j]) syn[c] ^= 1;
                        }
                    }
                    for (int i = 0; i < M; i++) if (syn[i]) { any_syn = true; break; }

                    if (!any_syn) {
                        batch_conv++;
                        if (true_obs != 0) batch_err++;
                        local_hist[0]++;
                        continue;
                    }

                    bool ok = false;
                    int total_it = 0;

                    if (cfg.is_float) {
                        lam_f = llr_init;
                        for (int leg = 0; leg <= cfg_legs && !ok; leg++) {
                            int n_it = (leg == 0) ? pre_iter : leg_iters;
                            if (leg == 0) {
                                std::fill(gamma_f.begin(), gamma_f.end(), 0.125);
                            } else if (cfg.per_pattern) {
                                for (int pid = 0; pid < num_patterns; pid++)
                                    pat_draw[pid] = static_cast<int>(rng_d.next_u64() & 7);
                                for (int j = 0; j < N; j++) gamma_f[j] = g8_f[pat_draw[pat_id[j]]];
                            } else {
                                for (int j = 0; j < N; j++) gamma_f[j] = g8_f[rng_d.next_u64() & 7];
                            }
                            marg_f = lam_f;
                            std::fill(c2v_f.begin(), c2v_f.end(), 0.0);

                            for (int it = 0; it < n_it; it++) {
                                total_it++;
                                if (!cfg.layered) {
                                    for (int i = 0; i < M; i++) {
                                        int st = chk_start[i], en = chk_start[i + 1];
                                        double min1 = 1e30, min2 = 1e30; int idx1 = st; int ps = syn[i] & 1;
                                        for (int e = st; e < en; e++) {
                                            double v = marg_f[edge_var[e]] - c2v_f[e];
                                            int sg = (v < 0.0) ? 1 : 0; double mg = std::fabs(v);
                                            ps ^= sg;
                                            if (mg < min1) { min2 = min1; min1 = mg; idx1 = e; }
                                            else if (mg < min2) min2 = mg;
                                        }
                                        double m1s = alpha * min1, m2s = alpha * min2;
                                        for (int e = st; e < en; e++) {
                                            double v = marg_f[edge_var[e]] - c2v_f[e];
                                            int sg = (v < 0.0) ? 1 : 0;
                                            new_c2v_f[e] = ((ps ^ sg) ? -1.0 : 1.0) * ((e == idx1) ? m2s : m1s);
                                        }
                                    }
                                    c2v_f.swap(new_c2v_f);
                                    marg_f = lam_f;
                                    for (int e = 0; e < E; e++) marg_f[edge_var[e]] += c2v_f[e];
                                } else {
                                    for (int l = 0; l < num_layers; l++) {
                                        for (int i : layers[l]) {
                                            int st = chk_start[i], en = chk_start[i + 1];
                                            double min1 = 1e30, min2 = 1e30; int idx1 = st; int ps = syn[i] & 1;
                                            for (int e = st; e < en; e++) {
                                                double v = marg_f[edge_var[e]] - c2v_f[e];
                                                int sg = (v < 0.0) ? 1 : 0; double mg = std::fabs(v);
                                                ps ^= sg;
                                                if (mg < min1) { min2 = min1; min1 = mg; idx1 = e; }
                                                else if (mg < min2) min2 = mg;
                                            }
                                            double m1s = alpha * min1, m2s = alpha * min2;
                                            for (int e = st; e < en; e++) {
                                                int vidx = edge_var[e]; double old_c = c2v_f[e];
                                                double v = marg_f[vidx] - old_c;
                                                int sg = (v < 0.0) ? 1 : 0;
                                                double nc = ((ps ^ sg) ? -1.0 : 1.0) * ((e == idx1) ? m2s : m1s);
                                                c2v_f[e] = nc;
                                                marg_f[vidx] = marg_f[vidx] - old_c + nc;
                                            }
                                        }
                                    }
                                }
                                std::fill(par.begin(), par.end(), 0);
                                for (int j = 0; j < N; j++) hard[j] = (marg_f[j] < 0.0) ? 1 : 0;
                                for (int e = 0; e < E; e++) par[edge_chk[e]] ^= hard[edge_var[e]];
                                bool match = true;
                                for (int i = 0; i < M; i++) if (par[i] != syn[i]) { match = false; break; }
                                if (match) { ok = true; break; }
                            }
                            if (!ok && leg < cfg_legs) {
                                for (int j = 0; j < N; j++)
                                    lam_f[j] = (1.0 - gamma_f[j]) * llr_init[j] + gamma_f[j] * marg_f[j];
                            }
                        }
                    } else {
                        lam_i = lam0_int;
                        for (int leg = 0; leg <= cfg_legs && !ok; leg++) {
                            int n_it = (leg == 0) ? pre_iter : leg_iters;
                            if (leg == 0) {
                                std::fill(gamma_lvl.begin(), gamma_lvl.end(), -1);
                            } else if (cfg.per_pattern) {
                                for (int pid = 0; pid < num_patterns; pid++)
                                    pat_draw[pid] = static_cast<int>(rng_d.next_u64() % cfg.gamma_levels);
                                for (int j = 0; j < N; j++) gamma_lvl[j] = pat_draw[pat_id[j]];
                            } else {
                                for (int j = 0; j < N; j++)
                                    gamma_lvl[j] = static_cast<int>(rng_d.next_u64() % cfg.gamma_levels);
                            }
                            marg_i = lam_i;
                            std::fill(c2v_i.begin(), c2v_i.end(), 0);

                            for (int it = 0; it < n_it; it++) {
                                total_it++;
                                for (int l = 0; l < num_layers; l++) {
                                    for (int i : layers[l]) {
                                        int st = chk_start[i], en = chk_start[i + 1];
                                        int32_t min1 = msg_max, min2 = msg_max; int idx1 = st; int ps = syn[i] & 1;
                                        for (int e = st; e < en; e++) {
                                            int32_t v = clamp_signed(marg_i[edge_var[e]] - c2v_i[e], cfg.q_msg);
                                            int sg = (v < 0) ? 1 : 0;
                                            int32_t mg = (v < 0) ? -v : v;
                                            if (mg > msg_max) mg = msg_max;
                                            ps ^= sg;
                                            if (mg < min1) { min2 = min1; min1 = mg; idx1 = e; }
                                            else if (mg < min2) min2 = mg;
                                        }
                                        int32_t m1s = (min1 >> 1) + (min1 >> 2);
                                        int32_t m2s = (min2 >> 1) + (min2 >> 2);
                                        for (int e = st; e < en; e++) {
                                            int vidx = edge_var[e]; int32_t old_c = c2v_i[e];
                                            int32_t v = clamp_signed(marg_i[vidx] - old_c, cfg.q_msg);
                                            int sg = (v < 0) ? 1 : 0;
                                            int32_t mag = (e == idx1) ? m2s : m1s;
                                            int32_t nc = clamp_signed((ps ^ sg) ? -mag : mag, cfg.q_msg);
                                            c2v_i[e] = nc;
                                            marg_i[vidx] = clamp_signed(marg_i[vidx] - old_c + nc, cfg.q_acc);
                                        }
                                    }
                                }
                                std::fill(par.begin(), par.end(), 0);
                                for (int j = 0; j < N; j++) hard[j] = (marg_i[j] < 0) ? 1 : 0;
                                for (int e = 0; e < E; e++) par[edge_chk[e]] ^= hard[edge_var[e]];
                                bool match = true;
                                for (int i = 0; i < M; i++) if (par[i] != syn[i]) { match = false; break; }
                                if (match) { ok = true; break; }
                            }
                            if (!ok && leg < cfg_legs) {
                                for (int j = 0; j < N; j++) {
                                    int32_t diff = marg_i[j] - lam0_int[j];
                                    int32_t gd = (gamma_lvl[j] < 0) ? (diff >> 3)
                                                                    : apply_gamma_int(diff, gamma_lvl[j], cfg.gamma_levels);
                                    lam_i[j] = clamp_signed(lam0_int[j] + gd, cfg.q_acc);
                                }
                            }
                        }
                    }

                    uint64_t pred_obs = 0;
                    for (int j = 0; j < N; j++) if (hard[j]) pred_obs ^= obs_mask[j];
                    if (ok) batch_conv++;
                    if (!ok || (pred_obs != true_obs)) batch_err++;
                    batch_sum_it += total_it;
                    local_hist[total_it]++;
                }

                #pragma omp critical
                {
                    for (int i = 0; i <= cfg_max_it; i++) batch_hist[i] += local_hist[i];
                }
            }

            total_shots += this_batch;
            total_err += batch_err;
            total_conv += batch_conv;
            sum_iter += batch_sum_it;
            for (int i = 0; i <= cfg_max_it; i++) iter_hist[i] += batch_hist[i];

            if (total_shots >= min_shots && total_err >= min_errors) break;
        }

        auto pct = [&](double q) -> int {
            uint64_t target = static_cast<uint64_t>(std::ceil(q * static_cast<double>(total_shots)));
            uint64_t acc = 0;
            for (int i = 0; i <= cfg_max_it; i++) {
                acc += iter_hist[i];
                if (acc >= target) return i;
            }
            return cfg_max_it;
        };

        double pl = static_cast<double>(total_err) / static_cast<double>(total_shots);
        double lo, hi;
        wilson_ci95(total_err, total_shots, lo, hi);
        double ler_r = 1.0 - std::pow(1.0 - pl, 1.0 / rounds);
        double ler_lo = 1.0 - std::pow(1.0 - lo, 1.0 / rounds);
        double ler_hi = 1.0 - std::pow(1.0 - hi, 1.0 / rounds);
        double mean_it = static_cast<double>(sum_iter) / static_cast<double>(total_shots);
        int p50 = pct(0.50), p90 = pct(0.90), p99 = pct(0.99), p9999 = pct(0.9999);
        double elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();

        std::cout << std::left << std::setw(25) << cfg.name
                  << " | shots=" << std::setw(7) << total_shots
                  << " | err=" << std::setw(5) << total_err
                  << " | LER/r=" << std::scientific << std::setprecision(3) << ler_r
                  << " [" << ler_lo << "," << ler_hi << "]"
                  << std::fixed << std::setprecision(2)
                  << " | mean=" << std::setw(5) << mean_it
                  << " | p99=" << std::setw(3) << p99
                  << " | p99.99=" << std::setw(3) << p9999
                  << " | " << elapsed << "s\n";

        csv << code_label << "," << p_phys << "," << cfg.suite_tag << "," << cfg.name << ","
            << total_shots << "," << total_err << "," << total_conv << ","
            << std::scientific << std::setprecision(6) << pl << "," << ler_r << ","
            << ler_lo << "," << ler_hi << ","
            << std::fixed << std::setprecision(3) << mean_it << ","
            << p50 << "," << p90 << "," << p99 << "," << p9999 << ","
            << std::setprecision(4) << llr_scale << ","
            << cfg.gamma_levels << ","
            << (cfg.per_pattern ? "per_pattern" : "per_lane") << ","
            << (cfg.use_legs ? 1 : 0) << ","
            << std::setprecision(2) << elapsed << "\n";
        csv.flush();

        if (hist_f.is_open()) {
            for (int it = 0; it <= cfg_max_it; it++) {
                if (iter_hist[it] > 0) {
                    hist_f << code_label << "," << p_phys << "," << cfg.name << "," << it << "," << iter_hist[it] << "\n";
                }
            }
            hist_f.flush();
        }
    }
    return 0;
}
