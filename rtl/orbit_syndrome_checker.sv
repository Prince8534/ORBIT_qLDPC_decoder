// ============================================================================
// orbit_syndrome_checker.sv
// Synthesizable, 0-DSP, exact full-matrix GF(2) orbit-folded syndrome checker
// for IBM bivariate bicycle (BB) qLDPC codes.
//
// Computes the EXACT residual syndrome across ALL detectors (252 / 936 / 2,736)
// and ALL error variables (2,232 / 8,784 / 26,208) using the exact torus-folded
// Stim 1.16.0 DEM schedules:
//   res[r][lane] = target_syn[r][lane] ^ XOR_{(p,da,db) in sched[r]}
//                    err_vec[p][((a+da)%L)*M + ((b+db)%M)]
//
// Asserts syndrome_zero = 1 iff EVERY single detector row is 0 mod 2.
//
// Defines:
//   - +define+USE_ROM_72  : [[72,12,6]]   (252 x 2,232,   7,776 exact edges)
//   - default             : [[144,12,12]] (936 x 8,784,  30,672 exact edges)
//   - +define+USE_ROM_288 : [[288,12,18]] (2,736 x 26,208, 91,584 exact edges)
// ============================================================================
module orbit_syndrome_checker (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        start,

    // Write port for candidate error vector e[pat][lane] (1 bit per variable)
    input  logic        err_we,
`ifdef USE_ROM_288
    input  logic [7:0]  err_pat_addr,
    input  logic [143:0] err_wdata,
    input  logic        syn_we,
    input  logic [4:0]  syn_rnd_addr,
    input  logic [143:0] syn_wdata,
    output logic [143:0] res_rdata,
    input  logic [4:0]  res_rnd_addr,
`elsif USE_ROM_72
    input  logic [5:0]  err_pat_addr,
    input  logic [35:0] err_wdata,
    input  logic        syn_we,
    input  logic [2:0]  syn_rnd_addr,
    input  logic [35:0] syn_wdata,
    output logic [35:0] res_rdata,
    input  logic [2:0]  res_rnd_addr,
`else
    input  logic [6:0]  err_pat_addr,
    input  logic [71:0] err_wdata,
    input  logic        syn_we,
    input  logic [3:0]  syn_rnd_addr,
    input  logic [71:0] syn_wdata,
    output logic [71:0] res_rdata,
    input  logic [3:0]  res_rnd_addr,
`endif

    output logic        busy,
    output logic        done,
    output logic        syndrome_zero,
    output logic [15:0] cycle_count
);
`ifdef USE_ROM_288
    `include "orbit_full_rom_288.svh"
`elsif USE_ROM_72
    `include "orbit_full_rom_72.svh"
`else
    `include "orbit_full_rom_144.svh"
`endif

    localparam int RND_W = $clog2(FULL_ROUNDS);

    // On-chip candidate error, target syndrome, and residual syndrome memories
    (* ram_style = "block" *) logic [FULL_LANES-1:0] err_mem [0:FULL_NUM_PATTERNS-1];
    (* ram_style = "distributed" *) logic [FULL_LANES-1:0] syn_mem [0:FULL_ROUNDS-1];
    (* ram_style = "distributed" *) logic [FULL_LANES-1:0] res_mem [0:FULL_ROUNDS-1];

    always_ff @(posedge clk) begin
        if (err_we) err_mem[err_pat_addr] <= err_wdata;
        if (syn_we) syn_mem[syn_rnd_addr] <= syn_wdata;
    end

    assign res_rdata = res_mem[res_rnd_addr];

    // FSM
    typedef enum logic [1:0] {
        ST_IDLE,
        ST_RUN,
        ST_STORE,
        ST_DONE
    } state_t;

    state_t state_r;
    logic [RND_W-1:0]      rnd_r;
    logic [FULL_DEG_W-1:0] idx_r;
    logic [FULL_LANES-1:0] acc_r;
    logic                  any_nz_r;
    logic [15:0]           cyc_r;

    // Exact ROM lookup for current (rnd_r, idx_r)
    logic [FULL_ENT_W-1:0] entry_addr;
    logic [FULL_PAT_W-1:0] cur_pat;
    logic [FULL_SA_W-1:0]  cur_sa;
    logic [FULL_SB_W-1:0]  cur_sb;
    logic [FULL_LANES-1:0] cur_err_row;
    logic [FULL_LANES-1:0] shifted_err;

    assign entry_addr  = ROUND_START[rnd_r] + FULL_ENT_W'(idx_r);
    assign cur_pat     = FULL_PAT_ID[entry_addr];
    assign cur_sa      = FULL_SHIFT_A[entry_addr];
    assign cur_sb      = FULL_SHIFT_B[entry_addr];
    assign cur_err_row = err_mem[cur_pat];

    // Exact 2D torus cyclic gather: shifted_err[ca*M + cb] = cur_err_row[((ca+sa)%L)*M + ((cb+sb)%M)]
    integer ca, cb, da, db;
    always_comb begin
        shifted_err = '0;
        for (ca = 0; ca < FULL_L; ca++) begin
            for (cb = 0; cb < FULL_M; cb++) begin
                da = (ca + int'(cur_sa)) % FULL_L;
                db = (cb + int'(cur_sb)) % FULL_M;
                shifted_err[ca * FULL_M + cb] = cur_err_row[da * FULL_M + db];
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r       <= ST_IDLE;
            rnd_r         <= '0;
            idx_r         <= '0;
            acc_r         <= '0;
            any_nz_r      <= 1'b0;
            cyc_r         <= 16'd0;
            done          <= 1'b0;
            syndrome_zero <= 1'b0;
            cycle_count   <= 16'd0;
        end else begin
            done <= 1'b0;
            case (state_r)
                ST_IDLE: begin
                    if (start) begin
                        state_r  <= ST_RUN;
                        rnd_r    <= '0;
                        idx_r    <= '0;
                        acc_r    <= syn_mem[0];
                        any_nz_r <= 1'b0;
                        cyc_r    <= 16'd0;
                    end
                end

                ST_RUN: begin
                    cyc_r <= cyc_r + 16'd1;
                    acc_r <= acc_r ^ shifted_err;
                    if (idx_r + FULL_DEG_W'(1) == ROUND_LEN[rnd_r]) begin
                        state_r <= ST_STORE;
                    end else begin
                        idx_r <= idx_r + FULL_DEG_W'(1);
                    end
                end

                ST_STORE: begin
                    cyc_r          <= cyc_r + 16'd1;
                    res_mem[rnd_r] <= acc_r;
                    any_nz_r       <= any_nz_r | (|acc_r);
                    if (rnd_r == RND_W'(FULL_ROUNDS - 1)) begin
                        state_r <= ST_DONE;
                    end else begin
                        state_r <= ST_RUN;
                        rnd_r   <= rnd_r + RND_W'(1);
                        idx_r   <= '0;
                        acc_r   <= syn_mem[rnd_r + RND_W'(1)];
                    end
                end

                ST_DONE: begin
                    done          <= 1'b1;
                    syndrome_zero <= ~any_nz_r;
                    cycle_count   <= cyc_r + 16'd1;
                    state_r       <= ST_IDLE;
                end

                default: state_r <= ST_IDLE;
            endcase
        end
    end

    assign busy = (state_r != ST_IDLE);

endmodule
