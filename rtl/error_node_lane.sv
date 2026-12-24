// ============================================================================
// error_node_lane.sv
// Single ORBIT error-node + Relay-BP memory update + 16-bit LFSR disorder lane.
// Implements:  Lambda_j = (1 - gamma_j) * Lambda_j(0) + gamma_j * M_j
// using power-of-two shift-and-add gamma levels (no multipliers, zero DSPs)
// and saturating signed Q-bit arithmetic.
//
// Gamma encoding (3 bits -> 8 discrete levels covering [-0.25, +0.75]):
//   3'd0: -0.25   (-x >>> 2)
//   3'd1:  0.00   (0)
//   3'd2: +0.125  ( x >>> 3)
//   3'd3: +0.25   ( x >>> 2)
//   3'd4: +0.375  ( x >>> 2) + ( x >>> 3)
//   3'd5: +0.50   ( x >>> 1)
//   3'd6: +0.625  ( x >>> 1) + ( x >>> 3)
//   3'd7: +0.75   ( x >>> 1) + ( x >>> 2)
// ============================================================================
module error_node_lane #(
    parameter int Q           = 5,
    parameter int GAMMA_LEVELS = 8   // 2, 4, or 8 levels for E3 ablation
) (
    input  logic                    clk,
    input  logic                    rst_n,
    input  logic                    leg_start,     // Resample gamma from LFSR
    input  logic                    valid_in,
    input  logic signed [Q-1:0]     prior_in,      // Lambda_j(0)
    input  logic signed [Q-1:0]     margin_in,     // M_j (sum of c2v + prior)
    input  logic signed [Q-1:0]     c2v_old_in,    // Old c2v message to subtract
    output logic                    valid_out,
    output logic signed [Q-1:0]     v2c_out,       // Extrinsic output
    output logic signed [Q-1:0]     lambda_out     // Updated Relay memory term
);
    localparam int W_EXT = Q + 2;
    localparam logic signed [Q-1:0] Q_MAX = {1'b0, {(Q-1){1'b1}}};
    localparam logic signed [Q-1:0] Q_MIN = {1'b1, {(Q-1){1'b0}}};

    // 16-bit maximal-length Fibonacci LFSR (x^16 + x^14 + x^13 + x^11 + 1)
    logic [15:0] lfsr_r;
    logic        lfsr_fb;
    logic [2:0]  gamma_sel_r;

    assign lfsr_fb = lfsr_r[15] ^ lfsr_r[13] ^ lfsr_r[12] ^ lfsr_r[10];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_r      <= 16'hACE1;
            gamma_sel_r <= 3'd3;
        end else if (leg_start) begin
            lfsr_r <= {lfsr_r[14:0], lfsr_fb};
            if (GAMMA_LEVELS == 2)
                gamma_sel_r <= lfsr_r[0] ? 3'd5 : 3'd0;
            else if (GAMMA_LEVELS == 4)
                gamma_sel_r <= {lfsr_r[1:0], 1'b0};
            else
                gamma_sel_r <= lfsr_r[2:0];
        end
    end

    // Shift-and-add helper for gamma * diff where diff = margin_in - prior_in
    // Note: (1 - g)*prior + g*margin = prior + g*(margin - prior)
    logic signed [W_EXT-1:0] diff_ext;
    logic signed [W_EXT-1:0] g_diff_ext;
    logic signed [W_EXT-1:0] lam_ext;
    logic signed [W_EXT-1:0] v2c_ext;

    function automatic logic signed [Q-1:0] sat_q(input logic signed [W_EXT-1:0] val);
        if (val > W_EXT'(Q_MAX))      return Q_MAX;
        else if (val < W_EXT'(Q_MIN)) return Q_MIN;
        else                          return val[Q-1:0];
    endfunction

    always_comb begin
        diff_ext = W_EXT'(margin_in) - W_EXT'(prior_in);
        unique case (gamma_sel_r)
            3'd0: g_diff_ext = -(diff_ext >>> 2);
            3'd1: g_diff_ext = '0;
            3'd2: g_diff_ext =  (diff_ext >>> 3);
            3'd3: g_diff_ext =  (diff_ext >>> 2);
            3'd4: g_diff_ext =  (diff_ext >>> 2) + (diff_ext >>> 3);
            3'd5: g_diff_ext =  (diff_ext >>> 1);
            3'd6: g_diff_ext =  (diff_ext >>> 1) + (diff_ext >>> 3);
            3'd7: g_diff_ext =  (diff_ext >>> 1) + (diff_ext >>> 2);
            default: g_diff_ext = '0;
        endcase
        lam_ext = W_EXT'(prior_in) + g_diff_ext;
        v2c_ext = W_EXT'(margin_in) - W_EXT'(c2v_old_in);
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_out  <= 1'b0;
            v2c_out    <= '0;
            lambda_out <= '0;
        end else if (valid_in) begin
            valid_out  <= 1'b1;
            v2c_out    <= sat_q(v2c_ext);
            lambda_out <= sat_q(lam_ext);
        end else begin
            valid_out  <= 1'b0;
        end
    end
endmodule
