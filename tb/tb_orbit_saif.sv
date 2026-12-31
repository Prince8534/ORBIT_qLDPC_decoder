`timescale 1ns/1ps
// ============================================================================
// tb_orbit_saif.sv
// Reproducible SystemVerilog testbench for Vivado xsim SAIF switching-activity
// capture on orbit_top_mem_param across all 3 BB codes:
//   - +define+USE_ROM_72  : 36 lanes  ([[72,12,6]])
//   - default             : 72 lanes  ([[144,12,12]] gross)
//   - +define+USE_ROM_288 : 144 lanes ([[288,12,18]] two-gross)
//
// Stimulus mimics realistic p=1e-3 int5.1.8 decoding activity:
//   - 10% zero-syndrome fast-exit windows
//   - 90% active multi-iteration noisy windows with signed 5-bit LLRs
//   - Periodic leg_start toggles for Relay-BP leg transitions
// ============================================================================
module tb_orbit_saif;

    localparam int Q         = 5;
    localparam int Q_ACC     = 8;
    localparam int DEG       = 35;
    localparam int E         = 5;
    localparam int MAX_ITER  = 20;
    localparam int GAMMA_LVL = 8;
    localparam int N_WINDOWS = 24;

`ifdef USE_ROM_288
    localparam int LANES = 144;
`elsif USE_ROM_72
    localparam int LANES = 36;
`else
    localparam int LANES = 72;
`endif

    localparam int IT_W = $clog2(MAX_ITER + 1);

    logic                    clk;
    logic                    rst_n;
    logic                    start;
    logic                    leg_start;
    logic [LANES-1:0]        syndrome_in;
    logic signed [Q-1:0]     prior_in [0:LANES-1];
    logic [LANES-1:0]        hard_decision;
    logic                    busy;
    logic                    done;
    logic                    converged;
    logic [IT_W-1:0]         iter_count;
    logic [15:0]             cycle_count;

    // 250 MHz clock (4.000 ns period)
    initial clk = 1'b0;
    always #2.000 clk <= ~clk;

    orbit_top_mem_param #(
        .Q         (Q),
        .Q_ACC     (Q_ACC),
        .DEG       (DEG),
        .E         (E),
        .MAX_ITER  (MAX_ITER),
        .GAMMA_LVL (GAMMA_LVL)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .start         (start),
        .leg_start     (leg_start),
        .syndrome_in   (syndrome_in),
        .prior_in      (prior_in),
        .hard_decision (hard_decision),
        .busy          (busy),
        .done          (done),
        .converged     (converged),
        .iter_count    (iter_count),
        .cycle_count   (cycle_count)
    );

    // Deterministic 32-bit Galois LFSR PRNG
    logic [31:0] lfsr;
    function automatic logic [31:0] next_lfsr(input logic [31:0] s);
        logic fb;
        fb = s[0];
        next_lfsr = s >> 1;
        if (fb) next_lfsr = next_lfsr ^ 32'hD000_0001;
    endfunction

    int win;
    int lane;
    int done_count;
    int conv_count;
    int total_cycles;
    int total_iters;
    int timeout_cnt;
    logic [Q-1:0]        mag5;
    logic [Q-1:0]        pos5;
    logic [Q-1:0]        neg5;
    logic signed [Q-1:0] llr_val;
    logic                hd_parity;

    initial begin
        rst_n        = 1'b0;
        start        = 1'b0;
        leg_start    = 1'b0;
        syndrome_in  = '0;
        lfsr         = 32'hACE1_2026;
        done_count   = 0;
        conv_count   = 0;
        total_cycles = 0;
        total_iters  = 0;
        hd_parity    = 1'b0;

        for (lane = 0; lane < LANES; lane++) begin
            prior_in[lane] = '0;
        end

        repeat (8) @(posedge clk);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        for (win = 0; win < N_WINDOWS; win++) begin
            // 10% zero-syndrome fast-exit, 90% active multi-iteration noisy windows
            if ((win % 10) == 0) begin
                syndrome_in = '0;
            end else begin
                for (lane = 0; lane < LANES; lane++) begin
                    lfsr = next_lfsr(lfsr);
                    // ~12% active syndrome bits per noisy window
                    syndrome_in[lane] = (lfsr[7:0] < 8'd31);
                end
            end

            // Realistic signed 5-bit int5.1.8 LLRs in [-15, +15]
            for (lane = 0; lane < LANES; lane++) begin
                lfsr = next_lfsr(lfsr);
                mag5 = 5'd5 + {1'b0, (lfsr[3:0] < 4'd11) ? lfsr[3:0] : (lfsr[3:0] - 4'd11)};
                pos5 = {2'b00, lfsr[2:0]} + 5'd1;
                neg5 = (~mag5) + 5'd1;
                if (syndrome_in[lane]) begin
                    llr_val = lfsr[4] ? $signed(neg5) : $signed(pos5);
                end else begin
                    llr_val = $signed(mag5);
                end
                prior_in[lane] = llr_val;
            end

            leg_start = ((win % 4) == 0) ? 1'b1 : 1'b0;
            @(posedge clk);
            start = 1'b1;
            @(posedge clk);
            start     = 1'b0;
            leg_start = 1'b0;

            timeout_cnt = 0;
            while (!done && timeout_cnt < 50000) begin
                @(posedge clk);
                timeout_cnt++;
            end

            if (done) begin
                done_count++;
                if (converged) conv_count++;
                total_cycles += int'(cycle_count);
                total_iters  += int'(iter_count);
                hd_parity    ^= (^hard_decision) ^ busy;
            end else begin
                $display("ERROR: timeout on window %0d", win);
            end

            repeat (2) @(posedge clk);
        end

        $display("SAIF_SIM_DONE lanes=%0d windows=%0d done=%0d converged=%0d total_iters=%0d total_cycles=%0d hd_xor=%0d",
                 LANES, N_WINDOWS, done_count, conv_count, total_iters, total_cycles, hd_parity);
        $finish;
    end

endmodule
