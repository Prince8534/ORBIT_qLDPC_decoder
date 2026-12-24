#include "Vorbit_top_mem.h"
#include "verilated.h"
#include <cassert>
#include <cstdint>
#include <iostream>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto* top = new Vorbit_top_mem;

    auto tick = [&]() {
        top->clk = 0; top->eval();
        top->clk = 1; top->eval();
    };

    // Reset
    top->rst_n = 0;
    top->start = 0;
    top->leg_start = 0;
    for (int i = 0; i < 3; i++) top->syndrome_in[i] = 0;
    for (int i = 0; i < 72; i++) top->prior_in[i] = 5;  // clean positive prior
    for (int c = 0; c < 4; c++) tick();
    top->rst_n = 1;
    tick();

    // Launch 1 decode with zero syndrome (should converge in 1 iteration!)
    top->start = 1;
    top->leg_start = 1;
    tick();
    top->start = 0;
    top->leg_start = 0;

    int max_cyc = 5000;
    int seen_done = 0;
    int cyc = 0;
    for (cyc = 0; cyc < max_cyc; cyc++) {
        tick();
        if (top->done) {
            seen_done = 1;
            break;
        }
    }

    assert(seen_done && "orbit_top_mem did not assert done within timeout!");
    std::cout << "PASS: orbit_top_mem E=5 converged=" << int(top->converged)
              << " iter_count=" << int(top->iter_count)
              << " cycle_count=" << int(top->cycle_count)
              << " (expected 120 cyc/iter for E=5)\n";
    delete top;
    return 0;
}
