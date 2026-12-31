// ============================================================================
// orbit_core_v4.sv
// ORBIT v4.0 — E=6, B=9 (pat_id % 9) BANKED, K_col=2, II=1, ASIC-PORTABLE,
// ZERO-CYCLE marg_snap + PIPELINED EX->SCAT->WB OR-TREE SCATTER.
//
// BB144 ([[144,12,12]]):
//   - 13 rounds -> 75 packed cycles/pass (vs 426 @ E=1 = 5.68x speedup!)
//   - Zero pat_id collisions & zero bank collisions within every packed cycle
//   - Zero vendor primitives (generic orbit_sram_sdp wrappers, 0 DSPs)
//   - Same top-level ports as orbit_core_v3_2.sv
// ============================================================================
module orbit_core_v4 #(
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

    output logic        busy,
    output logic        done,
    output logic        converged,
    output logic [7:0]  total_iters,
    output logic [2:0]  final_leg,
    output logic [31:0] cycle_count
);

    `include "orbit_full_rom_144.svh"
    `include "orbit_color_k2_144.svh"
    // --- Inlined from orbit_e6_sched_144.svh ---
    // Auto-generated conflict-free E=6, B=9 (pat_id % 9) packed schedule ROM for BB144
    // 13 rounds -> 75 packed cycles/pass (vs 426 @ E=1 = 5.68x speedup!)
    // Max bank depth = 14 (marg/snap banks), c2v slot-bank depth = 75
    localparam int E6_E        = 6;
    localparam int E6_B        = 9;
    localparam int E6_TOT_CYC  = 75;
    localparam int E6_BANK_DEP = 14;
    localparam int E6_BANK_W   = 4;
    localparam int E6_ROW_W    = 4;
    localparam int E6_CYC_W    = 7;
    localparam logic [6:0] E6_R_START [0:12] = '{
        7'd0, 7'd3, 7'd9, 7'd15, 7'd21, 7'd27, 7'd33, 7'd39, 7'd45, 7'd51, 7'd57, 7'd63,
        7'd69
    };
    localparam logic [3:0] E6_R_LEN [0:12] = '{
        4'd3, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6,
        4'd6
    };
    localparam logic [8:0] E6_ENT [0:449] = '{
        9'd0, 9'd5, 9'd3, 9'd8, 9'd10, 9'd12, 9'd1, 9'd6, 9'd4, 9'd9, 9'd11, 9'd13,
        9'd2, 9'd7, 9'd14, 9'd15, 9'd0, 9'd0, 9'd34, 9'd23, 9'd29, 9'd40, 9'd21, 9'd27,
        9'd35, 9'd24, 9'd17, 9'd30, 9'd32, 9'd43, 9'd36, 9'd25, 9'd41, 9'd45, 9'd16, 9'd19,
        9'd37, 9'd18, 9'd20, 9'd22, 9'd26, 9'd28, 9'd38, 9'd31, 9'd33, 9'd42, 9'd44, 9'd46,
        9'd39, 9'd47, 9'd48, 9'd49, 9'd50, 9'd0, 9'd69, 9'd58, 9'd64, 9'd75, 9'd56, 9'd62,
        9'd70, 9'd59, 9'd52, 9'd65, 9'd67, 9'd78, 9'd71, 9'd60, 9'd76, 9'd80, 9'd51, 9'd54,
        9'd72, 9'd53, 9'd55, 9'd57, 9'd61, 9'd63, 9'd73, 9'd66, 9'd68, 9'd77, 9'd79, 9'd81,
        9'd74, 9'd82, 9'd83, 9'd84, 9'd85, 9'd0, 9'd104, 9'd93, 9'd99, 9'd110, 9'd91, 9'd97,
        9'd105, 9'd94, 9'd87, 9'd100, 9'd102, 9'd113, 9'd106, 9'd95, 9'd111, 9'd115, 9'd86, 9'd89,
        9'd107, 9'd88, 9'd90, 9'd92, 9'd96, 9'd98, 9'd108, 9'd101, 9'd103, 9'd112, 9'd114, 9'd116,
        9'd109, 9'd117, 9'd118, 9'd119, 9'd120, 9'd0, 9'd139, 9'd128, 9'd134, 9'd145, 9'd126, 9'd132,
        9'd140, 9'd129, 9'd122, 9'd135, 9'd137, 9'd148, 9'd141, 9'd130, 9'd146, 9'd150, 9'd121, 9'd124,
        9'd142, 9'd123, 9'd125, 9'd127, 9'd131, 9'd133, 9'd143, 9'd136, 9'd138, 9'd147, 9'd149, 9'd151,
        9'd144, 9'd152, 9'd153, 9'd154, 9'd155, 9'd0, 9'd174, 9'd163, 9'd169, 9'd180, 9'd161, 9'd167,
        9'd175, 9'd164, 9'd157, 9'd170, 9'd172, 9'd183, 9'd176, 9'd165, 9'd181, 9'd185, 9'd156, 9'd159,
        9'd177, 9'd158, 9'd160, 9'd162, 9'd166, 9'd168, 9'd178, 9'd171, 9'd173, 9'd182, 9'd184, 9'd186,
        9'd179, 9'd187, 9'd188, 9'd189, 9'd190, 9'd0, 9'd209, 9'd198, 9'd204, 9'd215, 9'd196, 9'd202,
        9'd210, 9'd199, 9'd192, 9'd205, 9'd207, 9'd218, 9'd211, 9'd200, 9'd216, 9'd220, 9'd191, 9'd194,
        9'd212, 9'd193, 9'd195, 9'd197, 9'd201, 9'd203, 9'd213, 9'd206, 9'd208, 9'd217, 9'd219, 9'd221,
        9'd214, 9'd222, 9'd223, 9'd224, 9'd225, 9'd0, 9'd244, 9'd233, 9'd239, 9'd250, 9'd231, 9'd237,
        9'd245, 9'd234, 9'd227, 9'd240, 9'd242, 9'd253, 9'd246, 9'd235, 9'd251, 9'd255, 9'd226, 9'd229,
        9'd247, 9'd228, 9'd230, 9'd232, 9'd236, 9'd238, 9'd248, 9'd241, 9'd243, 9'd252, 9'd254, 9'd256,
        9'd249, 9'd257, 9'd258, 9'd259, 9'd260, 9'd0, 9'd279, 9'd268, 9'd274, 9'd285, 9'd266, 9'd272,
        9'd280, 9'd269, 9'd262, 9'd275, 9'd277, 9'd288, 9'd281, 9'd270, 9'd286, 9'd290, 9'd261, 9'd264,
        9'd282, 9'd263, 9'd265, 9'd267, 9'd271, 9'd273, 9'd283, 9'd276, 9'd278, 9'd287, 9'd289, 9'd291,
        9'd284, 9'd292, 9'd293, 9'd294, 9'd295, 9'd0, 9'd314, 9'd303, 9'd309, 9'd320, 9'd301, 9'd307,
        9'd315, 9'd304, 9'd297, 9'd310, 9'd312, 9'd323, 9'd316, 9'd305, 9'd321, 9'd325, 9'd296, 9'd299,
        9'd317, 9'd298, 9'd300, 9'd302, 9'd306, 9'd308, 9'd318, 9'd311, 9'd313, 9'd322, 9'd324, 9'd326,
        9'd319, 9'd327, 9'd328, 9'd329, 9'd330, 9'd0, 9'd349, 9'd338, 9'd344, 9'd355, 9'd336, 9'd342,
        9'd350, 9'd339, 9'd332, 9'd345, 9'd347, 9'd358, 9'd351, 9'd340, 9'd356, 9'd360, 9'd331, 9'd334,
        9'd352, 9'd333, 9'd335, 9'd337, 9'd341, 9'd343, 9'd353, 9'd346, 9'd348, 9'd357, 9'd359, 9'd361,
        9'd354, 9'd362, 9'd363, 9'd364, 9'd365, 9'd0, 9'd384, 9'd373, 9'd379, 9'd390, 9'd371, 9'd377,
        9'd385, 9'd374, 9'd367, 9'd380, 9'd382, 9'd393, 9'd386, 9'd375, 9'd391, 9'd395, 9'd366, 9'd369,
        9'd387, 9'd368, 9'd370, 9'd372, 9'd376, 9'd378, 9'd388, 9'd381, 9'd383, 9'd392, 9'd394, 9'd396,
        9'd389, 9'd397, 9'd398, 9'd399, 9'd400, 9'd0, 9'd417, 9'd408, 9'd414, 9'd423, 9'd402, 9'd406,
        9'd418, 9'd409, 9'd412, 9'd415, 9'd424, 9'd403, 9'd419, 9'd410, 9'd401, 9'd404, 9'd405, 9'd407,
        9'd420, 9'd411, 9'd413, 9'd416, 9'd425, 9'd0, 9'd421, 9'd0, 9'd0, 9'd0, 9'd0, 9'd0,
        9'd422, 9'd0, 9'd0, 9'd0, 9'd0, 9'd0
    };
    localparam logic [5:0] E6_K [0:449] = '{
        6'd0, 6'd5, 6'd3, 6'd8, 6'd10, 6'd12, 6'd1, 6'd6, 6'd4, 6'd9, 6'd11, 6'd13,
        6'd2, 6'd7, 6'd14, 6'd15, 6'd0, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd18, 6'd7, 6'd13, 6'd24, 6'd5, 6'd11,
        6'd19, 6'd8, 6'd1, 6'd14, 6'd16, 6'd27, 6'd20, 6'd9, 6'd25, 6'd29, 6'd0, 6'd3,
        6'd21, 6'd2, 6'd4, 6'd6, 6'd10, 6'd12, 6'd22, 6'd15, 6'd17, 6'd26, 6'd28, 6'd30,
        6'd23, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd16, 6'd7, 6'd13, 6'd22, 6'd1, 6'd5,
        6'd17, 6'd8, 6'd11, 6'd14, 6'd23, 6'd2, 6'd18, 6'd9, 6'd0, 6'd3, 6'd4, 6'd6,
        6'd19, 6'd10, 6'd12, 6'd15, 6'd24, 6'd0, 6'd20, 6'd0, 6'd0, 6'd0, 6'd0, 6'd0,
        6'd21, 6'd0, 6'd0, 6'd0, 6'd0, 6'd0
    };
    localparam logic [6:0] E6_PAT [0:449] = '{
        7'd0, 7'd2, 7'd1, 7'd3, 7'd4, 7'd5, 7'd0, 7'd2, 7'd1, 7'd3, 7'd4, 7'd6,
        7'd0, 7'd2, 7'd7, 7'd8, 7'd0, 7'd0, 7'd11, 7'd7, 7'd9, 7'd12, 7'd6, 7'd8,
        7'd11, 7'd7, 7'd3, 7'd9, 7'd10, 7'd13, 7'd11, 7'd7, 7'd12, 7'd14, 7'd1, 7'd4,
        7'd11, 7'd3, 7'd5, 7'd6, 7'd7, 7'd8, 7'd11, 7'd9, 7'd10, 7'd12, 7'd13, 7'd14,
        7'd11, 7'd15, 7'd16, 7'd17, 7'd18, 7'd0, 7'd21, 7'd17, 7'd19, 7'd22, 7'd16, 7'd18,
        7'd21, 7'd17, 7'd13, 7'd19, 7'd20, 7'd23, 7'd21, 7'd17, 7'd22, 7'd24, 7'd10, 7'd14,
        7'd21, 7'd13, 7'd15, 7'd16, 7'd17, 7'd18, 7'd21, 7'd19, 7'd20, 7'd22, 7'd23, 7'd24,
        7'd21, 7'd25, 7'd26, 7'd27, 7'd28, 7'd0, 7'd31, 7'd27, 7'd29, 7'd32, 7'd26, 7'd28,
        7'd31, 7'd27, 7'd23, 7'd29, 7'd30, 7'd33, 7'd31, 7'd27, 7'd32, 7'd34, 7'd20, 7'd24,
        7'd31, 7'd23, 7'd25, 7'd26, 7'd27, 7'd28, 7'd31, 7'd29, 7'd30, 7'd32, 7'd33, 7'd34,
        7'd31, 7'd35, 7'd36, 7'd37, 7'd38, 7'd0, 7'd41, 7'd37, 7'd39, 7'd42, 7'd36, 7'd38,
        7'd41, 7'd37, 7'd33, 7'd39, 7'd40, 7'd43, 7'd41, 7'd37, 7'd42, 7'd44, 7'd30, 7'd34,
        7'd41, 7'd33, 7'd35, 7'd36, 7'd37, 7'd38, 7'd41, 7'd39, 7'd40, 7'd42, 7'd43, 7'd44,
        7'd41, 7'd45, 7'd46, 7'd47, 7'd48, 7'd0, 7'd51, 7'd47, 7'd49, 7'd52, 7'd46, 7'd48,
        7'd51, 7'd47, 7'd43, 7'd49, 7'd50, 7'd53, 7'd51, 7'd47, 7'd52, 7'd54, 7'd40, 7'd44,
        7'd51, 7'd43, 7'd45, 7'd46, 7'd47, 7'd48, 7'd51, 7'd49, 7'd50, 7'd52, 7'd53, 7'd54,
        7'd51, 7'd55, 7'd56, 7'd57, 7'd58, 7'd0, 7'd61, 7'd57, 7'd59, 7'd62, 7'd56, 7'd58,
        7'd61, 7'd57, 7'd53, 7'd59, 7'd60, 7'd63, 7'd61, 7'd57, 7'd62, 7'd64, 7'd50, 7'd54,
        7'd61, 7'd53, 7'd55, 7'd56, 7'd57, 7'd58, 7'd61, 7'd59, 7'd60, 7'd62, 7'd63, 7'd64,
        7'd61, 7'd65, 7'd66, 7'd67, 7'd68, 7'd0, 7'd71, 7'd67, 7'd69, 7'd72, 7'd66, 7'd68,
        7'd71, 7'd67, 7'd63, 7'd69, 7'd70, 7'd73, 7'd71, 7'd67, 7'd72, 7'd74, 7'd60, 7'd64,
        7'd71, 7'd63, 7'd65, 7'd66, 7'd67, 7'd68, 7'd71, 7'd69, 7'd70, 7'd72, 7'd73, 7'd74,
        7'd71, 7'd75, 7'd76, 7'd77, 7'd78, 7'd0, 7'd81, 7'd77, 7'd79, 7'd82, 7'd76, 7'd78,
        7'd81, 7'd77, 7'd73, 7'd79, 7'd80, 7'd83, 7'd81, 7'd77, 7'd82, 7'd84, 7'd70, 7'd74,
        7'd81, 7'd73, 7'd75, 7'd76, 7'd77, 7'd78, 7'd81, 7'd79, 7'd80, 7'd82, 7'd83, 7'd84,
        7'd81, 7'd85, 7'd86, 7'd87, 7'd88, 7'd0, 7'd91, 7'd87, 7'd89, 7'd92, 7'd86, 7'd88,
        7'd91, 7'd87, 7'd83, 7'd89, 7'd90, 7'd93, 7'd91, 7'd87, 7'd92, 7'd94, 7'd80, 7'd84,
        7'd91, 7'd83, 7'd85, 7'd86, 7'd87, 7'd88, 7'd91, 7'd89, 7'd90, 7'd92, 7'd93, 7'd94,
        7'd91, 7'd95, 7'd96, 7'd97, 7'd98, 7'd0, 7'd101, 7'd97, 7'd99, 7'd102, 7'd96, 7'd98,
        7'd101, 7'd97, 7'd93, 7'd99, 7'd100, 7'd103, 7'd101, 7'd97, 7'd102, 7'd104, 7'd90, 7'd94,
        7'd101, 7'd93, 7'd95, 7'd96, 7'd97, 7'd98, 7'd101, 7'd99, 7'd100, 7'd102, 7'd103, 7'd104,
        7'd101, 7'd105, 7'd106, 7'd107, 7'd108, 7'd0, 7'd111, 7'd107, 7'd109, 7'd112, 7'd106, 7'd108,
        7'd111, 7'd107, 7'd103, 7'd109, 7'd110, 7'd113, 7'd111, 7'd107, 7'd112, 7'd114, 7'd100, 7'd104,
        7'd111, 7'd103, 7'd105, 7'd106, 7'd107, 7'd108, 7'd111, 7'd109, 7'd110, 7'd112, 7'd113, 7'd114,
        7'd111, 7'd115, 7'd116, 7'd117, 7'd118, 7'd0, 7'd120, 7'd117, 7'd119, 7'd121, 7'd113, 7'd116,
        7'd120, 7'd117, 7'd118, 7'd119, 7'd121, 7'd113, 7'd120, 7'd117, 7'd110, 7'd114, 7'd115, 7'd116,
        7'd120, 7'd117, 7'd118, 7'd119, 7'd121, 7'd0, 7'd120, 7'd0, 7'd0, 7'd0, 7'd0, 7'd0,
        7'd120, 7'd0, 7'd0, 7'd0, 7'd0, 7'd0
    };
    localparam logic [3:0] E6_BANK [0:449] = '{
        4'd0, 4'd2, 4'd1, 4'd3, 4'd4, 4'd5, 4'd0, 4'd2, 4'd1, 4'd3, 4'd4, 4'd6,
        4'd0, 4'd2, 4'd7, 4'd8, 4'd0, 4'd0, 4'd2, 4'd7, 4'd0, 4'd3, 4'd6, 4'd8,
        4'd2, 4'd7, 4'd3, 4'd0, 4'd1, 4'd4, 4'd2, 4'd7, 4'd3, 4'd5, 4'd1, 4'd4,
        4'd2, 4'd3, 4'd5, 4'd6, 4'd7, 4'd8, 4'd2, 4'd0, 4'd1, 4'd3, 4'd4, 4'd5,
        4'd2, 4'd6, 4'd7, 4'd8, 4'd0, 4'd0, 4'd3, 4'd8, 4'd1, 4'd4, 4'd7, 4'd0,
        4'd3, 4'd8, 4'd4, 4'd1, 4'd2, 4'd5, 4'd3, 4'd8, 4'd4, 4'd6, 4'd1, 4'd5,
        4'd3, 4'd4, 4'd6, 4'd7, 4'd8, 4'd0, 4'd3, 4'd1, 4'd2, 4'd4, 4'd5, 4'd6,
        4'd3, 4'd7, 4'd8, 4'd0, 4'd1, 4'd0, 4'd4, 4'd0, 4'd2, 4'd5, 4'd8, 4'd1,
        4'd4, 4'd0, 4'd5, 4'd2, 4'd3, 4'd6, 4'd4, 4'd0, 4'd5, 4'd7, 4'd2, 4'd6,
        4'd4, 4'd5, 4'd7, 4'd8, 4'd0, 4'd1, 4'd4, 4'd2, 4'd3, 4'd5, 4'd6, 4'd7,
        4'd4, 4'd8, 4'd0, 4'd1, 4'd2, 4'd0, 4'd5, 4'd1, 4'd3, 4'd6, 4'd0, 4'd2,
        4'd5, 4'd1, 4'd6, 4'd3, 4'd4, 4'd7, 4'd5, 4'd1, 4'd6, 4'd8, 4'd3, 4'd7,
        4'd5, 4'd6, 4'd8, 4'd0, 4'd1, 4'd2, 4'd5, 4'd3, 4'd4, 4'd6, 4'd7, 4'd8,
        4'd5, 4'd0, 4'd1, 4'd2, 4'd3, 4'd0, 4'd6, 4'd2, 4'd4, 4'd7, 4'd1, 4'd3,
        4'd6, 4'd2, 4'd7, 4'd4, 4'd5, 4'd8, 4'd6, 4'd2, 4'd7, 4'd0, 4'd4, 4'd8,
        4'd6, 4'd7, 4'd0, 4'd1, 4'd2, 4'd3, 4'd6, 4'd4, 4'd5, 4'd7, 4'd8, 4'd0,
        4'd6, 4'd1, 4'd2, 4'd3, 4'd4, 4'd0, 4'd7, 4'd3, 4'd5, 4'd8, 4'd2, 4'd4,
        4'd7, 4'd3, 4'd8, 4'd5, 4'd6, 4'd0, 4'd7, 4'd3, 4'd8, 4'd1, 4'd5, 4'd0,
        4'd7, 4'd8, 4'd1, 4'd2, 4'd3, 4'd4, 4'd7, 4'd5, 4'd6, 4'd8, 4'd0, 4'd1,
        4'd7, 4'd2, 4'd3, 4'd4, 4'd5, 4'd0, 4'd8, 4'd4, 4'd6, 4'd0, 4'd3, 4'd5,
        4'd8, 4'd4, 4'd0, 4'd6, 4'd7, 4'd1, 4'd8, 4'd4, 4'd0, 4'd2, 4'd6, 4'd1,
        4'd8, 4'd0, 4'd2, 4'd3, 4'd4, 4'd5, 4'd8, 4'd6, 4'd7, 4'd0, 4'd1, 4'd2,
        4'd8, 4'd3, 4'd4, 4'd5, 4'd6, 4'd0, 4'd0, 4'd5, 4'd7, 4'd1, 4'd4, 4'd6,
        4'd0, 4'd5, 4'd1, 4'd7, 4'd8, 4'd2, 4'd0, 4'd5, 4'd1, 4'd3, 4'd7, 4'd2,
        4'd0, 4'd1, 4'd3, 4'd4, 4'd5, 4'd6, 4'd0, 4'd7, 4'd8, 4'd1, 4'd2, 4'd3,
        4'd0, 4'd4, 4'd5, 4'd6, 4'd7, 4'd0, 4'd1, 4'd6, 4'd8, 4'd2, 4'd5, 4'd7,
        4'd1, 4'd6, 4'd2, 4'd8, 4'd0, 4'd3, 4'd1, 4'd6, 4'd2, 4'd4, 4'd8, 4'd3,
        4'd1, 4'd2, 4'd4, 4'd5, 4'd6, 4'd7, 4'd1, 4'd8, 4'd0, 4'd2, 4'd3, 4'd4,
        4'd1, 4'd5, 4'd6, 4'd7, 4'd8, 4'd0, 4'd2, 4'd7, 4'd0, 4'd3, 4'd6, 4'd8,
        4'd2, 4'd7, 4'd3, 4'd0, 4'd1, 4'd4, 4'd2, 4'd7, 4'd3, 4'd5, 4'd0, 4'd4,
        4'd2, 4'd3, 4'd5, 4'd6, 4'd7, 4'd8, 4'd2, 4'd0, 4'd1, 4'd3, 4'd4, 4'd5,
        4'd2, 4'd6, 4'd7, 4'd8, 4'd0, 4'd0, 4'd3, 4'd8, 4'd1, 4'd4, 4'd7, 4'd0,
        4'd3, 4'd8, 4'd4, 4'd1, 4'd2, 4'd5, 4'd3, 4'd8, 4'd4, 4'd6, 4'd1, 4'd5,
        4'd3, 4'd4, 4'd6, 4'd7, 4'd8, 4'd0, 4'd3, 4'd1, 4'd2, 4'd4, 4'd5, 4'd6,
        4'd3, 4'd7, 4'd8, 4'd0, 4'd1, 4'd0, 4'd3, 4'd0, 4'd2, 4'd4, 4'd5, 4'd8,
        4'd3, 4'd0, 4'd1, 4'd2, 4'd4, 4'd5, 4'd3, 4'd0, 4'd2, 4'd6, 4'd7, 4'd8,
        4'd3, 4'd0, 4'd1, 4'd2, 4'd4, 4'd0, 4'd3, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0,
        4'd3, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0
    };
    localparam logic [3:0] E6_ROW [0:449] = '{
        4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0,
        4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd1, 4'd0, 4'd1, 4'd1, 4'd0, 4'd0,
        4'd1, 4'd0, 4'd0, 4'd1, 4'd1, 4'd1, 4'd1, 4'd0, 4'd1, 4'd1, 4'd0, 4'd0,
        4'd1, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1,
        4'd1, 4'd1, 4'd1, 4'd1, 4'd2, 4'd0, 4'd2, 4'd1, 4'd2, 4'd2, 4'd1, 4'd2,
        4'd2, 4'd1, 4'd1, 4'd2, 4'd2, 4'd2, 4'd2, 4'd1, 4'd2, 4'd2, 4'd1, 4'd1,
        4'd2, 4'd1, 4'd1, 4'd1, 4'd1, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2,
        4'd2, 4'd2, 4'd2, 4'd3, 4'd3, 4'd0, 4'd3, 4'd3, 4'd3, 4'd3, 4'd2, 4'd3,
        4'd3, 4'd3, 4'd2, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd2, 4'd2,
        4'd3, 4'd2, 4'd2, 4'd2, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3,
        4'd3, 4'd3, 4'd4, 4'd4, 4'd4, 4'd0, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4,
        4'd4, 4'd4, 4'd3, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd3, 4'd3,
        4'd4, 4'd3, 4'd3, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4,
        4'd4, 4'd5, 4'd5, 4'd5, 4'd5, 4'd0, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5,
        4'd5, 4'd5, 4'd4, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd6, 4'd4, 4'd4,
        4'd5, 4'd4, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd6,
        4'd5, 4'd6, 4'd6, 4'd6, 4'd6, 4'd0, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6,
        4'd6, 4'd6, 4'd5, 4'd6, 4'd6, 4'd7, 4'd6, 4'd6, 4'd6, 4'd7, 4'd5, 4'd6,
        4'd6, 4'd5, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd7, 4'd7,
        4'd6, 4'd7, 4'd7, 4'd7, 4'd7, 4'd0, 4'd7, 4'd7, 4'd7, 4'd8, 4'd7, 4'd7,
        4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd8, 4'd7, 4'd7, 4'd8, 4'd8, 4'd6, 4'd7,
        4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd8, 4'd8, 4'd8,
        4'd7, 4'd8, 4'd8, 4'd8, 4'd8, 4'd0, 4'd9, 4'd8, 4'd8, 4'd9, 4'd8, 4'd8,
        4'd9, 4'd8, 4'd8, 4'd8, 4'd8, 4'd9, 4'd9, 4'd8, 4'd9, 4'd9, 4'd7, 4'd8,
        4'd9, 4'd8, 4'd8, 4'd8, 4'd8, 4'd8, 4'd9, 4'd8, 4'd8, 4'd9, 4'd9, 4'd9,
        4'd9, 4'd9, 4'd9, 4'd9, 4'd9, 4'd0, 4'd10, 4'd9, 4'd9, 4'd10, 4'd9, 4'd9,
        4'd10, 4'd9, 4'd9, 4'd9, 4'd10, 4'd10, 4'd10, 4'd9, 4'd10, 4'd10, 4'd8, 4'd9,
        4'd10, 4'd9, 4'd9, 4'd9, 4'd9, 4'd9, 4'd10, 4'd9, 4'd10, 4'd10, 4'd10, 4'd10,
        4'd10, 4'd10, 4'd10, 4'd10, 4'd10, 4'd0, 4'd11, 4'd10, 4'd11, 4'd11, 4'd10, 4'd10,
        4'd11, 4'd10, 4'd10, 4'd11, 4'd11, 4'd11, 4'd11, 4'd10, 4'd11, 4'd11, 4'd10, 4'd10,
        4'd11, 4'd10, 4'd10, 4'd10, 4'd10, 4'd10, 4'd11, 4'd11, 4'd11, 4'd11, 4'd11, 4'd11,
        4'd11, 4'd11, 4'd11, 4'd11, 4'd12, 4'd0, 4'd12, 4'd11, 4'd12, 4'd12, 4'd11, 4'd12,
        4'd12, 4'd11, 4'd11, 4'd12, 4'd12, 4'd12, 4'd12, 4'd11, 4'd12, 4'd12, 4'd11, 4'd11,
        4'd12, 4'd11, 4'd11, 4'd11, 4'd11, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12,
        4'd12, 4'd12, 4'd12, 4'd13, 4'd13, 4'd0, 4'd13, 4'd13, 4'd13, 4'd13, 4'd12, 4'd12,
        4'd13, 4'd13, 4'd13, 4'd13, 4'd13, 4'd12, 4'd13, 4'd13, 4'd12, 4'd12, 4'd12, 4'd12,
        4'd13, 4'd13, 4'd13, 4'd13, 4'd13, 4'd0, 4'd13, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0,
        4'd13, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0
    };
    localparam logic [0:0] E6_VLD [0:449] = '{
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd1,
        1'd1, 1'd1, 1'd1, 1'd1, 1'd1, 1'd0, 1'd1, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0,
        1'd1, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0
    };
    // --- End orbit_e6_sched_144.svh ---

    localparam int P_C        = K2_PC;      // 40
    localparam int E          = E6_E;       // 6
    localparam int B          = E6_B;       // 9
    localparam int L          = FULL_L;     // 12
    localparam int M_DIM      = FULL_M;     // 6
    localparam int LANES      = FULL_LANES; // 72
    localparam int ROUNDS     = FULL_ROUNDS;// 13
    localparam int NUM_PAT    = FULL_NUM_PATTERNS; // 122
    localparam int ACT_ROUNDS = WINDOW_MODE ? WIN_W : ROUNDS;
    localparam int PAT_W      = $clog2(NUM_PAT);   // 7
    localparam int RND_W      = $clog2(ROUNDS);    // 4
    localparam int LANE_W     = $clog2(LANES);     // 7
    localparam int CA_W       = $clog2(L);         // 4
    localparam int CB_W       = $clog2(M_DIM);     // 3
    localparam int DEG_W      = 6;
    localparam int GRP_W      = 1;
    localparam int ROW_W      = E6_ROW_W;          // 4
    localparam int BANK_W     = E6_BANK_W;         // 4
    localparam int CYC_W      = E6_CYC_W;          // 7
    localparam int BANK_DEP   = E6_BANK_DEP;       // 14
    localparam int C2V_DEP    = E6_TOT_CYC;        // 75
    localparam int MSG_MAX    = (1 << (Q_MSG - 1)) - 1;
    localparam int ACC_MAX    = (1 << (Q_ACC - 1)) - 1;
    localparam int ACC_MIN    = -(1 << (Q_ACC - 1));

    // Zero-divider lookup: pat_id -> (bank = pat_id % 9, row = pat_id / 9)
    function automatic logic [BANK_W-1:0] pat_to_bank(input logic [PAT_W-1:0] pid);
        int p;
        p = int'(pid);
        return BANK_W'(p % B);
    endfunction

    function automatic logic [ROW_W-1:0] pat_to_row(input logic [PAT_W-1:0] pid);
        int p;
        p = int'(pid);
        return ROW_W'(p / B);
    endfunction

    function automatic int wrap_idx(input int x, input int m);
        if (x >= m) return x - m;
        else if (x < 0) return x + m;
        else return x;
    endfunction

    function automatic logic signed [Q_ACC:0] apply_gamma_n(
        input logic signed [Q_ACC:0] diff,
        input logic [3:0] gs
    );
        logic s;
        logic [Q_ACC:0] mag;
        logic [Q_ACC+3:0] prod;
        s   = diff[Q_ACC];
        mag = s ? -diff : diff;
        prod = ({3'b0, mag} * { {(Q_ACC){1'b0}}, gs });
        if (s) return -$signed(prod[Q_ACC+3:3]);
        else   return  $signed(prod[Q_ACC+3:3]);
    endfunction

    // ------------------------------------------------------------------------
    // Strictly synchronous SDP SRAM banks (zero vendor primitives, ASIC-clean!)
    //   marg[0..8]  : 9 banks x (14 x 576b)
    //   snap[0..8]  : 9 banks x (14 x 576b)
    //   c2v[0..5]   : 6 slot-banks x (75 x 360b) -- 0 crossbar!
    //   lam0, lam   : 122 x 576b
    //   gamma       : 122 x 216b
    // ------------------------------------------------------------------------
    logic                   lam_we_i, lam0_re_i, lam_re_i, gamma_re_i;
    logic [PAT_W-1:0]       lam0_raddr_i, lam_raddr_i, lam_waddr_i, gamma_raddr_i;
    logic [LANES*Q_ACC-1:0] lam0_q, lam_q, lam_wdata_i;
    logic [LANES*3-1:0]     gamma_q;

    logic [B-1:0]           marg_re_b, marg_we_b, snap_re_b, snap_we_b;
    logic [ROW_W-1:0]       marg_raddr_b [0:B-1], marg_waddr_b [0:B-1];
    logic [ROW_W-1:0]       snap_raddr_b [0:B-1], snap_waddr_b [0:B-1];
    logic [LANES*Q_ACC-1:0] marg_wdata_b [0:B-1], snap_wdata_b [0:B-1];
    logic [LANES*Q_ACC-1:0] marg_q_b     [0:B-1], snap_q_b     [0:B-1];

    logic [E-1:0]           c2v_re_e, c2v_we_e;
    logic [CYC_W-1:0]       c2v_raddr_e [0:E-1], c2v_waddr_e [0:E-1];
    logic [LANES*Q_MSG-1:0] c2v_wdata_e [0:E-1], c2v_q_e     [0:E-1];

    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_lam0_sram (
        .clk(clk), .we(lam0_we), .waddr(lam0_pat_addr), .wdata(lam0_wdata),
        .re(lam0_re_i), .raddr(lam0_raddr_i), .rdata(lam0_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_lam_sram (
        .clk(clk), .we(lam_we_i), .waddr(lam_waddr_i), .wdata(lam_wdata_i),
        .re(lam_re_i), .raddr(lam_raddr_i), .rdata(lam_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*3), .DEPTH(NUM_PAT), .RAM_STYLE("block")) u_gamma_sram (
        .clk(clk), .we(gamma_we), .waddr(gamma_pat_addr), .wdata(gamma_wdata),
        .re(gamma_re_i), .raddr(gamma_raddr_i), .rdata(gamma_q)
    );

    genvar gb, ge;
    generate
        for (gb = 0; gb < B; gb++) begin : gen_mbanks
            orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(BANK_DEP), .RAM_STYLE("block")) u_marg_b (
                .clk(clk), .we(marg_we_b[gb]), .waddr(marg_waddr_b[gb]), .wdata(marg_wdata_b[gb]),
                .re(marg_re_b[gb]), .raddr(marg_raddr_b[gb]), .rdata(marg_q_b[gb])
            );
            orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(BANK_DEP), .RAM_STYLE("block")) u_snap_b (
                .clk(clk), .we(snap_we_b[gb]), .waddr(snap_waddr_b[gb]), .wdata(snap_wdata_b[gb]),
                .re(snap_re_b[gb]), .raddr(snap_raddr_b[gb]), .rdata(snap_q_b[gb])
            );
        end
        for (ge = 0; ge < E; ge++) begin : gen_cbanks
            orbit_sram_sdp #(.DATA_W(LANES*Q_MSG), .DEPTH(C2V_DEP), .RAM_STYLE("block")) u_c2v_e (
                .clk(clk), .we(c2v_we_e[ge]), .waddr(c2v_waddr_e[ge]), .wdata(c2v_wdata_e[ge]),
                .re(c2v_re_e[ge]), .raddr(c2v_raddr_e[ge]), .rdata(c2v_q_e[ge])
            );
        end
    endgenerate

    // Hard-decision read mux (selects bank registered 1 cycle after hard_re)
    logic [BANK_W-1:0] hard_bank_r;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) hard_bank_r <= '0;
        else if (hard_re) hard_bank_r <= pat_to_bank(hard_pat_addr);
    end
    always_comb begin
        int j;
        for (j = 0; j < LANES; j++)
            hard_rdata[j] = marg_q_b[hard_bank_r][j*Q_ACC + (Q_ACC - 1)];
    end

    // Syndrome register bank
    logic [LANES-1:0] syn_buf [0:ROUNDS-1];
    logic [3:0]       win_base_r;
    assign win_base_rnd = win_base_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            win_base_r <= 4'd0;
            for (int r = 0; r < ROUNDS; r++) syn_buf[r] <= '0;
        end else begin
            if (syn_we) syn_buf[syn_rnd_addr] <= syn_wdata;
            if (WINDOW_MODE && win_advance) begin
                win_base_r <= (int'(win_base_r) + WIN_C >= WIN_W)
                            ? 4'(int'(win_base_r) + WIN_C - WIN_W)
                            : 4'(int'(win_base_r) + WIN_C);
            end
        end
    end

    // ------------------------------------------------------------------------
    // FSM & schedule registers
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
    int                 leg_r, it_r, tot_it_r;
    logic [RND_W-1:0]   rnd_r;
    logic [COLOR_W-1:0] col_r;
    logic [GRP_W-1:0]   grp_r;
    logic [3:0]         t_r;        // packed cycle index within round (0..5)
    logic               k_done_r;
    logic [PAT_W-1:0]   init_idx_r, init_s1_idx_r;
    logic               init_s1_vld_r;
    logic [LANES-1:0]   syn_par_r;
    logic               syn_ok_r;
    logic [31:0]        cyc_r;
    logic               load_ps_r;

    assign busy = (state_r != ST_IDLE) && (state_r != ST_DONE);

    logic [RND_W-1:0] sched_rnd, phys_syn_rnd;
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

    // Active packed cycle descriptor (E=6 entries)
    logic [CYC_W-1:0]  rd_cidx_c;
    assign rd_cidx_c = E6_R_START[sched_rnd] + CYC_W'(t_r);

    logic [E-1:0]      rd_vld_c;
    logic [PAT_W-1:0]  rd_pat_c  [0:E-1];
    logic [BANK_W-1:0] rd_bank_c [0:E-1];
    logic [ROW_W-1:0]  rd_row_c  [0:E-1];
    logic [DEG_W-1:0]  rd_k_c    [0:E-1];
    logic [FULL_SA_W-1:0] rd_sa_c[0:E-1];
    logic [FULL_SB_W-1:0] rd_sb_c[0:E-1];

    always_comb begin
        for (int e = 0; e < E; e++) begin
            int idx;
            logic [8:0] ent;
            idx          = int'(rd_cidx_c) * E + e;
            rd_vld_c[e]  = E6_VLD[idx];
            ent          = E6_ENT[idx];
            rd_pat_c[e]  = E6_PAT[idx];
            rd_bank_c[e] = E6_BANK[idx];
            rd_row_c[e]  = E6_ROW[idx];
            rd_k_c[e]    = E6_K[idx];
            rd_sa_c[e]   = FULL_SHIFT_A[ent];
            rd_sb_c[e]   = FULL_SHIFT_B[ent];
        end
    end

    // Pipeline tracking registers (5-stage ST_P2_PIPE: RD -> GATH -> EX -> SCAT -> WB)
    logic              s1_vld_r, s2_vld_r, s3_vld_r, s4_vld_r;
    logic [CYC_W-1:0]  s1_cidx_r, s2_cidx_r, s3_cidx_r, s4_cidx_r;
    logic [E-1:0]      s1_evld_r, s2_evld_r, s3_evld_r, s4_evld_r;
    logic [PAT_W-1:0]  s1_pat_r [0:E-1], s2_pat_r [0:E-1], s3_pat_r [0:E-1], s4_pat_r [0:E-1];
    logic [BANK_W-1:0] s1_bank_r[0:E-1], s2_bank_r[0:E-1], s3_bank_r[0:E-1], s4_bank_r[0:E-1];
    logic [ROW_W-1:0]  s1_row_r [0:E-1], s2_row_r [0:E-1], s3_row_r [0:E-1], s4_row_r [0:E-1];
    logic [DEG_W-1:0]  s1_k_r   [0:E-1], s2_k_r   [0:E-1];
    logic [FULL_SA_W-1:0] s1_sa_r[0:E-1];
    logic [FULL_SB_W-1:0] s1_sb_r[0:E-1];

    // Exact pat_id RAW hazard interlock across all E=6 slots and s1..s4!
    logic p2_hazard;
    always_comb begin
        p2_hazard = 1'b0;
        if ((state_r == ST_P2_PIPE) && !k_done_r) begin
            for (int e1 = 0; e1 < E; e1++) begin
                if (rd_vld_c[e1]) begin
                    for (int e2 = 0; e2 < E; e2++) begin
                        if (s1_vld_r && s1_evld_r[e2] && (s1_pat_r[e2] == rd_pat_c[e1])) p2_hazard = 1'b1;
                        if (s2_vld_r && s2_evld_r[e2] && (s2_pat_r[e2] == rd_pat_c[e1])) p2_hazard = 1'b1;
                        if (s3_vld_r && s3_evld_r[e2] && (s3_pat_r[e2] == rd_pat_c[e1])) p2_hazard = 1'b1;
                        if (s4_vld_r && s4_evld_r[e2] && (s4_pat_r[e2] == rd_pat_c[e1])) p2_hazard = 1'b1;
                    end
                end
            end
        end
    end

    // Pre-muxed SRAM bank rows for E=6 slots (eliminates 40x redundant 9:1 muxes per slot
    // and guarantees clean Verilog/Verilator slice indexing!)
    logic [LANES*Q_ACC-1:0]  s1_marg_row_c [0:E-1];
    logic [LANES*Q_ACC-1:0]  s1_snap_row_c [0:E-1];
    logic [LANE_W-1:0]       g_vlane_c     [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] g_mval_p1_c   [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] g_mval_p2_c   [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] g_mcur_c      [0:E-1][0:P_C-1];
    logic signed [Q_MSG-1:0] g_cval_c      [0:E-1][0:P_C-1];

    always_comb begin
        for (int e = 0; e < E; e++) begin
            s1_marg_row_c[e] = marg_q_b[s1_bank_r[e]];
            s1_snap_row_c[e] = snap_q_b[s1_bank_r[e]];
        end
    end

    always_comb begin
        int ln_g, da_g, db_g, vl_g;
        for (int e = 0; e < E; e++) begin
            for (int p = 0; p < P_C; p++) begin
                ln_g = int'(act_lane_id_r[p]);
                da_g = wrap_idx(int'(act_ca_r[p]) + int'(s1_sa_r[e]), L);
                db_g = wrap_idx(int'(act_cb_r[p]) + int'(s1_sb_r[e]), M_DIM);
                vl_g = ((da_g << 2) + (da_g << 1)) + db_g;
                g_vlane_c[e][p]   = LANE_W'(vl_g);
                g_mval_p2_c[e][p] = $signed(s1_snap_row_c[e][vl_g*Q_ACC +: Q_ACC]);
                g_mcur_c[e][p]    = $signed(s1_marg_row_c[e][vl_g*Q_ACC +: Q_ACC]);
                g_mval_p1_c[e][p] = (grp_r == '0) ? g_mcur_c[e][p] : g_mval_p2_c[e][p];
                g_cval_c[e][p]    = $signed(c2v_q_e[e][ln_g*Q_MSG +: Q_MSG]);
            end
        end
    end

    // Active color / group ROM decode (K_col=2, P_C=40)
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
                act_lane_id_c[p]  = COL_R0_LANE[base_r0 + p];
                act_ca_c[p]       = COL_R0_CA[base_r0 + p];
                act_cb_c[p]       = COL_R0_CB[base_r0 + p];
                act_lane_vld_c[p] = COL_R0_VLD[base_r0 + p];
            end else begin
                act_lane_id_c[p]  = COL_MID_LANE[base_mid + p];
                act_ca_c[p]       = COL_MID_CA[base_mid + p];
                act_cb_c[p]       = COL_MID_CB[base_mid + p];
                act_lane_vld_c[p] = COL_MID_VLD[base_mid + p];
            end
        end
    end

    // Active P_C check-node engine state
    logic [Q_MSG-2:0] min1_r [0:P_C-1];
    logic [Q_MSG-2:0] min2_r [0:P_C-1];
    logic [DEG_W-1:0] idx1_r [0:P_C-1];
    logic [P_C-1:0]   ps_r;

    // GATH registers (Stage 1 -> Stage 2)
    logic [P_C-1:0]          g_vld_r;
    logic [LANE_W-1:0]       g_lane_r  [0:P_C-1];
    logic [LANE_W-1:0]       g_vlane_r [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] g_mval_r  [0:E-1][0:P_C-1]; // frozen snap_q
    logic signed [Q_ACC-1:0] g_mcur_r  [0:E-1][0:P_C-1]; // live marg_q
    logic signed [Q_MSG-1:0] g_cval_r  [0:E-1][0:P_C-1];
    logic [LANES*Q_ACC-1:0]  marg_hold_r [0:E-1];
    logic [LANES*Q_MSG-1:0]  c2v_hold_r  [0:E-1];
    logic [LANES*Q_ACC-1:0]  lam0_hold_r, lam_upd_r, lam_upd_row;
    logic [LANES*3-1:0]      gamma_hold_r;

    // EX registers (Stage 2 -> Stage 3)
    logic [P_C-1:0]          ex_vld_r;
    logic [LANE_W-1:0]       ex_lane_r  [0:P_C-1];
    logic [LANE_W-1:0]       ex_vlane_r [0:E-1][0:P_C-1];
    logic signed [Q_MSG-1:0] ex_nc_c    [0:E-1][0:P_C-1], ex_nc_r  [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] ex_upd_c   [0:E-1][0:P_C-1], ex_upd_r [0:E-1][0:P_C-1];
    logic [LANES*Q_ACC-1:0]  ex_marg_hold_r [0:E-1];
    logic [LANES*Q_MSG-1:0]  ex_c2v_hold_r  [0:E-1];

    // WB registers (Stage 3 -> Stage 4)
    logic [LANES*Q_ACC-1:0]  marg_next_row [0:E-1], marg_wb_r [0:E-1];
    logic [LANES*Q_MSG-1:0]  c2v_next_row  [0:E-1], c2v_wb_r  [0:E-1];

    // ------------------------------------------------------------------------
    // SRAM read controls
    // ------------------------------------------------------------------------
    always_comb begin
        lam0_re_i     = 1'b0;
        lam_re_i      = 1'b0;
        gamma_re_i    = 1'b0;
        lam0_raddr_i  = init_idx_r;
        lam_raddr_i   = init_idx_r;
        gamma_raddr_i = init_idx_r;
        marg_re_b     = '0;
        snap_re_b     = '0;
        c2v_re_e      = '0;
        for (int b = 0; b < B; b++) begin
            marg_raddr_b[b] = '0;
            snap_raddr_b[b] = '0;
        end
        for (int e = 0; e < E; e++) c2v_raddr_e[e] = rd_cidx_c;

        case (state_r)
            ST_IDLE: begin
                if (hard_re) begin
                    marg_re_b[pat_to_bank(hard_pat_addr)]    = 1'b1;
                    marg_raddr_b[pat_to_bank(hard_pat_addr)] = pat_to_row(hard_pat_addr);
                end
            end
            ST_INIT_PIPE: begin
                if (!k_done_r) begin
                    lam0_re_i = 1'b1;
                    lam_re_i  = 1'b1;
                end
            end
            ST_P1_PIPE: begin
                if (!k_done_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_c[e]) begin
                            if (grp_r == '0) begin
                                marg_re_b[rd_bank_c[e]]    = 1'b1;
                                marg_raddr_b[rd_bank_c[e]] = rd_row_c[e];
                            end else begin
                                snap_re_b[rd_bank_c[e]]    = 1'b1;
                                snap_raddr_b[rd_bank_c[e]] = rd_row_c[e];
                            end
                            c2v_re_e[e] = 1'b1;
                        end
                    end
                end
            end
            ST_P2_PIPE: begin
                if (!k_done_r && !p2_hazard) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_c[e]) begin
                            marg_re_b[rd_bank_c[e]]    = 1'b1;
                            marg_raddr_b[rd_bank_c[e]] = rd_row_c[e];
                            snap_re_b[rd_bank_c[e]]    = 1'b1;
                            snap_raddr_b[rd_bank_c[e]] = rd_row_c[e];
                            c2v_re_e[e]                = 1'b1;
                        end
                    end
                end
            end
            ST_SYN_PIPE: begin
                if (!k_done_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_c[e]) begin
                            marg_re_b[rd_bank_c[e]]    = 1'b1;
                            marg_raddr_b[rd_bank_c[e]] = rd_row_c[e];
                        end
                    end
                end
            end
            ST_LU_RD: begin
                lam0_re_i  = 1'b1;
                gamma_re_i = 1'b1;
                marg_re_b[pat_to_bank(init_idx_r)]    = 1'b1;
                marg_raddr_b[pat_to_bank(init_idx_r)] = pat_to_row(init_idx_r);
            end
            default: ;
        endcase
    end

    // ------------------------------------------------------------------------
    // SRAM write controls
    // ------------------------------------------------------------------------
    always_comb begin
        logic [BANK_W-1:0] ib;
        logic [ROW_W-1:0]  ir;
        ib          = '0;
        ir          = '0;
        lam_we_i    = 1'b0;
        lam_waddr_i = init_s1_idx_r;
        lam_wdata_i = lam0_q;
        marg_we_b   = '0;
        snap_we_b   = '0;
        c2v_we_e    = '0;
        for (int b = 0; b < B; b++) begin
            marg_waddr_b[b] = '0;
            marg_wdata_b[b] = '0;
            snap_waddr_b[b] = '0;
            snap_wdata_b[b] = '0;
        end
        for (int e = 0; e < E; e++) begin
            c2v_waddr_e[e] = s4_cidx_r;
            c2v_wdata_e[e] = c2v_wb_r[e];
        end

        case (state_r)
            ST_INIT_PIPE: begin
                if (init_s1_vld_r) begin
                    ib = pat_to_bank(init_s1_idx_r);
                    ir = pat_to_row(init_s1_idx_r);
                    if (leg_r == 0) begin
                        lam_we_i         = 1'b1;
                        lam_wdata_i      = lam0_q;
                        marg_we_b[ib]    = 1'b1;
                        marg_waddr_b[ib] = ir;
                        marg_wdata_b[ib] = lam0_q;
                        snap_we_b[ib]    = 1'b1;
                        snap_waddr_b[ib] = ir;
                        snap_wdata_b[ib] = lam0_q;
                    end else begin
                        marg_we_b[ib]    = 1'b1;
                        marg_waddr_b[ib] = ir;
                        marg_wdata_b[ib] = lam_q;
                        snap_we_b[ib]    = 1'b1;
                        snap_waddr_b[ib] = ir;
                        snap_wdata_b[ib] = lam_q;
                    end
                    if (int'(init_s1_idx_r) < C2V_DEP) begin
                        for (int e = 0; e < E; e++) begin
                            c2v_we_e[e]    = 1'b1;
                            c2v_waddr_e[e] = init_s1_idx_r[CYC_W-1:0];
                            c2v_wdata_e[e] = '0;
                        end
                    end
                end
            end
            // Zero-cycle snap fill piggybacked on ST_P1_PIPE reads when grp_r == 0!
            ST_P1_PIPE: begin
                if (s1_vld_r && (grp_r == '0)) begin
                    for (int e = 0; e < E; e++) begin
                        if (s1_evld_r[e]) begin
                            snap_we_b[s1_bank_r[e]]    = 1'b1;
                            snap_waddr_b[s1_bank_r[e]] = s1_row_r[e];
                            snap_wdata_b[s1_bank_r[e]] = s1_marg_row_c[e];
                        end
                    end
                end
            end
            ST_P2_PIPE: begin
                if (s4_vld_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (s4_evld_r[e]) begin
                            c2v_we_e[e]                 = 1'b1;
                            c2v_waddr_e[e]              = s4_cidx_r;
                            c2v_wdata_e[e]              = c2v_wb_r[e];
                            marg_we_b[s4_bank_r[e]]     = 1'b1;
                            marg_waddr_b[s4_bank_r[e]]  = s4_row_r[e];
                            marg_wdata_b[s4_bank_r[e]]  = marg_wb_r[e];
                        end
                    end
                end
            end
            ST_LU_WB: begin
                lam_we_i    = 1'b1;
                lam_waddr_i = init_idx_r;
                lam_wdata_i = lam_upd_r;
            end
            default: ;
        endcase
    end

    // ------------------------------------------------------------------------
    // Stage 2: Check-node EX datapath (E=6 entries/cycle into P_C=40 engines)
    // ------------------------------------------------------------------------
    logic [Q_MSG-2:0] next_min1 [0:P_C-1];
    logic [Q_MSG-2:0] next_min2 [0:P_C-1];
    logic [DEG_W-1:0] next_idx1 [0:P_C-1];
    logic [P_C-1:0]   next_ps;
    logic [LANES-1:0] next_syn_par;

    always_comb begin
        int p, e, ca, cb, da, db, lane, vlane;
        logic signed [Q_ACC:0] m_ext, mc_ext, c_ext, diff_mc, nc_ext, upd_ext;
        logic signed [Q_MSG-1:0] v_n, nc_n;
        logic [Q_MSG-2:0] mg_n, m1s_n, m2s_n, mag_n;
        logic [Q_ACC-1:0] upd_clamped;
        logic sg;

        next_ps      = ps_r;
        next_syn_par = syn_par_r;
        m_ext = '0; mc_ext = '0; c_ext = '0; diff_mc = '0; nc_ext = '0; upd_ext = '0;
        v_n = '0; nc_n = '0; mg_n = '0; m1s_n = '0; m2s_n = '0; mag_n = '0;
        upd_clamped = '0; sg = 1'b0;
        lane = 0; da = 0; db = 0; vlane = 0;

        for (p = 0; p < P_C; p++) begin
            next_min1[p] = min1_r[p];
            next_min2[p] = min2_r[p];
            next_idx1[p] = idx1_r[p];
            for (e = 0; e < E; e++) begin
                ex_nc_c[e][p]  = '0;
                ex_upd_c[e][p] = '0;
                if (g_vld_r[p] && s2_evld_r[e]) begin
                    m_ext   = {g_mval_r[e][p][Q_ACC-1], g_mval_r[e][p]};
                    c_ext   = {{(Q_ACC+1-Q_MSG){g_cval_r[e][p][Q_MSG-1]}}, g_cval_r[e][p]};
                    diff_mc = m_ext - c_ext;

                    if (diff_mc > (Q_ACC+1)'(MSG_MAX))       v_n = Q_MSG'(MSG_MAX);
                    else if (diff_mc < -(Q_ACC+1)'(MSG_MAX)) v_n = Q_MSG'(-MSG_MAX);
                    else                                     v_n = diff_mc[Q_MSG-1:0];

                    sg   = v_n[Q_MSG-1];
                    mg_n = sg ? (Q_MSG-1)'(-$signed({v_n[Q_MSG-1], v_n})) : v_n[Q_MSG-2:0];

                    // Pass 1 running min1/min2/idx1/ps across all E=6 entries
                    next_ps[p] = next_ps[p] ^ sg;
                    if (mg_n < next_min1[p]) begin
                        next_min2[p] = next_min1[p];
                        next_min1[p] = mg_n;
                        next_idx1[p] = s2_k_r[e];
                    end else if (mg_n < next_min2[p]) begin
                        next_min2[p] = mg_n;
                    end

                    // Pass 2 Jacobi-within-color delta update (alpha = 0.75)
                    m1s_n = (min1_r[p] >> 1) + (min1_r[p] >> 2);
                    m2s_n = (min2_r[p] >> 1) + (min2_r[p] >> 2);
                    mag_n = (s2_k_r[e] == idx1_r[p]) ? m2s_n : m1s_n;
                    nc_n  = (ps_r[p] ^ sg) ? -$signed({1'b0, mag_n}) : $signed({1'b0, mag_n});
                    ex_nc_c[e][p] = nc_n;

                    mc_ext  = {g_mcur_r[e][p][Q_ACC-1], g_mcur_r[e][p]};
                    nc_ext  = {{(Q_ACC+1-Q_MSG){nc_n[Q_MSG-1]}}, nc_n};
                    upd_ext = mc_ext + (nc_ext - c_ext);
                    if (upd_ext > (Q_ACC+1)'(ACC_MAX))
                        upd_clamped = Q_ACC'(ACC_MAX);
                    else if (upd_ext < -(Q_ACC+1)'(1 << (Q_ACC - 1)))
                        upd_clamped = Q_ACC'(-(1 << (Q_ACC - 1)));
                    else
                        upd_clamped = upd_ext[Q_ACC-1:0];
                    ex_upd_c[e][p] = upd_clamped;
                end
            end
        end

        // Exact E=6 GF(2) residual syndrome check (75 cycles across all 13 rounds!)
        for (e = 0; e < E; e++) begin
            if (s1_evld_r[e]) begin
                for (ca = 0; ca < L; ca++) begin
                    for (cb = 0; cb < M_DIM; cb++) begin
                        lane  = ca * M_DIM + cb;
                        da    = wrap_idx(ca + int'(s1_sa_r[e]), L);
                        db    = wrap_idx(cb + int'(s1_sb_r[e]), M_DIM);
                        vlane = ((da << 2) + (da << 1)) + db;
                        next_syn_par[lane] = next_syn_par[lane] ^ s1_marg_row_c[e][vlane*Q_ACC + (Q_ACC - 1)];
                    end
                end
            end
        end
    end

    // Stage 3: Conflict-free parallel OR-tree scatter (E=6 independent slot banks)
    always_comb begin
        int e, j, p;
        logic             hit_c, hit_m;
        logic [Q_MSG-1:0] or_c;
        logic [Q_ACC-1:0] or_m;
        for (e = 0; e < E; e++) begin
            c2v_next_row[e]  = '0;
            marg_next_row[e] = '0;
            for (j = 0; j < LANES; j++) begin
                hit_c = 1'b0; hit_m = 1'b0;
                or_c  = '0;   or_m  = '0;
                for (p = 0; p < P_C; p++) begin
                    if (ex_vld_r[p] && (int'(ex_lane_r[p]) == j)) begin
                        hit_c = 1'b1;
                        or_c  = or_c | ex_nc_r[e][p];
                    end
                    if (ex_vld_r[p] && (int'(ex_vlane_r[e][p]) == j)) begin
                        hit_m = 1'b1;
                        or_m  = or_m | ex_upd_r[e][p];
                    end
                end
                c2v_next_row[e][j*Q_MSG +: Q_MSG]  = hit_c ? or_c : ex_c2v_hold_r[e][j*Q_MSG +: Q_MSG];
                marg_next_row[e][j*Q_ACC +: Q_ACC] = hit_m ? or_m : ex_marg_hold_r[e][j*Q_ACC +: Q_ACC];
            end
        end
    end

    // Relay leg update (registered 4-stage sequence; rare restarts)
    always_comb begin
        int j;
        logic signed [Q_ACC:0]   mv_n, l0_n, diff_n, gd_n;
        logic signed [Q_ACC+1:0] sum_n;
        logic [3:0] gs;
        lam_upd_row = '0;
        mv_n = '0; l0_n = '0; diff_n = '0; gd_n = '0; sum_n = '0; gs = '0;
        for (j = 0; j < LANES; j++) begin
            mv_n   = {marg_hold_r[0][j*Q_ACC + Q_ACC - 1], marg_hold_r[0][j*Q_ACC +: Q_ACC]};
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

    // Init ps slice from syn_buf[phys_syn_rnd]
    logic [P_C-1:0] init_ps_slice;
    always_comb begin
        for (int p = 0; p < P_C; p++)
            init_ps_slice[p] = act_lane_vld_c[p] ? syn_buf[phys_syn_rnd][act_lane_id_c[p]] : 1'b0;
    end

    // ------------------------------------------------------------------------
    // Check-node engine register updates
    // ------------------------------------------------------------------------
    genvar gp;
    generate
        for (gp = 0; gp < P_C; gp++) begin : gen_chk_regs
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    min1_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gp] <= '0;
                end else if (load_ps_r && (state_r == ST_P1_PIPE)) begin
                    min1_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[gp] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[gp] <= '0;
                end else if ((state_r == ST_P1_PIPE) && s2_vld_r) begin
                    min1_r[gp] <= next_min1[gp];
                    min2_r[gp] <= next_min2[gp];
                    idx1_r[gp] <= next_idx1[gp];
                end
            end
        end
        for (ge = 0; ge < E; ge++) begin : gen_pipe_e
            for (gp = 0; gp < P_C; gp++) begin : gen_pipe_p
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        g_vlane_r[ge][gp]  <= '0;
                        g_mval_r[ge][gp]   <= '0;
                        g_mcur_r[ge][gp]   <= '0;
                        g_cval_r[ge][gp]   <= '0;
                        ex_vlane_r[ge][gp] <= '0;
                        ex_nc_r[ge][gp]    <= '0;
                        ex_upd_r[ge][gp]   <= '0;
                    end else begin
                        if ((state_r == ST_P1_PIPE) && s1_vld_r) begin
                            g_vlane_r[ge][gp] <= g_vlane_c[ge][gp];
                            g_mval_r[ge][gp]  <= g_mval_p1_c[ge][gp];
                            g_cval_r[ge][gp]  <= g_cval_c[ge][gp];
                        end else if ((state_r == ST_P2_PIPE) && s1_vld_r) begin
                            g_vlane_r[ge][gp] <= g_vlane_c[ge][gp];
                            g_mval_r[ge][gp]  <= g_mval_p2_c[ge][gp];
                            g_mcur_r[ge][gp]  <= g_mcur_c[ge][gp];
                            g_cval_r[ge][gp]  <= g_cval_c[ge][gp];
                        end
                        if ((state_r == ST_P2_PIPE) && s2_vld_r) begin
                            ex_nc_r[ge][gp]    <= ex_nc_c[ge][gp];
                            ex_upd_r[ge][gp]   <= ex_upd_c[ge][gp];
                            ex_vlane_r[ge][gp] <= g_vlane_r[ge][gp];
                        end
                    end
                end
            end
        end
    endgenerate

    // ------------------------------------------------------------------------
    // Main sequential FSM
    // ------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_r       <= ST_IDLE;
            leg_r         <= 0;
            it_r          <= 0;
            tot_it_r      <= 0;
            rnd_r         <= '0;
            col_r         <= '0;
            grp_r         <= '0;
            t_r           <= '0;
            k_done_r      <= 1'b0;
            init_idx_r    <= '0;
            init_s1_idx_r <= '0;
            init_s1_vld_r <= 1'b0;
            s1_vld_r      <= 1'b0;
            s2_vld_r      <= 1'b0;
            s3_vld_r      <= 1'b0;
            s4_vld_r      <= 1'b0;
            s1_cidx_r     <= '0;
            s2_cidx_r     <= '0;
            s3_cidx_r     <= '0;
            s4_cidx_r     <= '0;
            s1_evld_r     <= '0;
            s2_evld_r     <= '0;
            s3_evld_r     <= '0;
            s4_evld_r     <= '0;
            ps_r          <= '0;
            load_ps_r     <= 1'b0;
            syn_par_r     <= '0;
            syn_ok_r      <= 1'b1;
            cyc_r         <= 32'd0;
            g_vld_r       <= '0;
            ex_vld_r      <= '0;
            lam0_hold_r   <= '0;
            lam_upd_r     <= '0;
            gamma_hold_r  <= '0;
            done          <= 1'b0;
            converged     <= 1'b0;
            total_iters   <= 8'd0;
            final_leg     <= 3'd0;
            cycle_count   <= 32'd0;
            for (int e = 0; e < E; e++) begin
                s1_pat_r[e]       <= '0; s2_pat_r[e]  <= '0; s3_pat_r[e]  <= '0; s4_pat_r[e]  <= '0;
                s1_bank_r[e]      <= '0; s2_bank_r[e] <= '0; s3_bank_r[e] <= '0; s4_bank_r[e] <= '0;
                s1_row_r[e]       <= '0; s2_row_r[e]  <= '0; s3_row_r[e]  <= '0; s4_row_r[e]  <= '0;
                s1_k_r[e]         <= '0; s2_k_r[e]    <= '0;
                s1_sa_r[e]        <= '0; s1_sb_r[e]   <= '0;
                marg_hold_r[e]    <= '0; c2v_hold_r[e]    <= '0;
                ex_marg_hold_r[e] <= '0; ex_c2v_hold_r[e] <= '0;
                marg_wb_r[e]      <= '0; c2v_wb_r[e]      <= '0;

            end
            for (int p = 0; p < P_C; p++) begin
                act_lane_id_r[p]  <= '0; act_ca_r[p] <= '0; act_cb_r[p] <= '0;
                act_lane_vld_r[p] <= 1'b0;
                g_lane_r[p]       <= '0; ex_lane_r[p] <= '0;
            end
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

                // II=1 init: 122 cycles (lam0/lam -> marg[9] & snap[9] + clear c2v[6] in parallel!)
                ST_INIT_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (!k_done_r) begin
                        init_s1_vld_r <= 1'b1;
                        init_s1_idx_r <= init_idx_r;
                        if (int'(init_idx_r) + 1 >= NUM_PAT) k_done_r <= 1'b1;
                        else init_idx_r <= init_idx_r + PAT_W'(1);
                    end else begin
                        init_s1_vld_r <= 1'b0;
                        if (!init_s1_vld_r) begin
                            init_idx_r <= '0;
                            k_done_r   <= 1'b0;
                            it_r       <= 0;
                            rnd_r      <= '0;
                            col_r      <= '0;
                            grp_r      <= '0;
                            t_r        <= '0;
                            s1_vld_r   <= 1'b0;
                            s2_vld_r   <= 1'b0;
                            load_ps_r  <= 1'b1;
                            state_r    <= ST_P1_PIPE;
                        end
                    end
                end

                // II=1 Pass 1: E=6 entries/cycle -> P_C=40 engines (0 hazards + free snap fill!)
                ST_P1_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;

                    // Stage 2: EX
                    if (s2_vld_r) ps_r <= next_ps;

                    // Stage 1: GATH
                    s2_vld_r  <= s1_vld_r;
                    s2_evld_r <= s1_evld_r;
                    s2_cidx_r <= s1_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s2_k_r[e]    <= s1_k_r[e];
                        s2_pat_r[e]  <= s1_pat_r[e];
                        s2_bank_r[e] <= s1_bank_r[e];
                        s2_row_r[e]  <= s1_row_r[e];
                    end
                    if (s1_vld_r) begin
                        g_vld_r <= act_lane_vld_r;
                        for (int p = 0; p < P_C; p++) begin
                            g_lane_r[p] <= act_lane_id_r[p];
                        end
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 0: RD issue
                    if (!k_done_r) begin
                        s1_vld_r  <= 1'b1;
                        s1_cidx_r <= rd_cidx_c;
                        s1_evld_r <= rd_vld_c;
                        for (int e = 0; e < E; e++) begin
                            s1_pat_r[e]  <= rd_pat_c[e];
                            s1_bank_r[e] <= rd_bank_c[e];
                            s1_row_r[e]  <= rd_row_c[e];
                            s1_k_r[e]    <= rd_k_c[e];
                            s1_sa_r[e]   <= rd_sa_c[e];
                            s1_sb_r[e]   <= rd_sb_c[e];
                        end
                        for (int p = 0; p < P_C; p++) begin
                            act_lane_id_r[p]  <= act_lane_id_c[p];
                            act_ca_r[p]       <= act_ca_c[p];
                            act_cb_r[p]       <= act_cb_c[p];
                            act_lane_vld_r[p] <= act_lane_vld_c[p];
                        end
                        if (t_r + 4'd1 == E6_R_LEN[sched_rnd]) k_done_r <= 1'b1;
                        else t_r <= t_r + 4'd1;
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r && !s2_vld_r) begin
                            t_r      <= '0;
                            k_done_r <= 1'b0;
                            s3_vld_r <= 1'b0;
                            s4_vld_r <= 1'b0;
                            ex_vld_r <= '0;
                            state_r  <= ST_P2_PIPE;
                        end
                    end
                end

                // II=1 Pass 2: 5-stage pipeline RD -> GATH -> EX -> SCAT -> WB (E=6, B=9)
                ST_P2_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;

                    // Stage 3: SCAT -> WB regs
                    s4_vld_r  <= s3_vld_r;
                    s4_evld_r <= s3_evld_r;
                    s4_cidx_r <= s3_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s4_pat_r[e]  <= s3_pat_r[e];
                        s4_bank_r[e] <= s3_bank_r[e];
                        s4_row_r[e]  <= s3_row_r[e];
                        if (s3_vld_r && s3_evld_r[e]) begin
                            marg_wb_r[e] <= marg_next_row[e];
                            c2v_wb_r[e]  <= c2v_next_row[e];
                        end
                    end

                    // Stage 2: EX -> EX regs
                    s3_vld_r  <= s2_vld_r;
                    s3_evld_r <= s2_evld_r;
                    s3_cidx_r <= s2_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s3_pat_r[e]  <= s2_pat_r[e];
                        s3_bank_r[e] <= s2_bank_r[e];
                        s3_row_r[e]  <= s2_row_r[e];
                    end
                    if (s2_vld_r) begin
                        ex_vld_r <= g_vld_r;
                        for (int p = 0; p < P_C; p++) ex_lane_r[p] <= g_lane_r[p];
                        for (int e = 0; e < E; e++) begin
                            ex_marg_hold_r[e] <= marg_hold_r[e];
                            ex_c2v_hold_r[e]  <= c2v_hold_r[e];

                        end
                    end else begin
                        ex_vld_r <= '0;
                    end

                    // Stage 1: GATH
                    s2_vld_r  <= s1_vld_r;
                    s2_evld_r <= s1_evld_r;
                    s2_cidx_r <= s1_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s2_k_r[e]    <= s1_k_r[e];
                        s2_pat_r[e]  <= s1_pat_r[e];
                        s2_bank_r[e] <= s1_bank_r[e];
                        s2_row_r[e]  <= s1_row_r[e];
                    end
                    if (s1_vld_r) begin
                        g_vld_r <= act_lane_vld_r;
                        for (int e = 0; e < E; e++) begin
                            marg_hold_r[e] <= s1_marg_row_c[e];
                            c2v_hold_r[e]  <= c2v_q_e[e];
                        end
                        for (int p = 0; p < P_C; p++) begin
                            g_lane_r[p] <= act_lane_id_r[p];
                        end
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 0: RD issue (stall on exact pat_id RAW hazard)
                    if (!k_done_r) begin
                        if (!p2_hazard) begin
                            s1_vld_r  <= 1'b1;
                            s1_cidx_r <= rd_cidx_c;
                            s1_evld_r <= rd_vld_c;
                            for (int e = 0; e < E; e++) begin
                                s1_pat_r[e]  <= rd_pat_c[e];
                                s1_bank_r[e] <= rd_bank_c[e];
                                s1_row_r[e]  <= rd_row_c[e];
                                s1_k_r[e]    <= rd_k_c[e];
                                s1_sa_r[e]   <= rd_sa_c[e];
                                s1_sb_r[e]   <= rd_sb_c[e];
                            end
                            for (int p = 0; p < P_C; p++) begin
                                act_lane_id_r[p]  <= act_lane_id_c[p];
                                act_ca_r[p]       <= act_ca_c[p];
                                act_cb_r[p]       <= act_cb_c[p];
                                act_lane_vld_r[p] <= act_lane_vld_c[p];
                            end
                            if (t_r + 4'd1 == E6_R_LEN[sched_rnd]) k_done_r <= 1'b1;
                            else t_r <= t_r + 4'd1;
                        end else begin
                            s1_vld_r <= 1'b0;
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r && !s2_vld_r && !s3_vld_r && !s4_vld_r) begin
                            t_r      <= '0;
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

                // II=1 E=6 Syndrome check: 75 cycles across all 13 rounds!
                ST_SYN_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (s1_vld_r) syn_par_r <= next_syn_par;
                    if (!k_done_r) begin
                        s1_vld_r  <= 1'b1;
                        s1_evld_r <= rd_vld_c;
                        for (int e = 0; e < E; e++) begin
                            s1_bank_r[e] <= rd_bank_c[e];
                            s1_sa_r[e]   <= rd_sa_c[e];
                            s1_sb_r[e]   <= rd_sb_c[e];
                        end
                        if (t_r + 4'd1 == E6_R_LEN[sched_rnd]) k_done_r <= 1'b1;
                        else t_r <= t_r + 4'd1;
                    end else begin
                        s1_vld_r <= 1'b0;
                        if (!s1_vld_r) begin
                            t_r      <= '0;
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
                    marg_hold_r[0] <= marg_q_b[pat_to_bank(init_idx_r)];
                    lam0_hold_r    <= lam0_q;
                    gamma_hold_r   <= gamma_q;
                    state_r        <= ST_LU_EX;
                end
                ST_LU_EX: begin
                    cyc_r     <= cyc_r + 32'd1;
                    lam_upd_r <= lam_upd_row;
                    state_r   <= ST_LU_WB;
                end
                ST_LU_WB: begin
                    cyc_r <= cyc_r + 32'd1;
                    if (int'(init_idx_r) + 1 >= NUM_PAT) begin
                        leg_r         <= leg_r + 1;
                        init_idx_r    <= '0;
                        init_s1_vld_r <= 1'b0;
                        k_done_r      <= 1'b0;
                        state_r       <= ST_INIT_PIPE;
                    end else begin
                        init_idx_r <= init_idx_r + PAT_W'(1);
                        state_r    <= ST_LU_RD;
                    end
                end

                ST_DONE: begin
                    total_iters <= 8'(tot_it_r);
                    final_leg   <= 3'(leg_r);
                    cycle_count <= cyc_r;
                    done        <= 1'b1;
                    state_r     <= ST_IDLE;
                end

                default: state_r <= ST_IDLE;
            endcase
        end
    end

endmodule