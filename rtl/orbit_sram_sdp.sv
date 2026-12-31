// ============================================================================
// orbit_sram_sdp.sv
// ASIC-PORTABLE & VIVADO-BRAM-SAFE SYNCHRONOUS SIMPLE-DUAL-PORT (SDP) MEMORY.
//
// - Vivado UltraScale+: strictly synchronous 1R + 1W -> infers RAMB36E2/18E2.
// - Cadence Genus/Innovus (GPDK045): swap this module 1-for-1 for compiled
//   SRAM macros or FF/latch arrays without touching orbit_core_v1.sv.
// - Zero vendor primitives. Single clock, active-high write enable & read enable.
// ============================================================================
module orbit_sram_sdp #(
    parameter int DATA_W    = 64,
    parameter int DEPTH     = 64,
    parameter int ADDR_W    = (DEPTH <= 1) ? 1 : $clog2(DEPTH),
    parameter     RAM_STYLE = "block"
) (
    input  logic              clk,
    input  logic              we,
    input  logic [ADDR_W-1:0] waddr,
    input  logic [DATA_W-1:0] wdata,
    input  logic              re,
    input  logic [ADDR_W-1:0] raddr,
    output logic [DATA_W-1:0] rdata
);

    (* ram_style = RAM_STYLE *) logic [DATA_W-1:0] mem [0:DEPTH-1];

    always_ff @(posedge clk) begin
        if (we) begin
            mem[waddr] <= wdata;
        end
        if (re) begin
            rdata <= mem[raddr];
        end
    end

endmodule
