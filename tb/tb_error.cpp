#include <cstdint>
#include <cstdlib>
#include <iostream>
#include "Verror_node_lane.h"
#include "verilated.h"

static int8_t sext5(uint8_t v) {
    v &= 0x1F;
    return (v & 0x10) ? static_cast<int8_t>(v | 0xE0) : static_cast<int8_t>(v);
}

static int8_t sat5(int v) {
    if (v > 15) return 15;
    if (v < -16) return -16;
    return static_cast<int8_t>(v);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Verror_node_lane;

    // Mirror exact 16-bit Fibonacci LFSR (reset = 0xACE1, gamma_sel = 3)
    uint16_t lfsr = 0xACE1;
    int gamma_sel = 3;

    dut->clk = 0; dut->rst_n = 0; dut->leg_start = 0; dut->valid_in = 0;
    dut->prior_in = 0; dut->margin_in = 0; dut->c2v_old_in = 0;
    for (int k = 0; k < 4; k++) { dut->clk ^= 1; dut->eval(); }
    dut->rst_n = 1;

    srand(123);
    int tests = 200;
    int mismatches = 0;

    for (int t = 0; t < tests; t++) {
        int leg = (t % 10 == 0) ? 1 : 0;
        int8_t prior = static_cast<int8_t>((rand() % 32) - 16);
        int8_t marg  = static_cast<int8_t>((rand() % 32) - 16);
        int8_t c2v   = static_cast<int8_t>((rand() % 32) - 16);

        dut->leg_start  = leg;
        dut->valid_in   = 1;
        dut->prior_in   = prior & 0x1F;
        dut->margin_in  = marg  & 0x1F;
        dut->c2v_old_in = c2v   & 0x1F;

        // Combinational update uses gamma_sel_r BEFORE this posedge
        int diff = static_cast<int>(marg) - static_cast<int>(prior);
        int g_diff = 0;
        switch (gamma_sel) {
            case 0: g_diff = -(diff >> 2); break;
            case 1: g_diff = 0; break;
            case 2: g_diff = (diff >> 3); break;
            case 3: g_diff = (diff >> 2); break;
            case 4: g_diff = (diff >> 2) + (diff >> 3); break;
            case 5: g_diff = (diff >> 1); break;
            case 6: g_diff = (diff >> 1) + (diff >> 3); break;
            case 7: g_diff = (diff >> 1) + (diff >> 2); break;
        }
        int8_t exp_lam = sat5(static_cast<int>(prior) + g_diff);
        int8_t exp_v2c = sat5(static_cast<int>(marg)  - static_cast<int>(c2v));

        dut->clk = 0; dut->eval();
        dut->clk = 1; dut->eval();

        // Advance LFSR model if leg_start
        if (leg) {
            uint16_t fb = ((lfsr >> 15) ^ (lfsr >> 13) ^ (lfsr >> 12) ^ (lfsr >> 10)) & 1;
            gamma_sel = lfsr & 0x7;
            lfsr = static_cast<uint16_t>((lfsr << 1) | fb);
        }

        int8_t got_lam = sext5(dut->lambda_out);
        int8_t got_v2c = sext5(dut->v2c_out);
        if (got_lam != exp_lam || got_v2c != exp_v2c || dut->valid_out != 1) {
            std::cerr << "FAIL t=" << t << " lam: got=" << (int)got_lam << " exp=" << (int)exp_lam
                      << " v2c: got=" << (int)got_v2c << " exp=" << (int)exp_v2c << "\n";
            mismatches++;
        }
    }

    delete dut;
    std::cout << "[error_node_lane]   " << tests << " LFSR/memory update vectors, "
              << mismatches << " mismatches -> "
              << (mismatches == 0 ? "PASS" : "FAIL") << "\n";
    return mismatches == 0 ? 0 : 1;
}
