#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <random>
#include <string>
#include <vector>

#include "Vorbit_syndrome_checker.h"
#include "verilated.h"

#ifdef USE_ROM_288
static constexpr int L_VAL = 12, M_VAL = 12, LANES = 144, ROUNDS = 19, NUM_PAT = 182;
static const char* CODE_LBL = "[[288,12,18]]";
static const char* VEC_FILE = "full_parity_pack/vec_288.txt";
#elif defined(USE_ROM_72)
static constexpr int L_VAL = 6, M_VAL = 6, LANES = 36, ROUNDS = 7, NUM_PAT = 62;
static const char* CODE_LBL = "[[72,12,6]]";
static const char* VEC_FILE = "full_parity_pack/vec_72.txt";
#else
static constexpr int L_VAL = 12, M_VAL = 6, LANES = 72, ROUNDS = 13, NUM_PAT = 122;
static const char* CODE_LBL = "[[144,12,12]]";
static const char* VEC_FILE = "full_parity_pack/vec_144.txt";
#endif

static constexpr int WORDS = (LANES + 31) / 32;

static inline void tick(Vorbit_syndrome_checker* top) {
    top->clk = 0; top->eval();
    top->clk = 1; top->eval();
}

template <typename PortT>
static void write_wide(PortT& port, const std::vector<uint32_t>& w) {
    if constexpr (WORDS == 1) {
        port = w[0];
    } else if constexpr (WORDS == 2) {
        port = (static_cast<uint64_t>(w[1]) << 32) | w[0];
    } else {
        for (int i = 0; i < WORDS; i++) port[i] = w[i];
    }
}

template <typename PortT>
static void read_wide(const PortT& port, std::vector<uint32_t>& w) {
    w.assign(WORDS, 0);
    if constexpr (WORDS == 1) {
        w[0] = static_cast<uint32_t>(port);
    } else if constexpr (WORDS == 2) {
        uint64_t v = static_cast<uint64_t>(port);
        w[0] = static_cast<uint32_t>(v & 0xFFFFFFFFULL);
        w[1] = static_cast<uint32_t>(v >> 32);
    } else {
        for (int i = 0; i < WORDS; i++) w[i] = port[i];
    }
}

static std::vector<uint32_t> hex_to_words(const std::string& hex) {
    std::vector<uint32_t> w(WORDS, 0);
    int len = static_cast<int>(hex.size());
    for (int i = 0; i < WORDS; i++) {
        int end = len - i * 8;
        if (end <= 0) break;
        int start = std::max(0, end - 8);
        w[i] = static_cast<uint32_t>(std::stoul(hex.substr(start, end - start), nullptr, 16));
    }
    return w;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* top = new Vorbit_syndrome_checker;

    std::ifstream fin(VEC_FILE);
    if (!fin) {
        std::fprintf(stderr, "ERROR: cannot open %s\n", VEC_FILE);
        return 1;
    }

    int n_tests = 0;
    fin >> n_tests;

    top->rst_n = 0;
    top->start = 0;
    top->err_we = 0;
    top->syn_we = 0;
    for (int i = 0; i < 4; i++) tick(top);
    top->rst_n = 1;
    tick(top);

    int passed = 0, zero_syn_cnt = 0, total_cyc = 0;
    for (int t = 0; t < n_tests; t++) {
        int exp_zero = 0;
        fin >> exp_zero;

        // Load err_mem[0..NUM_PAT-1]
        for (int p = 0; p < NUM_PAT; p++) {
            std::string hx; fin >> hx;
            auto w = hex_to_words(hx);
            top->err_we = 1;
            top->err_pat_addr = p;
            write_wide(top->err_wdata, w);
            tick(top);
        }
        top->err_we = 0;

        // Load syn_mem[0..ROUNDS-1]
        for (int r = 0; r < ROUNDS; r++) {
            std::string hx; fin >> hx;
            auto w = hex_to_words(hx);
            top->syn_we = 1;
            top->syn_rnd_addr = r;
            write_wide(top->syn_wdata, w);
            tick(top);
        }
        top->syn_we = 0;

        // Pulse start
        top->start = 1;
        tick(top);
        top->start = 0;

        int guard = 0;
        while (!top->done && guard < 20000) {
            tick(top);
            guard++;
        }
        if (!top->done) {
            std::fprintf(stderr, "FAIL: timeout on %s test %d\n", CODE_LBL, t);
            return 1;
        }
        total_cyc += static_cast<int>(top->cycle_count);
        if (top->syndrome_zero != exp_zero) {
            std::fprintf(stderr, "FAIL: %s test %d syndrome_zero got=%d exp=%d\n",
                         CODE_LBL, t, (int)top->syndrome_zero, exp_zero);
            return 1;
        }
        if (exp_zero) zero_syn_cnt++;

        // Verify EVERY SINGLE detector word across ALL rounds
        for (int r = 0; r < ROUNDS; r++) {
            std::string hx; fin >> hx;
            auto exp_w = hex_to_words(hx);
            top->res_rnd_addr = r;
            top->eval();
            std::vector<uint32_t> got_w;
            read_wide(top->res_rdata, got_w);
            for (int i = 0; i < WORDS; i++) {
                if (got_w[i] != exp_w[i]) {
                    std::fprintf(stderr, "FAIL: %s test %d round %d word %d got=0x%08x exp=0x%08x\n",
                                 CODE_LBL, t, r, i, got_w[i], exp_w[i]);
                    return 1;
                }
            }
        }
        passed++;
    }

    std::printf("PASS: %s %d/%d EXACT BIT-TRUE FULL-MATRIX VECTORS VERIFIED | zero_syn=%d | avg_cyc=%.1f | 0 mismatches\n",
                CODE_LBL, passed, n_tests, zero_syn_cnt, static_cast<double>(total_cyc) / n_tests);
    delete top;
    return 0;
}
