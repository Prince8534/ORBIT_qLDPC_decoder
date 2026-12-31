// ============================================================================
// orbit_dual_v6_3b_m3_oms_fast.sv
// Dual-Core ORBIT Wrapper: 2 x orbit_core_v6_3b_m3_oms_fast (4 shots in flight!)
//
// Target: BB144 ([[144,12,12]]) on ZCU104 (xczu7ev-ffvc1156-2-e)
//   - Independent start/done/busy/converged/iters/cycle_count per core
//   - Broadcast lam0 load (bcast_lam0=1 writes both cores simultaneously)
//   - Zero cross-core combinational paths (clean dual-region placement)
//   - Zero vendor primitives (ASIC-portable)
// ============================================================================
module orbit_dual_v6_3b_m3_oms_fast #(
    parameter int Q_MSG       = 5,
    parameter int Q_ACC       = 7,
    parameter int PRE_ITER    = 20,
    parameter int LEG_ITER    = 20,
    parameter int MAX_LEGS    = 5,
    parameter bit WINDOW_MODE = 1'b0,
    parameter int WIN_W       = 12,
    parameter int WIN_C       = 8
) (
    input  logic                clk,
    input  logic                rst_n,

    // Core & slot addressing for host load/read ports
    input  logic                core_sel,
    input  logic                slot_sel,
    input  logic                bcast_lam0,

    // Independent per-core control
    input  logic [1:0]          start,
    input  logic [1:0]          win_advance,
    output logic [3:0]          win_base_rnd_c0,
    output logic [3:0]          win_base_rnd_c1,

    // Shared host write/read bus (gated by core_sel, or bcast_lam0 for lam0)
    input  logic                lam0_we,
    input  logic [6:0]          lam0_pat_addr,
    input  logic [72*Q_ACC-1:0] lam0_wdata,
    input  logic                gamma_we,
    input  logic [6:0]          gamma_pat_addr,
    input  logic [72*3-1:0]     gamma_wdata,
    input  logic                syn_we,
    input  logic [3:0]          syn_rnd_addr,
    input  logic [71:0]         syn_wdata,
    input  logic                hard_re,
    input  logic [6:0]          hard_pat_addr,
    output logic [71:0]         hard_rdata,

    // Independent per-core status
    output logic [1:0]          busy,
    output logic [1:0]          done,
    output logic [1:0]          converged_c0,
    output logic [1:0]          converged_c1,
    output logic [7:0]          total_iters_c0_s0,
    output logic [7:0]          total_iters_c0_s1,
    output logic [7:0]          total_iters_c1_s0,
    output logic [7:0]          total_iters_c1_s1,
    output logic [2:0]          final_leg_c0_s0,
    output logic [2:0]          final_leg_c0_s1,
    output logic [2:0]          final_leg_c1_s0,
    output logic [2:0]          final_leg_c1_s1,
    output logic [31:0]         cycle_count_c0,
    output logic [31:0]         cycle_count_c1
);

    logic        lam0_we_c0, lam0_we_c1;
    logic        gamma_we_c0, gamma_we_c1;
    logic        syn_we_c0, syn_we_c1;
    logic        hard_re_c0, hard_re_c1;
    logic [71:0] hard_rdata_c0, hard_rdata_c1;
    logic        hard_sel_r;

    assign lam0_we_c0  = lam0_we  & (bcast_lam0 | ~core_sel);
    assign lam0_we_c1  = lam0_we  & (bcast_lam0 |  core_sel);
    assign gamma_we_c0 = gamma_we & ~core_sel;
    assign gamma_we_c1 = gamma_we &  core_sel;
    assign syn_we_c0   = syn_we   & ~core_sel;
    assign syn_we_c1   = syn_we   &  core_sel;
    assign hard_re_c0  = hard_re  & ~core_sel;
    assign hard_re_c1  = hard_re  &  core_sel;

    // Track core_sel across synchronous 1-cycle hard_rdata read latency
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)      hard_sel_r <= 1'b0;
        else if (hard_re) hard_sel_r <= core_sel;
    end
    assign hard_rdata = hard_sel_r ? hard_rdata_c1 : hard_rdata_c0;

    orbit_core_v6_3b_m3_oms_fast #(
        .Q_MSG       (Q_MSG),
        .Q_ACC       (Q_ACC),
        .PRE_ITER    (PRE_ITER),
        .LEG_ITER    (LEG_ITER),
        .MAX_LEGS    (MAX_LEGS),
        .WINDOW_MODE (WINDOW_MODE),
        .WIN_W       (WIN_W),
        .WIN_C       (WIN_C)
    ) u_core0 (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start[0]),
        .slot_sel       (slot_sel),
        .win_advance    (win_advance[0]),
        .win_base_rnd   (win_base_rnd_c0),
        .lam0_we        (lam0_we_c0),
        .lam0_pat_addr  (lam0_pat_addr),
        .lam0_wdata     (lam0_wdata),
        .gamma_we       (gamma_we_c0),
        .gamma_pat_addr (gamma_pat_addr),
        .gamma_wdata    (gamma_wdata),
        .syn_we         (syn_we_c0),
        .syn_rnd_addr   (syn_rnd_addr),
        .syn_wdata      (syn_wdata),
        .hard_re        (hard_re_c0),
        .hard_pat_addr  (hard_pat_addr),
        .hard_rdata     (hard_rdata_c0),
        .busy           (busy[0]),
        .done           (done[0]),
        .converged_slot (converged_c0),
        .total_iters_s0 (total_iters_c0_s0),
        .total_iters_s1 (total_iters_c0_s1),
        .final_leg_s0   (final_leg_c0_s0),
        .final_leg_s1   (final_leg_c0_s1),
        .cycle_count    (cycle_count_c0)
    );

    orbit_core_v6_3b_m3_oms_fast #(
        .Q_MSG       (Q_MSG),
        .Q_ACC       (Q_ACC),
        .PRE_ITER    (PRE_ITER),
        .LEG_ITER    (LEG_ITER),
        .MAX_LEGS    (MAX_LEGS),
        .WINDOW_MODE (WINDOW_MODE),
        .WIN_W       (WIN_W),
        .WIN_C       (WIN_C)
    ) u_core1 (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start[1]),
        .slot_sel       (slot_sel),
        .win_advance    (win_advance[1]),
        .win_base_rnd   (win_base_rnd_c1),
        .lam0_we        (lam0_we_c1),
        .lam0_pat_addr  (lam0_pat_addr),
        .lam0_wdata     (lam0_wdata),
        .gamma_we       (gamma_we_c1),
        .gamma_pat_addr (gamma_pat_addr),
        .gamma_wdata    (gamma_wdata),
        .syn_we         (syn_we_c1),
        .syn_rnd_addr   (syn_rnd_addr),
        .syn_wdata      (syn_wdata),
        .hard_re        (hard_re_c1),
        .hard_pat_addr  (hard_pat_addr),
        .hard_rdata     (hard_rdata_c1),
        .busy           (busy[1]),
        .done           (done[1]),
        .converged_slot (converged_c1),
        .total_iters_s0 (total_iters_c1_s0),
        .total_iters_s1 (total_iters_c1_s1),
        .final_leg_s0   (final_leg_c1_s0),
        .final_leg_s1   (final_leg_c1_s1),
        .cycle_count    (cycle_count_c1)
    );

endmodule