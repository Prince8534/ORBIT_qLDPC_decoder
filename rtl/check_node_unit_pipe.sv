// ============================================================================
// check_node_unit_pipe.sv
// Two-stage pipelined streaming normalized min-sum check-node unit for ORBIT.
// Fixes the unpipelined check_node_unit.sv critical path (WNS = -0.920 ns @ 250 MHz)
// by separating:
//   Stage 1: Sign-magnitude conversion + balanced reduction across E inputs -> regs
//   Stage 2: Single 2-way merge into running (min1, min2, idx1, parity_sign) -> regs
// Zero DSPs: alpha = 0.75 = 1/2 + 1/4 via shift-and-add.
// ============================================================================
module check_node_unit_pipe #(
    parameter int Q   = 5,
    parameter int E   = 5,
    parameter int DEG = 35
) (
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    layer_start,   // High on first beat of a round
    input  logic                    valid_in,
    input  logic                    syndrome_bit,
    input  logic [$clog2(DEG)-1:0]  base_idx,
    input  logic signed [Q-1:0]     v2c_in [0:E-1],
    output logic                    valid_out,
    output logic [Q-2:0]            c2v_min1_scaled,
    output logic [Q-2:0]            c2v_min2_scaled,
    output logic [$clog2(DEG)-1:0]  c2v_min1_idx,
    output logic                    c2v_sign
);
    localparam int MAG_W = Q - 1;
    localparam int IDX_W = $clog2(DEG);
    localparam logic [MAG_W-1:0] MAG_MAX = {MAG_W{1'b1}};

    // ------------------------------------------------------------------------
    // Stage 1 (combinational): Per-input abs + balanced pair-wise min1/min2
    // ------------------------------------------------------------------------
    logic [MAG_W-1:0] mag_e [0:E-1];
    logic             sgn_e [0:E-1];
    logic [IDX_W-1:0] idx_e [0:E-1];

    always_comb begin
        for (int e = 0; e < E; e++) begin
            sgn_e[e] = v2c_in[e][Q-1];
            if (sgn_e[e]) begin
                mag_e[e] = (v2c_in[e] == {1'b1, {(Q-1){1'b0}}})
                           ? MAG_MAX : MAG_W'(-v2c_in[e]);
            end else begin
                mag_e[e] = MAG_W'(v2c_in[e]);
            end
            idx_e[e] = base_idx + IDX_W'(e);
        end
    end

    // Compute block (min1, min2, idx1, sign) across E inputs via two-pass split
    // (lower half + upper half merged once) to halve combinational depth.
    localparam int HALF = (E > 1) ? (E / 2) : 1;

    logic [MAG_W-1:0] lo_min1, lo_min2, hi_min1, hi_min2;
    logic [IDX_W-1:0] lo_idx1, hi_idx1;
    logic             lo_sgn,  hi_sgn;

    logic [MAG_W-1:0] blk_min1_c, blk_min2_c;
    logic [IDX_W-1:0] blk_idx1_c;
    logic             blk_sgn_c;

    always_comb begin
        lo_min1 = MAG_MAX; lo_min2 = MAG_MAX; lo_idx1 = '0; lo_sgn = 1'b0;
        for (int e = 0; e < HALF; e++) begin
            lo_sgn = lo_sgn ^ sgn_e[e];
            if (mag_e[e] < lo_min1) begin
                lo_min2 = lo_min1;
                lo_min1 = mag_e[e];
                lo_idx1 = idx_e[e];
            end else if (mag_e[e] < lo_min2) begin
                lo_min2 = mag_e[e];
            end
        end

        hi_min1 = MAG_MAX; hi_min2 = MAG_MAX; hi_idx1 = '0; hi_sgn = 1'b0;
        if (E > 1) begin
            for (int e = HALF; e < E; e++) begin
                hi_sgn = hi_sgn ^ sgn_e[e];
                if (mag_e[e] < hi_min1) begin
                    hi_min2 = hi_min1;
                    hi_min1 = mag_e[e];
                    hi_idx1 = idx_e[e];
                end else if (mag_e[e] < hi_min2) begin
                    hi_min2 = mag_e[e];
                end
            end
        end

        // Single 2-way merge of lower and upper halves
        blk_sgn_c = lo_sgn ^ hi_sgn;
        if (lo_min1 <= hi_min1) begin
            blk_min1_c = lo_min1;
            blk_idx1_c = lo_idx1;
            blk_min2_c = (hi_min1 < lo_min2) ? hi_min1 : lo_min2;
        end else begin
            blk_min1_c = hi_min1;
            blk_idx1_c = hi_idx1;
            blk_min2_c = (lo_min1 < hi_min2) ? lo_min1 : hi_min2;
        end
    end

    // Stage 1 pipeline registers
    logic             s1_valid_r, s1_start_r, s1_syn_r, s1_sgn_r;
    logic [MAG_W-1:0] s1_min1_r, s1_min2_r;
    logic [IDX_W-1:0] s1_idx1_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid_r <= 1'b0;
            s1_start_r <= 1'b0;
            s1_syn_r   <= 1'b0;
            s1_sgn_r   <= 1'b0;
            s1_min1_r  <= MAG_MAX;
            s1_min2_r  <= MAG_MAX;
            s1_idx1_r  <= '0;
        end else begin
            s1_valid_r <= valid_in;
            if (valid_in) begin
                s1_start_r <= layer_start;
                s1_syn_r   <= syndrome_bit;
                s1_sgn_r   <= blk_sgn_c;
                s1_min1_r  <= blk_min1_c;
                s1_min2_r  <= blk_min2_c;
                s1_idx1_r  <= blk_idx1_c;
            end
        end
    end

    // ------------------------------------------------------------------------
    // Stage 2 (single 2-way merge into running state registers)
    // ------------------------------------------------------------------------
    logic [MAG_W-1:0] min1_r, min2_r;
    logic [IDX_W-1:0] idx1_r;
    logic             sign_r;

    logic [MAG_W-1:0] nxt_min1, nxt_min2;
    logic [IDX_W-1:0] nxt_idx1;
    logic             nxt_sign;

    always_comb begin
        if (s1_start_r) begin
            nxt_min1 = s1_min1_r;
            nxt_min2 = s1_min2_r;
            nxt_idx1 = s1_idx1_r;
            nxt_sign = s1_syn_r ^ s1_sgn_r;
        end else begin
            nxt_sign = sign_r ^ s1_sgn_r;
            if (s1_min1_r < min1_r) begin
                nxt_min1 = s1_min1_r;
                nxt_idx1 = s1_idx1_r;
                nxt_min2 = (min1_r < s1_min2_r) ? min1_r : s1_min2_r;
            end else begin
                nxt_min1 = min1_r;
                nxt_idx1 = idx1_r;
                nxt_min2 = (s1_min1_r < min2_r) ? s1_min1_r : min2_r;
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            min1_r    <= MAG_MAX;
            min2_r    <= MAG_MAX;
            idx1_r    <= '0;
            sign_r    <= 1'b0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= s1_valid_r;
            if (s1_valid_r) begin
                min1_r <= nxt_min1;
                min2_r <= nxt_min2;
                idx1_r <= nxt_idx1;
                sign_r <= nxt_sign;
            end
        end
    end

    // Shift-add normalization alpha = 0.75 = 1/2 + 1/4 (zero DSPs)
    assign c2v_min1_scaled = (min1_r >> 1) + (min1_r >> 2);
    assign c2v_min2_scaled = (min2_r >> 1) + (min2_r >> 2);
    assign c2v_min1_idx    = idx1_r;
    assign c2v_sign        = sign_r;
endmodule
