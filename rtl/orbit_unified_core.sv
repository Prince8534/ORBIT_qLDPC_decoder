// ============================================================================
// orbit_unified_core.sv
// UNIFIED, PUBLICATION-GRADE, 0-DSP, FULL-ROUND, PARALLEL ORBIT RELAY-BP CORE
// WITH CONFLICT-FREE COLORED SUB-LAYER GAUSS-SEIDEL SCHEDULING.
//
// Eliminates ALL architectural shortcuts from orbit_top_mem_param.sv:
//   - Exact full-round Stim 1.16.0 DEM ROM (first + middle + last rounds)
//   - Zero modulo addressing: exact BRAM banks for ALL variables & ALL edges
//       * [[72,12,6]]   (USE_ROM_72)  :  36 parallel lanes,  252 chk,  2,232 var,  7,776 edges
//       * [[144,12,12]] (default)     :  72 parallel lanes,  936 chk,  8,784 var, 30,672 edges
//       * [[288,12,18]] (USE_ROM_288) : 144 parallel lanes, 2,736 chk, 26,208 var, 91,584 edges
//   - Exact 2-pass normalized min-sum (Q_MSG=5 [-15,+15], Q_ACC=8 [-128,+127],
//     alpha = 0.75 = 1/2 + 1/4 shift-add, zero DSPs) with real c2v writeback
//   - Exact conflict-free colored sub-layer Gauss-Seidel update (ENABLE_COLORING=1):
//       * [[72,12,6]]   : r=0 C=3 (12L/sublayer), r>=1 C=9  (4L/sublayer,  0 conflicts)
//       * [[144,12,12]] : r=0 C=3 (24L/sublayer), r>=1 C=9  (8L/sublayer,  0 conflicts)
//       * [[288,12,18]] : r=0 C=3 (48L/sublayer), r>=1 C=10 (8-18L/subl.,  0 conflicts)
//     Recovers check-sequential Gauss-Seidel convergence while keeping parallel lanes!
//   - Exact per-variable Relay memory lam_bram + per-variable gamma_bram
//     + multi-leg restart (PRE_ITER=20, LEG_ITER=20, MAX_LEGS=5)
//   - Exact full-matrix GF(2) residual syndrome check across ALL M detectors
//   - Non-uniform per-variable prior support via runtime-writable lam0_bram
// ============================================================================
module orbit_unified_core #(
    parameter int Q_MSG           = 5,
    parameter int Q_ACC           = 8,
    parameter int PRE_ITER        = 20,
    parameter int LEG_ITER        = 20,
    parameter int MAX_LEGS        = 5,
    parameter bit ENABLE_COLORING = 1'b1
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,

`ifdef USE_ROM_288
    input  logic        lam0_we,
    input  logic [7:0]  lam0_pat_addr,
    input  logic [144*Q_ACC-1:0] lam0_wdata,
    input  logic        gamma_we,
    input  logic [7:0]  gamma_pat_addr,
    input  logic [144*3-1:0] gamma_wdata,
    input  logic        syn_we,
    input  logic [4:0]  syn_rnd_addr,
    input  logic [143:0] syn_wdata,
    input  logic [7:0]  hard_pat_addr,
    output logic [143:0] hard_rdata,
`elsif USE_ROM_72
    input  logic        lam0_we,
    input  logic [5:0]  lam0_pat_addr,
    input  logic [36*Q_ACC-1:0] lam0_wdata,
    input  logic        gamma_we,
    input  logic [5:0]  gamma_pat_addr,
    input  logic [36*3-1:0] gamma_wdata,
    input  logic        syn_we,
    input  logic [2:0]  syn_rnd_addr,
    input  logic [35:0] syn_wdata,
    input  logic [5:0]  hard_pat_addr,
    output logic [35:0] hard_rdata,
`else
    input  logic        lam0_we,
    input  logic [6:0]  lam0_pat_addr,
    input  logic [72*Q_ACC-1:0] lam0_wdata,
    input  logic        gamma_we,
    input  logic [6:0]  gamma_pat_addr,
    input  logic [72*3-1:0] gamma_wdata,
    input  logic        syn_we,
    input  logic [3:0]  syn_rnd_addr,
    input  logic [71:0] syn_wdata,
    input  logic [6:0]  hard_pat_addr,
    output logic [71:0] hard_rdata,
`endif

    output logic        busy,
    output logic        done,
    output logic        converged,
    output logic [7:0]  total_iters,
    output logic [2:0]  final_leg,
    output logic [31:0] cycle_count
);

