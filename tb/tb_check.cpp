#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#include "Vcheck_node_unit.h"
#include "verilated.h"

static int8_t sext5(uint8_t v) {
    v &= 0x1F;
    return (v & 0x10) ? static_cast<int8_t>(v | 0xE0) : static_cast<int8_t>(v);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vcheck_node_unit;

    const int E = 7, DEG = 35, BEATS = DEG / E;
    dut->clk = 0; dut->rst_n = 0; dut->valid_in = 0; dut->layer_start = 0;
    dut->syndrome_bit = 0; dut->base_idx = 0;
    for (int e = 0; e < E; e++) dut->v2c_in[e] = 0;
    for (int k = 0; k < 4; k++) { dut->clk ^= 1; dut->eval(); }
    dut->rst_n = 1;

    srand(42);
    int tests = 200;
    int mismatches = 0;

    for (int t = 0; t < tests; t++) {
        int syn = rand() & 1;
        int exp_min1 = 15, exp_min2 = 15, exp_idx1 = 0, exp_sign = syn;

        for (int beat = 0; beat < BEATS; beat++) {
            dut->layer_start = (beat == 0) ? 1 : 0;
            dut->valid_in = 1;
            dut->syndrome_bit = syn;
            dut->base_idx = beat * E;

            for (int e = 0; e < E; e++) {
                int8_t val = static_cast<int8_t>((rand() % 32) - 16);
                dut->v2c_in[e] = val & 0x1F;

                int s = (val < 0) ? 1 : 0;
                int mag = (val == -16) ? 15 : std::abs(val);
                exp_sign ^= s;
                if (mag < exp_min1) {
                    exp_min2 = exp_min1;
                    exp_min1 = mag;
                    exp_idx1 = beat * E + e;
                } else if (mag < exp_min2) {
                    exp_min2 = mag;
                }
            }

            dut->clk = 0; dut->eval();
            dut->clk = 1; dut->eval();
        }

        int exp_m1s = (exp_min1 >> 1) + (exp_min1 >> 2);
        int exp_m2s = (exp_min2 >> 1) + (exp_min2 >> 2);

        if (dut->c2v_min1_scaled != exp_m1s ||
            dut->c2v_min2_scaled != exp_m2s ||
            dut->c2v_min1_idx    != exp_idx1 ||
            dut->c2v_sign        != exp_sign ||
            dut->valid_out       != 1) {
            std::cerr << "FAIL t=" << t
                      << " got=(" << (int)dut->c2v_min1_scaled << "," << (int)dut->c2v_min2_scaled
                      << "," << (int)dut->c2v_min1_idx << "," << (int)dut->c2v_sign << ")"
                      << " exp=(" << exp_m1s << "," << exp_m2s << "," << exp_idx1 << "," << exp_sign << ")\n";
            mismatches++;
        }
    }

    delete dut;
    std::cout << "[check_node_unit]   " << tests << " 35-input streaming layers, "
              << mismatches << " mismatches -> "
              << (mismatches == 0 ? "PASS" : "FAIL") << "\n";
    return mismatches == 0 ? 0 : 1;
}
