// Multi-threaded Verilator 10^6-shot benchmark + RingBP-style Table IV
// deadline/buffer matrix runner for orbit_core_s6 (s6b, WINDOW_MODE=1, WIN_W=12, WIN_C=8).
//
// Each worker thread owns an independent Vorbit_core_s6 instance, loads lam0 once,
// and decodes streaming pairs (2 shots/pair) on real Stim DEM BB144 error mechanisms
// strictly inside rounds 0..11 (win0_11_clean, 8064/8784 vars) unless --all13 is passed.
//
// Usage:
//   ./Vtb_s6b_1m_deadline <n_pairs> <dem_path> <graph_144.txt> [options]
// Options:
//   --threads <N>       Worker threads (default: hardware_concurrency)
//   --seed <S>          Base RNG seed (default: 20270102)
//   --fmax-mhz <F>      Clock frequency for latency/deadline conversion (default: 245.04)
//   --trnd-ns <T>       QEC round period in ns (default: 1000.0 -> 8 us/window at C=8)
//   --csv <path>        Write summary + percentiles + Table IV matrix to CSV
//   --all13             Diagnostic: include round-12 errors

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <mutex>
#include <random>
#include <string>
#include <thread>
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
static constexpr int MAX_CYC_HIST = 250000;
static constexpr int MAX_IT_HIST  = 500;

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
    std::string tok;
    if (!(in >> tok)) return false;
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

struct PairRecord {
    uint32_t cycles;
    uint8_t conv0, conv1;
    uint8_t err0, err1;
};

struct WorkerStats {
    long long pairs = 0;
    long long sum_pair_cyc = 0;
    long long sum_it = 0;
    long long sum_errs = 0;
    long long conv_cnt = 0;
    long long obs_err_cnt = 0;
    long long log_err_cnt = 0;
    uint32_t max_pair_cyc = 0;
    uint32_t max_it = 0;
    std::vector<uint64_t> cyc_pair_hist;
    std::vector<uint64_t> it_hist;
    std::vector<PairRecord> stream; // ordered trace for Table IV FIFO queueing
};

static uint64_t hist_pct(const std::vector<uint64_t>& h, long long total, double q) {
    if (total <= 0) return 0;
    uint64_t tgt = static_cast<uint64_t>(std::ceil(q * static_cast<double>(total)));
    uint64_t cum = 0;
    for (size_t i = 0; i < h.size(); i++) {
        cum += h[i];
        if (cum >= tgt) return static_cast<uint64_t>(i);
    }
    return static_cast<uint64_t>(h.size() - 1);
}

