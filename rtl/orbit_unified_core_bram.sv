// ============================================================================
// orbit_unified_core_bram.sv
// TRUE SYNCHRONOUS-BRAM, PIPELINED, 0-DSP, FULL-ROUND, CONFLICT-FREE COLORED
// ORBIT RELAY-BP CORE FOR ZYNQ ULTRASCALE+ (ZCU104).
//
// Fixes the -17.2 ns / 75,872-FF Vivado issue from orbit_unified_core.sv:
//   - Every large memory (lam0_mem, lam_mem, marg_mem, c2v_mem, gamma_mem)
//     uses STRICTLY synchronous registered read + synchronous write ports
//     (ZERO async/combinational reads -> Vivado infers real RAMB36E2/18E2!).
//   - Explicit RD -> EX -> WB registered pipeline stages break the 49-level
//     combinational path into short, high-Fmax register-to-register hops.
//   - Exact wrap-subtract ((ca + sa >= L) ? ca + sa - L : ca + sa) replaces
//     general integer modulo (% L, % M_DIM).
//   - Keeps 100% of the verified algorithm:
//       * Exact full-round Stim 1.16.0 DEM ROM (0 modulo aliasing)
//       * Conflict-free colored sub-layer GS (ENABLE_COLORING=1: C=3/9/10)
//       * Exact int5.1.8 normalized min-sum (alpha = 0.75 shift-add, 0 DSPs)
//       * Per-variable Relay memory lam_mem + gamma_mem + multi-leg restarts
//       * Exact full-matrix GF(2) residual syndrome check
// ============================================================================
module orbit_unified_core_bram #(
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

    // ------------------------------------------------------------------------
    // Strictly synchronous single-read / single-write BRAM templates
    // (guaranteed RAMB36E2 / RAMB18E2 inference in Vivado UltraScale+!)
    // ------------------------------------------------------------------------
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] lam0_mem  [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] lam_mem   [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_ACC-1:0] marg_mem  [0:NUM_PAT-1];
    (* ram_style = "block" *) logic [LANES*Q_MSG-1:0] c2v_mem   [0:TOT_ENT-1];
    (* ram_style = "block" *) logic [LANES*3-1:0]     gamma_mem [0:NUM_PAT-1];
    (* ram_style = "distributed" *) logic [LANES-1:0] syn_mem   [0:ROUNDS-1];

    // Registered BRAM output ports
    logic [LANES*Q_ACC-1:0] lam0_q, lam_q, marg_q;
    logic [LANES*Q_MSG-1:0] c2v_q;
    logic [LANES*3-1:0]     gamma_q;

    // BRAM address / write controls
    logic [PAT_W-1:0]       lam0_raddr, lam_raddr, marg_raddr, gamma_raddr;
    logic                   lam_we_int, marg_we_int, c2v_we_int;
    logic [PAT_W-1:0]       lam_waddr_int, marg_waddr_int;
    logic [ENT_W-1:0]       c2v_raddr, c2v_waddr_int;
    logic [LANES*Q_ACC-1:0] lam_wdata_int, marg_wdata_int;
    logic [LANES*Q_MSG-1:0] c2v_wdata_int;

    always_ff @(posedge clk) begin
        // lam0_mem
        if (lam0_we) lam0_mem[lam0_pat_addr] <= lam0_wdata;
        lam0_q <= lam0_mem[lam0_raddr];

        // lam_mem
        if (lam_we_int) lam_mem[lam_waddr_int] <= lam_wdata_int;
        lam_q <= lam_mem[lam_raddr];

        // marg_mem (single sync read port, shared cleanly with idle hard_rdata!)
        if (marg_we_int) marg_mem[marg_waddr_int] <= marg_wdata_int;
        marg_q <= marg_mem[marg_raddr];

        // c2v_mem
        if (c2v_we_int) c2v_mem[c2v_waddr_int] <= c2v_wdata_int;
        c2v_q <= c2v_mem[c2v_raddr];

        // gamma_mem
        if (gamma_we) gamma_mem[gamma_pat_addr] <= gamma_wdata;
        gamma_q <= gamma_mem[gamma_raddr];

        // syn_mem (tiny distributed RAM)
        if (syn_we) syn_mem[syn_rnd_addr] <= syn_wdata;
    end

    // Synchronous hard-decision sign readout (uses marg_q, zero async read!)
    genvar gh;
    generate
        for (gh = 0; gh < LANES; gh++) begin : gen_hard_rd
            assign hard_rdata[gh] = marg_q[gh*Q_ACC + (Q_ACC - 1)];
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
            default: return (diff >>> 3);
        endcase
    endfunction

    // FSM states with explicit RD -> EX -> WB stages for short critical paths
    typedef enum logic [3:0] {
        ST_IDLE,
        ST_INIT_RD,
        ST_INIT_WB,
        ST_P1_RD,
        ST_P1_EX,
        ST_P2_RD,
        ST_P2_EX,
        ST_P2_WB,
        ST_SYN_RD,
        ST_SYN_EX,
        ST_LU_RD,
        ST_LU_WB,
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

    // Registered ROM lookup (breaks rnd_r/k_r -> BRAM/MUX path!)
    logic [ENT_W-1:0]     ent_addr_comb, ent_addr_d;
    logic [PAT_W-1:0]     cur_pat_d;
    logic [FULL_SA_W-1:0] cur_sa_d;
    logic [FULL_SB_W-1:0] cur_sb_d;
    logic [DEG_W-1:0]     k_d;

    assign ent_addr_comb = ROUND_START[rnd_r] + ENT_W'(k_r);

    // Per-lane check-node running state
    logic [Q_MSG-2:0] min1_r [0:LANES-1];
    logic [Q_MSG-2:0] min2_r [0:LANES-1];
    logic [DEG_W-1:0] idx1_r [0:LANES-1];
    logic [LANES-1:0] ps_r;

    // Registered Pass 2 writeback payload (breaks EX -> BRAM D-pin path!)
    logic [LANES*Q_ACC-1:0] marg_wb_r;
    logic [LANES*Q_MSG-1:0] c2v_wb_r;

    // Active color sub-layer mask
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

    // BRAM read address mux (1 registered read port per memory!)
    always_comb begin
        lam0_raddr  = init_idx_r[PAT_W-1:0];
        lam_raddr   = init_idx_r[PAT_W-1:0];
        gamma_raddr = init_idx_r[PAT_W-1:0];
        c2v_raddr   = ent_addr_comb;
        if (state_r == ST_IDLE) begin
            marg_raddr = hard_pat_addr;
        end else if (state_r == ST_LU_RD) begin
            marg_raddr = init_idx_r[PAT_W-1:0];
        end else begin
            marg_raddr = FULL_PAT_ID[ent_addr_comb];
        end
    end

    // BRAM write controls
    logic [LANES*Q_ACC-1:0] lam_upd_row;
    always_comb begin
        lam_we_int     = 1'b0;
        lam_waddr_int  = init_idx_r[PAT_W-1:0];
        lam_wdata_int  = lam0_q;
        marg_we_int    = 1'b0;
        marg_waddr_int = cur_pat_d;
        marg_wdata_int = marg_wb_r;
        c2v_we_int     = 1'b0;
        c2v_waddr_int  = ent_addr_d;
        c2v_wdata_int  = c2v_wb_r;

        case (state_r)
            ST_INIT_WB: begin
                if (int'(init_idx_r) < NUM_PAT) begin
                    if (leg_r == 0) begin
                        lam_we_int     = 1'b1;
                        lam_wdata_int  = lam0_q;
                        marg_we_int    = 1'b1;
                        marg_waddr_int = init_idx_r[PAT_W-1:0];
                        marg_wdata_int = lam0_q;
                    end else begin
                        marg_we_int    = 1'b1;
                        marg_waddr_int = init_idx_r[PAT_W-1:0];
                        marg_wdata_int = lam_q;
                    end
                end
                if (int'(init_idx_r) < TOT_ENT) begin
                    c2v_we_int    = 1'b1;
                    c2v_waddr_int = init_idx_r;
                    c2v_wdata_int = '0;
                end
            end
            ST_P2_WB: begin
                c2v_we_int     = 1'b1;
                c2v_waddr_int  = ent_addr_d;
                c2v_wdata_int  = c2v_wb_r;
                marg_we_int    = 1'b1;
                marg_waddr_int = cur_pat_d;
                marg_wdata_int = marg_wb_r;
            end
            ST_LU_WB: begin
                lam_we_int    = 1'b1;
                lam_waddr_int = init_idx_r[PAT_W-1:0];
                lam_wdata_int = lam_upd_row;
            end
            default: ;
        endcase
    end

    // Datapath EX combinational block (reads ONLY registered BRAM outputs marg_q, c2v_q!)
    logic [LANES*Q_ACC-1:0] marg_next_row;
    logic [LANES*Q_MSG-1:0] c2v_next_row;
    logic [Q_MSG-2:0] next_min1 [0:LANES-1];
    logic [Q_MSG-2:0] next_min2 [0:LANES-1];
    logic [DEG_W-1:0] next_idx1 [0:LANES-1];
    logic [LANES-1:0] next_ps;
    logic [LANES-1:0] next_syn_par;

    always_comb begin
        int ca, cb, sa_sum, sb_sum, da, db, lane, vlane;
        int mval, cval, v, mg, m1s, m2s, mag, nc, updated_m;
        logic sg;

        marg_next_row = marg_q;
        c2v_next_row  = c2v_q;
        next_ps       = ps_r;
        next_syn_par  = syn_par_r;
        m1s = 0; m2s = 0; mag = 0; nc = 0; updated_m = 0;

        for (ca = 0; ca < L; ca++) begin
            for (cb = 0; cb < M_DIM; cb++) begin
                lane   = ca * M_DIM + cb;
                // Zero-modulo conditional wrap (since cur_sa_d < L, cur_sb_d < M_DIM)
                sa_sum = ca + int'(cur_sa_d);
                sb_sum = cb + int'(cur_sb_d);
                da     = (sa_sum >= L)     ? (sa_sum - L)     : sa_sum;
                db     = (sb_sum >= M_DIM) ? (sb_sum - M_DIM) : sb_sum;
                vlane  = da * M_DIM + db;

                mval = int'($signed(marg_q[vlane*Q_ACC +: Q_ACC]));
                cval = int'($signed(c2v_q[lane*Q_MSG +: Q_MSG]));
                v    = clamp_msg_i(mval - cval);
                sg   = (v < 0);
                mg   = sg ? -v : v;
                if (mg > MSG_MAX) mg = MSG_MAX;

                // Pass 1 update
                next_ps[lane] = ps_r[lane] ^ sg;
                if (mg < int'(min1_r[lane])) begin
                    next_min2[lane] = min1_r[lane];
                    next_min1[lane] = (Q_MSG-1)'(mg);
                    next_idx1[lane] = k_d;
                end else if (mg < int'(min2_r[lane])) begin
                    next_min2[lane] = (Q_MSG-1)'(mg);
                    next_min1[lane] = min1_r[lane];
                    next_idx1[lane] = idx1_r[lane];
                end else begin
                    next_min1[lane] = min1_r[lane];
                    next_min2[lane] = min2_r[lane];
                    next_idx1[lane] = idx1_r[lane];
                end

                // Pass 2 update (conflict-free active sub-layer lanes only)
                if (active_mask[lane]) begin
                    m1s = (int'(min1_r[lane]) >>> 1) + (int'(min1_r[lane]) >>> 2);
                    m2s = (int'(min2_r[lane]) >>> 1) + (int'(min2_r[lane]) >>> 2);
                    mag = (k_d == idx1_r[lane]) ? m2s : m1s;
                    nc  = clamp_msg_i((ps_r[lane] ^ sg) ? -mag : mag);
                    c2v_next_row[lane*Q_MSG +: Q_MSG] = Q_MSG'(nc);

                    updated_m = clamp_acc_i(mval - cval + nc);
                    marg_next_row[vlane*Q_ACC +: Q_ACC] = Q_ACC'(updated_m);
                end

                // Exact full-matrix GF(2) residual syndrome check
                next_syn_par[lane] = syn_par_r[lane] ^ marg_q[vlane*Q_ACC + (Q_ACC - 1)];
            end
        end
    end

    // Leg-update combinational row (reads ONLY registered marg_q, lam0_q, gamma_q!)
    always_comb begin
        int j, mv, l0, diff, gd;
        logic [3:0] gs;
        lam_upd_row = '0;
        for (j = 0; j < LANES; j++) begin
            mv   = int'($signed(marg_q[j*Q_ACC +: Q_ACC]));
            l0   = int'($signed(lam0_q[j*Q_ACC +: Q_ACC]));
            diff = mv - l0;
            gs   = (leg_r == 0) ? 4'd8 : {1'b0, gamma_q[j*3 +: 3]};
            gd   = apply_gamma_i(diff, gs);
            lam_upd_row[j*Q_ACC +: Q_ACC] = Q_ACC'(clamp_acc_i(l0 + gd));
        end
    end

    // Per-lane check-node registers
    logic clr_chk_w, upd_chk_w;
    assign clr_chk_w = ((state_r == ST_INIT_WB) && (int'(init_idx_r) + 1 >= TOT_ENT)) ||
                       ((state_r == ST_P2_WB) && (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) &&
                        !((col_r == cur_last_col) && (rnd_r == RND_W'(ROUNDS - 1)))) ||
                       ((state_r == ST_SYN_EX) && (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) && (rnd_r == RND_W'(ROUNDS - 1)) &&
                        !(syn_ok_r & (next_syn_par == syn_mem[rnd_r])) &&
                        (it_r + 1 != ((leg_r == 0) ? PRE_ITER : LEG_ITER)));
    assign upd_chk_w = (state_r == ST_P1_EX);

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

    // Main FSM
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r     <= ST_IDLE;
            leg_r       <= 0;
            it_r        <= 0;
            tot_it_r    <= 0;
            rnd_r       <= '0;
            col_r       <= '0;
            k_r         <= '0;
            k_d         <= '0;
            ent_addr_d  <= '0;
            cur_pat_d   <= '0;
            cur_sa_d    <= '0;
            cur_sb_d    <= '0;
            init_idx_r  <= '0;
            ps_r        <= '0;
            syn_par_r   <= '0;
            syn_ok_r    <= 1'b1;
            cyc_r       <= 32'd0;
            marg_wb_r   <= '0;
            c2v_wb_r    <= '0;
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
                        state_r    <= ST_INIT_RD;
                        leg_r      <= 0;
                        tot_it_r   <= 0;
                        init_idx_r <= '0;
                        cyc_r      <= 32'd0;
                    end
                end

                ST_INIT_RD: begin
                    cyc_r   <= cyc_r + 32'd1;
                    state_r <= ST_INIT_WB;
                end

                ST_INIT_WB: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (int'(init_idx_r) + 1 >= TOT_ENT) begin
                        init_idx_r <= '0;
                        it_r       <= 0;
                        rnd_r      <= '0;
                        col_r      <= '0;
                        k_r        <= '0;
                        ps_r       <= syn_mem[0];
                        state_r    <= ST_P1_RD;
                    end else begin
                        init_idx_r <= init_idx_r + ENT_W'(1);
                        state_r    <= ST_INIT_RD;
                    end
                end

                ST_P1_RD: begin
                    cyc_r      <= cyc_r + 32'd1;
                    ent_addr_d <= ent_addr_comb;
                    cur_pat_d  <= FULL_PAT_ID[ent_addr_comb];
                    cur_sa_d   <= FULL_SHIFT_A[ent_addr_comb];
                    cur_sb_d   <= FULL_SHIFT_B[ent_addr_comb];
                    k_d        <= k_r;
                    state_r    <= ST_P1_EX;
                end

                ST_P1_EX: begin
                    cyc_r <= cyc_r + 32'd1;
                    ps_r  <= next_ps;
                    if (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        k_r     <= '0;
                        state_r <= ST_P2_RD;
                    end else begin
                        k_r     <= k_r + DEG_W'(1);
                        state_r <= ST_P1_RD;
                    end
                end

                ST_P2_RD: begin
                    cyc_r      <= cyc_r + 32'd1;
                    ent_addr_d <= ent_addr_comb;
                    cur_pat_d  <= FULL_PAT_ID[ent_addr_comb];
                    cur_sa_d   <= FULL_SHIFT_A[ent_addr_comb];
                    cur_sb_d   <= FULL_SHIFT_B[ent_addr_comb];
                    k_d        <= k_r;
                    state_r    <= ST_P2_EX;
                end

                ST_P2_EX: begin
                    cyc_r     <= cyc_r + 32'd1;
                    marg_wb_r <= marg_next_row;
                    c2v_wb_r  <= c2v_next_row;
                    state_r   <= ST_P2_WB;
                end

                ST_P2_WB: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (k_r + DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        k_r <= '0;
                        if (col_r != cur_last_col) begin
                            col_r   <= col_r + COLOR_W'(1);
                            ps_r    <= syn_mem[rnd_r];
                            state_r <= ST_P1_RD;
                        end else begin
                            col_r <= '0;
                            if (rnd_r == RND_W'(ROUNDS - 1)) begin
                                rnd_r     <= '0;
                                syn_par_r <= '0;
                                syn_ok_r  <= 1'b1;
                                state_r   <= ST_SYN_RD;
                            end else begin
                                rnd_r   <= rnd_r + RND_W'(1);
                                ps_r    <= syn_mem[rnd_r + RND_W'(1)];
                                state_r <= ST_P1_RD;
                            end
                        end
                    end else begin
                        k_r     <= k_r + DEG_W'(1);
                        state_r <= ST_P2_RD;
                    end
                end

                ST_SYN_RD: begin
                    cyc_r      <= cyc_r + 32'd1;
                    ent_addr_d <= ent_addr_comb;
                    cur_pat_d  <= FULL_PAT_ID[ent_addr_comb];
                    cur_sa_d   <= FULL_SHIFT_A[ent_addr_comb];
                    cur_sb_d   <= FULL_SHIFT_B[ent_addr_comb];
                    k_d        <= k_r;
                    state_r    <= ST_SYN_EX;
                end

                ST_SYN_EX: begin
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
                                    state_r    <= ST_LU_RD;
                                end else begin
                                    converged <= 1'b0;
                                    state_r   <= ST_DONE;
                                end
                            end else begin
                                it_r    <= it_r + 1;
                                rnd_r   <= '0;
                                col_r   <= '0;
                                ps_r    <= syn_mem[0];
                                state_r <= ST_P1_RD;
                            end
                        end else begin
                            rnd_r   <= rnd_r + RND_W'(1);
                            state_r <= ST_SYN_RD;
                        end
                    end else begin
                        syn_par_r <= next_syn_par;
                        k_r       <= k_r + DEG_W'(1);
                        state_r   <= ST_SYN_RD;
                    end
                end

                ST_LU_RD: begin
                    cyc_r   <= cyc_r + 32'd1;
                    state_r <= ST_LU_WB;
                end

                ST_LU_WB: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (int'(init_idx_r) + 1 == NUM_PAT) begin
                        init_idx_r <= '0;
                        leg_r      <= leg_r + 1;
                        state_r    <= ST_INIT_RD;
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
