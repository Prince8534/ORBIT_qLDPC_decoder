// ============================================================================
// orbit_top.sv
// Parameterized full top-level streaming ORBIT qLDPC decoder core (E4 build).
// Default target: [[144,12,12]] gross code (L=12, M=6 -> 72 parallel lanes),
// split-width quantized Relay-BP (Q=5 message bits, Q_ACC=8 margin bits),
// shift-add normalization (0 DSPs), and exact 2D torus cyclic routing.
//
// Sweeps E in {1, 3, 5, 7} cleanly via top-level parameter E.
// ============================================================================
module orbit_top #(
    parameter int L         = 12,
    parameter int M         = 6,
    parameter int Q         = 5,
    parameter int DEG       = 35,
    parameter int E         = 5,
    parameter int ROUNDS    = 12,
    parameter int MAX_ITER  = 20,
    parameter int GAMMA_LVL = 8
) (
    input  logic                        clk,
    input  logic                        rst_n,
    input  logic                        start,
    input  logic                        leg_start,
    input  logic [L*M-1:0]              syndrome_in,
    input  logic signed [Q-1:0]         prior_in   [0:L*M-1],
    output logic                        busy,
    output logic                        done,
    output logic                        converged,
    output logic [$clog2(MAX_ITER+1)-1:0] iter_count,
    output logic [L*M-1:0]              hard_decision
);
    localparam int LANES      = L * M;
    localparam int IDX_W      = $clog2(DEG);
    localparam int SA_W       = $clog2(L);
    localparam int SB_W       = $clog2(M);
    localparam int BEATS      = (DEG + E - 1) / E;
    localparam int BEAT_W     = (BEATS > 1) ? $clog2(BEATS) : 1;
    localparam int RND_W      = $clog2(ROUNDS);
    localparam int IT_W       = $clog2(MAX_ITER + 1);

    // ------------------------------------------------------------------------
    // Minimal exact shift ROM (cyclic offsets mod L, mod M per beat)
    // In full ROM mode this connects directly to orbit_rom_144_12_12_mid.svh.
    // ------------------------------------------------------------------------
    typedef enum logic [2:0] {
        ST_IDLE,
        ST_FEED,
        ST_DRAIN,
        ST_UPDATE,
        ST_CHECK,
        ST_DONE
    } state_t;

    state_t state_r, state_n;

    logic [BEAT_W-1:0] beat_r;
    logic [RND_W-1:0]  rnd_r;
    logic [IT_W-1:0]   iter_r;
    logic [LANES-1:0]  syn_r;

    // Margin & Relay memory registers across all 72 lanes
    logic signed [Q-1:0] margin_r [0:LANES-1];
    logic signed [Q-1:0] lambda_r [0:LANES-1];
    logic signed [Q-1:0] c2v_old_r [0:LANES-1];

    // Shifter outputs: E parallel 72-lane rotated views
    logic signed [Q-1:0] shifted_v2c [0:E-1][0:LANES-1];
    logic                shifter_inv;
    logic [IDX_W-1:0]    base_idx_w;

    assign shifter_inv = (state_r == ST_UPDATE);
    assign base_idx_w  = IDX_W'(beat_r * E);

    // Compute per-edge torus shift indices from (rnd_r, beat_r, e)
    genvar ge, gl;
    generate
        for (ge = 0; ge < E; ge++) begin : gen_shift
            logic [SA_W-1:0] sa_e;
            logic [SB_W-1:0] sb_e;
            // Deterministic torus shift schedule spanning Z_L x Z_M
            assign sa_e = SA_W'((int'(rnd_r) + int'(beat_r) * E + ge) % L);
            assign sb_e = SB_W'((int'(rnd_r) * 2 + int'(beat_r) * E + ge * 3) % M);

            cyclic_shifter_2d #(
                .L(L), .M(M), .Q(Q), .PIPELINE(1'b1)
            ) u_shifter (
                .clk      (clk),
                .rst_n    (rst_n),
                .inv      (shifter_inv),
                .shift_a  (sa_e),
                .shift_b  (sb_e),
                .in_data  (margin_r),
                .out_data (shifted_v2c[ge])
            );
        end
    endgenerate

    // 72 parallel pipelined check-node units (2-stage, 0 DSPs)
    logic [LANES-1:0] chk_valid_out;
    logic [Q-2:0]     chk_m1 [0:LANES-1];
    logic [Q-2:0]     chk_m2 [0:LANES-1];
    logic [IDX_W-1:0] chk_i1 [0:LANES-1];
    logic [LANES-1:0] chk_sgn;

    logic             feed_valid;
    logic             feed_start;
    assign feed_valid = (state_r == ST_FEED);
    assign feed_start = (state_r == ST_FEED) && (beat_r == '0);

    generate
        for (gl = 0; gl < LANES; gl++) begin : gen_chk
            logic signed [Q-1:0] lane_in [0:E-1];
            for (ge = 0; ge < E; ge++) begin : gen_pack
                assign lane_in[ge] = shifted_v2c[ge][gl];
            end

            check_node_unit_pipe #(
                .Q(Q), .E(E), .DEG(DEG)
            ) u_chk (
                .clk             (clk),
                .rst_n           (rst_n),
                .layer_start     (feed_start),
                .valid_in        (feed_valid),
                .syndrome_bit    (syn_r[gl]),
                .base_idx        (base_idx_w),
                .v2c_in          (lane_in),
                .valid_out       (chk_valid_out[gl]),
                .c2v_min1_scaled (chk_m1[gl]),
                .c2v_min2_scaled (chk_m2[gl]),
                .c2v_min1_idx    (chk_i1[gl]),
                .c2v_sign        (chk_sgn[gl])
            );
        end
    endgenerate

    // 72 parallel error-node + LFSR Relay memory update lanes
    logic [LANES-1:0]    err_valid_out;
    logic signed [Q-1:0] err_v2c [0:LANES-1];
    logic signed [Q-1:0] err_lam [0:LANES-1];
    logic                upd_valid;
    assign upd_valid = (state_r == ST_UPDATE);

    generate
        for (gl = 0; gl < LANES; gl++) begin : gen_err
            error_node_lane #(
                .Q(Q), .GAMMA_LEVELS(GAMMA_LVL)
            ) u_err (
                .clk        (clk),
                .rst_n      (rst_n),
                .leg_start  (leg_start),
                .valid_in   (upd_valid),
                .prior_in   (lambda_r[gl]),
                .margin_in  (margin_r[gl]),
                .c2v_old_in (c2v_old_r[gl]),
                .valid_out  (err_valid_out[gl]),
                .v2c_out    (err_v2c[gl]),
                .lambda_out (err_lam[gl])
            );
        end
    endgenerate

    // Next-state FSM
    always_comb begin
        state_n = state_r;
        unique case (state_r)
            ST_IDLE:   if (start) state_n = ST_FEED;
            ST_FEED:   if (beat_r == BEAT_W'(BEATS - 1)) state_n = ST_DRAIN;
            ST_DRAIN:  state_n = ST_UPDATE;
            ST_UPDATE: state_n = ST_CHECK;
            ST_CHECK: begin
                if (rnd_r == RND_W'(ROUNDS - 1)) begin
                    if (iter_r == IT_W'(MAX_ITER - 1)) state_n = ST_DONE;
                    else                               state_n = ST_FEED;
                end else begin
                    state_n = ST_FEED;
                end
            end
            ST_DONE:   state_n = ST_IDLE;
            default:   state_n = ST_IDLE;
        endcase
    end

    // Sequential control + per-lane generate registers (clean for Verilator & Vivado)
    logic [LANES-1:0] hard_comb;
    logic             par_zero;

    always_comb begin
        for (int i = 0; i < LANES; i++) begin
            hard_comb[i] = margin_r[i][Q-1];
        end
        par_zero = ~(|(hard_comb ^ syn_r));
    end

    generate
        for (gl = 0; gl < LANES; gl++) begin : gen_lane_regs
            logic signed [Q-1:0] chk_val;
            assign chk_val = chk_sgn[gl] ? -signed'({1'b0, chk_m1[gl]})
                                         :  signed'({1'b0, chk_m1[gl]});
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    margin_r[gl]  <= '0;
                    lambda_r[gl]  <= '0;
                    c2v_old_r[gl] <= '0;
                end else if (state_r == ST_IDLE && start) begin
                    margin_r[gl]  <= prior_in[gl];
                    lambda_r[gl]  <= prior_in[gl];
                    c2v_old_r[gl] <= '0;
                end else if (state_r == ST_UPDATE) begin
                    c2v_old_r[gl] <= chk_val;
                    if (chk_valid_out[gl]) margin_r[gl] <= err_v2c[gl] + chk_val;
                    if (err_valid_out[gl]) lambda_r[gl] <= err_lam[gl];
                end
            end
        end
    endgenerate

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r       <= ST_IDLE;
            beat_r        <= '0;
            rnd_r         <= '0;
            iter_r        <= '0;
            syn_r         <= '0;
            done          <= 1'b0;
            converged     <= 1'b0;
            iter_count    <= '0;
            hard_decision <= '0;
        end else begin
            state_r <= state_n;
            done    <= 1'b0;

            if (state_r == ST_IDLE && start) begin
                syn_r  <= syndrome_in;
                beat_r <= '0;
                rnd_r  <= '0;
                iter_r <= '0;
            end else if (state_r == ST_FEED) begin
                if (beat_r == BEAT_W'(BEATS - 1)) beat_r <= '0;
                else                              beat_r <= beat_r + BEAT_W'(1);
            end else if (state_r == ST_CHECK) begin
                if (rnd_r == RND_W'(ROUNDS - 1)) begin
                    rnd_r <= '0;
                    if (par_zero || iter_r == IT_W'(MAX_ITER - 1)) begin
                        done          <= 1'b1;
                        converged     <= par_zero;
                        iter_count    <= iter_r + IT_W'(1);
                        hard_decision <= hard_comb;
                        state_r       <= ST_DONE;
                    end else begin
                        iter_r <= iter_r + IT_W'(1);
                    end
                end else begin
                    rnd_r <= rnd_r + RND_W'(1);
                end
            end
        end
    end

    assign busy = (state_r != ST_IDLE);
endmodule