int main(int argc, char** argv) {
    if (argc < 4) {
        std::fprintf(stderr, "Usage: %s <n_pairs> <dem_path> <graph_144.txt> [--threads N] [--seed S] [--fmax-mhz F] [--trnd-ns T] [--csv path] [--all13]\n", argv[0]);
        return 1;
    }
    long long n_pairs = std::atoll(argv[1]);
    std::string dem_path = argv[2], graph_path = argv[3];
    int n_threads = std::max(1u, std::thread::hardware_concurrency());
    uint64_t base_seed = 20270102ULL;
    double fmax_mhz = 245.04;
    double trnd_ns = 1000.0;
    bool all13 = false;
    std::string csv_path;

    for (int i = 4; i < argc; i++) {
        std::string a(argv[i]);
        if (a == "--all13") all13 = true;
        else if (a == "--threads" && i + 1 < argc) n_threads = std::max(1, std::atoi(argv[++i]));
        else if (a == "--seed" && i + 1 < argc) base_seed = std::strtoull(argv[++i], nullptr, 10);
        else if (a == "--fmax-mhz" && i + 1 < argc) fmax_mhz = std::atof(argv[++i]);
        else if (a == "--trnd-ns" && i + 1 < argc) trnd_ns = std::atof(argv[++i]);
        else if (a == "--csv" && i + 1 < argc) csv_path = argv[++i];
    }
    if (n_threads > n_pairs) n_threads = static_cast<int>(std::max(1LL, n_pairs));

    DemData dem;
    if (!load_dem(dem_path, dem) || dem.M != M_CHK || dem.N != N_VAR) {
        std::fprintf(stderr, "Failed to load valid DEM: %s\n", dem_path.c_str()); return 1;
    }
    std::ifstream gf(graph_path);
    if (!gf) { std::fprintf(stderr, "Failed to open graph: %s\n", graph_path.c_str()); return 1; }
    std::vector<std::vector<int>> chk_vars(M_CHK);
    std::vector<uint8_t> touches_r12(N_VAR, 0);
    for (int r = 0; r < ROUNDS; r++) {
        for (int lane = 0; lane < LANES; lane++) {
            int ci = r * LANES + lane, deg = 0; gf >> deg;
            chk_vars[ci].resize(deg);
            for (int k = 0; k < deg; k++) {
                gf >> chk_vars[ci][k];
                if (r == 12) touches_r12[chk_vars[ci][k]] = 1;
            }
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
    std::vector<int> active_vars;
    for (int v = 0; v < N_VAR; v++) {
        std::sort(g_cols[v].begin(), g_cols[v].end());
        auto it = d_sig.find(g_cols[v]);
        if (it == d_sig.end()) { std::fprintf(stderr, "Missing graph sig\n"); return 1; }
        int j = it->second;
        probs_g[v] = dem.probs[j];
        obs_g[v] = dem.obs_mask[j];
        lam0_g[v] = to_fixed(dem.llr_init[j], 1);
        if (all13 || !touches_r12[v]) active_vars.push_back(v);
    }

    // Precompute var->check adjacency for fast syndrome generation
    std::vector<std::vector<int>> v2c(N_VAR);
    for (int m = 0; m < M_CHK; m++)
        for (int v : chk_vars[m]) v2c[v].push_back(m);

    auto t0 = std::chrono::steady_clock::now();
    std::vector<WorkerStats> wstats(n_threads);
    std::vector<std::thread> threads;
    std::atomic<long long> pairs_done{0};

    long long base_chunk = n_pairs / n_threads;
    long long rem = n_pairs % n_threads;

    for (int tid = 0; tid < n_threads; tid++) {
        long long my_pairs = base_chunk + (tid < rem ? 1 : 0);
        threads.emplace_back([&, tid, my_pairs]() {
            WorkerStats& ws = wstats[tid];
            ws.cyc_pair_hist.assign(MAX_CYC_HIST + 1, 0);
            ws.it_hist.assign(MAX_IT_HIST + 1, 0);
            ws.stream.reserve(static_cast<size_t>(my_pairs));

            // Thread-local Verilator context + instance
            VerilatedContext ctx;
            auto* top = new TOP_CLASS(&ctx);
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

            std::mt19937_64 rng(base_seed + 1000003ULL * (static_cast<uint64_t>(tid) + 1ULL));
            std::uniform_real_distribution<double> u01(0.0, 1.0);
            uint8_t syn[M_CHK];

            for (long long pr = 0; pr < my_pairs; pr++) {
                int wb = static_cast<int>(top->win_base_rnd);
                uint64_t true_obs[2] = {0, 0};
                for (int sl = 0; sl < 2; sl++) {
                    std::fill(syn, syn + M_CHK, 0);
                    for (int v : active_vars) {
                        if (u01(rng) < probs_g[v]) {
                            true_obs[sl] ^= obs_g[v];
                            ws.sum_errs++;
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
                    top->gamma_we = 0;
                }

                top->start = 1; tick(top); top->start = 0;
                int guard = 0;
                while (!top->done && guard < 20000000) { tick(top); guard++; }
                if (!top->done) {
                    std::fprintf(stderr, "TIMEOUT on tid=%d pair=%lld\n", tid, pr);
                    std::exit(1);
                }

                uint32_t cyc = static_cast<uint32_t>(top->cycle_count);
                int got_conv[2] = { static_cast<int>(top->converged_slot & 1), static_cast<int>((top->converged_slot >> 1) & 1) };
                uint32_t it0 = static_cast<uint32_t>(top->total_iters_s0);
                uint32_t it1 = static_cast<uint32_t>(top->total_iters_s1);
                ws.sum_it += it0 + it1;
                ws.it_hist[std::min<uint32_t>(it0, MAX_IT_HIST)]++;
                ws.it_hist[std::min<uint32_t>(it1, MAX_IT_HIST)]++;
                ws.max_it = std::max(ws.max_it, std::max(it0, it1));

                uint8_t err_f[2] = {0, 0};
                for (int sl = 0; sl < 2; sl++) {
                    uint64_t pred_obs = 0;
                    top->slot_sel = sl;
                    for (int p = 0; p < NUM_PAT; p++) {
                        top->hard_re = 1; top->hard_pat_addr = p; tick(top); top->hard_re = 0;
                        for (int lane = 0; lane < LANES; lane++)
                            if ((top->hard_rdata[lane / 32] >> (lane % 32)) & 1) pred_obs ^= obs_g[p * LANES + lane];
                    }
                    ws.conv_cnt += got_conv[sl];
                    if (pred_obs != true_obs[sl]) { ws.obs_err_cnt++; err_f[sl] = 1; }
                    if (!got_conv[sl] || err_f[sl]) ws.log_err_cnt++;
                }

                ws.pairs++;
                ws.sum_pair_cyc += cyc;
                ws.max_pair_cyc = std::max(ws.max_pair_cyc, cyc);
                ws.cyc_pair_hist[std::min<uint32_t>(cyc, MAX_CYC_HIST)]++;
                ws.stream.push_back({cyc, static_cast<uint8_t>(got_conv[0]), static_cast<uint8_t>(got_conv[1]), err_f[0], err_f[1]});

                top->win_advance = 1; tick(top); top->win_advance = 0;

                long long pd = ++pairs_done;
                if (n_pairs >= 50000 && (pd % 25000 == 0)) {
                    double pct = 100.0 * static_cast<double>(pd) / static_cast<double>(n_pairs);
                    std::fprintf(stderr, "  progress: %lld / %lld pairs (%.1f%%)\n", pd, n_pairs, pct);
                }
            }
            delete top;
        });
    }
    for (auto& th : threads) th.join();
    auto t1 = std::chrono::steady_clock::now();
    double wall_s = std::chrono::duration<double>(t1 - t0).count();

    // Aggregate
    long long tot_pairs = 0, sum_pair_cyc = 0, sum_it = 0, sum_errs = 0;
    long long conv_cnt = 0, obs_err_cnt = 0, log_err_cnt = 0;
    uint32_t max_pair_cyc = 0, max_it = 0;
    std::vector<uint64_t> cyc_pair_hist(MAX_CYC_HIST + 1, 0), it_hist(MAX_IT_HIST + 1, 0);
    for (const auto& ws : wstats) {
        tot_pairs += ws.pairs;
        sum_pair_cyc += ws.sum_pair_cyc;
        sum_it += ws.sum_it;
        sum_errs += ws.sum_errs;
        conv_cnt += ws.conv_cnt;
        obs_err_cnt += ws.obs_err_cnt;
        log_err_cnt += ws.log_err_cnt;
        max_pair_cyc = std::max(max_pair_cyc, ws.max_pair_cyc);
        max_it = std::max(max_it, ws.max_it);
        for (size_t i = 0; i < cyc_pair_hist.size(); i++) cyc_pair_hist[i] += ws.cyc_pair_hist[i];
        for (size_t i = 0; i < it_hist.size(); i++) it_hist[i] += ws.it_hist[i];
    }

    long long tot_shots = tot_pairs * 2;
    double us_per_cyc = 1.0 / fmax_mhz;
    double mean_cyc_shot = static_cast<double>(sum_pair_cyc) / tot_shots;
    double mean_it = static_cast<double>(sum_it) / tot_shots;
    double ler_rnd = static_cast<double>(obs_err_cnt) / (tot_shots * 12.0);
    double p50_c  = hist_pct(cyc_pair_hist, tot_pairs, 0.50) / 2.0;
    double p90_c  = hist_pct(cyc_pair_hist, tot_pairs, 0.90) / 2.0;
    double p95_c  = hist_pct(cyc_pair_hist, tot_pairs, 0.95) / 2.0;
    double p99_c  = hist_pct(cyc_pair_hist, tot_pairs, 0.99) / 2.0;
    double p999_c = hist_pct(cyc_pair_hist, tot_pairs, 0.999) / 2.0;
    double p9999_c= hist_pct(cyc_pair_hist, tot_pairs, 0.9999) / 2.0;
    double max_c  = max_pair_cyc / 2.0;

    std::printf("===========================================================================\n");
    std::printf("ORBIT s6b 1M-Shot Verilator Benchmark (%d threads, %.2f s wall, %.1f shots/s)\n",
                n_threads, wall_s, tot_shots / std::max(1e-6, wall_s));
    std::printf("DEM p=%.4f | mode=%s (%d/%d vars) | Fmax=%.2f MHz | T_rnd=%.0f ns\n",
                dem.p_phys, all13 ? "all13_diag" : "win0_11_clean", all13 ? N_VAR : n_pure, N_VAR, fmax_mhz, trnd_ns);
    std::printf("N=%lld shots (%lld pairs) | E[#err]=%.2f | conv=%lld/%lld (%.4f%%)\n",
                tot_shots, tot_pairs, static_cast<double>(sum_errs) / tot_shots,
                conv_cnt, tot_shots, 100.0 * conv_cnt / tot_shots);
    std::printf("obs_err=%lld | log_err=%lld | LER/rnd=%.3e\n", obs_err_cnt, log_err_cnt, ler_rnd);
    std::printf("Cycles/shot: mean=%.1f | p50=%.1f | p90=%.1f | p95=%.1f | p99=%.1f | p99.9=%.1f | p99.99=%.1f | max=%.1f\n",
                mean_cyc_shot, p50_c, p90_c, p95_c, p99_c, p999_c, p9999_c, max_c);
    std::printf("Latency(us): mean=%.3f | p50=%.3f | p90=%.3f | p95=%.3f | p99=%.3f | p99.9=%.3f | p99.99=%.3f | max=%.3f\n",
                mean_cyc_shot * us_per_cyc, p50_c * us_per_cyc, p90_c * us_per_cyc, p95_c * us_per_cyc,
                p99_c * us_per_cyc, p999_c * us_per_cyc, p9999_c * us_per_cyc, max_c * us_per_cyc);
    std::printf("Iters/shot : mean=%.3f | p50=%llu | p99=%llu | p99.9=%llu | max=%u\n",
                mean_it,
                static_cast<unsigned long long>(hist_pct(it_hist, tot_shots, 0.50)),
                static_cast<unsigned long long>(hist_pct(it_hist, tot_shots, 0.99)),
                static_cast<unsigned long long>(hist_pct(it_hist, tot_shots, 0.999)),
                max_it);

    // RingBP-style Table IV Deadline & Buffer Matrix (streaming FIFO simulation per worker stream)
    // One window arrives every WIN_C * T_rnd = 8 * T_rnd (default 8.0 us).
    // Each pair decodes 2 independent windows in parallel across slot0/slot1 (service time = cycles / fmax_mhz).
    const double t_win_us = WIN_C * (trnd_ns * 1e-3);
    const double D_list[] = {16.0, 32.0, 64.0, 1e9};
    const int    B_list[] = {1, 2, 4, 8, 16};

    std::printf("---------------------------------------------------------------------------\n");
    std::printf("RingBP-Style Table IV Deadline / Buffer Matrix (1 win every %.1f us, 2 win/pair)\n", t_win_us);
    std::printf("  D(us)   B  | trunc_shots  trunc%%   | ovf_shots  ovf%%     | LER_wc/rnd  | mean_q_us  p99_q_us\n");

    std::ofstream csv;
    if (!csv_path.empty()) {
        csv.open(csv_path);
        csv << "p_phys,n_shots,fmax_mhz,trnd_ns,conv,obs_err,log_err,ler_rnd,mean_cyc_shot,p99_cyc_shot,max_cyc_shot,D_us,B,trunc_shots,ovf_shots,ler_wc_rnd,mean_q_us,p99_q_us\n";
    }

    for (double D_us : D_list) {
        for (int B : B_list) {
            long long trunc_shots = 0;
            long long ovf_shots = 0;
            long long wc_errs = 0;
            std::vector<uint64_t> q_hist(2001, 0); // 0..2000 us in 1 us bins
            long long q_cnt = 0;
            double q_sum = 0.0;

            for (const auto& ws : wstats) {
                // Single-core FIFO queue: pair k arrives at t_arr = k * (2 * t_win_us)
                // Service completes at t_fin = max(t_arr, t_free) + svc_us
                double t_free = 0.0;
                double t_arr = 0.0;
                for (const auto& pr : ws.stream) {
                    double svc_us = pr.cycles * us_per_cyc;
                    double t_start = std::max(t_arr, t_free);
                    double wait_us = t_start - t_arr;
                    // Buffer overflow if backlog exceeds B * t_win_us
                    bool is_ovf = (wait_us > B * t_win_us);
                    double t_fin = t_start + svc_us;
                    double tot_lat_us = t_fin - t_arr;
                    bool is_trunc = (tot_lat_us > D_us);
                    // If truncated at D_us, decoder stops at t_arr + D_us
                    t_free = is_trunc ? (t_arr + D_us) : t_fin;
                    if (is_trunc && t_free < t_start) t_free = t_start;

                    double q_lat = is_trunc ? D_us : tot_lat_us;
                    q_sum += q_lat;
                    q_cnt++;
                    size_t bin = std::min<size_t>(2000, static_cast<size_t>(std::max(0.0, q_lat)));
                    q_hist[bin]++;

                    if (is_ovf) ovf_shots += 2;
                    if (is_trunc) {
                        trunc_shots += 2;
                        wc_errs += 2; // worst-case bound: treat truncated pair as logical errors
                    } else {
                        wc_errs += pr.err0 + pr.err1;
                    }
                    t_arr += 2.0 * t_win_us;
                }
            }
            double trunc_pct = 100.0 * trunc_shots / tot_shots;
            double ovf_pct   = 100.0 * ovf_shots / tot_shots;
            double ler_wc    = static_cast<double>(wc_errs) / (tot_shots * 12.0);
            double mean_q    = q_sum / std::max(1LL, q_cnt);
            uint64_t p99_q   = hist_pct(q_hist, q_cnt, 0.99);
            if (D_us > 1e8)
                std::printf("   inf   %2d  | %11lld %7.4f%% | %9lld %7.4f%% | %11.3e | %9.2f %8llu\n",
                            B, trunc_shots, trunc_pct, ovf_shots, ovf_pct, ler_wc, mean_q, static_cast<unsigned long long>(p99_q));
            else
                std::printf("  %5.0f  %2d  | %11lld %7.4f%% | %9lld %7.4f%% | %11.3e | %9.2f %8llu\n",
                            D_us, B, trunc_shots, trunc_pct, ovf_shots, ovf_pct, ler_wc, mean_q, static_cast<unsigned long long>(p99_q));
            if (csv.is_open()) {
                csv << dem.p_phys << "," << tot_shots << "," << fmax_mhz << "," << trnd_ns << ","
                    << conv_cnt << "," << obs_err_cnt << "," << log_err_cnt << "," << ler_rnd << ","
                    << mean_cyc_shot << "," << p99_c << "," << max_c << ","
                    << (D_us > 1e8 ? -1.0 : D_us) << "," << B << "," << trunc_shots << "," << ovf_shots << ","
                    << ler_wc << "," << mean_q << "," << p99_q << "\n";
            }
        }
    }
    std::printf("===========================================================================\n");
    return 0;
}

double sc_time_stamp() { return 0.0; }
