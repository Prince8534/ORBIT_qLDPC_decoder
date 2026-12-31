// ============================================================================
// orbit_core_v3.sv
// ORBIT v3.2 (K_col=2, II=1, OR-tree scatter + Jacobi-within-color marg_snap SRAM) — II=1 PIPELINED, ASIC-PORTABLE, SYNCHRONOUS-SRAM,
// CONFLICT-FREE COLORED ACTIVE-FOLD STREAMING RELAY-BP DECODER.
//
// Upgrades over orbit_core_v1.sv (same ports & exact bit-true semantics):
//   - ST_INIT_PIPE: II=1 overlapped RD -> WB (2x faster init/restarts).
//   - ST_P1_PIPE:   II=1 3-stage pipeline RD -> GATH -> EX (0 hazards).
//   - ST_P2_PIPE:   II=1 4-stage pipeline RD -> GATH -> EX -> WB using
//                   round-robin interleaved entry order (P2_ORD_K) to cut
//                   pat_id RAW hazards from ~51.6% -> ~5.6%, plus an exact
//                   s1/s2/s3 pat_id interlock so zero stale reads or SRAM
//                   read/write collisions can ever occur on any FPGA/ASIC.
//   - ST_SYN_PIPE:  II=1 2-stage pipeline RD -> EX + registered ST_SYN_CHK.
//   - ST_LU_*:      Registered ST_LU_RD -> ST_LU_GATH -> ST_LU_EX -> ST_LU_WB
//                   with narrow apply_gamma_n (zero vendor primitives, 0 DSPs).
// ============================================================================
module orbit_core_v3_2 #(
    parameter int Q_MSG           = 5,
    parameter int Q_ACC           = 8,
    parameter int PRE_ITER        = 20,
    parameter int LEG_ITER        = 20,
    parameter int MAX_LEGS        = 5,
    parameter bit WINDOW_MODE     = 1'b0,
    parameter int WIN_W           = 12,
    parameter int WIN_C           = 8
) (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,

    // Streaming window commit advance (used when WINDOW_MODE = 1)
    input  logic        win_advance,
    output logic [3:0]  win_base_rnd,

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
    input  logic        hard_re,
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
    input  logic        hard_re,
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
    input  logic        hard_re,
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
    `include "orbit_color_k2_288.svh"
    `include "orbit_p2_ord_288.svh"
    localparam int P_C = K2_PC;
`elsif USE_ROM_72
    `include "orbit_full_rom_72.svh"
    `include "orbit_color_k2_72.svh"
    `include "orbit_p2_ord_72.svh"
    localparam int P_C = K2_PC;
`else
    `include "orbit_full_rom_144.svh"
    `include "orbit_color_k2_144.svh"
    `include "orbit_p2_ord_144.svh"
    localparam int P_C = K2_PC;
`endif

    localparam int L          = FULL_L;
    localparam int M_DIM      = FULL_M;
    localparam int LANES      = FULL_LANES;
    localparam int ROUNDS     = FULL_ROUNDS;
    localparam int NUM_PAT    = FULL_NUM_PATTERNS;
    localparam int TOT_ENT    = FULL_TOTAL_ENTRIES;
    localparam int MSG_MAX    = (1 << (Q_MSG - 1)) - 1; // 15
    localparam int ACC_MAX    = (1 << (Q_ACC - 1)) - 1; // 127
    localparam int RND_W      = $clog2(ROUNDS);
    localparam int PAT_W      = FULL_PAT_W;
    localparam int ENT_W      = FULL_ENT_W;
    localparam int DEG_W      = FULL_DEG_W;
    localparam int LANE_W     = $clog2(LANES);
    localparam int NUM_GRP    = (LANES + P_C - 1) / P_C;
    localparam int GRP_W      = (NUM_GRP <= 1) ? 1 : $clog2(NUM_GRP);
    localparam int ACT_ROUNDS = WINDOW_MODE ? WIN_W : ROUNDS;
    localparam int CA_W       = $clog2(L);
    localparam int CB_W       = $clog2(M_DIM);
    localparam int IDX_R0_W   = $clog2(COLOR_NUM_R0  * COL_R0_N_GRP  * P_C);
    localparam int IDX_MID_W  = $clog2(COLOR_NUM_MID * COL_MID_N_GRP * P_C);

    // ------------------------------------------------------------------------
    // Streaming circular syndrome buffer (tiny FF array)
    // ------------------------------------------------------------------------
    logic [LANES-1:0] syn_buf [0:ROUNDS-1];
    logic [3:0]       win_base_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            win_base_r <= 4'd0;
            for (int r = 0; r < ROUNDS; r++) syn_buf[r] <= '0;
        end else begin
            if (syn_we) begin
                syn_buf[syn_rnd_addr] <= syn_wdata;
            end
            if (WINDOW_MODE && win_advance) begin
                int next_b;
                next_b = int'(win_base_r) + WIN_C;
                win_base_r <= (next_b >= WIN_W) ? 4'(next_b - WIN_W) : 4'(next_b);
            end
        end
    end
    assign win_base_rnd = win_base_r;

    // Conditional wrap helper (zero %)
    function automatic int wrap_idx(input int x, input int lim);
        wrap_idx = (x >= lim) ? (x - lim) : x;
    endfunction

    function automatic logic signed [Q_ACC:0] apply_gamma_n(
        input logic signed [Q_ACC:0] diff,
        input logic [3:0] gsel
    );
        case (gsel)
            4'd0: return -(diff >>> 2);
            4'd1: return '0;
            4'd2: return  (diff >>> 3);
            4'd3: return  (diff >>> 2);
            4'd4: return  (diff >>> 2) + (diff >>> 3);
            4'd5: return  (diff >>> 1);
            4'd6: return  (diff >>> 1) + (diff >>> 3);
            4'd7: return  (diff >>> 1) + (diff >>> 2);
            default: return (diff >>> 3);
        endcase
    endfunction

    // ------------------------------------------------------------------------
    // Strictly synchronous SDP SRAM instances (zero async reads, ASIC-clean!)
    // ------------------------------------------------------------------------
    logic                   lam_we_i, marg_we_i, snap_we_i, c2v_we_i;
    logic                   lam0_re_i, lam_re_i, marg_re_i, snap_re_i, c2v_re_i, gamma_re_i;
    logic [PAT_W-1:0]       lam0_raddr_i, lam_raddr_i, lam_waddr_i;
    logic [PAT_W-1:0]       marg_raddr_i, marg_waddr_i, snap_raddr_i, snap_waddr_i, gamma_raddr_i;
    logic [ENT_W-1:0]       c2v_raddr_i, c2v_waddr_i;
    logic [LANES*Q_ACC-1:0] lam0_q, lam_q, marg_q, snap_q, lam_wdata_i, marg_wdata_i, snap_wdata_i;
    logic [LANES*Q_MSG-1:0] c2v_q, c2v_wdata_i;
    logic [LANES*3-1:0]     gamma_q;

    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_lam0_sram (
        .clk(clk), .we(lam0_we), .waddr(lam0_pat_addr), .wdata(lam0_wdata),
        .re(lam0_re_i), .raddr(lam0_raddr_i), .rdata(lam0_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_lam_sram (
        .clk(clk), .we(lam_we_i), .waddr(lam_waddr_i), .wdata(lam_wdata_i),
        .re(lam_re_i), .raddr(lam_raddr_i), .rdata(lam_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_marg_sram (
        .clk(clk), .we(marg_we_i), .waddr(marg_waddr_i), .wdata(marg_wdata_i),
        .re(marg_re_i), .raddr(marg_raddr_i), .rdata(marg_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_snap_sram (
        .clk(clk), .we(snap_we_i), .waddr(snap_waddr_i), .wdata(snap_wdata_i),
        .re(snap_re_i), .raddr(snap_raddr_i), .rdata(snap_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_MSG), .DEPTH(TOT_ENT), .RAM_STYLE("block")) u_c2v_sram (
        .clk(clk), .we(c2v_we_i), .waddr(c2v_waddr_i), .wdata(c2v_wdata_i),
        .re(c2v_re_i), .raddr(c2v_raddr_i), .rdata(c2v_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*3), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_gamma_sram (
        .clk(clk), .we(gamma_we), .waddr(gamma_pat_addr), .wdata(gamma_wdata),
        .re(gamma_re_i), .raddr(gamma_raddr_i), .rdata(gamma_q)
    );

    genvar gh;
    generate
        for (gh = 0; gh < LANES; gh++) begin : gen_hard_rd
            assign hard_rdata[gh] = marg_q[gh*Q_ACC + (Q_ACC - 1)];
        end
    endgenerate

    // ------------------------------------------------------------------------
    // FSM & counters
    // ------------------------------------------------------------------------
    typedef enum logic [3:0] {
        ST_IDLE,
        ST_INIT_PIPE,
        ST_P1_PIPE,
        ST_P2_PIPE,
        ST_SYN_PIPE,
        ST_SYN_CHK,
        ST_LU_RD,
        ST_LU_GATH,
        ST_LU_EX,
        ST_LU_WB,
        ST_DONE
    } state_t;

    state_t             state_r;
    int                 leg_r;
    int                 it_r;
    int                 tot_it_r;
    logic [RND_W-1:0]   rnd_r;
    logic [COLOR_W-1:0] col_r;
    logic [GRP_W-1:0]   grp_r;
    logic [DEG_W-1:0]   k_r;
    logic               k_done_r;   // 1 once all entries for current phase issued
    logic [ENT_W-1:0]   init_idx_r;
    logic               init_s1_vld_r;
    logic [ENT_W-1:0]   init_s1_idx_r;
    logic [LANES-1:0]   syn_par_r;
    logic               syn_ok_r;
    logic [31:0]        cyc_r;

    // Effective ROM schedule round (streaming window reuses middle round 1!)
    logic [RND_W-1:0]   sched_rnd;
    logic [RND_W-1:0]   phys_syn_rnd;
    always_comb begin
        if (WINDOW_MODE) begin
            if (rnd_r == '0)                        sched_rnd = '0;
            else if (int'(rnd_r) == ACT_ROUNDS - 1) sched_rnd = RND_W'(ROUNDS - 1);
            else                                    sched_rnd = RND_W'(1);
            phys_syn_rnd = RND_W'(wrap_idx(int'(win_base_r) + int'(rnd_r), WIN_W));
        end else begin
            sched_rnd    = rnd_r;
            phys_syn_rnd = rnd_r;
        end
    end

    // Entry address generation (natural for P1/SYN, interleaved P2_ORD_K for P2!)
    logic [ENT_W-1:0] seq_addr_c, p2_ent_c, rd_ent_c;
    logic [DEG_W-1:0] p2_k_eff_c, rd_k_c;
    logic [PAT_W-1:0] rd_pat_c;
    assign seq_addr_c = ROUND_START[sched_rnd] + ENT_W'(k_r);
    assign p2_k_eff_c = P2_ORD_K[seq_addr_c];
    assign p2_ent_c   = ROUND_START[sched_rnd] + ENT_W'(p2_k_eff_c);
    assign rd_ent_c   = (state_r == ST_P2_PIPE) ? p2_ent_c   : seq_addr_c;
    assign rd_k_c     = (state_r == ST_P2_PIPE) ? p2_k_eff_c : k_r;
    assign rd_pat_c   = FULL_PAT_ID[rd_ent_c];

    // Pipeline tracking registers (shared across P1/P2/SYN phases; P2 uses 5-stage RD->GATH->EX->SCAT->WB)
    logic                 s1_vld_r, s2_vld_r, s3_vld_r, s4_vld_r;
    logic [ENT_W-1:0]     s1_ent_r, s2_ent_r, s3_ent_r, s4_ent_r;
    logic [PAT_W-1:0]     s1_pat_r, s2_pat_r, s3_pat_r, s4_pat_r;
    logic [FULL_SA_W-1:0] s1_sa_r;
    logic [FULL_SB_W-1:0] s1_sb_r;
    logic [DEG_W-1:0]     s1_k_r, s2_k_r;

    // Exact Pass-2 pat_id RAW hazard interlock (zero stale reads, zero SRAM RW collision)
    logic p2_hazard;
    assign p2_hazard = (state_r == ST_P2_PIPE) && !k_done_r && (
        (s1_vld_r && (s1_pat_r == rd_pat_c)) ||
        (s2_vld_r && (s2_pat_r == rd_pat_c)) ||
        (s3_vld_r && (s3_pat_r == rd_pat_c)) ||
        (s4_vld_r && (s4_pat_r == rd_pat_c))
    );

    // Active P_C check-node engine registers
    logic [Q_MSG-2:0] min1_r [0:P_C-1];
    logic [Q_MSG-2:0] min2_r [0:P_C-1];
    logic [DEG_W-1:0] idx1_r [0:P_C-1];
    logic [P_C-1:0]   ps_r;

    // Zero-divider compile-time color coordinate lookup
    logic [COLOR_W-1:0] cur_last_col;
    logic [GRP_W-1:0]   last_grp;
    logic [LANE_W-1:0]  act_lane_id_c [0:P_C-1], act_lane_id_r [0:P_C-1];
    logic [CA_W-1:0]    act_ca_c      [0:P_C-1], act_ca_r      [0:P_C-1];
    logic [CB_W-1:0]    act_cb_c      [0:P_C-1], act_cb_r      [0:P_C-1];
    logic [P_C-1:0]     act_lane_vld_c, act_lane_vld_r;

    always_comb begin
        int base_r0, base_mid;
        if (sched_rnd == '0) begin
            cur_last_col = COLOR_W'(COLOR_NUM_R0 - 1);
            last_grp     = GRP_W'(COL_R0_LAST_GRP[col_r]);
        end else begin
            cur_last_col = COLOR_W'(COLOR_NUM_MID - 1);
            last_grp     = GRP_W'(COL_MID_LAST_GRP[col_r]);
        end
        base_r0  = (int'(col_r) * COL_R0_N_GRP  + int'(grp_r)) * P_C;
        base_mid = (int'(col_r) * COL_MID_N_GRP + int'(grp_r)) * P_C;
        for (int p = 0; p < P_C; p++) begin
            if (sched_rnd == '0) begin
                act_lane_id_c[p]  = COL_R0_LANE[IDX_R0_W'(base_r0 + p)];
                act_ca_c[p]       = COL_R0_CA[IDX_R0_W'(base_r0 + p)];
                act_cb_c[p]       = COL_R0_CB[IDX_R0_W'(base_r0 + p)];
                act_lane_vld_c[p] = COL_R0_VLD[IDX_R0_W'(base_r0 + p)];
            end else begin
                act_lane_id_c[p]  = COL_MID_LANE[IDX_MID_W'(base_mid + p)];
                act_ca_c[p]       = COL_MID_CA[IDX_MID_W'(base_mid + p)];
                act_cb_c[p]       = COL_MID_CB[IDX_MID_W'(base_mid + p)];
                act_lane_vld_c[p] = COL_MID_VLD[IDX_MID_W'(base_mid + p)];
            end
        end
    end

    // SRAM read addresses & enables (strictly synchronous!)
    always_comb begin
        lam0_re_i     = 1'b0;
        lam_re_i      = 1'b0;
        marg_re_i     = 1'b0;
        c2v_re_i      = 1'b0;
        gamma_re_i    = 1'b0;
        snap_re_i     = 1'b0;
        lam0_raddr_i  = init_idx_r[PAT_W-1:0];
        lam_raddr_i   = init_idx_r[PAT_W-1:0];
        gamma_raddr_i = init_idx_r[PAT_W-1:0];
        c2v_raddr_i   = rd_ent_c;
        marg_raddr_i  = rd_pat_c;
        snap_raddr_i  = rd_pat_c;

        case (state_r)
            ST_IDLE: begin
                marg_re_i    = hard_re;
                marg_raddr_i = hard_pat_addr;
            end
            ST_INIT_PIPE: begin
                if (!k_done_r) begin
                    lam0_re_i = 1'b1;
                    lam_re_i  = 1'b1;
                end
            end
            ST_P1_PIPE: begin
                if (!k_done_r) begin
                    if (grp_r == '0) marg_re_i = 1'b1;
                    else             snap_re_i = 1'b1;
                    c2v_re_i  = 1'b1;
                end
            end
            ST_P2_PIPE: begin
                if (!k_done_r && !p2_hazard) begin
                    marg_re_i = 1'b1;
                    snap_re_i = 1'b1;
                    c2v_re_i  = 1'b1;
                end
            end
            ST_SYN_PIPE: begin
                if (!k_done_r) begin
                    marg_re_i = 1'b1;
                end
            end
            ST_LU_RD: begin
                lam0_re_i    = 1'b1;
                gamma_re_i   = 1'b1;
                marg_re_i    = 1'b1;
                marg_raddr_i = init_idx_r[PAT_W-1:0];
            end
            default: ;
        endcase
    end

    // Pipeline data / writeback registers
    logic [LANES*Q_ACC-1:0]  marg_wb_r, marg_next_row, lam_upd_row, lam_upd_r;
    logic [LANES*Q_MSG-1:0]  c2v_wb_r,  c2v_next_row;
    logic [LANES*Q_ACC-1:0]  ex_marg_hold_r;
    logic [LANES*Q_MSG-1:0]  ex_c2v_hold_r;
    logic signed [Q_MSG-1:0] ex_nc_c   [0:P_C-1], ex_nc_r   [0:P_C-1];
    logic signed [Q_ACC-1:0] ex_upd_c  [0:P_C-1], ex_upd_r  [0:P_C-1];
    logic [LANE_W-1:0]       ex_lane_r [0:P_C-1];
    logic [LANE_W-1:0]       ex_vlane_r[0:P_C-1];
    logic [P_C-1:0]          ex_vld_r;
    logic signed [Q_ACC-1:0] g_mval_r [0:P_C-1];
    logic signed [Q_ACC-1:0] g_mcur_r [0:P_C-1];
    logic signed [Q_MSG-1:0] g_cval_r [0:P_C-1];
    logic [LANE_W-1:0]       g_lane_r [0:P_C-1];
    logic [LANE_W-1:0]       g_vlane_r[0:P_C-1];
    logic [P_C-1:0]          g_vld_r;
    logic [LANES*Q_ACC-1:0]  marg_hold_r, lam0_hold_r;
    logic [LANES*Q_MSG-1:0]  c2v_hold_r;
    logic [LANES*3-1:0]      gamma_hold_r;

    // SRAM write controls
    always_comb begin
        lam_we_i     = 1'b0;
        lam_waddr_i  = init_idx_r[PAT_W-1:0];
        lam_wdata_i  = lam0_q;
        marg_we_i    = 1'b0;
        marg_waddr_i = s4_pat_r;
        marg_wdata_i = marg_wb_r;
        snap_we_i    = 1'b0;
        snap_waddr_i = init_s1_idx_r[PAT_W-1:0];
        snap_wdata_i = marg_q;
        c2v_we_i     = 1'b0;
        c2v_waddr_i  = s4_ent_r;
        c2v_wdata_i  = c2v_wb_r;

        case (state_r)
            ST_INIT_PIPE: begin
                if (init_s1_vld_r) begin
                    if (int'(init_s1_idx_r) < NUM_PAT) begin
                        if (leg_r == 0) begin
                            lam_we_i     = 1'b1;
                            lam_waddr_i  = init_s1_idx_r[PAT_W-1:0];
                            lam_wdata_i  = lam0_q;
                            marg_we_i    = 1'b1;
                            marg_waddr_i = init_s1_idx_r[PAT_W-1:0];
                            marg_wdata_i = lam0_q;
                            snap_we_i    = 1'b1;
                            snap_waddr_i = init_s1_idx_r[PAT_W-1:0];
                            snap_wdata_i = lam0_q;
                        end else begin
                            marg_we_i    = 1'b1;
                            marg_waddr_i = init_s1_idx_r[PAT_W-1:0];
                            marg_wdata_i = lam_q;
                            snap_we_i    = 1'b1;
                            snap_waddr_i = init_s1_idx_r[PAT_W-1:0];
                            snap_wdata_i = lam_q;
                        end
                    end
                    if (int'(init_s1_idx_r) < TOT_ENT) begin
                        c2v_we_i    = 1'b1;
                        c2v_waddr_i = init_s1_idx_r;
                        c2v_wdata_i = '0;
                    end
                end
            end
            ST_P1_PIPE: begin
                if (s1_vld_r && (grp_r == '0)) begin
                    snap_we_i    = 1'b1;
                    snap_waddr_i = s1_pat_r;
                    snap_wdata_i = marg_q;
                end
            end
            ST_P2_PIPE: begin
                if (s4_vld_r) begin
                    c2v_we_i     = 1'b1;
                    c2v_waddr_i  = s4_ent_r;
                    c2v_wdata_i  = c2v_wb_r;
                    marg_we_i    = 1'b1;
                    marg_waddr_i = s4_pat_r;
                    marg_wdata_i = marg_wb_r;
                end
            end
            ST_LU_WB: begin
                lam_we_i    = 1'b1;
                lam_waddr_i = init_idx_r[PAT_W-1:0];
                lam_wdata_i = lam_upd_r;
            end
            default: ;
        endcase
    end

    // Active P_C check-node datapath (narrow signed math, zero DSPs)
    logic [Q_MSG-2:0] next_min1 [0:P_C-1];
    logic [Q_MSG-2:0] next_min2 [0:P_C-1];
    logic [DEG_W-1:0] next_idx1 [0:P_C-1];
    logic [P_C-1:0]   next_ps;
    logic [LANES-1:0] next_syn_par;

    always_comb begin
        int p, lane, ca, cb, da, db, vlane;
        logic signed [Q_ACC:0]   m_ext, mc_ext, c_ext, diff_mc, nc_ext, upd_ext;
        logic signed [Q_MSG-1:0] v_n, nc_n;
        logic        [Q_MSG-2:0] mg_n, m1s_n, m2s_n, mag_n;
        logic        [Q_ACC-1:0] upd_clamped;
        logic                    sg;

        next_ps       = ps_r;
        next_syn_par  = syn_par_r;
        m_ext = '0; mc_ext = '0; c_ext = '0; diff_mc = '0; nc_ext = '0; upd_ext = '0;
        v_n = '0; nc_n = '0; mg_n = '0; m1s_n = '0; m2s_n = '0; mag_n = '0;
        upd_clamped = '0; sg = 1'b0;

        for (p = 0; p < P_C; p++) begin
            next_min1[p] = min1_r[p];
            next_min2[p] = min2_r[p];
            next_idx1[p] = idx1_r[p];
            ex_nc_c[p]   = '0;
            ex_upd_c[p]  = '0;
            if (g_vld_r[p]) begin
                lane  = int'(g_lane_r[p]);
                vlane = int'(g_vlane_r[p]);

                m_ext   = {g_mval_r[p][Q_ACC-1], g_mval_r[p]};
                c_ext   = {{(Q_ACC+1-Q_MSG){g_cval_r[p][Q_MSG-1]}}, g_cval_r[p]};
                diff_mc = m_ext - c_ext;

                if (diff_mc > (Q_ACC+1)'(MSG_MAX))
                    v_n = Q_MSG'(MSG_MAX);
                else if (diff_mc < -(Q_ACC+1)'(MSG_MAX))
                    v_n = Q_MSG'(-MSG_MAX);
                else
                    v_n = diff_mc[Q_MSG-1:0];

                sg   = v_n[Q_MSG-1];
                mg_n = sg ? (Q_MSG-1)'(-$signed({v_n[Q_MSG-1], v_n})) : v_n[Q_MSG-2:0];

                // Pass 1 running min1/min2/idx1/parity
                next_ps[p] = ps_r[p] ^ sg;
                if (mg_n < min1_r[p]) begin
                    next_min2[p] = min1_r[p];
                    next_min1[p] = mg_n;
                    next_idx1[p] = s2_k_r;
                end else if (mg_n < min2_r[p]) begin
                    next_min2[p] = mg_n;
                end

                // Pass 2 update (conflict-free active slice; alpha = 0.75)
                m1s_n = (min1_r[p] >> 1) + (min1_r[p] >> 2);
                m2s_n = (min2_r[p] >> 1) + (min2_r[p] >> 2);
                mag_n = (s2_k_r == idx1_r[p]) ? m2s_n : m1s_n;
                nc_n  = (ps_r[p] ^ sg) ? -$signed({1'b0, mag_n}) : $signed({1'b0, mag_n});
                ex_nc_c[p] = nc_n;

                mc_ext  = {g_mcur_r[p][Q_ACC-1], g_mcur_r[p]};
                nc_ext  = {{(Q_ACC+1-Q_MSG){nc_n[Q_MSG-1]}}, nc_n};
                upd_ext = mc_ext + (nc_ext - c_ext);
                if (upd_ext > (Q_ACC+1)'(ACC_MAX))
                    upd_clamped = Q_ACC'(ACC_MAX);
                else if (upd_ext < -(Q_ACC+1)'(1 << (Q_ACC - 1)))
                    upd_clamped = Q_ACC'(-(1 << (Q_ACC - 1)));
                else
                    upd_clamped = upd_ext[Q_ACC-1:0];

                ex_upd_c[p] = upd_clamped;
            end
        end

        // Exact full-matrix GF(2) residual syndrome check (all LANES in parallel!)
        for (ca = 0; ca < L; ca++) begin
            for (cb = 0; cb < M_DIM; cb++) begin
                lane  = ca * M_DIM + cb;
                da    = wrap_idx(ca + int'(s1_sa_r), L);
                db    = wrap_idx(cb + int'(s1_sb_r), M_DIM);
                vlane = ((M_DIM == 6) ? ((da << 2) + (da << 1)) : ((da << 3) + (da << 2))) + db;
                next_syn_par[lane] = syn_par_r[lane] ^ marg_q[vlane*Q_ACC + (Q_ACC - 1)];
            end
        end
    end

    // Conflict-free parallel OR-reduction scatter (zero priority chain!)
    // By bijection proof, all active engines in a group hit DISTINCT lane & vlane indices.
    always_comb begin
        int j, p;
        logic               hit_c, hit_m;
        logic [Q_MSG-1:0]   or_c;
        logic [Q_ACC-1:0]   or_m;
        c2v_next_row  = '0;
        marg_next_row = '0;
        for (j = 0; j < LANES; j++) begin
            hit_c = 1'b0;
            hit_m = 1'b0;
            or_c  = '0;
            or_m  = '0;
            for (p = 0; p < P_C; p++) begin
                if (ex_vld_r[p] && (int'(ex_lane_r[p]) == j)) begin
                    hit_c = 1'b1;
                    or_c  = or_c | ex_nc_r[p];
                end
                if (ex_vld_r[p] && (int'(ex_vlane_r[p]) == j)) begin
                    hit_m = 1'b1;
                    or_m  = or_m | ex_upd_r[p];
                end
            end
            c2v_next_row[j*Q_MSG +: Q_MSG]  = hit_c ? or_c : ex_c2v_hold_r[j*Q_MSG +: Q_MSG];
            marg_next_row[j*Q_ACC +: Q_ACC] = hit_m ? or_m : ex_marg_hold_r[j*Q_ACC +: Q_ACC];
        end
    end

    // Relay leg update (registered hold FFs + narrow signed math)
    always_comb begin
        int j;
        logic signed [Q_ACC:0]   mv_n, l0_n, diff_n, gd_n;
        logic signed [Q_ACC+1:0] sum_n;
        logic        [3:0]       gs;
        lam_upd_row = '0;
        mv_n = '0; l0_n = '0; diff_n = '0; gd_n = '0; sum_n = '0; gs = '0;
        for (j = 0; j < LANES; j++) begin
            mv_n   = {marg_hold_r[j*Q_ACC + Q_ACC - 1], marg_hold_r[j*Q_ACC +: Q_ACC]};
            l0_n   = {lam0_hold_r[j*Q_ACC + Q_ACC - 1], lam0_hold_r[j*Q_ACC +: Q_ACC]};
            diff_n = mv_n - l0_n;
            gs     = (leg_r == 0) ? 4'd8 : {1'b0, gamma_hold_r[j*3 +: 3]};
            gd_n   = apply_gamma_n(diff_n, gs);
            sum_n  = {l0_n[Q_ACC], l0_n} + {gd_n[Q_ACC], gd_n};
            if (sum_n > (Q_ACC+2)'(ACC_MAX))
                lam_upd_row[j*Q_ACC +: Q_ACC] = Q_ACC'(ACC_MAX);
            else if (sum_n < -(Q_ACC+2)'(1 << (Q_ACC - 1)))
                lam_upd_row[j*Q_ACC +: Q_ACC] = Q_ACC'(-(1 << (Q_ACC - 1)));
            else
                lam_upd_row[j*Q_ACC +: Q_ACC] = sum_n[Q_ACC-1:0];
        end
    end

    // Initial parity sign for active slice from syn_buf[phys_syn_rnd]
    logic [P_C-1:0] init_ps_slice;
    always_comb begin
        init_ps_slice = '0;
        for (int p = 0; p < P_C; p++) begin
            if (act_lane_vld_c[p]) init_ps_slice[p] = syn_buf[phys_syn_rnd][act_lane_id_c[p]];
        end
    end

    logic clr_chk_w, upd_chk_w;
    assign clr_chk_w = ((state_r == ST_INIT_PIPE) && k_done_r && !init_s1_vld_r) ||
                       ((state_r == ST_P2_PIPE)   && k_done_r && !s1_vld_r && !s2_vld_r && !s3_vld_r);
    assign upd_chk_w = (state_r == ST_P1_PIPE) && s2_vld_r;

    genvar gp;
    generate
        for (gp = 0; gp < P_C; gp++) begin : gen_chk_regs
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    min1_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gp] <= '0;
                end else if (clr_chk_w) begin
                    min1_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gp] <= '0;
                end else if (upd_chk_w) begin
                    min1_r[gp] <= next_min1[gp];
                    min2_r[gp] <= next_min2[gp];
                    idx1_r[gp] <= next_idx1[gp];
                end
            end
        end
    endgenerate

    // Main FSM & II=1 Pipeline Control
    logic load_ps_r;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r       <= ST_IDLE;
            leg_r         <= 0;
            it_r          <= 0;
            tot_it_r      <= 0;
            rnd_r         <= '0;
            col_r         <= '0;
            grp_r         <= '0;
            k_r           <= '0;
            k_done_r      <= 1'b0;
            init_idx_r    <= '0;
            init_s1_vld_r <= 1'b0;
            init_s1_idx_r <= '0;
            s1_vld_r      <= 1'b0;
            s2_vld_r      <= 1'b0;
            s3_vld_r      <= 1'b0;
            s1_ent_r      <= '0;
            s2_ent_r      <= '0;
            s3_ent_r      <= '0;
            s1_pat_r      <= '0;
            s2_pat_r      <= '0;
            s3_pat_r      <= '0;
            s1_sa_r       <= '0;
            s1_sb_r       <= '0;
            s1_k_r        <= '0;
            s2_k_r         <= '0;
            s4_vld_r       <= 1'b0;
            s4_ent_r       <= '0;
            s4_pat_r       <= '0;
            ex_vld_r       <= '0;
            ex_marg_hold_r <= '0;
            ex_c2v_hold_r  <= '0;
            for (int p = 0; p < P_C; p++) begin
                ex_nc_r[p]     <= '0;
                ex_upd_r[p]    <= '0;
                ex_lane_r[p]   <= '0;
                ex_vlane_r[p]  <= '0;
                act_lane_id_r[p]  <= '0;
                act_ca_r[p]       <= '0;
                act_cb_r[p]       <= '0;
                act_lane_vld_r[p] <= 1'b0;
                g_mval_r[p]       <= '0;
                g_mcur_r[p]       <= '0;
                g_cval_r[p]       <= '0;
                g_lane_r[p]       <= '0;
                g_vlane_r[p]      <= '0;
            end
            g_vld_r      <= '0;
            ps_r         <= '0;
            load_ps_r    <= 1'b0;
            syn_par_r    <= '0;
            syn_ok_r     <= 1'b1;
            cyc_r        <= 32'd0;
            marg_wb_r    <= '0;
            c2v_wb_r     <= '0;
            lam_upd_r    <= '0;
            marg_hold_r  <= '0;
            lam0_hold_r  <= '0;
            c2v_hold_r   <= '0;
            gamma_hold_r <= '0;
            done         <= 1'b0;
            converged    <= 1'b0;
            total_iters  <= 8'd0;
            final_leg    <= 3'd0;
            cycle_count  <= 32'd0;
        end else begin
            done <= 1'b0;
            if (load_ps_r && (state_r == ST_P1_PIPE)) begin
                ps_r      <= init_ps_slice;
                load_ps_r <= 1'b0;
            end

            case (state_r)
                ST_IDLE: begin
                    if (start) begin
                        state_r       <= ST_INIT_PIPE;
                        leg_r         <= 0;
                        tot_it_r      <= 0;
                        init_idx_r    <= '0;
                        init_s1_vld_r <= 1'b0;
                        k_done_r      <= 1'b0;
                        cyc_r         <= 32'd0;
                    end
                end

                // II=1 init: issue RD every cycle, WB 1 cycle behind
                ST_INIT_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (!k_done_r) begin
                        init_s1_vld_r <= 1'b1;
                        init_s1_idx_r <= init_idx_r;
                        if (int'(init_idx_r) + 1 >= TOT_ENT) begin
                            k_done_r <= 1'b1;
                        end else begin
                            init_idx_r <= init_idx_r + ENT_W'(1);
                        end
                    end else begin
                        init_s1_vld_r <= 1'b0;
                        if (!init_s1_vld_r) begin
                            init_idx_r <= '0;
                            k_done_r   <= 1'b0;
                            it_r       <= 0;
                            rnd_r      <= '0;
                            col_r      <= '0;
                            grp_r      <= '0;
                            k_r        <= '0;
                            s1_vld_r   <= 1'b0;
                            s2_vld_r   <= 1'b0;
                            s3_vld_r   <= 1'b0;
                            load_ps_r  <= 1'b1;
                            state_r    <= ST_P1_PIPE;
                        end
                    end
                end

                // II=1 Pass 1: 3-stage pipeline RD -> GATH -> EX (0 hazards!)
                ST_P1_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;

                    // Stage 2: EX (update running min1/min2/idx1/ps)
                    if (s2_vld_r) begin
                        ps_r <= next_ps;
                    end

                    // Stage 1: GATH (RAMB36E2 DOUT -> FFs)
                    s2_vld_r <= s1_vld_r;
                    s2_k_r   <= s1_k_r;
                    s2_pat_r <= s1_pat_r;
                    s2_ent_r <= s1_ent_r;
                    if (s1_vld_r) begin
                        g_vld_r <= act_lane_vld_r;
                        for (int p = 0; p < P_C; p++) begin
                            int da_g, db_g, vl_g, ln_g;
                            ln_g = int'(act_lane_id_r[p]);
                            da_g = wrap_idx(int'(act_ca_r[p]) + int'(s1_sa_r), L);
                            db_g = wrap_idx(int'(act_cb_r[p]) + int'(s1_sb_r), M_DIM);
                            vl_g = ((M_DIM == 6) ? ((da_g << 2) + (da_g << 1)) : ((da_g << 3) + (da_g << 2))) + db_g;
                            g_lane_r[p]  <= act_lane_id_r[p];
                            g_vlane_r[p] <= LANE_W'(vl_g);
                            g_mval_r[p]  <= (grp_r == '0) ? $signed(marg_q[vl_g*Q_ACC +: Q_ACC]) : $signed(snap_q[vl_g*Q_ACC +: Q_ACC]);
                            g_cval_r[p]  <= $signed(c2v_q[ln_g*Q_MSG +: Q_MSG]);
                        end
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 0: RD issue
                    if (!k_done_r) begin
                        s1_vld_r <= 1'b1;
                        s1_ent_r <= rd_ent_c;
                        s1_pat_r <= rd_pat_c;
                        s1_sa_r  <= FULL_SHIFT_A[rd_ent_c];
                        s1_sb_r  <= FULL_SHIFT_B[rd_ent_c];
                        s1_k_r   <= rd_k_c;
                        for (int p = 0; p < P_C; p++) begin
                            act_lane_id_r[p]  <= act_lane_id_c[p];
                            act_ca_r[p]       <= act_ca_c[p];
                            act_cb_r[p]       <= act_cb_c[p];
                            act_lane_vld_r[p] <= act_lane_vld_c[p];
                        end
                        if (k_r + DEG_W'(1) == ROUND_LEN[sched_rnd]) begin
                            k_done_r <= 1'b1;
                        end else begin
                            k_r <= k_r + DEG_W'(1);
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r && !s2_vld_r) begin
                            k_r      <= '0;
                            k_done_r <= 1'b0;
                            s3_vld_r <= 1'b0;
                            s4_vld_r <= 1'b0;
                            ex_vld_r <= '0;
                            state_r  <= ST_P2_PIPE;
                        end
                    end
                end

                // II=1 Pass 2: 5-stage pipeline RD -> GATH -> EX -> SCAT -> WB
                // Interleaved P2_ORD_K + exact s1..s4 pat_id RAW interlock + OR-tree scatter!
                ST_P2_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;

                    // Stage 4: WB handled in SRAM write comb block when s4_vld_r == 1

                    // Stage 3: SCAT (conflict-free OR-tree) -> latch WB registers
                    s4_vld_r <= s3_vld_r;
                    s4_pat_r <= s3_pat_r;
                    s4_ent_r <= s3_ent_r;
                    if (s3_vld_r) begin
                        marg_wb_r <= marg_next_row;
                        c2v_wb_r  <= c2v_next_row;
                    end

                    // Stage 2: EX (per-lane independent ALU) -> latch EX registers
                    s3_vld_r <= s2_vld_r;
                    s3_pat_r <= s2_pat_r;
                    s3_ent_r <= s2_ent_r;
                    if (s2_vld_r) begin
                        ex_marg_hold_r <= marg_hold_r;
                        ex_c2v_hold_r  <= c2v_hold_r;
                        ex_vld_r       <= g_vld_r;
                        for (int p = 0; p < P_C; p++) begin
                            ex_nc_r[p]    <= ex_nc_c[p];
                            ex_upd_r[p]   <= ex_upd_c[p];
                            ex_lane_r[p]  <= g_lane_r[p];
                            ex_vlane_r[p] <= g_vlane_r[p];
                        end
                    end else begin
                        ex_vld_r <= '0;
                    end

                    // Stage 1: GATH (RAMB36E2 DOUT -> FFs)
                    s2_vld_r <= s1_vld_r;
                    s2_k_r   <= s1_k_r;
                    s2_pat_r <= s1_pat_r;
                    s2_ent_r <= s1_ent_r;
                    if (s1_vld_r) begin
                        marg_hold_r <= marg_q;
                        c2v_hold_r  <= c2v_q;
                        g_vld_r     <= act_lane_vld_r;
                        for (int p = 0; p < P_C; p++) begin
                            int da_g, db_g, vl_g, ln_g;
                            ln_g = int'(act_lane_id_r[p]);
                            da_g = wrap_idx(int'(act_ca_r[p]) + int'(s1_sa_r), L);
                            db_g = wrap_idx(int'(act_cb_r[p]) + int'(s1_sb_r), M_DIM);
                            vl_g = ((M_DIM == 6) ? ((da_g << 2) + (da_g << 1)) : ((da_g << 3) + (da_g << 2))) + db_g;
                            g_lane_r[p]  <= act_lane_id_r[p];
                            g_vlane_r[p] <= LANE_W'(vl_g);
                            g_mval_r[p]  <= $signed(snap_q[vl_g*Q_ACC +: Q_ACC]);
                            g_mcur_r[p]  <= $signed(marg_q[vl_g*Q_ACC +: Q_ACC]);
                            g_cval_r[p]  <= $signed(c2v_q[ln_g*Q_MSG +: Q_MSG]);
                        end
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 0: RD issue (inject bubble on pat_id hazard)
                    if (!k_done_r) begin
                        if (!p2_hazard) begin
                            s1_vld_r <= 1'b1;
                            s1_ent_r <= rd_ent_c;
                            s1_pat_r <= rd_pat_c;
                            s1_sa_r  <= FULL_SHIFT_A[rd_ent_c];
                            s1_sb_r  <= FULL_SHIFT_B[rd_ent_c];
                            s1_k_r   <= rd_k_c;
                            for (int p = 0; p < P_C; p++) begin
                                act_lane_id_r[p]  <= act_lane_id_c[p];
                                act_ca_r[p]       <= act_ca_c[p];
                                act_cb_r[p]       <= act_cb_c[p];
                                act_lane_vld_r[p] <= act_lane_vld_c[p];
                            end
                            if (k_r + DEG_W'(1) == ROUND_LEN[sched_rnd]) begin
                                k_done_r <= 1'b1;
                            end else begin
                                k_r <= k_r + DEG_W'(1);
                            end
                        end else begin
                            s1_vld_r <= 1'b0;
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r && !s2_vld_r && !s3_vld_r && !s4_vld_r) begin
                            k_r      <= '0;
                            k_done_r <= 1'b0;
                            if (grp_r != last_grp) begin
                                grp_r     <= grp_r + GRP_W'(1);
                                load_ps_r <= 1'b1;
                                state_r   <= ST_P1_PIPE;
                            end else begin
                                grp_r <= '0;
                                if (col_r != cur_last_col) begin
                                    col_r     <= col_r + COLOR_W'(1);
                                    load_ps_r <= 1'b1;
                                    state_r   <= ST_P1_PIPE;
                                end else begin
                                    col_r <= '0;
                                    if (int'(rnd_r) == ACT_ROUNDS - 1) begin
                                        rnd_r     <= '0;
                                        syn_par_r <= '0;
                                        syn_ok_r  <= 1'b1;
                                        state_r   <= ST_SYN_PIPE;
                                    end else begin
                                        rnd_r     <= rnd_r + RND_W'(1);
                                        load_ps_r <= 1'b1;
                                        state_r   <= ST_P1_PIPE;
                                    end
                                end
                            end
                        end
                    end
                end

                // II=1 Syndrome Check: 2-stage pipeline RD -> EX
                ST_SYN_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (s1_vld_r) begin
                        syn_par_r <= next_syn_par;
                    end
                    if (!k_done_r) begin
                        s1_vld_r <= 1'b1;
                        s1_ent_r <= rd_ent_c;
                        s1_pat_r <= rd_pat_c;
                        s1_sa_r  <= FULL_SHIFT_A[rd_ent_c];
                        s1_sb_r  <= FULL_SHIFT_B[rd_ent_c];
                        s1_k_r   <= rd_k_c;
                        if (k_r + DEG_W'(1) == ROUND_LEN[sched_rnd]) begin
                            k_done_r <= 1'b1;
                        end else begin
                            k_r <= k_r + DEG_W'(1);
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r) begin
                            k_r      <= '0;
                            k_done_r <= 1'b0;
                            state_r  <= ST_SYN_CHK;
                        end
                    end
                end

                ST_SYN_CHK: begin
                    logic round_ok;
                    cyc_r     <= cyc_r + 32'd1;
                    round_ok   = (syn_par_r == syn_buf[phys_syn_rnd]);
                    syn_par_r <= '0;
                    syn_ok_r  <= syn_ok_r & round_ok;
                    if (int'(rnd_r) == ACT_ROUNDS - 1) begin
                        tot_it_r <= tot_it_r + 1;
                        if (syn_ok_r & round_ok) begin
                            converged <= 1'b1;
                            state_r   <= ST_DONE;
                        end else if (it_r + 1 == ((leg_r == 0) ? PRE_ITER : LEG_ITER)) begin
                            if (leg_r < MAX_LEGS) begin
                                init_idx_r <= '0;
                                state_r    <= ST_LU_RD;
                            end else begin
                                converged <= 1'b0;
                                state_r   <= ST_DONE;
                            end
                        end else begin
                            it_r      <= it_r + 1;
                            rnd_r     <= '0;
                            col_r     <= '0;
                            grp_r     <= '0;
                            load_ps_r <= 1'b1;
                            state_r   <= ST_P1_PIPE;
                        end
                    end else begin
                        rnd_r   <= rnd_r + RND_W'(1);
                        state_r <= ST_SYN_PIPE;
                    end
                end

                // Relay leg update (registered 4-stage sequence; rare restarts)
                ST_LU_RD: begin
                    cyc_r   <= cyc_r + 32'd1;
                    state_r <= ST_LU_GATH;
                end

                ST_LU_GATH: begin
                    cyc_r        <= cyc_r + 32'd1;
                    marg_hold_r  <= marg_q;
                    lam0_hold_r  <= lam0_q;
                    gamma_hold_r <= gamma_q;
                    state_r      <= ST_LU_EX;
                end

                ST_LU_EX: begin
                    cyc_r     <= cyc_r + 32'd1;
                    lam_upd_r <= lam_upd_row;
                    state_r   <= ST_LU_WB;
                end

                ST_LU_WB: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (int'(init_idx_r) + 1 == NUM_PAT) begin
                        init_idx_r    <= '0;
                        init_s1_vld_r <= 1'b0;
                        k_done_r      <= 1'b0;
                        leg_r         <= leg_r + 1;
                        state_r       <= ST_INIT_PIPE;
                    end else begin
                        init_idx_r <= init_idx_r + ENT_W'(1);
                        state_r    <= ST_LU_RD;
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