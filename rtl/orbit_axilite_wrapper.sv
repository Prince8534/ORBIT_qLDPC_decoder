// ============================================================================
// orbit_axilite_wrapper.sv
// Clean AXI4-Lite slave + on-board burn-in generator + mark_debug ILA probes
// wrapping orbit_top_mem_param for Day-1 ZCU104 bring-up & power measurement.
// ============================================================================
module orbit_axilite_wrapper #(
    parameter int C_S_AXI_ADDR_WIDTH = 8,
    parameter int C_S_AXI_DATA_WIDTH = 32,
    parameter int Q                  = 5,
    parameter int Q_ACC              = 8,
    parameter int DEG                = 35,
    parameter int E                  = 5,
    parameter int MAX_ITER           = 20,
    parameter int GAMMA_LVL          = 8
) (
    input  logic                              s_axi_aclk,
    input  logic                              s_axi_aresetn,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_awaddr,
    input  logic [2:0]                        s_axi_awprot,
    input  logic                              s_axi_awvalid,
    output logic                              s_axi_awready,
    input  logic [C_S_AXI_DATA_WIDTH-1:0]     s_axi_wdata,
    input  logic [(C_S_AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb,
    input  logic                              s_axi_wvalid,
    output logic                              s_axi_wready,
    output logic [1:0]                        s_axi_bresp,
    output logic                              s_axi_bvalid,
    input  logic                              s_axi_bready,
    input  logic [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_araddr,
    input  logic [2:0]                        s_axi_arprot,
    input  logic                              s_axi_arvalid,
    output logic                              s_axi_arready,
    output logic [C_S_AXI_DATA_WIDTH-1:0]     s_axi_rdata,
    output logic [1:0]                        s_axi_rresp,
    output logic                              s_axi_rvalid,
    input  logic                              s_axi_rready
);
`ifdef USE_ROM_288
    localparam int LANES = 144;
`elsif USE_ROM_72
    localparam int LANES = 36;
`else
    localparam int LANES = 72;
`endif
    localparam int IT_W = $clog2(MAX_ITER + 1);

    logic        ctrl_start_pulse, ctrl_leg_start, ctrl_soft_rst, burn_in_en;
    logic        done_sticky, conv_latched;
    logic [IT_W-1:0] iter_latched;
    logic [15:0] cyc_latched;
    logic [31:0] win_count;
    logic [31:0] syn_reg  [0:4];
    logic [31:0] hard_reg [0:4];
    logic [31:0] prio_cfg_reg, lfsr_reg;

    (* mark_debug = "true" *) logic            core_start, core_leg_start, core_busy, core_done, core_converged;
    (* mark_debug = "true" *) logic [IT_W-1:0] core_iter_count;
    (* mark_debug = "true" *) logic [15:0]     core_cycle_count;
    (* mark_debug = "true" *) logic            dbg_burn_in_en;
    (* mark_debug = "true" *) logic [15:0]     dbg_syn_lo, dbg_hard_lo;

    logic [LANES-1:0]    core_syn_in, core_hard_out;
    logic signed [Q-1:0] core_prior_in [0:LANES-1];

    assign dbg_burn_in_en = burn_in_en;
    assign dbg_syn_lo     = core_syn_in[15:0];
    assign dbg_hard_lo    = core_hard_out[15:0];

    logic [159:0] syn_bus_160, lfsr_bus_160, hard_bus_160;
    assign syn_bus_160  = {syn_reg[4], syn_reg[3], syn_reg[2], syn_reg[1], syn_reg[0]};
    assign lfsr_bus_160 = {128'd0, lfsr_reg};
    assign hard_bus_160 = {{(160-LANES){1'b0}}, core_hard_out};
    assign core_syn_in  = burn_in_en
                          ? (syn_bus_160[LANES-1:0] ^ lfsr_bus_160[LANES-1:0])
                          : syn_bus_160[LANES-1:0];

    genvar gl;
    generate
        for (gl = 0; gl < LANES; gl++) begin : gen_prior_map
            assign core_prior_in[gl] = core_syn_in[gl]
                ? $signed(prio_cfg_reg[9:5])
                : $signed(prio_cfg_reg[4:0]);
        end
    endgenerate

    logic core_rst_n;
    assign core_rst_n     = s_axi_aresetn & ~ctrl_soft_rst;
    assign core_start     = ctrl_start_pulse | (burn_in_en & ~core_busy & ~core_done);
    assign core_leg_start = ctrl_leg_start;

    orbit_top_mem_param #(
        .Q(Q), .Q_ACC(Q_ACC), .DEG(DEG), .E(E), .MAX_ITER(MAX_ITER), .GAMMA_LVL(GAMMA_LVL)
    ) u_orbit_core (
        .clk(s_axi_aclk), .rst_n(core_rst_n), .start(core_start), .leg_start(core_leg_start),
        .syndrome_in(core_syn_in), .prior_in(core_prior_in), .hard_decision(core_hard_out),
        .busy(core_busy), .done(core_done), .converged(core_converged),
        .iter_count(core_iter_count), .cycle_count(core_cycle_count)
    );

    logic aw_en;
    logic [C_S_AXI_ADDR_WIDTH-1:0] awaddr_r, araddr_r;
    integer k;

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_awready <= 1'b0; s_axi_wready <= 1'b0;
            s_axi_bvalid  <= 1'b0; s_axi_bresp  <= 2'b00;
            aw_en <= 1'b1; awaddr_r <= '0;
        end else begin
            if (~s_axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                s_axi_awready <= 1'b1; s_axi_wready <= 1'b1;
                awaddr_r <= s_axi_awaddr; aw_en <= 1'b0;
            end else if (s_axi_bready && s_axi_bvalid) begin
                aw_en <= 1'b1; s_axi_awready <= 1'b0; s_axi_wready <= 1'b0;
            end else begin
                s_axi_awready <= 1'b0; s_axi_wready <= 1'b0;
            end
            if (s_axi_awready && s_axi_awvalid && s_axi_wready && s_axi_wvalid && ~s_axi_bvalid) begin
                s_axi_bvalid <= 1'b1; s_axi_bresp <= 2'b00;
            end else if (s_axi_bready && s_axi_bvalid) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    wire slv_reg_wren = s_axi_awready && s_axi_awvalid && s_axi_wready && s_axi_wvalid;

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            ctrl_start_pulse <= 1'b0; ctrl_leg_start <= 1'b0; ctrl_soft_rst <= 1'b0;
            burn_in_en <= 1'b0; done_sticky <= 1'b0; conv_latched <= 1'b0;
            iter_latched <= '0; cyc_latched <= 16'd0; win_count <= 32'd0;
            prio_cfg_reg <= 32'h0000_038C; lfsr_reg <= 32'hACE1_2026;
            for (k = 0; k < 5; k++) begin syn_reg[k] <= 32'd0; hard_reg[k] <= 32'd0; end
        end else begin
            ctrl_start_pulse <= 1'b0; ctrl_leg_start <= 1'b0; ctrl_soft_rst <= 1'b0;
            if (slv_reg_wren) begin
                case (awaddr_r[7:2])
                    6'h00: begin
                        ctrl_start_pulse <= s_axi_wdata[0];
                        ctrl_leg_start   <= s_axi_wdata[1];
                        ctrl_soft_rst    <= s_axi_wdata[2];
                        burn_in_en       <= s_axi_wdata[3];
                        if (s_axi_wdata[0] || s_axi_wdata[2]) done_sticky <= 1'b0;
                        if (s_axi_wdata[2]) win_count <= 32'd0;
                    end
                    6'h04: syn_reg[0]   <= s_axi_wdata;
                    6'h05: syn_reg[1]   <= s_axi_wdata;
                    6'h06: syn_reg[2]   <= s_axi_wdata;
                    6'h07: syn_reg[3]   <= s_axi_wdata;
                    6'h08: syn_reg[4]   <= s_axi_wdata;
                    6'h09: prio_cfg_reg <= s_axi_wdata;
                    6'h0A: lfsr_reg     <= s_axi_wdata;
                    default: ;
                endcase
            end
            if (core_done) begin
                done_sticky  <= 1'b1; conv_latched <= core_converged;
                iter_latched <= core_iter_count; cyc_latched <= core_cycle_count;
                win_count    <= win_count + 32'd1;
                hard_reg[0]  <= hard_bus_160[31:0];
                hard_reg[1]  <= hard_bus_160[63:32];
                hard_reg[2]  <= hard_bus_160[95:64];
                hard_reg[3]  <= hard_bus_160[127:96];
                hard_reg[4]  <= hard_bus_160[159:128];
                if (burn_in_en)
                    lfsr_reg <= {lfsr_reg[30:0], lfsr_reg[31] ^ lfsr_reg[21] ^ lfsr_reg[1] ^ lfsr_reg[0]};
            end
        end
    end

    always_ff @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_arready <= 1'b0; araddr_r <= '0;
            s_axi_rvalid  <= 1'b0; s_axi_rresp <= 2'b00; s_axi_rdata <= 32'd0;
        end else begin
            if (~s_axi_arready && s_axi_arvalid) begin
                s_axi_arready <= 1'b1; araddr_r <= s_axi_araddr;
            end else begin
                s_axi_arready <= 1'b0;
            end
            if (s_axi_arready && s_axi_arvalid && ~s_axi_rvalid) begin
                s_axi_rvalid <= 1'b1; s_axi_rresp <= 2'b00;
                case (araddr_r[7:2])
                    6'h00: s_axi_rdata <= {28'd0, burn_in_en, 3'b000};
                    6'h01: s_axi_rdata <= {16'd0, {(8-IT_W){1'b0}}, iter_latched, 4'd0, burn_in_en, conv_latched, done_sticky, core_busy};
                    6'h02: s_axi_rdata <= {LANES[15:0], cyc_latched};
                    6'h03: s_axi_rdata <= win_count;
                    6'h04: s_axi_rdata <= syn_reg[0];
                    6'h05: s_axi_rdata <= syn_reg[1];
                    6'h06: s_axi_rdata <= syn_reg[2];
                    6'h07: s_axi_rdata <= syn_reg[3];
                    6'h08: s_axi_rdata <= syn_reg[4];
                    6'h09: s_axi_rdata <= prio_cfg_reg;
                    6'h0A: s_axi_rdata <= lfsr_reg;
                    6'h0C: s_axi_rdata <= hard_reg[0];
                    6'h0D: s_axi_rdata <= hard_reg[1];
                    6'h0E: s_axi_rdata <= hard_reg[2];
                    6'h0F: s_axi_rdata <= hard_reg[3];
                    6'h10: s_axi_rdata <= hard_reg[4];
                    default: s_axi_rdata <= 32'hDEAD_BEEF;
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end
endmodule
