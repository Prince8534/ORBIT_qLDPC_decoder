#include <cassert>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#include "Vcyclic_shifter_2d.h"
#include "verilated.h"

static int8_t sext5(uint8_t v) {
    v &= 0x1F;
    return (v & 0x10) ? static_cast<int8_t>(v | 0xE0) : static_cast<int8_t>(v);
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* dut = new Vcyclic_shifter_2d;

    const int L = 12, M = 6, N = L * M;
    // Reset
    dut->clk = 0; dut->rst_n = 0; dut->inv = 0; dut->shift_a = 0; dut->shift_b = 0;
    for (int i = 0; i < N; i++) dut->in_data[i] = 0;
    for (int k = 0; k < 4; k++) { dut->clk ^= 1; dut->eval(); }
    dut->rst_n = 1;

    int tests = 0;
    int mismatches = 0;

    // Test ALL 12 x 6 = 72 shifts for BOTH inv=0 and inv=1 (144 full-vector tests)
    for (int inv = 0; inv <= 1; inv++) {
        for (int sa = 0; sa < L; sa++) {
            for (int sb = 0; sb < M; sb++) {
                std::vector<int8_t> inp(N);
                for (int i = 0; i < N; i++) {
                    // Distinct signed 5-bit values in [-16, 15]
                    int8_t val = static_cast<int8_t>(((i * 7 + sa * 3 + sb * 5 + inv * 11) % 32) - 16);
                    inp[i] = val;
                    dut->in_data[i] = val & 0x1F;
                }
                dut->inv = inv;
                dut->shift_a = sa;
                dut->shift_b = sb;

                // 2 pipeline stages -> 2 rising edges
                dut->clk = 0; dut->eval();
                dut->clk = 1; dut->eval();
                dut->clk = 0; dut->eval();
                dut->clk = 1; dut->eval();

                int eff_a = inv ? ((sa == 0) ? 0 : (L - sa)) : sa;
                int eff_b = inv ? ((sb == 0) ? 0 : (M - sb)) : sb;

                for (int a = 0; a < L; a++) {
                    for (int b = 0; b < M; b++) {
                        int src_a = (a + eff_a) % L;
                        int src_b = (b + eff_b) % M;
                        int8_t exp = inp[src_a * M + src_b];
                        int8_t got = sext5(dut->out_data[a * M + b]);
                        if (got != exp) {
                            std::cerr << "FAIL inv=" << inv << " sa=" << sa << " sb=" << sb
                                      << " at (" << a << "," << b << "): got=" << (int)got
                                      << " exp=" << (int)exp << "\n";
                            mismatches++;
                        }
                    }
                }
                tests++;
            }
        }
    }

    delete dut;
    std::cout << "[cyclic_shifter_2d] " << tests << " full 72-lane tests, "
              << mismatches << " mismatches -> "
              << (mismatches == 0 ? "PASS" : "FAIL") << "\n";
    return mismatches == 0 ? 0 : 1;
}