`ifdef USE_ROM_288
    `include "orbit_full_rom_288.svh"
    `include "orbit_color_rom_288.svh"
`elsif USE_ROM_72
    `include "orbit_full_rom_72.svh"
    `include "orbit_color_rom_72.svh"
`else
    `include "orbit_full_rom_144.svh"
    `include "orbit_color_rom_144.svh"
`endif

    localparam int L       = FULL_L;
    localparam int M_DIM   = FULL_M;
    localparam int LANES   = FULL_LANES;
    localparam int ROUNDS  = FULL_ROUNDS;
    localparam int NUM_PAT = FULL_NUM_PATTERNS;
    localparam int TOT_ENT = FULL_TOTAL_ENTRIES;
    localparam int MSG_MAX = (1 << (Q_MSG - 1)) - 1; // 15
    localparam int MSG_MIN = -MSG_MAX;               // -15
    localparam int ACC_MAX = (1 << (Q_ACC - 1)) - 1; // 127
    localparam int ACC_MIN = -(1 << (Q_ACC - 1));    // -128
    localparam int RND_W   = $clog2(ROUNDS);
    localparam int PAT_W   = FULL_PAT_W;
    localparam int ENT_W   = FULL_ENT_W;
    localparam int DEG_W   = FULL_DEG_W;

    // Real full-size on-chip memories (ZERO modulo aliasing!)
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] lam0_mem  [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] lam_mem   [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] marg_mem  [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_MSG-1:0] c2v_mem   [0:TOT_ENT-1];
    (* ram_style = "block" *) logic [LANES*3-1:0]     gamma_mem [0:NUM_PAT-1];
    (* ram_style = "distributed" *) logic [LANES-1:0] syn_mem   [0:ROUNDS-1];

    always_ff @(posedge clk) begin
        if (lam0_we)  lam0_mem[lam0_pat_addr]   <= lam0_wdata;
        if (gamma_we) gamma_mem[gamma_pat_addr] <= gamma_wdata;
        if (syn_we)   syn_mem[syn_rnd_addr]     <= syn_wdata;
    end

    // Hard decision readout: sign bit of each Q_ACC entry in marg_mem[hard_pat_addr]
    genvar gh;
    generate
        for (gh = 0; gh < LANES; gh++) begin : gen_hard_rd
            assign hard_rdata[gh] = marg_mem[hard_pat_addr][gh*Q_ACC + (Q_ACC - 1)];
        end
    endgenerate

    // Exact fixed-point helpers (0 DSPs)
    function automatic int clamp_msg_i(input int v);
        if (v > MSG_MAX)      return MSG_MAX;
        else if (v < MSG_MIN) return MSG_MIN;
        else                  return v;
    endfunction

    function automatic int clamp_acc_i(input int v);
        if (v > ACC_MAX)      return ACC_MAX;
        else if (v < ACC_MIN) return ACC_MIN;
        else                  return v;
    endfunction

    function automatic int apply_gamma_i(input int diff, input logic [3:0] gsel);
        case (gsel)
            4'd0: return -(diff >>> 2);
            4'd1: return 0;
            4'd2: return  (diff >>> 3);
            4'd3: return  (diff >>> 2);
            4'd4: return  (diff >>> 2) + (diff >>> 3);
            4'd5: return  (diff >>> 1);
            4'd6: return  (diff >>> 1) + (diff >>> 3);
            4'd7: return  (diff >>> 1) + (diff >>> 2);
            default: return (diff >>> 3); // leg 0 fixed gamma = 1/8
        endcase
    endfunction

    // Per-lane check-node running state
    logic [Q_MSG-2:0] min1_r [0:LANES-1];
    logic [Q_MSG-2:0] min2_r [0:LANES-1];
    logic [DEG_W-1:0] idx1_r [0:LANES-1];
    logic [LANES-1:0] ps_r;

    // FSM
    typedef enum logic [2:0] {
        ST_IDLE,
        ST_INIT_LEG,
        ST_PASS1,
        ST_PASS2,
        ST_SYN_CHECK,
        ST_LEG_UPDATE,
        ST_DONE
    } state_t;

    state_t             state_r;
    int                 leg_r;
    int                 it_r;
    int                 tot_it_r;
    logic [RND_W-1:0]   rnd_r;
    logic [COLOR_W-1:0] col_r;
    logic [DEG_W-1:0]   k_r;
    logic [ENT_W-1:0]   init_idx_r;
    logic [LANES-1:0]   syn_par_r;
    logic               syn_ok_r;
    logic [31:0]        cyc_r;

    // Conflict-free sub-layer mask for current (rnd_r, col_r)
    logic [LANES-1:0]   active_mask;
    logic [COLOR_W-1:0] cur_last_col;

    always_comb begin
        if (!ENABLE_COLORING) begin
            active_mask  = {LANES{1'b1}};
            cur_last_col = '0;
        end else if (rnd_r == '0) begin
            active_mask  = (int'(col_r) < COLOR_NUM_R0) ? COLOR_MASK_R0[col_r[1:0]] : '0;
            cur_last_col = COLOR_W'(COLOR_NUM_R0 - 1);
        end else begin
            active_mask  = (int'(col_r) < COLOR_NUM_MID) ? COLOR_MASK_MID[col_r] : '0;
            cur_last_col = COLOR_W'(COLOR_NUM_MID - 1);
        end
    end

    // Current orbit entry lookup from exact Stim 1.16.0 ROM
    logic [ENT_W-1:0]     ent_addr;
    logic [PAT_W-1:0]     cur_pat;
    logic [FULL_SA_W-1:0] cur_sa;
    logic [FULL_SB_W-1:0] cur_sb;

    assign ent_addr = ROUND_START[rnd_r] + ENT_W'(k_r);
    assign cur_pat  = FULL_PAT_ID[ent_addr];
    assign cur_sa   = FULL_SHIFT_A[ent_addr];
    assign cur_sb   = FULL_SHIFT_B[ent_addr];

    // Combinational next-values for Pass 1, Pass 2, Syndrome Check, and Leg Update
    logic [LANES*Q_ACC-1:0] marg_cur_row;
    logic [LANES*Q_MSG-1:0] c2v_cur_row;
    logic [LANES*Q_ACC-1:0] marg_next_row;
    logic [LANES*Q_MSG-1:0] c2v_next_row;
    logic [LANES*Q_ACC-1:0] lam_upd_row;

    logic [Q_MSG-2:0] next_min1 [0:LANES-1];
    logic [Q_MSG-2:0] next_min2 [0:LANES-1];
    logic [DEG_W-1:0] next_idx1 [0:LANES-1];
    logic [LANES-1:0] next_ps;
    logic [LANES-1:0] next_syn_par;

    assign marg_cur_row = marg_mem[cur_pat];
    assign c2v_cur_row  = c2v_mem[ent_addr];

    // Pass 1 & Syndrome Check & Pass 2 (masked by active_mask for conflict-free GS!)
    always_comb begin
        int ca, cb, da, db, lane, vlane;
        int mval, cval, v, mg, m1s, m2s, mag, nc, updated_m;
        logic sg;

        marg_next_row = marg_cur_row;
        c2v_next_row  = c2v_cur_row;
        next_ps       = ps_r;
        next_syn_par  = syn_par_r;
        m1s = 0; m2s = 0; mag = 0; nc = 0; updated_m = 0;

        for (ca = 0; ca < L; ca++) begin
            for (cb = 0; cb < M_DIM; cb++) begin
                lane  = ca * M_DIM + cb;
                da    = (ca + int'(cur_sa)) % L;
                db    = (cb + int'(cur_sb)) % M_DIM;
                vlane = da * M_DIM + db;

                mval = int'($signed(marg_cur_row[vlane*Q_ACC +: Q_ACC]));
                cval = int'($signed(c2v_cur_row[lane*Q_MSG +: Q_MSG]));
                v    = clamp_msg_i(mval - cval);
                sg   = (v < 0);
                mg   = sg ? -v : v;
                if (mg > MSG_MAX) mg = MSG_MAX;

                // Pass 1 update (only meaningful for active_mask lanes)
                next_ps[lane] = ps_r[lane] ^ sg;
                if (mg < int'(min1_r[lane])) begin
                    next_min2[lane] = min1_r[lane];
                    next_min1[lane] = (Q_MSG-1)'(mg);
                    next_idx1[lane] = k_r;
                end else if (mg < int'(min2_r[lane])) begin
                    next_min2[lane] = (Q_MSG-1)'(mg);
                    next_min1[lane] = min1_r[lane];
                    next_idx1[lane] = idx1_r[lane];
                end else begin
                    next_min1[lane] = min1_r[lane];
                    next_min2[lane] = min2_r[lane];
                    next_idx1[lane] = idx1_r[lane];
                end

                // Pass 2 update: write ONLY for conflict-free active sub-layer lanes!
                if (active_mask[lane]) begin
                    m1s = (int'(min1_r[lane]) >>> 1) + (int'(min1_r[lane]) >>> 2);
                    m2s = (int'(min2_r[lane]) >>> 1) + (int'(min2_r[lane]) >>> 2);
                    mag = (k_r == idx1_r[lane]) ? m2s : m1s;
                    nc  = clamp_msg_i((ps_r[lane] ^ sg) ? -mag : mag);
                    c2v_next_row[lane*Q_MSG +: Q_MSG] = Q_MSG'(nc);

                    updated_m = clamp_acc_i(mval - cval + nc);
                    marg_next_row[vlane*Q_ACC +: Q_ACC] = Q_ACC'(updated_m);
                end

                // Exact full-matrix GF(2) residual syndrome parity bit (all lanes)
                next_syn_par[lane] = syn_par_r[lane] ^ marg_cur_row[vlane*Q_ACC + (Q_ACC - 1)];
            end
        end
    end

    // Leg-update combinational row (all LANES variables of pattern init_idx_r in parallel)
    logic [LANES*Q_ACC-1:0] lu_marg_row, lu_lam0_row;
    logic [LANES*3-1:0]     lu_gamma_row;
    assign lu_marg_row  = marg_mem[init_idx_r[PAT_W-1:0]];
    assign lu_lam0_row  = lam0_mem[init_idx_r[PAT_W-1:0]];
    assign lu_gamma_row = gamma_mem[init_idx_r[PAT_W-1:0]];

    always_comb begin
        int j, mv, l0, diff, gd;
        logic [3:0] gs;
        lam_upd_row = '0;
        for (j = 0; j < LANES; j++) begin
            mv   = int'($signed(lu_marg_row[j*Q_ACC +: Q_ACC]));
            l0   = int'($signed(lu_lam0_row[j*Q_ACC +: Q_ACC]));
            diff = mv - l0;
            gs   = (leg_r == 0) ? 4'd8 : {1'b0, lu_gamma_row[j*3 +: 3]};
            gd   = apply_gamma_i(diff, gs);
            lam_upd_row[j*Q_ACC +: Q_ACC] = Q_ACC'(clamp_acc_i(l0 + gd));
        end
    end

    logic clr_chk_w, upd_chk_w;
    assign clr_chk_w = ((state_r == ST_INIT_LEG) && (int'(init_idx_r) + 1 >= TOT_ENT)) ||
                       ((state_r == ST_PASS2) && (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) &&
                        !((col_r == cur_last_col) && (rnd_r == RND_W'(ROUNDS - 1)))) ||
                       ((state_r == ST_SYN_CHECK) && (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) && (rnd_r == RND_W'(ROUNDS - 1)) &&
                        !(syn_ok_r & (next_syn_par == syn_mem[rnd_r])) &&
                        (it_r + 1 != ((leg_r == 0) ? PRE_ITER : LEG_ITER)));
    assign upd_chk_w = (state_r == ST_PASS1);

    genvar gl;
    generate
        for (gl = 0; gl < LANES; gl++) begin : gen_chk_regs
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    min1_r[gl] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gl] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gl] <= '0;
                end else if (clr_chk_w) begin
                    min1_r[gl] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gl] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gl] <= '0;
                end else if (upd_chk_w) begin
                    min1_r[gl] <= next_min1[gl];
                    min2_r[gl] <= next_min2[gl];
                    idx1_r[gl] <= next_idx1[gl];
                end
            end
        end
    endgenerate

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r     <= ST_IDLE;
            leg_r       <= 0;
            it_r        <= 0;
            tot_it_r    <= 0;
            rnd_r       <= '0;
            col_r       <= '0;
            k_r         <= '0;
            init_idx_r  <= '0;
            ps_r        <= '0;
            syn_par_r   <= '0;
            syn_ok_r    <= 1'b1;
            cyc_r       <= 32'd0;
            done        <= 1'b0;
            converged   <= 1'b0;
            total_iters <= 8'd0;
            final_leg   <= 3'd0;
            cycle_count <= 32'd0;
        end else begin
            done <= 1'b0;
            case (state_r)
                ST_IDLE: begin
                    if (start) begin
                        state_r    <= ST_INIT_LEG;
                        leg_r      <= 0;
                        tot_it_r   <= 0;
                        init_idx_r <= '0;
                        cyc_r      <= 32'd0;
                    end
                end

                ST_INIT_LEG: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (int'(init_idx_r) < NUM_PAT) begin
                        if (leg_r == 0) begin
                            lam_mem[init_idx_r[PAT_W-1:0]]  <= lam0_mem[init_idx_r[PAT_W-1:0]];
                            marg_mem[init_idx_r[PAT_W-1:0]] <= lam0_mem[init_idx_r[PAT_W-1:0]];
                        end else begin
                            marg_mem[init_idx_r[PAT_W-1:0]] <= lam_mem[init_idx_r[PAT_W-1:0]];
                        end
                    end
                    if (int'(init_idx_r) < TOT_ENT) begin
                        c2v_mem[init_idx_r] <= '0;
                    end
                    if (int'(init_idx_r) + 1 >= TOT_ENT) begin
                        init_idx_r <= '0;
                        it_r       <= 0;
                        rnd_r      <= '0;
                        col_r      <= '0;
                        k_r        <= '0;
                        ps_r       <= syn_mem[0];
                        state_r    <= ST_PASS1;
                    end else begin
                        init_idx_r <= init_idx_r + ENT_W'(1);
                    end
                end

                ST_PASS1: begin
                    cyc_r <= cyc_r + 32'd1;
                    ps_r  <= next_ps;
                    if (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        k_r     <= '0;
                        state_r <= ST_PASS2;
                    end else begin
                        k_r <= k_r + DEG_W'(1);
                    end
                end

                ST_PASS2: begin
                    cyc_r             <= cyc_r + 32'd1;
                    c2v_mem[ent_addr] <= c2v_next_row;
                    marg_mem[cur_pat] <= marg_next_row;
                    if (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        k_r <= '0;
                        if (col_r != cur_last_col) begin
                            // Next conflict-free color sub-layer inside the same round
                            col_r   <= col_r + COLOR_W'(1);
                            ps_r    <= syn_mem[rnd_r];
                            state_r <= ST_PASS1;
                        end else begin
                            col_r <= '0;
                            if (rnd_r == RND_W'(ROUNDS - 1)) begin
                                rnd_r     <= '0;
                                syn_par_r <= '0;
                                syn_ok_r  <= 1'b1;
                                state_r   <= ST_SYN_CHECK;
                            end else begin
                                rnd_r   <= rnd_r + RND_W'(1);
                                ps_r    <= syn_mem[rnd_r + RND_W'(1)];
                                state_r <= ST_PASS1;
                            end
                        end
                    end else begin
                        k_r <= k_r + DEG_W'(1);
                    end
                end

                ST_SYN_CHECK: begin
                    logic round_ok;
                    cyc_r <= cyc_r + 32'd1;
                    if (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        round_ok  = (next_syn_par == syn_mem[rnd_r]);
                        syn_par_r <= '0;
                        syn_ok_r  <= syn_ok_r & round_ok;
                        k_r       <= '0;
                        if (rnd_r == RND_W'(ROUNDS - 1)) begin
                            tot_it_r <= tot_it_r + 1;
                            if (syn_ok_r & round_ok) begin
                                converged <= 1'b1;
                                state_r   <= ST_DONE;
                            end else if (it_r + 1 == ((leg_r == 0) ? PRE_ITER : LEG_ITER)) begin
                                if (leg_r < MAX_LEGS) begin
                                    init_idx_r <= '0;
                                    state_r    <= ST_LEG_UPDATE;
                                end else begin
                                    converged <= 1'b0;
                                    state_r   <= ST_DONE;
                                end
                            end else begin
                                it_r    <= it_r + 1;
                                rnd_r   <= '0;
                                col_r   <= '0;
                                ps_r    <= syn_mem[0];
                                state_r <= ST_PASS1;
                            end
                        end else begin
                            rnd_r <= rnd_r + RND_W'(1);
                        end
                    end else begin
                        syn_par_r <= next_syn_par;
                        k_r       <= k_r + DEG_W'(1);
                    end
                end

                ST_LEG_UPDATE: begin
                    cyc_r <= cyc_r + 32'd1;
                    lam_mem[init_idx_r[PAT_W-1:0]] <= lam_upd_row;
                    if (int'(init_idx_r) + 1 == NUM_PAT) begin
                        init_idx_r <= '0;
                        leg_r      <= leg_r + 1;
                        state_r    <= ST_INIT_LEG;
                    end else begin
                        init_idx_r <= init_idx_r + ENT_W'(1);
                    end
                end

                ST_DONE: begin
                    done        <= 1'b1;
                    total_iters <= 8'(tot_it_r);
                    final_leg   <= 3'(leg_r);
                    cycle_count <= cyc_r + 32'd1;
                    state_r     <= ST_IDLE;
                end

                default: state_r <= ST_IDLE;
            endcase
        end
    end

    assign busy = (state_r != ST_IDLE);

endmodule
