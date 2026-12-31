// ============================================================================
// orbit_top_mem_wrap.sv
// Packed-port wrapper around orbit_top_mem_param for clean Vivado post-route
// functional simulation netlist export (write_verilog -mode funcsim) and
// High-confidence (>95% matched nets) SAIF power annotation.
//
// Defines:
//   - +define+USE_ROM_72  : 36 lanes  ([[72,12,6]])
//   - default             : 72 lanes  ([[144,12,12]] gross)
//   - +define+USE_ROM_288 : 144 lanes ([[288,12,18]] two-gross)
// ============================================================================
module orbit_top_mem_wrap #(
    parameter int Q         = 5,
    parameter int Q_ACC     = 8,
    parameter int DEG       = 35,
    parameter int E         = 5,
    parameter int MAX_ITER  = 20,
    parameter int GAMMA_LVL = 8
) (
    input  logic                          clk,
    input  logic                          rst_n,
    input  logic                          start,
    input  logic                          leg_start,
`ifdef USE_ROM_288
    input  logic [143:0]                  syndrome_in,
    input  logic [144*Q-1:0]              prior_in_flat,
    output logic [143:0]                  hard_decision,
`elsif USE_ROM_72
    input  logic [35:0]                   syndrome_in,
    input  logic [36*Q-1:0]               prior_in_flat,
    output logic [35:0]                   hard_decision,
`else
    input  logic [71:0]                   syndrome_in,
    input  logic [72*Q-1:0]               prior_in_flat,
    output logic [71:0]                   hard_decision,
`endif
    output logic                          busy,
    output logic                          done,
    output logic                          converged,
    output logic [$clog2(MAX_ITER+1)-1:0] iter_count,
    output logic [15:0]                   cycle_count
);
`ifdef USE_ROM_288
    localparam int LANES = 144;
`elsif USE_ROM_72
    localparam int LANES = 36;
`else
    localparam int LANES = 72;
`endif

    logic signed [Q-1:0] prior_in [0:LANES-1];

    genvar g;
    generate
        for (g = 0; g < LANES; g++) begin : gen_unpack_prior
            assign prior_in[g] = $signed(prior_in_flat[g*Q +: Q]);
        end
    endgenerate

    orbit_top_mem_param #(
        .Q         (Q),
        .Q_ACC     (Q_ACC),
        .DEG       (DEG),
        .E         (E),
        .MAX_ITER  (MAX_ITER),
        .GAMMA_LVL (GAMMA_LVL)
    ) u_core (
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

endmodule
