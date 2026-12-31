// ============================================================================ | Q_ACC=7 (int5.1.7)
// orbit_core_v4.sv
// ORBIT v4.0 — E=3, B=5 (pat_id % 9) BANKED, K_col=2, II=1, ASIC-PORTABLE,
// ZERO-CYCLE marg_snap + PIPELINED EX->SCAT->WB OR-TREE SCATTER.
//
// BB144 ([[144,12,12]]):
//   - 13 rounds -> 147 packed cycles/pass (vs 426 @ E=1 = 5.68x speedup!)
//   - Zero pat_id collisions & zero bank collisions within every packed cycle
//   - Zero vendor primitives (generic orbit_sram_sdp wrappers, 0 DSPs)
//   - Same top-level ports as orbit_core_v3_2.sv
// ============================================================================
module orbit_core_v5_9_sp2 #(
    parameter int Q_MSG           = 5,
    parameter int Q_ACC           = 7,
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

    // 2-Shot C-Slow slot select for host load/read ports (0 or 1)
    input  logic        slot_sel,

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
    output logic [1:0]  converged_slot,
    output logic [7:0]  total_iters_s0,
    output logic [7:0]  total_iters_s1,
    output logic [2:0]  final_leg_s0,
    output logic [2:0]  final_leg_s1,
    output logic [31:0] cycle_count
);

    `include "orbit_full_rom_144.svh"
    `include "orbit_color_k2_144.svh"
    // --- Inlined from orbit_e3_b5_sched_144_cslow.svh (Held-Karp C=2: 114->2 stalls/iter) ---
// C=2 C-Slow optimal row permutation (Held-Karp DP): 2 adj stalls/iter (vs 16 unopt, 114 1-shot W=3)
// v5 W=3-optimal row permutation (1205 -> 231 P2 stalls/iter, -80.8% vs v4_e3_pf) + distributed ROM attr
// Auto-generated conflict-free E=3, B=5 (pat_id % 5) packed schedule ROM for BB144
// 13 rounds -> 147 packed cycles/pass (vs 426 @ E=1 = 2.90x speedup!)
// Max bank depth = 25 (marg/snap banks), c2v slot-bank depth = 147
// Verified: 426/426 entries, 0 pat_id collisions, 0 bank collisions.
localparam int E3_E        = 3;
localparam int E3_B        = 5;
localparam int E3_TOT_CYC  = 147;
localparam int E3_BANK_DEP = 25;
localparam int E3_BANK_W   = 3;
localparam int E3_ROW_W    = 5;
localparam int E3_CYC_W    = 8;
(* rom_style = "distributed" *) localparam logic [7:0] E3_R_START [0:12] = '{
    8'd0, 8'd6, 8'd18, 8'd30, 8'd42, 8'd54, 8'd66, 8'd78, 8'd90, 8'd102, 8'd114, 8'd126, 8'd138
};
(* rom_style = "distributed" *) localparam logic [3:0] E3_R_LEN [0:12] = '{
    4'd6, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd9
};
(* rom_style = "distributed" *) localparam logic [8:0] E3_ENT [0:440] = '{
    9'd2, 9'd4, 9'd7, 9'd9, 9'd10, 9'd12, 9'd0, 9'd5, 9'd3, 9'd15, 9'd0, 9'd0, 9'd11, 9'd13, 9'd14, 9'd1, 9'd6, 9'd8,
    9'd37, 9'd40, 9'd31, 9'd16, 9'd23, 9'd17, 9'd32, 9'd38, 9'd41, 9'd21, 9'd24, 9'd18, 9'd43, 9'd33, 9'd39, 9'd22, 9'd19, 9'd25,
    9'd35, 9'd29, 9'd20, 9'd42, 9'd44, 9'd45, 9'd49, 9'd50, 9'd0, 9'd36, 9'd28, 9'd30, 9'd46, 9'd47, 9'd48, 9'd34, 9'd26, 9'd27,
    9'd78, 9'd68, 9'd74, 9'd56, 9'd58, 9'd52, 9'd67, 9'd73, 9'd76, 9'd57, 9'd59, 9'd53, 9'd72, 9'd75, 9'd66, 9'd84, 9'd85, 9'd0,
    9'd62, 9'd64, 9'd71, 9'd77, 9'd79, 9'd80, 9'd69, 9'd54, 9'd60, 9'd81, 9'd82, 9'd83, 9'd55, 9'd63, 9'd65, 9'd70, 9'd51, 9'd61,
    9'd107, 9'd110, 9'd101, 9'd91, 9'd93, 9'd87, 9'd113, 9'd103, 9'd109, 9'd116, 9'd117, 9'd118, 9'd119, 9'd120, 9'd0, 9'd97, 9'd99, 9'd106,
    9'd92, 9'd94, 9'd88, 9'd102, 9'd108, 9'd111, 9'd90, 9'd98, 9'd100, 9'd104, 9'd89, 9'd95, 9'd112, 9'd114, 9'd115, 9'd105, 9'd86, 9'd96,
    9'd139, 9'd124, 9'd130, 9'd125, 9'd133, 9'd135, 9'd147, 9'd149, 9'd150, 9'd140, 9'd121, 9'd131, 9'd154, 9'd155, 9'd0, 9'd148, 9'd138, 9'd144,
    9'd127, 9'd129, 9'd123, 9'd137, 9'd143, 9'd146, 9'd151, 9'd152, 9'd153, 9'd132, 9'd134, 9'd141, 9'd126, 9'd128, 9'd122, 9'd142, 9'd145, 9'd136,
    9'd183, 9'd173, 9'd179, 9'd161, 9'd163, 9'd157, 9'd167, 9'd169, 9'd176, 9'd186, 9'd187, 9'd188, 9'd162, 9'd164, 9'd158, 9'd177, 9'd180, 9'd171,
    9'd189, 9'd190, 9'd0, 9'd175, 9'd156, 9'd166, 9'd182, 9'd184, 9'd185, 9'd174, 9'd159, 9'd165, 9'd160, 9'd168, 9'd170, 9'd172, 9'd178, 9'd181,
    9'd218, 9'd208, 9'd214, 9'd224, 9'd225, 9'd0, 9'd196, 9'd198, 9'd192, 9'd202, 9'd204, 9'd211, 9'd217, 9'd219, 9'd220, 9'd209, 9'd194, 9'd200,
    9'd195, 9'd203, 9'd205, 9'd210, 9'd191, 9'd201, 9'd221, 9'd222, 9'd223, 9'd212, 9'd215, 9'd206, 9'd197, 9'd199, 9'd193, 9'd207, 9'd213, 9'd216,
    9'd244, 9'd229, 9'd235, 9'd252, 9'd254, 9'd255, 9'd245, 9'd226, 9'd236, 9'd230, 9'd238, 9'd240, 9'd253, 9'd243, 9'd249, 9'd232, 9'd234, 9'd228,
    9'd237, 9'd239, 9'd246, 9'd259, 9'd260, 9'd0, 9'd256, 9'd257, 9'd258, 9'd242, 9'd248, 9'd251, 9'd231, 9'd233, 9'd227, 9'd247, 9'd250, 9'd241,
    9'd272, 9'd274, 9'd281, 9'd291, 9'd292, 9'd293, 9'd279, 9'd264, 9'd270, 9'd287, 9'd289, 9'd290, 9'd265, 9'd273, 9'd275, 9'd280, 9'd261, 9'd271,
    9'd294, 9'd295, 9'd0, 9'd282, 9'd285, 9'd276, 9'd266, 9'd268, 9'd262, 9'd277, 9'd283, 9'd286, 9'd267, 9'd269, 9'd263, 9'd288, 9'd278, 9'd284,
    9'd317, 9'd320, 9'd311, 9'd301, 9'd303, 9'd297, 9'd307, 9'd309, 9'd316, 9'd302, 9'd304, 9'd298, 9'd312, 9'd318, 9'd321, 9'd300, 9'd308, 9'd310,
    9'd329, 9'd330, 9'd0, 9'd323, 9'd313, 9'd319, 9'd326, 9'd327, 9'd328, 9'd314, 9'd299, 9'd305, 9'd322, 9'd324, 9'd325, 9'd315, 9'd296, 9'd306,
    9'd342, 9'd344, 9'd351, 9'd357, 9'd359, 9'd360, 9'd349, 9'd334, 9'd340, 9'd335, 9'd343, 9'd345, 9'd350, 9'd331, 9'd341, 9'd361, 9'd362, 9'd363,
    9'd347, 9'd353, 9'd356, 9'd337, 9'd339, 9'd333, 9'd364, 9'd365, 9'd0, 9'd352, 9'd355, 9'd346, 9'd336, 9'd338, 9'd332, 9'd358, 9'd348, 9'd354,
    9'd387, 9'd390, 9'd381, 9'd371, 9'd373, 9'd367, 9'd382, 9'd388, 9'd391, 9'd370, 9'd378, 9'd380, 9'd384, 9'd369, 9'd375, 9'd396, 9'd397, 9'd398,
    9'd393, 9'd383, 9'd389, 9'd372, 9'd374, 9'd368, 9'd399, 9'd400, 9'd0, 9'd377, 9'd379, 9'd386, 9'd392, 9'd394, 9'd395, 9'd385, 9'd366, 9'd376,
    9'd419, 9'd423, 9'd410, 9'd401, 9'd406, 9'd402, 9'd420, 9'd412, 9'd415, 9'd425, 9'd0, 9'd0, 9'd413, 9'd416, 9'd422, 9'd405, 9'd404, 9'd407,
    9'd417, 9'd408, 9'd403, 9'd418, 9'd409, 9'd414, 9'd421, 9'd424, 9'd411
};
(* rom_style = "distributed" *) localparam logic [5:0] E3_K [0:440] = '{
    6'd2, 6'd4, 6'd7, 6'd9, 6'd10, 6'd12, 6'd0, 6'd5, 6'd3, 6'd15, 6'd0, 6'd0, 6'd11, 6'd13, 6'd14, 6'd1, 6'd6, 6'd8,
    6'd21, 6'd24, 6'd15, 6'd0, 6'd7, 6'd1, 6'd16, 6'd22, 6'd25, 6'd5, 6'd8, 6'd2, 6'd27, 6'd17, 6'd23, 6'd6, 6'd3, 6'd9,
    6'd19, 6'd13, 6'd4, 6'd26, 6'd28, 6'd29, 6'd33, 6'd34, 6'd0, 6'd20, 6'd12, 6'd14, 6'd30, 6'd31, 6'd32, 6'd18, 6'd10, 6'd11,
    6'd27, 6'd17, 6'd23, 6'd5, 6'd7, 6'd1, 6'd16, 6'd22, 6'd25, 6'd6, 6'd8, 6'd2, 6'd21, 6'd24, 6'd15, 6'd33, 6'd34, 6'd0,
    6'd11, 6'd13, 6'd20, 6'd26, 6'd28, 6'd29, 6'd18, 6'd3, 6'd9, 6'd30, 6'd31, 6'd32, 6'd4, 6'd12, 6'd14, 6'd19, 6'd0, 6'd10,
    6'd21, 6'd24, 6'd15, 6'd5, 6'd7, 6'd1, 6'd27, 6'd17, 6'd23, 6'd30, 6'd31, 6'd32, 6'd33, 6'd34, 6'd0, 6'd11, 6'd13, 6'd20,
    6'd6, 6'd8, 6'd2, 6'd16, 6'd22, 6'd25, 6'd4, 6'd12, 6'd14, 6'd18, 6'd3, 6'd9, 6'd26, 6'd28, 6'd29, 6'd19, 6'd0, 6'd10,
    6'd18, 6'd3, 6'd9, 6'd4, 6'd12, 6'd14, 6'd26, 6'd28, 6'd29, 6'd19, 6'd0, 6'd10, 6'd33, 6'd34, 6'd0, 6'd27, 6'd17, 6'd23,
    6'd6, 6'd8, 6'd2, 6'd16, 6'd22, 6'd25, 6'd30, 6'd31, 6'd32, 6'd11, 6'd13, 6'd20, 6'd5, 6'd7, 6'd1, 6'd21, 6'd24, 6'd15,
    6'd27, 6'd17, 6'd23, 6'd5, 6'd7, 6'd1, 6'd11, 6'd13, 6'd20, 6'd30, 6'd31, 6'd32, 6'd6, 6'd8, 6'd2, 6'd21, 6'd24, 6'd15,
    6'd33, 6'd34, 6'd0, 6'd19, 6'd0, 6'd10, 6'd26, 6'd28, 6'd29, 6'd18, 6'd3, 6'd9, 6'd4, 6'd12, 6'd14, 6'd16, 6'd22, 6'd25,
    6'd27, 6'd17, 6'd23, 6'd33, 6'd34, 6'd0, 6'd5, 6'd7, 6'd1, 6'd11, 6'd13, 6'd20, 6'd26, 6'd28, 6'd29, 6'd18, 6'd3, 6'd9,
    6'd4, 6'd12, 6'd14, 6'd19, 6'd0, 6'd10, 6'd30, 6'd31, 6'd32, 6'd21, 6'd24, 6'd15, 6'd6, 6'd8, 6'd2, 6'd16, 6'd22, 6'd25,
    6'd18, 6'd3, 6'd9, 6'd26, 6'd28, 6'd29, 6'd19, 6'd0, 6'd10, 6'd4, 6'd12, 6'd14, 6'd27, 6'd17, 6'd23, 6'd6, 6'd8, 6'd2,
    6'd11, 6'd13, 6'd20, 6'd33, 6'd34, 6'd0, 6'd30, 6'd31, 6'd32, 6'd16, 6'd22, 6'd25, 6'd5, 6'd7, 6'd1, 6'd21, 6'd24, 6'd15,
    6'd11, 6'd13, 6'd20, 6'd30, 6'd31, 6'd32, 6'd18, 6'd3, 6'd9, 6'd26, 6'd28, 6'd29, 6'd4, 6'd12, 6'd14, 6'd19, 6'd0, 6'd10,
    6'd33, 6'd34, 6'd0, 6'd21, 6'd24, 6'd15, 6'd5, 6'd7, 6'd1, 6'd16, 6'd22, 6'd25, 6'd6, 6'd8, 6'd2, 6'd27, 6'd17, 6'd23,
    6'd21, 6'd24, 6'd15, 6'd5, 6'd7, 6'd1, 6'd11, 6'd13, 6'd20, 6'd6, 6'd8, 6'd2, 6'd16, 6'd22, 6'd25, 6'd4, 6'd12, 6'd14,
    6'd33, 6'd34, 6'd0, 6'd27, 6'd17, 6'd23, 6'd30, 6'd31, 6'd32, 6'd18, 6'd3, 6'd9, 6'd26, 6'd28, 6'd29, 6'd19, 6'd0, 6'd10,
    6'd11, 6'd13, 6'd20, 6'd26, 6'd28, 6'd29, 6'd18, 6'd3, 6'd9, 6'd4, 6'd12, 6'd14, 6'd19, 6'd0, 6'd10, 6'd30, 6'd31, 6'd32,
    6'd16, 6'd22, 6'd25, 6'd6, 6'd8, 6'd2, 6'd33, 6'd34, 6'd0, 6'd21, 6'd24, 6'd15, 6'd5, 6'd7, 6'd1, 6'd27, 6'd17, 6'd23,
    6'd21, 6'd24, 6'd15, 6'd5, 6'd7, 6'd1, 6'd16, 6'd22, 6'd25, 6'd4, 6'd12, 6'd14, 6'd18, 6'd3, 6'd9, 6'd30, 6'd31, 6'd32,
    6'd27, 6'd17, 6'd23, 6'd6, 6'd8, 6'd2, 6'd33, 6'd34, 6'd0, 6'd11, 6'd13, 6'd20, 6'd26, 6'd28, 6'd29, 6'd19, 6'd0, 6'd10,
    6'd18, 6'd22, 6'd9, 6'd0, 6'd5, 6'd1, 6'd19, 6'd11, 6'd14, 6'd24, 6'd0, 6'd0, 6'd12, 6'd15, 6'd21, 6'd4, 6'd3, 6'd6,
    6'd16, 6'd7, 6'd2, 6'd17, 6'd8, 6'd13, 6'd20, 6'd23, 6'd10
};
(* rom_style = "distributed" *) localparam logic [6:0] E3_PAT [0:440] = '{
    7'd0, 7'd1, 7'd2, 7'd3, 7'd4, 7'd5, 7'd0, 7'd2, 7'd1, 7'd8, 7'd0, 7'd0, 7'd4, 7'd6, 7'd7, 7'd0, 7'd2, 7'd3,
    7'd11, 7'd12, 7'd9, 7'd1, 7'd7, 7'd3, 7'd10, 7'd11, 7'd12, 7'd6, 7'd7, 7'd3, 7'd13, 7'd10, 7'd11, 7'd6, 7'd4, 7'd7,
    7'd11, 7'd9, 7'd5, 7'd12, 7'd13, 7'd14, 7'd17, 7'd18, 7'd0, 7'd11, 7'd8, 7'd9, 7'd14, 7'd15, 7'd16, 7'd11, 7'd7, 7'd8,
    7'd23, 7'd20, 7'd21, 7'd16, 7'd17, 7'd13, 7'd20, 7'd21, 7'd22, 7'd16, 7'd17, 7'd13, 7'd21, 7'd22, 7'd19, 7'd27, 7'd28, 7'd0,
    7'd18, 7'd19, 7'd21, 7'd22, 7'd23, 7'd24, 7'd21, 7'd14, 7'd17, 7'd24, 7'd25, 7'd26, 7'd15, 7'd18, 7'd19, 7'd21, 7'd10, 7'd17,
    7'd31, 7'd32, 7'd29, 7'd26, 7'd27, 7'd23, 7'd33, 7'd30, 7'd31, 7'd34, 7'd35, 7'd36, 7'd37, 7'd38, 7'd0, 7'd28, 7'd29, 7'd31,
    7'd26, 7'd27, 7'd23, 7'd30, 7'd31, 7'd32, 7'd25, 7'd28, 7'd29, 7'd31, 7'd24, 7'd27, 7'd32, 7'd33, 7'd34, 7'd31, 7'd20, 7'd27,
    7'd41, 7'd34, 7'd37, 7'd35, 7'd38, 7'd39, 7'd42, 7'd43, 7'd44, 7'd41, 7'd30, 7'd37, 7'd47, 7'd48, 7'd0, 7'd43, 7'd40, 7'd41,
    7'd36, 7'd37, 7'd33, 7'd40, 7'd41, 7'd42, 7'd44, 7'd45, 7'd46, 7'd38, 7'd39, 7'd41, 7'd36, 7'd37, 7'd33, 7'd41, 7'd42, 7'd39,
    7'd53, 7'd50, 7'd51, 7'd46, 7'd47, 7'd43, 7'd48, 7'd49, 7'd51, 7'd54, 7'd55, 7'd56, 7'd46, 7'd47, 7'd43, 7'd51, 7'd52, 7'd49,
    7'd57, 7'd58, 7'd0, 7'd51, 7'd40, 7'd47, 7'd52, 7'd53, 7'd54, 7'd51, 7'd44, 7'd47, 7'd45, 7'd48, 7'd49, 7'd50, 7'd51, 7'd52,
    7'd63, 7'd60, 7'd61, 7'd67, 7'd68, 7'd0, 7'd56, 7'd57, 7'd53, 7'd58, 7'd59, 7'd61, 7'd62, 7'd63, 7'd64, 7'd61, 7'd54, 7'd57,
    7'd55, 7'd58, 7'd59, 7'd61, 7'd50, 7'd57, 7'd64, 7'd65, 7'd66, 7'd61, 7'd62, 7'd59, 7'd56, 7'd57, 7'd53, 7'd60, 7'd61, 7'd62,
    7'd71, 7'd64, 7'd67, 7'd72, 7'd73, 7'd74, 7'd71, 7'd60, 7'd67, 7'd65, 7'd68, 7'd69, 7'd73, 7'd70, 7'd71, 7'd66, 7'd67, 7'd63,
    7'd68, 7'd69, 7'd71, 7'd77, 7'd78, 7'd0, 7'd74, 7'd75, 7'd76, 7'd70, 7'd71, 7'd72, 7'd66, 7'd67, 7'd63, 7'd71, 7'd72, 7'd69,
    7'd78, 7'd79, 7'd81, 7'd84, 7'd85, 7'd86, 7'd81, 7'd74, 7'd77, 7'd82, 7'd83, 7'd84, 7'd75, 7'd78, 7'd79, 7'd81, 7'd70, 7'd77,
    7'd87, 7'd88, 7'd0, 7'd81, 7'd82, 7'd79, 7'd76, 7'd77, 7'd73, 7'd80, 7'd81, 7'd82, 7'd76, 7'd77, 7'd73, 7'd83, 7'd80, 7'd81,
    7'd91, 7'd92, 7'd89, 7'd86, 7'd87, 7'd83, 7'd88, 7'd89, 7'd91, 7'd86, 7'd87, 7'd83, 7'd90, 7'd91, 7'd92, 7'd85, 7'd88, 7'd89,
    7'd97, 7'd98, 7'd0, 7'd93, 7'd90, 7'd91, 7'd94, 7'd95, 7'd96, 7'd91, 7'd84, 7'd87, 7'd92, 7'd93, 7'd94, 7'd91, 7'd80, 7'd87,
    7'd98, 7'd99, 7'd101, 7'd102, 7'd103, 7'd104, 7'd101, 7'd94, 7'd97, 7'd95, 7'd98, 7'd99, 7'd101, 7'd90, 7'd97, 7'd104, 7'd105, 7'd106,
    7'd100, 7'd101, 7'd102, 7'd96, 7'd97, 7'd93, 7'd107, 7'd108, 7'd0, 7'd101, 7'd102, 7'd99, 7'd96, 7'd97, 7'd93, 7'd103, 7'd100, 7'd101,
    7'd111, 7'd112, 7'd109, 7'd106, 7'd107, 7'd103, 7'd110, 7'd111, 7'd112, 7'd105, 7'd108, 7'd109, 7'd111, 7'd104, 7'd107, 7'd114, 7'd115, 7'd116,
    7'd113, 7'd110, 7'd111, 7'd106, 7'd107, 7'd103, 7'd117, 7'd118, 7'd0, 7'd108, 7'd109, 7'd111, 7'd112, 7'd113, 7'd114, 7'd111, 7'd100, 7'd107,
    7'd120, 7'd121, 7'd117, 7'd110, 7'd116, 7'd113, 7'd120, 7'd118, 7'd119, 7'd121, 7'd0, 7'd0, 7'd118, 7'd119, 7'd120, 7'd115, 7'd114, 7'd116,
    7'd120, 7'd117, 7'd113, 7'd120, 7'd117, 7'd119, 7'd120, 7'd121, 7'd117
};
(* rom_style = "distributed" *) localparam logic [2:0] E3_BANK [0:440] = '{
    3'd0, 3'd1, 3'd2, 3'd3, 3'd4, 3'd0, 3'd0, 3'd2, 3'd1, 3'd3, 3'd0, 3'd0, 3'd4, 3'd1, 3'd2, 3'd0, 3'd2, 3'd3,
    3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd1, 3'd2, 3'd3, 3'd3, 3'd0, 3'd1, 3'd1, 3'd4, 3'd2,
    3'd1, 3'd4, 3'd0, 3'd2, 3'd3, 3'd4, 3'd2, 3'd3, 3'd0, 3'd1, 3'd3, 3'd4, 3'd4, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3,
    3'd3, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd1, 3'd2, 3'd3, 3'd1, 3'd2, 3'd4, 3'd2, 3'd3, 3'd0,
    3'd3, 3'd4, 3'd1, 3'd2, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2, 3'd4, 3'd0, 3'd1, 3'd0, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2,
    3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd3, 3'd0, 3'd1, 3'd4, 3'd0, 3'd1, 3'd2, 3'd3, 3'd0, 3'd3, 3'd4, 3'd1,
    3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd0, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2, 3'd2, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2,
    3'd1, 3'd4, 3'd2, 3'd0, 3'd3, 3'd4, 3'd2, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2, 3'd2, 3'd3, 3'd0, 3'd3, 3'd0, 3'd1,
    3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd4, 3'd0, 3'd1, 3'd3, 3'd4, 3'd1, 3'd1, 3'd2, 3'd3, 3'd1, 3'd2, 3'd4,
    3'd3, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3, 3'd3, 3'd4, 3'd1, 3'd4, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3, 3'd1, 3'd2, 3'd4,
    3'd2, 3'd3, 3'd0, 3'd1, 3'd0, 3'd2, 3'd2, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2, 3'd0, 3'd3, 3'd4, 3'd0, 3'd1, 3'd2,
    3'd3, 3'd0, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd3, 3'd3, 3'd4, 3'd1, 3'd2, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2,
    3'd0, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2, 3'd4, 3'd0, 3'd1, 3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2,
    3'd1, 3'd4, 3'd2, 3'd2, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2, 3'd0, 3'd3, 3'd4, 3'd3, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3,
    3'd3, 3'd4, 3'd1, 3'd2, 3'd3, 3'd0, 3'd4, 3'd0, 3'd1, 3'd0, 3'd1, 3'd2, 3'd1, 3'd2, 3'd3, 3'd1, 3'd2, 3'd4,
    3'd3, 3'd4, 3'd1, 3'd4, 3'd0, 3'd1, 3'd1, 3'd4, 3'd2, 3'd2, 3'd3, 3'd4, 3'd0, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2,
    3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd1, 3'd2, 3'd3, 3'd3, 3'd0, 3'd1,
    3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd3, 3'd4, 3'd1, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd0, 3'd3, 3'd4,
    3'd2, 3'd3, 3'd0, 3'd3, 3'd0, 3'd1, 3'd4, 3'd0, 3'd1, 3'd1, 3'd4, 3'd2, 3'd2, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2,
    3'd3, 3'd4, 3'd1, 3'd2, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2, 3'd0, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2, 3'd4, 3'd0, 3'd1,
    3'd0, 3'd1, 3'd2, 3'd1, 3'd2, 3'd3, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd3, 3'd0, 3'd1,
    3'd1, 3'd2, 3'd4, 3'd1, 3'd2, 3'd3, 3'd0, 3'd1, 3'd2, 3'd0, 3'd3, 3'd4, 3'd1, 3'd4, 3'd2, 3'd4, 3'd0, 3'd1,
    3'd3, 3'd0, 3'd1, 3'd1, 3'd2, 3'd3, 3'd2, 3'd3, 3'd0, 3'd3, 3'd4, 3'd1, 3'd2, 3'd3, 3'd4, 3'd1, 3'd0, 3'd2,
    3'd0, 3'd1, 3'd2, 3'd0, 3'd1, 3'd3, 3'd0, 3'd3, 3'd4, 3'd1, 3'd0, 3'd0, 3'd3, 3'd4, 3'd0, 3'd0, 3'd4, 3'd1,
    3'd0, 3'd2, 3'd3, 3'd0, 3'd2, 3'd4, 3'd0, 3'd1, 3'd2
};
(* rom_style = "distributed" *) localparam logic [4:0] E3_ROW [0:440] = '{
    5'd0, 5'd0, 5'd0, 5'd0, 5'd0, 5'd1, 5'd0, 5'd0, 5'd0, 5'd1, 5'd0, 5'd0, 5'd0, 5'd1, 5'd1, 5'd0, 5'd0, 5'd0,
    5'd2, 5'd2, 5'd1, 5'd0, 5'd1, 5'd0, 5'd2, 5'd2, 5'd2, 5'd1, 5'd1, 5'd0, 5'd2, 5'd2, 5'd2, 5'd1, 5'd0, 5'd1,
    5'd2, 5'd1, 5'd1, 5'd2, 5'd2, 5'd2, 5'd3, 5'd3, 5'd0, 5'd2, 5'd1, 5'd1, 5'd2, 5'd3, 5'd3, 5'd2, 5'd1, 5'd1,
    5'd4, 5'd4, 5'd4, 5'd3, 5'd3, 5'd2, 5'd4, 5'd4, 5'd4, 5'd3, 5'd3, 5'd2, 5'd4, 5'd4, 5'd3, 5'd5, 5'd5, 5'd0,
    5'd3, 5'd3, 5'd4, 5'd4, 5'd4, 5'd4, 5'd4, 5'd2, 5'd3, 5'd4, 5'd5, 5'd5, 5'd3, 5'd3, 5'd3, 5'd4, 5'd2, 5'd3,
    5'd6, 5'd6, 5'd5, 5'd5, 5'd5, 5'd4, 5'd6, 5'd6, 5'd6, 5'd6, 5'd7, 5'd7, 5'd7, 5'd7, 5'd0, 5'd5, 5'd5, 5'd6,
    5'd5, 5'd5, 5'd4, 5'd6, 5'd6, 5'd6, 5'd5, 5'd5, 5'd5, 5'd6, 5'd4, 5'd5, 5'd6, 5'd6, 5'd6, 5'd6, 5'd4, 5'd5,
    5'd8, 5'd6, 5'd7, 5'd7, 5'd7, 5'd7, 5'd8, 5'd8, 5'd8, 5'd8, 5'd6, 5'd7, 5'd9, 5'd9, 5'd0, 5'd8, 5'd8, 5'd8,
    5'd7, 5'd7, 5'd6, 5'd8, 5'd8, 5'd8, 5'd8, 5'd9, 5'd9, 5'd7, 5'd7, 5'd8, 5'd7, 5'd7, 5'd6, 5'd8, 5'd8, 5'd7,
    5'd10, 5'd10, 5'd10, 5'd9, 5'd9, 5'd8, 5'd9, 5'd9, 5'd10, 5'd10, 5'd11, 5'd11, 5'd9, 5'd9, 5'd8, 5'd10, 5'd10, 5'd9,
    5'd11, 5'd11, 5'd0, 5'd10, 5'd8, 5'd9, 5'd10, 5'd10, 5'd10, 5'd10, 5'd8, 5'd9, 5'd9, 5'd9, 5'd9, 5'd10, 5'd10, 5'd10,
    5'd12, 5'd12, 5'd12, 5'd13, 5'd13, 5'd0, 5'd11, 5'd11, 5'd10, 5'd11, 5'd11, 5'd12, 5'd12, 5'd12, 5'd12, 5'd12, 5'd10, 5'd11,
    5'd11, 5'd11, 5'd11, 5'd12, 5'd10, 5'd11, 5'd12, 5'd13, 5'd13, 5'd12, 5'd12, 5'd11, 5'd11, 5'd11, 5'd10, 5'd12, 5'd12, 5'd12,
    5'd14, 5'd12, 5'd13, 5'd14, 5'd14, 5'd14, 5'd14, 5'd12, 5'd13, 5'd13, 5'd13, 5'd13, 5'd14, 5'd14, 5'd14, 5'd13, 5'd13, 5'd12,
    5'd13, 5'd13, 5'd14, 5'd15, 5'd15, 5'd0, 5'd14, 5'd15, 5'd15, 5'd14, 5'd14, 5'd14, 5'd13, 5'd13, 5'd12, 5'd14, 5'd14, 5'd13,
    5'd15, 5'd15, 5'd16, 5'd16, 5'd17, 5'd17, 5'd16, 5'd14, 5'd15, 5'd16, 5'd16, 5'd16, 5'd15, 5'd15, 5'd15, 5'd16, 5'd14, 5'd15,
    5'd17, 5'd17, 5'd0, 5'd16, 5'd16, 5'd15, 5'd15, 5'd15, 5'd14, 5'd16, 5'd16, 5'd16, 5'd15, 5'd15, 5'd14, 5'd16, 5'd16, 5'd16,
    5'd18, 5'd18, 5'd17, 5'd17, 5'd17, 5'd16, 5'd17, 5'd17, 5'd18, 5'd17, 5'd17, 5'd16, 5'd18, 5'd18, 5'd18, 5'd17, 5'd17, 5'd17,
    5'd19, 5'd19, 5'd0, 5'd18, 5'd18, 5'd18, 5'd18, 5'd19, 5'd19, 5'd18, 5'd16, 5'd17, 5'd18, 5'd18, 5'd18, 5'd18, 5'd16, 5'd17,
    5'd19, 5'd19, 5'd20, 5'd20, 5'd20, 5'd20, 5'd20, 5'd18, 5'd19, 5'd19, 5'd19, 5'd19, 5'd20, 5'd18, 5'd19, 5'd20, 5'd21, 5'd21,
    5'd20, 5'd20, 5'd20, 5'd19, 5'd19, 5'd18, 5'd21, 5'd21, 5'd0, 5'd20, 5'd20, 5'd19, 5'd19, 5'd19, 5'd18, 5'd20, 5'd20, 5'd20,
    5'd22, 5'd22, 5'd21, 5'd21, 5'd21, 5'd20, 5'd22, 5'd22, 5'd22, 5'd21, 5'd21, 5'd21, 5'd22, 5'd20, 5'd21, 5'd22, 5'd23, 5'd23,
    5'd22, 5'd22, 5'd22, 5'd21, 5'd21, 5'd20, 5'd23, 5'd23, 5'd0, 5'd21, 5'd21, 5'd22, 5'd22, 5'd22, 5'd22, 5'd22, 5'd20, 5'd21,
    5'd24, 5'd24, 5'd23, 5'd22, 5'd23, 5'd22, 5'd24, 5'd23, 5'd23, 5'd24, 5'd0, 5'd0, 5'd23, 5'd23, 5'd24, 5'd23, 5'd22, 5'd23,
    5'd24, 5'd23, 5'd22, 5'd24, 5'd23, 5'd23, 5'd24, 5'd24, 5'd23
};
(* rom_style = "distributed" *) localparam logic  E3_VLD [0:440] = '{
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b0, 1'b0, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1
};

    // --- End inlined orbit_e3_b5_sched_144_cslow.svh ---

    localparam int P_C        = K2_PC;      // 40
    localparam int E          = E3_E;       // 6
    localparam int B          = E3_B;       // 9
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
    localparam int ROW_W      = E3_ROW_W;          // 4
    localparam int BANK_W     = E3_BANK_W;         // 4
    localparam int CYC_W      = E3_CYC_W;          // 7
    localparam int BANK_DEP   = E3_BANK_DEP;       // 14
    localparam int C2V_DEP    = E3_TOT_CYC;        // 75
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
    logic                   tid_r, lam_wtid_i, marg_rtid_i, marg_wtid_i, snap_wtid_i, c2v_wtid_i;
    logic [1:0]             slot_done_r, slot_conv_r;
    logic [2:0]             slot_leg_r [0:1];
    logic [7:0]             slot_it_r [0:1], slot_tot_it_r [0:1];
    logic                   p2_stall_pair_r;
    logic                   s1_tid_r, s1b_tid_r, s2_tid_r, s3_tid_r, s4_tid_r, s5_tid_r, init_s1_tid_r;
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

    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(1<<(PAT_W+1)), .RAM_STYLE("block")) u_lam0_sram (
        .clk(clk), .we(lam0_we), .waddr({slot_sel, lam0_pat_addr}), .wdata(lam0_wdata),
        .re(lam0_re_i), .raddr({tid_r, lam0_raddr_i}), .rdata(lam0_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(1<<(PAT_W+1)), .RAM_STYLE("block")) u_lam_sram (
        .clk(clk), .we(lam_we_i), .waddr({lam_wtid_i, lam_waddr_i}), .wdata(lam_wdata_i),
        .re(lam_re_i), .raddr({tid_r, lam_raddr_i}), .rdata(lam_q)
    );
    orbit_sram_sdp #(.DATA_W(LANES*3), .DEPTH(1<<(PAT_W+1)), .RAM_STYLE("block")) u_gamma_sram (
        .clk(clk), .we(gamma_we), .waddr({slot_sel, gamma_pat_addr}), .wdata(gamma_wdata),
        .re(gamma_re_i), .raddr({tid_r, gamma_raddr_i}), .rdata(gamma_q)
    );

    genvar gb, ge;
    generate
        for (gb = 0; gb < B; gb++) begin : gen_mbanks
            orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(1<<(ROW_W+1)), .RAM_STYLE("distributed")) u_marg_b (
                .clk(clk), .we(marg_we_b[gb]), .waddr({marg_wtid_i, marg_waddr_b[gb]}), .wdata(marg_wdata_b[gb]),
                .re(1'b1), .raddr({marg_rtid_i, marg_raddr_b[gb]}), .rdata(marg_q_b[gb])
            );
            // v5.9_sp: u_marg_b2 mirrors u_marg_b for Consumer live-marg read + S4 delta update (0 lost updates!)
            orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(1<<(ROW_W+1)), .RAM_STYLE("distributed")) u_marg_b2 (
                .clk(clk), .we(marg_we_b[gb]), .waddr({marg_wtid_i, marg_waddr_b[gb]}), .wdata(marg_wdata_b[gb]),
                .re(1'b1), .raddr({sp_dr_s1_tid_r, marg2_raddr_b[gb]}), .rdata(snap_q_b[gb])
            );
        end
        for (ge = 0; ge < E; ge++) begin : gen_cbanks
            orbit_sram_sdp #(.DATA_W(LANES*Q_MSG), .DEPTH(1<<(CYC_W+1)), .RAM_STYLE("block")) u_c2v_e (
                .clk(clk), .we(c2v_we_e[ge]), .waddr({c2v_wtid_i, c2v_waddr_e[ge]}), .wdata(c2v_wdata_e[ge]),
                .re(c2v_re_e[ge]), .raddr({tid_r, c2v_raddr_e[ge]}), .rdata(c2v_q_e[ge])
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

    // Syndrome register bank (2 slots for C=2 C-Slow)
    logic [LANES-1:0] syn_buf [0:1][0:ROUNDS-1];
    // Inline GF(2) residual syndrome registers (0 extra BRAM!)
    logic [LANES-1:0] syn_res_r      [0:1][0:ROUNDS-1];
    logic [ROUNDS-1:0] syn_round_nz_r [0:1];
    logic [LANES-1:0] s4_flip_r      [0:E-1];
    logic [LANES-1:0] init_sign_vec_r;
    // --- v5.9_sp: True Single-Pass Layered Update (27 SLs, col-major even-odd, 0 overlapping pats!) ---
    localparam int SP_NUM_SL = 27;
    localparam int SP_SL_W   = 5;
    (* rom_style = "distributed" *) localparam logic [3:0] SP_RND [0:SP_NUM_SL-1] = '{
        4'd0,4'd2,4'd4,4'd6,4'd8,4'd10,4'd12,4'd1,4'd3,4'd5,4'd7,4'd9,4'd11,
        4'd0,4'd2,4'd4,4'd6,4'd8,4'd10,4'd12,4'd1,4'd3,4'd5,4'd7,4'd9,4'd11,
        4'd0
    };
    (* rom_style = "distributed" *) localparam logic SP_COL [0:SP_NUM_SL-1] = '{
        1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,
        1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,1'b1,
        1'b0
    };
    (* rom_style = "distributed" *) localparam logic SP_GRP [0:SP_NUM_SL-1] = '{
        1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,
        1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,1'b0,
        1'b1
    };

    logic [SP_SL_W-1:0] sp_sl_r;
    logic [3:0]         sp_wr_t_r;
    logic               sp_wr_buf_r;
    logic [1:0]         sp_dr_vld_r;
    logic [1:0]         sp_pend_vld_r;
    logic               sp_pend_buf_r [0:1];
    logic [3:0]         sp_pend_len_r [0:1];
    logic               sp_dr_buf_r [0:1];
    logic [3:0]         sp_dr_t_r   [0:1];
    logic [3:0]         sp_dr_len_r [0:1];
    logic               sp_prod_done_r;

    // Producer pipeline tracking for t, buf, last_t, rlen
    logic [3:0] s1_t_r, s1b_t_r, s2_t_r;
    logic       s1_buf_r, s1b_buf_r, s2_buf_r;
    logic       s1_last_t_r, s1b_last_t_r, s2_last_t_r;
    logic [3:0] s1_rlen_r, s1b_rlen_r, s2_rlen_r;
    logic [P_C-1:0] s1_ps_init_r, s1b_ps_init_r, s2_ps_init_r;
    logic [P_C-1:0] sp_dr_s1_gvld_r;
    logic [P_C*(Q_MSG+Q_ACC)-1:0] sp_dr_s1_vn_r [0:E-1];
    logic [LANES*Q_ACC-1:0]       sp_dr_s1_marg_r [0:E-1];
    logic [LANES*Q_MSG-1:0]       sp_dr_s1_c2v_r  [0:E-1];

    // Consumer EX pipeline tracking (from ping-pong LUTRAM read)
    logic       sp_dr_s1_vld_r, sp_dr_s1_tid_r, sp_dr_s1_buf_r;
    logic [2:0] sp_dr_s1_cfg_r;
    logic [E-1:0] sp_dr_s1_evld_r;
    logic [CYC_W-1:0] sp_dr_s1_cidx_r;
    logic [PAT_W-1:0] sp_dr_s1_pat_r  [0:E-1];
    logic [BANK_W-1:0] sp_dr_s1_bank_r [0:E-1];
    logic [ROW_W-1:0] sp_dr_s1_row_r  [0:E-1];
    logic [FULL_SA_W-1:0] sp_dr_s1_sa_r [0:E-1];
    logic [FULL_SB_W-1:0] sp_dr_s1_sb_r [0:E-1];
    logic [DEG_W-1:0] sp_dr_s1_k_r    [0:E-1];

    // Ping-pong sub-layer min-sum results: [tid][buf][p]
    logic [Q_MSG-2:0] sp_min1_r [0:1][0:1][0:P_C-1];
    logic [Q_MSG-2:0] sp_min2_r [0:1][0:1][0:P_C-1];
    logic [DEG_W-1:0] sp_idx1_r [0:1][0:1][0:P_C-1];
    logic [P_C-1:0]   sp_ps_r   [0:1][0:1];

    // Distributed LUTRAM ping-pong buffers (depth 64: {tid, buf, t[3:0]})
    logic [5:0] sp_waddr_c, sp_raddr_c;
    logic       sp_buf_we_c;
    assign sp_waddr_c  = {s2_tid_r, s2_buf_r, s2_t_r};
    assign sp_raddr_c  = {tid_r, sp_dr_buf_r[tid_r], sp_dr_t_r[tid_r]};
    assign sp_buf_we_c = (state_r == ST_SP_PIPE) && s2_vld_r;
    logic sp_buf_busy_c;
    assign sp_buf_busy_c = (sp_dr_vld_r[0]   && (sp_dr_buf_r[0]   == sp_wr_buf_r)) ||
                           (sp_dr_vld_r[1]   && (sp_dr_buf_r[1]   == sp_wr_buf_r)) ||
                           (sp_pend_vld_r[0] && (sp_pend_buf_r[0] == sp_wr_buf_r)) ||
                           (sp_pend_vld_r[1] && (sp_pend_buf_r[1] == sp_wr_buf_r));

    // Buffer widths per lane e:
    //   meta: cfg(3) + evld(1) + pat(7) + bank(4) + row(4) + sa(4) + sb(3) + k(6) + cidx(CYC_W)
    localparam int SP_META_W = E * (1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W) + 3 + CYC_W;
    localparam int SP_VN_W   = P_C * (Q_MSG + Q_MSG); // v_n(5) + c_old(5) per check lane
    logic [SP_META_W-1:0] sp_meta_w_c, sp_meta_q_c;
    logic [P_C-1:0]       sp_gvld_q_c;
    logic [SP_VN_W-1:0]   sp_vn_w_c [0:E-1], sp_vn_q_c [0:E-1];
    logic [LANES*Q_ACC-1:0] sp_marg_q_c [0:E-1];
    logic [ROW_W-1:0]       marg2_raddr_b [0:B-1];
    logic [LANES*Q_ACC-1:0] s3_marg_live_c [0:E-1];
    // v5.9_sp2: S3b pipeline stage splits SCAT/inv-BS (S3) from live-marg mux + delta add + flip XOR (S3b)
    logic                   s3b_vld_r, s3b_tid_r;
    logic [E-1:0]           s3b_evld_r;
    logic [CYC_W-1:0]       s3b_cidx_r;
    logic [PAT_W-1:0]       s3b_pat_r       [0:E-1];
    logic [BANK_W-1:0]      s3b_bank_r      [0:E-1];
    logic [ROW_W-1:0]       s3b_row_r       [0:E-1];
    logic [LANES*Q_ACC-1:0] s3b_marg_snap_r [0:E-1];
    logic [LANES*Q_MSG-1:0] s3b_c2v_r       [0:E-1];
    logic [LANES*(Q_ACC+1)-1:0] s3b_upd_r   [0:E-1];
    logic [E-1:0]           s3b_fwd_s4_oh_r [0:E-1];
    logic [E-1:0]           s3b_fwd_s5_oh_r [0:E-1];
    logic [E-1:0]           s3b_fwd_s6_oh_r [0:E-1];
    logic                   s6_vld_r, s6_tid_r;
    logic [E-1:0]           s6_evld_r;
    logic [PAT_W-1:0]       s6_pat_r        [0:E-1];
    logic [LANES*Q_ACC-1:0] s6_marg_r       [0:E-1];
    logic [LANES*Q_ACC-1:0] s3b_marg_live_c [0:E-1];
    logic [LANES*Q_ACC-1:0] s3b_marg_next_c [0:E-1];
    logic [LANES*Q_MSG-1:0] sp_c2v_q_c  [0:E-1];

    // Clamped v_n extracted from producer s2 (g_mval_r - g_cval_r)
    logic signed [Q_MSG-1:0] sp_vn_p_c [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] sp_qa_p_c [0:E-1][0:P_C-1];
    logic [Q_MSG-2:0] sp_next_min1_c [0:P_C-1];
    logic [Q_MSG-2:0] sp_next_min2_c [0:P_C-1];
    logic [DEG_W-1:0] sp_next_idx1_c [0:P_C-1];
    logic [P_C-1:0]   sp_next_ps_c;

    // Consumer EX outputs (computed from ping-pong LUTRAM read)
    logic signed [Q_MSG-1:0] sp_ex_nc_c  [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] sp_ex_upd_c [0:E-1][0:P_C-1];

    // Pack metadata write vector
    always_comb begin
        sp_meta_w_c = '0;
        sp_meta_w_c[2:0] = s2_cfg_r;
        sp_meta_w_c[3 +: CYC_W] = s2_cidx_r;
        for (int e = 0; e < E; e++) begin
            localparam int PER_E = 1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W;
            sp_meta_w_c[3 + CYC_W + e*PER_E +: PER_E] = {
                s2_evld_r[e], s2_pat_r[e], s2_bank_r[e], s2_row_r[e], s2_sa_r[e], s2_sb_r[e], s2_k_r[e]
            };
        end
        for (int e = 0; e < E; e++) begin
            sp_vn_w_c[e] = '0;
            for (int p = 0; p < P_C; p++) begin
                sp_vn_w_c[e][p*2*Q_MSG +: Q_MSG]         = sp_vn_p_c[e][p];
                sp_vn_w_c[e][p*2*Q_MSG + Q_MSG +: Q_MSG] = g_cval_r[e][p];
            end
        end
    end

    // Ping-pong distributed LUTRAM arrays (0 extra BRAM!)
    orbit_sram_sdp #(.DATA_W(SP_META_W), .DEPTH(64), .RAM_STYLE("distributed")) u_sp_meta (
        .clk(clk), .we(sp_buf_we_c), .waddr(sp_waddr_c), .wdata(sp_meta_w_c),
        .re(1'b1), .raddr(sp_raddr_c), .rdata(sp_meta_q_c)
    );
    orbit_sram_sdp #(.DATA_W(P_C), .DEPTH(64), .RAM_STYLE("distributed")) u_sp_gvld (
        .clk(clk), .we(sp_buf_we_c), .waddr(sp_waddr_c), .wdata(g_vld_r),
        .re(1'b1), .raddr(sp_raddr_c), .rdata(sp_gvld_q_c)
    );
    genvar gs;
    generate
        for (gs = 0; gs < E; gs++) begin : gen_sp_buf
            orbit_sram_sdp #(.DATA_W(SP_VN_W), .DEPTH(64), .RAM_STYLE("distributed")) u_sp_vn (
                .clk(clk), .we(sp_buf_we_c), .waddr(sp_waddr_c), .wdata(sp_vn_w_c[gs]),
                .re(1'b1), .raddr(sp_raddr_c), .rdata(sp_vn_q_c[gs])
            );
            orbit_sram_sdp #(.DATA_W(LANES*Q_ACC), .DEPTH(64), .RAM_STYLE("distributed")) u_sp_marg (
                .clk(clk), .we(sp_buf_we_c), .waddr(sp_waddr_c), .wdata(marg_hold_r[gs]),
                .re(1'b1), .raddr(sp_raddr_c), .rdata(sp_marg_q_c[gs])
            );
            orbit_sram_sdp #(.DATA_W(LANES*Q_MSG), .DEPTH(64), .RAM_STYLE("distributed")) u_sp_c2v (
                .clk(clk), .we(sp_buf_we_c), .waddr(sp_waddr_c), .wdata(c2v_hold_r[gs]),
                .re(1'b1), .raddr(sp_raddr_c), .rdata(sp_c2v_q_c[gs])
            );
        end
    endgenerate


    // v5.9_sp Consumer live-marg read address (u_marg_b2) + S4/S5 write-bypass
    always_comb begin
        localparam int PER_E = 1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W;
        logic ev;
        logic [BANK_W-1:0] bk;
        logic [ROW_W-1:0]  rw;
        ev = 1'b0; bk = '0; rw = '0;
        for (int b = 0; b < B; b++) marg2_raddr_b[b] = '0;
        if (state_r == ST_SP_PIPE && sp_dr_s1_vld_r) begin
            for (int e = 0; e < E; e++) begin
                ev = sp_meta_q_c[3 + CYC_W + (e+1)*PER_E - 1];
                bk = sp_meta_q_c[3 + CYC_W + e*PER_E + DEG_W + FULL_SB_W + FULL_SA_W + ROW_W +: BANK_W];
                rw = sp_meta_q_c[3 + CYC_W + e*PER_E + DEG_W + FULL_SB_W + FULL_SA_W +: ROW_W];
                if (ev) marg2_raddr_b[bk] = rw;
            end
        end
    end

    always_comb begin
        for (int e = 0; e < E; e++) begin
            logic [LANES*Q_ACC-1:0] ml;
            ml = snap_q_b[s3_bank_r[e]];
            // Forward S5 (2 cyc ago) then S4 (1 cyc ago) — S4 is newer so it wins!
            if (s5_vld_r && (s5_tid_r == s3_tid_r)) begin
                for (int fe = 0; fe < E; fe++)
                    if (s5_evld_r[fe] && (s5_pat_r[fe] == s3_pat_r[e]))
                        ml = s5_marg_r[fe];
            end
            if (s4_vld_r && (s4_tid_r == s3_tid_r)) begin
                for (int fe = 0; fe < E; fe++)
                    if (s4_evld_r[fe] && (s4_pat_r[fe] == s3_pat_r[e]))
                        ml = marg_wb_r[fe];
            end
            s3_marg_live_c[e] = ml;
        end
    end

    // v5.9_sp2 S3b combinational: pre-decoded 1-level fwd mux + 7-bit saturating delta add
    always_comb begin
        for (int e = 0; e < E; e++) begin
            logic [LANES*Q_ACC-1:0] ml;
            ml = s3b_marg_snap_r[e];
            for (int fe = 0; fe < E; fe++)
                if (s3b_fwd_s6_oh_r[e][fe]) ml = s6_marg_r[fe];
            for (int fe = 0; fe < E; fe++)
                if (s3b_fwd_s5_oh_r[e][fe]) ml = s5_marg_r[fe];
            for (int fe = 0; fe < E; fe++)
                if (s3b_fwd_s4_oh_r[e][fe]) ml = marg_wb_r[fe];
            s3b_marg_live_c[e] = ml;
            for (int j = 0; j < LANES; j++) begin
                logic signed [Q_ACC-1:0] cur_m, dc_m;
                logic signed [Q_ACC:0]   sum_m;
                cur_m = $signed(ml[j*Q_ACC +: Q_ACC]);
                dc_m  = $signed(s3b_upd_r[e][j*(Q_ACC+1) +: Q_ACC]);
                sum_m = {cur_m[Q_ACC-1], cur_m} + {dc_m[Q_ACC-1], dc_m};
                if (s3b_upd_r[e][j*(Q_ACC+1) + Q_ACC]) begin
                    if (sum_m > (Q_ACC+1)'(ACC_MAX))
                        s3b_marg_next_c[e][j*Q_ACC +: Q_ACC] = Q_ACC'(ACC_MAX);
                    else if (sum_m < -(Q_ACC+1)'(1 << (Q_ACC - 1)))
                        s3b_marg_next_c[e][j*Q_ACC +: Q_ACC] = Q_ACC'(-(1 << (Q_ACC - 1)));
                    else
                        s3b_marg_next_c[e][j*Q_ACC +: Q_ACC] = sum_m[Q_ACC-1:0];
                end else begin
                    s3b_marg_next_c[e][j*Q_ACC +: Q_ACC] = ml[j*Q_ACC +: Q_ACC];
                end
            end
        end
    end

    // Producer combinational: compute v_n + running min1/min2/idx1/ps for active sub-layer
    // Resets accumulator cleanly on s2_t_r == 0!
    always_comb begin
        logic signed [Q_ACC:0] m_ext, c_ext, diff_mc;
        logic signed [Q_MSG-1:0] v_n;
        logic [Q_MSG-2:0] mg_n;
        logic sg;
        m_ext = '0; c_ext = '0; diff_mc = '0; v_n = '0; mg_n = '0; sg = 1'b0;
        for (int p = 0; p < P_C; p++) begin
            if (s2_t_r == 4'd0) begin
                sp_next_min1_c[p] = (Q_MSG-1)'(MSG_MAX);
                sp_next_min2_c[p] = (Q_MSG-1)'(MSG_MAX);
                sp_next_idx1_c[p] = '0;
                sp_next_ps_c[p]   = s2_ps_init_r[p];
            end else begin
                sp_next_min1_c[p] = sp_min1_r[s2_tid_r][s2_buf_r][p];
                sp_next_min2_c[p] = sp_min2_r[s2_tid_r][s2_buf_r][p];
                sp_next_idx1_c[p] = sp_idx1_r[s2_tid_r][s2_buf_r][p];
                sp_next_ps_c[p]   = sp_ps_r[s2_tid_r][s2_buf_r][p];
            end
            for (int e = 0; e < E; e++) begin
                sp_vn_p_c[e][p] = '0;
                sp_qa_p_c[e][p] = '0;
                if (g_vld_r[p] && s2_evld_r[e]) begin
                    m_ext   = {g_mval_r[e][p][Q_ACC-1], g_mval_r[e][p]};
                    c_ext   = {{(Q_ACC+1-Q_MSG){g_cval_r[e][p][Q_MSG-1]}}, g_cval_r[e][p]};
                    diff_mc = m_ext - c_ext;
                    if (diff_mc > (Q_ACC+1)'(MSG_MAX))       v_n = Q_MSG'(MSG_MAX);
                    else if (diff_mc < -(Q_ACC+1)'(MSG_MAX)) v_n = Q_MSG'(-MSG_MAX);
                    else                                     v_n = diff_mc[Q_MSG-1:0];
                    sp_vn_p_c[e][p] = v_n;
                    if (diff_mc > (Q_ACC+1)'(ACC_MAX))
                        sp_qa_p_c[e][p] = Q_ACC'(ACC_MAX);
                    else if (diff_mc < -(Q_ACC+1)'(1 << (Q_ACC - 1)))
                        sp_qa_p_c[e][p] = Q_ACC'(-(1 << (Q_ACC - 1)));
                    else
                        sp_qa_p_c[e][p] = diff_mc[Q_ACC-1:0];
                    sg   = v_n[Q_MSG-1];
                    mg_n = sg ? (Q_MSG-1)'(-$signed({v_n[Q_MSG-1], v_n})) : v_n[Q_MSG-2:0];
                    sp_next_ps_c[p] = sp_next_ps_c[p] ^ sg;
                    if (mg_n < sp_next_min1_c[p]) begin
                        sp_next_min2_c[p] = sp_next_min1_c[p];
                        sp_next_min1_c[p] = mg_n;
                        sp_next_idx1_c[p] = s2_k_r[e];
                    end else if (mg_n < sp_next_min2_c[p]) begin
                        sp_next_min2_c[p] = mg_n;
                    end
                end
            end
        end
    end

    // Consumer combinational: compute nc_n and upd_clamped from ping-pong LUTRAM read!
    always_comb begin
        logic signed [Q_MSG-1:0] v_n, c_n, nc_n;
        logic signed [Q_ACC:0]   mc_ext, nc_ext, c_ext, upd_ext;
        logic [Q_MSG-2:0]        m1s_n, m2s_n, mag_n;
        logic signed [Q_ACC-1:0] upd_clamped;
        logic sg;
        localparam int PER_E = 1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W;
        v_n = '0; c_n = '0; nc_n = '0; mc_ext = '0; nc_ext = '0; c_ext = '0; upd_ext = '0;
        m1s_n = '0; m2s_n = '0; mag_n = '0; upd_clamped = '0; sg = 1'b0;
        for (int e = 0; e < E; e++) begin
            logic evld_e;
            logic [DEG_W-1:0] k_e;
            logic signed [Q_ACC-1:0] qa_n;
            evld_e = sp_meta_q_c[3 + CYC_W + (e+1)*PER_E - 1];
            k_e    = sp_meta_q_c[3 + CYC_W + e*PER_E +: DEG_W];
            qa_n   = '0;
            for (int p = 0; p < P_C; p++) begin
                sp_ex_nc_c[e][p]  = '0;
                sp_ex_upd_c[e][p] = '0;
                if (sp_gvld_q_c[p] && evld_e) begin
                    v_n = $signed(sp_vn_q_c[e][p*2*Q_MSG +: Q_MSG]);
                    c_n = $signed(sp_vn_q_c[e][p*2*Q_MSG + Q_MSG +: Q_MSG]);
                    sg  = v_n[Q_MSG-1];
                    m1s_n = (sp_min1_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p] >> 1) + (sp_min1_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p] >> 2);
                    m2s_n = (sp_min2_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p] >> 1) + (sp_min2_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p] >> 2);
                    mag_n = (k_e == sp_idx1_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p]) ? m2s_n : m1s_n;
                    nc_n  = (sp_ps_r[sp_dr_s1_tid_r][sp_dr_s1_buf_r][p] ^ sg) ? -$signed({1'b0, mag_n}) : $signed({1'b0, mag_n});
                    sp_ex_nc_c[e][p] = nc_n;

                    // Exact delta = nc_n - c_old (range [-30,+30], fits signed Q_ACC=7 bits!)
                    // Stage 4 applies clamp_acc(marg_live + delta) -> 0 lost updates on repeated pats!
                    nc_ext  = {{(Q_ACC+1-Q_MSG){nc_n[Q_MSG-1]}}, nc_n};
                    c_ext   = {{(Q_ACC+1-Q_MSG){c_n[Q_MSG-1]}},  c_n};
                    upd_ext = nc_ext - c_ext;
                    sp_ex_upd_c[e][p] = upd_ext[Q_ACC-1:0];
                end
            end
        end
    end

    logic [CYC_W-1:0] init_s2_idx_r;
    logic             init_s2_vld_r, init_s2_tid_r;

    // --- Inlined pattern -> check-round incidence ROM for inline GF(2) syndrome (BB144: 122 pats, max_deg=6) ---
    localparam int INC_MAX_DEG = 6;
    (* rom_style = "distributed" *) localparam logic [2:0] INC_CNT [0:NUM_PAT-1] = '{
        3'd3, 3'd3, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd3, 3'd6, 3'd3, 3'd4, 3'd3, 3'd2, 3'd3, 3'd5, 3'd3, 3'd3, 3'd6, 3'd3
    };
    (* rom_style = "distributed" *) localparam logic [3:0] INC_R [0:NUM_PAT-1][0:INC_MAX_DEG-1] = '{
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd1, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd1, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd1, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd1, 4'd1, 4'd1, 4'd1, 4'd0 },
        '{ 4'd0, 4'd1, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd1, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd1, 4'd1, 4'd1, 4'd1, 4'd1 },
        '{ 4'd1, 4'd1, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd1, 4'd2, 4'd2, 4'd0, 4'd0 },
        '{ 4'd1, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd2, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd2, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd2, 4'd2, 4'd2, 4'd2, 4'd0 },
        '{ 4'd1, 4'd2, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd2, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd2, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd2, 4'd2, 4'd2, 4'd2, 4'd2 },
        '{ 4'd2, 4'd2, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd2, 4'd3, 4'd3, 4'd0, 4'd0 },
        '{ 4'd2, 4'd2, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd3, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd3, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd2, 4'd3, 4'd3, 4'd3, 4'd3, 4'd0 },
        '{ 4'd2, 4'd3, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd3, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd3, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd3, 4'd3, 4'd3, 4'd3, 4'd3 },
        '{ 4'd3, 4'd3, 4'd3, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd3, 4'd4, 4'd4, 4'd0, 4'd0 },
        '{ 4'd3, 4'd3, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd4, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd4, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd3, 4'd4, 4'd4, 4'd4, 4'd4, 4'd0 },
        '{ 4'd3, 4'd4, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd4, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd4, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd4, 4'd4, 4'd4, 4'd4, 4'd4 },
        '{ 4'd4, 4'd4, 4'd4, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd4, 4'd5, 4'd5, 4'd0, 4'd0 },
        '{ 4'd4, 4'd4, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd5, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd5, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd4, 4'd5, 4'd5, 4'd5, 4'd5, 4'd0 },
        '{ 4'd4, 4'd5, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd5, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd5, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd5, 4'd5, 4'd5, 4'd5, 4'd5 },
        '{ 4'd5, 4'd5, 4'd5, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd5, 4'd6, 4'd6, 4'd0, 4'd0 },
        '{ 4'd5, 4'd5, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd6, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd6, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd5, 4'd6, 4'd6, 4'd6, 4'd6, 4'd0 },
        '{ 4'd5, 4'd6, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd6, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd6, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd6, 4'd6, 4'd6, 4'd6, 4'd6 },
        '{ 4'd6, 4'd6, 4'd6, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd6, 4'd7, 4'd7, 4'd0, 4'd0 },
        '{ 4'd6, 4'd6, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd7, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd7, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd6, 4'd7, 4'd7, 4'd7, 4'd7, 4'd0 },
        '{ 4'd6, 4'd7, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd7, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd7, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd7, 4'd7, 4'd7, 4'd7, 4'd7 },
        '{ 4'd7, 4'd7, 4'd7, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd7, 4'd8, 4'd8, 4'd0, 4'd0 },
        '{ 4'd7, 4'd7, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd8, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd8, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd7, 4'd8, 4'd8, 4'd8, 4'd8, 4'd0 },
        '{ 4'd7, 4'd8, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd8, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd8, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd8, 4'd8, 4'd8, 4'd8, 4'd8 },
        '{ 4'd8, 4'd8, 4'd8, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd8, 4'd9, 4'd9, 4'd0, 4'd0 },
        '{ 4'd8, 4'd8, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd9, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd8, 4'd9, 4'd9, 4'd9, 4'd9, 4'd0 },
        '{ 4'd8, 4'd9, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd9, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd9, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd9, 4'd9, 4'd9, 4'd9, 4'd9 },
        '{ 4'd9, 4'd9, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd9, 4'd10, 4'd10, 4'd0, 4'd0 },
        '{ 4'd9, 4'd9, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd10, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd10, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd10, 4'd10, 4'd10, 4'd10, 4'd0 },
        '{ 4'd9, 4'd10, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd10, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd10, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd10, 4'd10, 4'd10, 4'd10, 4'd10 },
        '{ 4'd10, 4'd10, 4'd10, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd10, 4'd11, 4'd11, 4'd0, 4'd0 },
        '{ 4'd10, 4'd10, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd11, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd11, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd11, 4'd11, 4'd11, 4'd11, 4'd0 },
        '{ 4'd10, 4'd11, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd11, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd11, 4'd12, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd11, 4'd11, 4'd11, 4'd11, 4'd11 },
        '{ 4'd11, 4'd11, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd11, 4'd12, 4'd12, 4'd0, 4'd0 },
        '{ 4'd11, 4'd11, 4'd12, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd12, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd12, 4'd12, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd12, 4'd12, 4'd12, 4'd12, 4'd0 },
        '{ 4'd11, 4'd12, 4'd12, 4'd0, 4'd0, 4'd0 },
        '{ 4'd12, 4'd12, 4'd12, 4'd0, 4'd0, 4'd0 },
        '{ 4'd12, 4'd12, 4'd12, 4'd12, 4'd12, 4'd12 },
        '{ 4'd12, 4'd12, 4'd12, 4'd0, 4'd0, 4'd0 }
    };
    (* rom_style = "distributed" *) localparam logic [3:0] INC_SA [0:NUM_PAT-1][0:INC_MAX_DEG-1] = '{
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd0, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd2, 4'd1, 4'd0 },
        '{ 4'd0, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd8, 4'd1, 4'd11, 4'd10, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd2, 4'd1, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd8, 4'd9, 4'd10, 4'd0, 4'd11 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd2, 4'd1, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd1, 4'd10, 4'd8, 4'd0, 4'd11 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd10, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd10, 4'd11, 4'd0 },
        '{ 4'd0, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd8, 4'd10, 4'd9 },
        '{ 4'd1, 4'd11, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd1, 4'd2, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd10, 4'd9, 4'd11, 4'd0, 4'd8 },
        '{ 4'd0, 4'd1, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd2, 4'd1, 4'd10, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd1, 4'd10, 4'd0, 4'd11, 4'd9, 4'd8 },
        '{ 4'd1, 4'd0, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd10, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd10, 4'd11, 4'd0 },
        '{ 4'd0, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd10, 4'd8, 4'd9 },
        '{ 4'd1, 4'd11, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd11, 4'd10, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd0, 4'd11, 4'd9, 4'd8, 4'd1 },
        '{ 4'd1, 4'd0, 4'd11, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd2, 4'd1, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd10, 4'd8, 4'd1, 4'd0, 4'd11 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd10, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd10, 4'd11, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd0, 4'd11, 4'd8, 4'd9, 4'd1 },
        '{ 4'd1, 4'd11, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd2, 4'd10, 4'd1, 4'd0 },
        '{ 4'd0, 4'd1, 4'd2, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd9, 4'd8, 4'd0, 4'd1, 4'd10, 4'd11 },
        '{ 4'd0, 4'd11, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd11, 4'd10, 4'd1, 4'd0, 4'd0 },
        '{ 4'd11, 4'd0, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd0, 4'd9, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd2, 4'd11, 4'd10, 4'd1, 4'd0 },
        '{ 4'd0, 4'd2, 4'd1, 4'd0, 4'd0, 4'd0 },
        '{ 4'd0, 4'd9, 4'd0, 4'd0, 4'd0, 4'd0 },
        '{ 4'd10, 4'd9, 4'd1, 4'd0, 4'd11, 4'd8 },
        '{ 4'd0, 4'd1, 4'd11, 4'd0, 4'd0, 4'd0 }
    };
    (* rom_style = "distributed" *) localparam logic [2:0] INC_SB [0:NUM_PAT-1][0:INC_MAX_DEG-1] = '{
        '{ 3'd1, 3'd0, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd1, 3'd2, 3'd5, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd1, 3'd0, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd2, 3'd2, 3'd3, 3'd0, 3'd5, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd1, 3'd2, 3'd5, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd1, 3'd0, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd3, 3'd2, 3'd2, 3'd5, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd1, 3'd2, 3'd5, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd1, 3'd0, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd2, 3'd3, 3'd5, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd2, 3'd4, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd1, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd2, 3'd5, 3'd1, 3'd4, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd2, 3'd5, 3'd2 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd1, 3'd5, 3'd2, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd1, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd3, 3'd5, 3'd2, 3'd0, 3'd0, 3'd2 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd2, 3'd5, 3'd1, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd3, 3'd5, 3'd0, 3'd0, 3'd2, 3'd2 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd2, 3'd4, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd1, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd2, 3'd5, 3'd1, 3'd4, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd5, 3'd2, 3'd2 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd2, 3'd5, 3'd4, 3'd1, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd0, 3'd2, 3'd2, 3'd3 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd1, 3'd2, 3'd5, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd1, 3'd0, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd2, 3'd5, 3'd2, 3'd3, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd2, 3'd4, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd1, 3'd5, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd2, 3'd5, 3'd1, 3'd4, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd0, 3'd0, 3'd2, 3'd2, 3'd3 },
        '{ 3'd3, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd4, 3'd2, 3'd1, 3'd5, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd1, 3'd5, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd2, 3'd2, 3'd0, 3'd3, 3'd5, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd4, 3'd2, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd3, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd0, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd5, 3'd1, 3'd0, 3'd0, 3'd0 },
        '{ 3'd0, 3'd2, 3'd4, 3'd1, 3'd5, 3'd0 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd1, 3'd0, 3'd0, 3'd0, 3'd0 },
        '{ 3'd5, 3'd2, 3'd3, 3'd0, 3'd0, 3'd2 },
        '{ 3'd0, 3'd3, 3'd0, 3'd0, 3'd0, 3'd0 }
    };

    // 1-bit 2D cyclic barrel shifter: variable sign-flip mask -> check round parity mask
    function automatic logic [71:0] qc_shift_fwd_bit(
        input logic [71:0]            vec_in,
        input logic [FULL_SA_W-1:0]   sa,
        input logic [FULL_SB_W-1:0]   sb
    );
        logic [11:0][5:0] g0, g1, g2, g3;
        int ca, cb;
        logic sb_ge3;
        logic [2:0] sb_m3;
        for (ca = 0; ca < 12; ca++)
            for (cb = 0; cb < 6; cb++)
                g0[ca][cb] = vec_in[ca*6 + cb];
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sa[1:0])
                    2'd0: g1[ca][cb] = g0[ca][cb];
                    2'd1: g1[ca][cb] = g0[(ca + 1) % 12][cb];
                    2'd2: g1[ca][cb] = g0[(ca + 2) % 12][cb];
                    default: g1[ca][cb] = g0[(ca + 3) % 12][cb];
                endcase
            end
        end
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sa[3:2])
                    2'd0: g2[ca][cb] = g1[ca][cb];
                    2'd1: g2[ca][cb] = g1[(ca + 4) % 12][cb];
                    default: g2[ca][cb] = g1[(ca + 8) % 12][cb];
                endcase
            end
        end
        sb_ge3 = (sb >= 3'd3);
        sb_m3  = sb_ge3 ? (sb - 3'd3) : sb;
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sb_m3[1:0])
                    2'd0: g3[ca][cb] = g2[ca][cb];
                    2'd1: g3[ca][cb] = g2[ca][(cb + 1) % 6];
                    default: g3[ca][cb] = g2[ca][(cb + 2) % 6];
                endcase
            end
        end
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                qc_shift_fwd_bit[ca*6 + cb] = sb_ge3 ? g3[ca][(cb + 3) % 6] : g3[ca][cb];
            end
        end
    endfunction

    logic [3:0]       win_base_r;
    assign win_base_rnd = win_base_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            win_base_r <= 4'd0;
            for (int sl = 0; sl < 2; sl++)
                for (int r = 0; r < ROUNDS; r++) syn_buf[sl][r] <= '0;
        end else begin
            if (syn_we) syn_buf[slot_sel][syn_rnd_addr] <= syn_wdata;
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
        ST_SP_PIPE,
        ST_SYN_PIPE,
        ST_SYN_CHK,
        ST_LU_RD,
        ST_LU_GATH,
        ST_LU_EX,
        ST_LU_WB,
        ST_DONE
    } state_t;

    state_t             state_r;
    logic [2:0]         leg_r;
    logic [7:0]         it_r, tot_it_r;
    logic               it_last_r, is_max_leg_r;
    logic [RND_W-1:0]   rnd_r;
    logic [COLOR_W-1:0] col_r;
    logic [GRP_W-1:0]   grp_r;
    logic [3:0]         t_r;        // packed cycle index within round (0..5)
    logic               k_done_r;
    logic [CYC_W-1:0]   init_idx_r, init_s1_idx_r;
    logic               init_s1_vld_r;
    logic [LANES-1:0]   syn_par_r [0:1];
    logic [1:0]         syn_ok_r;
    logic [31:0]        cyc_r;
    logic               load_ps_r;

    assign busy = (state_r != ST_IDLE) && (state_r != ST_DONE);

    logic [RND_W-1:0] sched_rnd, phys_syn_rnd;
    always_comb begin
        if (state_r == ST_SP_PIPE) begin
            sched_rnd    = SP_RND[sp_sl_r];
            phys_syn_rnd = SP_RND[sp_sl_r];
        end else if (WINDOW_MODE) begin
            if (rnd_r == '0)                        sched_rnd = '0;
            else if (int'(rnd_r) == ACT_ROUNDS - 1) sched_rnd = RND_W'(ROUNDS - 1);
            else                                    sched_rnd = RND_W'(1);
            phys_syn_rnd = RND_W'(wrap_idx(int'(win_base_r) + int'(rnd_r), WIN_W));
        end else begin
            sched_rnd    = rnd_r;
            phys_syn_rnd = rnd_r;
        end
    end

    // Static 5-config ID for K_col=2 (0:r0c0g0, 1:r0c0g1, 2:r0c1g0, 3:midc0, 4:midc1)
    logic [2:0] rd_cfg_c, s1_cfg_r, s1b_cfg_r, s2_cfg_r, ex_cfg_r;
    always_comb begin
        logic c_sel, g_sel;
        c_sel = (state_r == ST_SP_PIPE) ? SP_COL[sp_sl_r] : col_r;
        g_sel = (state_r == ST_SP_PIPE) ? SP_GRP[sp_sl_r] : grp_r;
        if (sched_rnd == '0) begin
            if (!c_sel) rd_cfg_c = (!g_sel) ? 3'd0 : 3'd1;
            else        rd_cfg_c = 3'd2;
        end else begin
            rd_cfg_c = (!c_sel) ? 3'd3 : 3'd4;
        end
    end

    // 1-cycle registered E3 ROM prefetch (cuts rnd_r -> E3 ROM -> LUTRAM async read path!)
    function automatic [RND_W-1:0] calc_sched_rnd(input [RND_W-1:0] rr);
        if (WINDOW_MODE) begin
            if (rr == '0)                        calc_sched_rnd = '0;
            else if (int'(rr) == ACT_ROUNDS - 1) calc_sched_rnd = RND_W'(ROUNDS - 1);
            else                                 calc_sched_rnd = RND_W'(1);
        end else begin
            calc_sched_rnd = rr;
        end
    endfunction

    logic              pf_we;
    logic [CYC_W-1:0]  pf_cidx_c;
    (* keep = "true", dont_touch = "true" *) logic [E-1:0]      pf_vld_c;
    (* keep = "true", dont_touch = "true" *) logic [PAT_W-1:0]  pf_pat_c  [0:E-1];
    (* keep = "true", dont_touch = "true" *) logic [BANK_W-1:0] pf_bank_c [0:E-1];
    (* keep = "true", dont_touch = "true" *) logic [ROW_W-1:0]  pf_row_c  [0:E-1];
    (* keep = "true", dont_touch = "true" *) logic [DEG_W-1:0]  pf_k_c    [0:E-1];
    (* keep = "true", dont_touch = "true" *) logic [FULL_SA_W-1:0] pf_sa_c[0:E-1];
    (* keep = "true", dont_touch = "true" *) logic [FULL_SB_W-1:0] pf_sb_c[0:E-1];

    (* shreg_extract = "no", ram_style = "registers" *) logic [CYC_W-1:0]  rd_cidx_r;
    (* shreg_extract = "no", ram_style = "registers" *) logic [E-1:0]      rd_vld_r;
    (* shreg_extract = "no", ram_style = "registers" *) logic [PAT_W-1:0]  rd_pat_r  [0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [BANK_W-1:0] rd_bank_r [0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [B-1:0]      rd_bank_onehot_r [0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [ROW_W-1:0]  rd_row_r  [0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [DEG_W-1:0]  rd_k_r    [0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [FULL_SA_W-1:0] rd_sa_r[0:E-1];
    (* shreg_extract = "no", ram_style = "registers" *) logic [FULL_SB_W-1:0] rd_sb_r[0:E-1];

    always_comb begin
        for (int e = 0; e < E; e++) begin
            int idx;
            logic [8:0] ent;
            idx          = int'(pf_cidx_c) * E + e;
            pf_vld_c[e]  = E3_VLD[idx];
            ent          = E3_ENT[idx];
            pf_pat_c[e]  = E3_PAT[idx];
            pf_bank_c[e] = E3_BANK[idx];
            pf_row_c[e]  = E3_ROW[idx];
            pf_k_c[e]    = E3_K[idx];
            pf_sa_c[e]   = FULL_SHIFT_A[ent];
            pf_sb_c[e]   = FULL_SHIFT_B[ent];
        end
    end

    // Inline GF(2) syndrome update (v5.8c):
    // 1) Registered init_sign_vec_r cuts u_lam_sram/u_lam0_sram BRAM clk-to-Q off BS!
    // 2) Shares 6 INIT 1-bit BS with lane e=0 S4 BS (24 -> 18 shifters, -25%!)
    //    and collapses 2 duplicate 13x72 XOR trees into 1 shared balanced tree!
    logic [LANES-1:0]  syn_res_next_c [0:ROUNDS-1];
    logic [LANES-1:0]  sh_vec_c       [0:E-1];
    logic [PAT_W-1:0]  sh_pat_c       [0:E-1];
    logic [E-1:0]      sh_vld_c;
    logic [LANES-1:0]  s4_sh_c        [0:E-1][0:INC_MAX_DEG-1];
    logic [ROUNDS-1:0] s4_rm_c        [0:E-1][0:INC_MAX_DEG-1];
    logic              is_init_syn_c, syn_base_tid_c;

    always_comb begin
        is_init_syn_c  = (state_r == ST_INIT_PIPE);
        syn_base_tid_c = is_init_syn_c ? init_s2_tid_r : s4_tid_r;

        // Share lane e=0 shifters between INIT (registered init_sign_vec_r) and S4
        sh_vec_c[0] = is_init_syn_c ? init_sign_vec_r : s4_flip_r[0];
        sh_pat_c[0] = is_init_syn_c ? init_s2_idx_r[PAT_W-1:0] : s4_pat_r[0];
        sh_vld_c[0] = is_init_syn_c
            ? (init_s2_vld_r && !slot_done_r[init_s2_tid_r] && (int'(init_s2_idx_r) < NUM_PAT))
            : (s4_vld_r && s4_evld_r[0]);

        sh_vec_c[1] = s4_flip_r[1];
        sh_pat_c[1] = s4_pat_r[1];
        sh_vld_c[1] = !is_init_syn_c && s4_vld_r && s4_evld_r[1];

        sh_vec_c[2] = s4_flip_r[2];
        sh_pat_c[2] = s4_pat_r[2];
        sh_vld_c[2] = !is_init_syn_c && s4_vld_r && s4_evld_r[2];

        // Parallel 1-bit 2D QC barrel shifts (18 total shifters instead of 24!)
        for (int e = 0; e < E; e++) begin
            for (int k = 0; k < INC_MAX_DEG; k++) begin
                s4_sh_c[e][k] = qc_shift_fwd_bit(sh_vec_c[e], INC_SA[sh_pat_c[e]][k], INC_SB[sh_pat_c[e]][k]);
                s4_rm_c[e][k] = '0;
                if (sh_vld_c[e] && (k < int'(INC_CNT[sh_pat_c[e]])))
                    s4_rm_c[e][k][INC_R[sh_pat_c[e]][k]] = 1'b1;
            end
        end

        // Single shared balanced per-round XOR tree (2 LUT6 levels!)
        for (int r = 0; r < ROUNDS; r++) begin
            logic [LANES-1:0] s_e [0:E-1];
            for (int e = 0; e < E; e++) begin
                logic [LANES-1:0] e_lo, e_hi;
                e_lo = (s4_rm_c[e][0][r] ? s4_sh_c[e][0] : '0)
                     ^ (s4_rm_c[e][1][r] ? s4_sh_c[e][1] : '0)
                     ^ (s4_rm_c[e][2][r] ? s4_sh_c[e][2] : '0);
                e_hi = (s4_rm_c[e][3][r] ? s4_sh_c[e][3] : '0)
                     ^ (s4_rm_c[e][4][r] ? s4_sh_c[e][4] : '0)
                     ^ (s4_rm_c[e][5][r] ? s4_sh_c[e][5] : '0);
                s_e[e] = e_lo ^ e_hi;
            end
            syn_res_next_c[r] = syn_res_r[syn_base_tid_c][r] ^ (s_e[0] ^ s_e[1] ^ s_e[2]);
        end
    end

    // Pipeline tracking registers (5-stage ST_P2_PIPE: RD -> GATH -> EX -> SCAT -> WB)
    logic              s1_vld_r, s1b_vld_r, s2_vld_r, s3_vld_r, s4_vld_r, s5_vld_r;
    logic              s1_is_p2_r, s1b_is_p2_r, s2_is_p2_r;
    logic              s1_syn_last_r, s1b_syn_last_r;
    logic [RND_W-1:0]  s1_syn_rnd_r, s1b_syn_rnd_r;
    logic [RND_W-1:0]  phys_syn_rnd_s1b;
    assign phys_syn_rnd_s1b = (WINDOW_MODE != 0) ? RND_W'(wrap_idx(int'(win_base_r) + int'(s1b_syn_rnd_r), WIN_W)) : s1b_syn_rnd_r;
    logic [E-1:0]      s5_evld_r;
    logic [PAT_W-1:0]  s5_pat_r  [0:E-1];
    logic [LANES*Q_ACC-1:0] s5_marg_r [0:E-1];
    logic [E-1:0]      fwd_sel_s4_r [0:E-1];
    logic [E-1:0]      fwd_sel_s5_r [0:E-1];
    logic [BANK_W-1:0] lu_bank_r;
    logic [ROW_W-1:0]  lu_row_r;
    logic [1:0]        syn_final_ok_r;
    logic [CYC_W-1:0]  s1_cidx_r, s1b_cidx_r, s2_cidx_r, s3_cidx_r, s4_cidx_r;
    logic [E-1:0]      s1_evld_r, s1b_evld_r, s2_evld_r, s3_evld_r, s4_evld_r;
    logic [PAT_W-1:0]  s1_pat_r [0:E-1], s1b_pat_r [0:E-1], s2_pat_r [0:E-1], s3_pat_r [0:E-1], s4_pat_r [0:E-1];
    logic [BANK_W-1:0] s1_bank_r[0:E-1], s1b_bank_r[0:E-1], s2_bank_r[0:E-1], s3_bank_r[0:E-1], s4_bank_r[0:E-1];
    logic [ROW_W-1:0]  s1_row_r [0:E-1], s1b_row_r [0:E-1], s2_row_r [0:E-1], s3_row_r [0:E-1], s4_row_r [0:E-1];
    logic [DEG_W-1:0]  s1_k_r   [0:E-1], s1b_k_r   [0:E-1], s2_k_r   [0:E-1];
    logic [FULL_SA_W-1:0] s1_sa_r[0:E-1], s1b_sa_r[0:E-1], s2_sa_r[0:E-1], s3_sa_r[0:E-1];
    logic [FULL_SB_W-1:0] s1_sb_r[0:E-1], s1b_sb_r[0:E-1], s2_sb_r[0:E-1], s3_sb_r[0:E-1];
    logic [P_C-1:0]       s1b_lane_vld_r;
    logic [LANE_W-1:0]    s1b_lane_id_r [0:P_C-1];
    logic [LANES*Q_ACC-1:0] s1b_marg_row_r [0:E-1], s1b_snap_row_r [0:E-1];
    logic [LANES*Q_MSG-1:0] s1b_c2v_row_r  [0:E-1];

    // Exact pat_id RAW hazard interlock across all E=6 slots and s1..s4!
    logic p2_hazard;
    always_comb begin
        p2_hazard = 1'b0;
        if ((state_r == ST_P2_PIPE) && !k_done_r) begin
            if (tid_r == 1'b0) begin
                // C=2 C-Slow: age 1 (s1) and age 3 (s2) are ALWAYS the other shot!
                // Only age 2 (s1b) can belong to the same shot.
                for (int e1 = 0; e1 < E; e1++) begin
                    if (rd_vld_r[e1]) begin
                        for (int e2 = 0; e2 < E; e2++) begin
                            if (s1b_vld_r && s1b_is_p2_r && (s1b_tid_r == 1'b0) && s1b_evld_r[e2] && (s1b_pat_r[e2] == rd_pat_r[e1]))
                                p2_hazard = 1'b1;
                        end
                    end
                end
            end else begin
                p2_hazard = p2_stall_pair_r;
            end
        end
    end

    // LUT6-friendly 2D cyclic barrel shifter: variable lane (da,db) -> check lane (ca,cb)
    // Shift by (+sa, +sb) mod (12, 6): 2 stages on L=12 (4:1 + 3:1) + 2 stages on M=6 (3:1 + 2:1)
    function automatic logic [71:0][Q_ACC-1:0] qc_shift_fwd_acc(
        input logic [LANES*Q_ACC-1:0] row_in,
        input logic [FULL_SA_W-1:0]   sa,
        input logic [FULL_SB_W-1:0]   sb
    );
        logic [11:0][5:0][Q_ACC-1:0] g0, g1, g2, g3;
        int ca, cb;
        logic sb_ge3;
        logic [2:0] sb_m3;
        for (ca = 0; ca < 12; ca++)
            for (cb = 0; cb < 6; cb++)
                g0[ca][cb] = row_in[(ca*6 + cb)*Q_ACC +: Q_ACC];
        // A-stage 1: shift by sa[1:0] (0,1,2,3)
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sa[1:0])
                    2'd0: g1[ca][cb] = g0[ca][cb];
                    2'd1: g1[ca][cb] = g0[(ca + 1) % 12][cb];
                    2'd2: g1[ca][cb] = g0[(ca + 2) % 12][cb];
                    default: g1[ca][cb] = g0[(ca + 3) % 12][cb];
                endcase
            end
        end
        // A-stage 2: shift by sa[3:2]*4 (0,4,8)
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sa[3:2])
                    2'd0: g2[ca][cb] = g1[ca][cb];
                    2'd1: g2[ca][cb] = g1[(ca + 4) % 12][cb];
                    default: g2[ca][cb] = g1[(ca + 8) % 12][cb];
                endcase
            end
        end
        // B-stage 1: shift by sb % 3 (0,1,2) — note: 3 is not a power of 2!
        sb_ge3 = (sb >= 3'd3);
        sb_m3  = sb_ge3 ? (sb - 3'd3) : sb;
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                unique case (sb_m3[1:0])
                    2'd0: g3[ca][cb] = g2[ca][cb];
                    2'd1: g3[ca][cb] = g2[ca][(cb + 1) % 6];
                    default: g3[ca][cb] = g2[ca][(cb + 2) % 6];
                endcase
            end
        end
        // B-stage 2: shift by (sb >= 3) ? 3 : 0
        for (ca = 0; ca < 12; ca++) begin
            for (cb = 0; cb < 6; cb++) begin
                qc_shift_fwd_acc[ca*6 + cb] = sb_ge3 ? g3[ca][(cb + 3) % 6] : g3[ca][cb];
            end
        end
    endfunction

    // Inverse 2D cyclic barrel shifter: check lane (ca,cb) -> variable lane (da,db)
    // Packs {hit_bit, upd[7:0]} = 9 bits per lane, shifts by (-sa, -sb) mod (12, 6).
    function automatic logic [71:0][Q_ACC:0] qc_shift_inv_hu(
        input logic [71:0]            hit_in,
        input logic [Q_ACC-1:0]       upd_in [0:71],
        input logic [FULL_SA_W-1:0]   sa,
        input logic [FULL_SB_W-1:0]   sb
    );
        logic [11:0][5:0][Q_ACC:0] g0, g1, g2, g3;
        int da, db;
        logic sb_ge3;
        logic [2:0] sb_m3;
        for (da = 0; da < 12; da++)
            for (db = 0; db < 6; db++)
                g0[da][db] = {hit_in[da*6 + db], upd_in[da*6 + db]};
        // A-stage 1: shift by -sa[1:0]
        for (da = 0; da < 12; da++) begin
            for (db = 0; db < 6; db++) begin
                unique case (sa[1:0])
                    2'd0: g1[da][db] = g0[da][db];
                    2'd1: g1[da][db] = g0[(da + 11) % 12][db];
                    2'd2: g1[da][db] = g0[(da + 10) % 12][db];
                    default: g1[da][db] = g0[(da + 9) % 12][db];
                endcase
            end
        end
        // A-stage 2: shift by -sa[3:2]*4
        for (da = 0; da < 12; da++) begin
            for (db = 0; db < 6; db++) begin
                unique case (sa[3:2])
                    2'd0: g2[da][db] = g1[da][db];
                    2'd1: g2[da][db] = g1[(da + 8) % 12][db];
                    default: g2[da][db] = g1[(da + 4) % 12][db];
                endcase
            end
        end
        // B-stage 1: shift by -(sb % 3)
        sb_ge3 = (sb >= 3'd3);
        sb_m3  = sb_ge3 ? (sb - 3'd3) : sb;
        for (da = 0; da < 12; da++) begin
            for (db = 0; db < 6; db++) begin
                unique case (sb_m3[1:0])
                    2'd0: g3[da][db] = g2[da][db];
                    2'd1: g3[da][db] = g2[da][(db + 5) % 6];
                    default: g3[da][db] = g2[da][(db + 4) % 6];
                endcase
            end
        end
        // B-stage 2: shift by -((sb >= 3) ? 3 : 0)
        for (da = 0; da < 12; da++) begin
            for (db = 0; db < 6; db++) begin
                qc_shift_inv_hu[da*6 + db] = sb_ge3 ? g3[da][(db + 3) % 6] : g3[da][db];
            end
        end
    endfunction

    // Pre-muxed SRAM bank rows for E=6 slots
    logic [LANES*Q_ACC-1:0]  s1_marg_row_c [0:E-1];
    logic [LANES*Q_ACC-1:0]  s1_snap_row_c [0:E-1];
    logic [71:0][Q_ACC-1:0]  s1_marg_sh_c  [0:E-1];
    logic [71:0][Q_ACC-1:0]  s1_snap_sh_c  [0:E-1];
    logic [71:0][Q_ACC-1:0]  s1_p1_sh_c    [0:E-1];
    logic signed [Q_ACC-1:0] g_mval_p1_c   [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] s1_snap_dummy [0:E-1][0:P_C-1];
    logic signed [Q_ACC-1:0] g_mcur_c      [0:E-1][0:P_C-1];
    logic signed [Q_MSG-1:0] g_cval_c      [0:E-1][0:P_C-1];

    always_comb begin
        for (int e = 0; e < E; e++) begin
            // Stage 1: pure 9:1 bank mux (registered into s1b_*_row_r -> breaks cross-die route!)
            s1_marg_row_c[e] = marg_q_b[s1_bank_r[e]];
            s1_snap_row_c[e] = snap_q_b[s1_bank_r[e]];
            // Stage 1b: 2D QC barrel shifter driven strictly from registered s1b_*_row_r!
            s1_marg_sh_c[e]  = qc_shift_fwd_acc(s1b_marg_row_r[e], s1b_sa_r[e], s1b_sb_r[e]);
            // v5.9_sp: s1_snap_sh_c eliminated (-3x 504-bit barrel shifters!)
            s1_snap_sh_c[e]  = '0;
            s1_p1_sh_c[e]    = s1_marg_sh_c[e];
        end
    end

    // Static 5-config GATH mux (avg 3.45:1, max 5:1 — replaces 720 dynamic 72:1 muxes!)
    always_comb begin
        for (int e = 0; e < E; e++) begin
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][0] = s1_p1_sh_c[e][0]; s1_snap_dummy[e][0] = s1_snap_sh_c[e][0]; g_mcur_c[e][0] = s1_marg_sh_c[e][0]; g_cval_c[e][0] = $signed(s1b_c2v_row_r[e][0 +: 5]); end
                3'd2: begin g_mval_p1_c[e][0] = s1_p1_sh_c[e][1]; s1_snap_dummy[e][0] = s1_snap_sh_c[e][1]; g_mcur_c[e][0] = s1_marg_sh_c[e][1]; g_cval_c[e][0] = $signed(s1b_c2v_row_r[e][5 +: 5]); end
                3'd3: begin g_mval_p1_c[e][0] = s1_p1_sh_c[e][6]; s1_snap_dummy[e][0] = s1_snap_sh_c[e][6]; g_mcur_c[e][0] = s1_marg_sh_c[e][6]; g_cval_c[e][0] = $signed(s1b_c2v_row_r[e][30 +: 5]); end
                3'd4: begin g_mval_p1_c[e][0] = s1_p1_sh_c[e][8]; s1_snap_dummy[e][0] = s1_snap_sh_c[e][8]; g_mcur_c[e][0] = s1_marg_sh_c[e][8]; g_cval_c[e][0] = $signed(s1b_c2v_row_r[e][40 +: 5]); end
                3'd1: begin g_mval_p1_c[e][0] = s1_p1_sh_c[e][48]; s1_snap_dummy[e][0] = s1_snap_sh_c[e][48]; g_mcur_c[e][0] = s1_marg_sh_c[e][48]; g_cval_c[e][0] = $signed(s1b_c2v_row_r[e][240 +: 5]); end
                default: begin g_mval_p1_c[e][0] = '0; s1_snap_dummy[e][0] = '0; g_mcur_c[e][0] = '0; g_cval_c[e][0] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][1] = s1_p1_sh_c[e][3]; s1_snap_dummy[e][1] = s1_snap_sh_c[e][3]; g_mcur_c[e][1] = s1_marg_sh_c[e][3]; g_cval_c[e][1] = $signed(s1b_c2v_row_r[e][15 +: 5]); end
                3'd2: begin g_mval_p1_c[e][1] = s1_p1_sh_c[e][4]; s1_snap_dummy[e][1] = s1_snap_sh_c[e][4]; g_mcur_c[e][1] = s1_marg_sh_c[e][4]; g_cval_c[e][1] = $signed(s1b_c2v_row_r[e][20 +: 5]); end
                3'd3: begin g_mval_p1_c[e][1] = s1_p1_sh_c[e][9]; s1_snap_dummy[e][1] = s1_snap_sh_c[e][9]; g_mcur_c[e][1] = s1_marg_sh_c[e][9]; g_cval_c[e][1] = $signed(s1b_c2v_row_r[e][45 +: 5]); end
                3'd4: begin g_mval_p1_c[e][1] = s1_p1_sh_c[e][12]; s1_snap_dummy[e][1] = s1_snap_sh_c[e][12]; g_mcur_c[e][1] = s1_marg_sh_c[e][12]; g_cval_c[e][1] = $signed(s1b_c2v_row_r[e][60 +: 5]); end
                3'd1: begin g_mval_p1_c[e][1] = s1_p1_sh_c[e][51]; s1_snap_dummy[e][1] = s1_snap_sh_c[e][51]; g_mcur_c[e][1] = s1_marg_sh_c[e][51]; g_cval_c[e][1] = $signed(s1b_c2v_row_r[e][255 +: 5]); end
                default: begin g_mval_p1_c[e][1] = '0; s1_snap_dummy[e][1] = '0; g_mcur_c[e][1] = '0; g_cval_c[e][1] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd2: begin g_mval_p1_c[e][2] = s1_p1_sh_c[e][6]; s1_snap_dummy[e][2] = s1_snap_sh_c[e][6]; g_mcur_c[e][2] = s1_marg_sh_c[e][6]; g_cval_c[e][2] = $signed(s1b_c2v_row_r[e][30 +: 5]); end
                3'd0: begin g_mval_p1_c[e][2] = s1_p1_sh_c[e][8]; s1_snap_dummy[e][2] = s1_snap_sh_c[e][8]; g_mcur_c[e][2] = s1_marg_sh_c[e][8]; g_cval_c[e][2] = $signed(s1b_c2v_row_r[e][40 +: 5]); end
                3'd4: begin g_mval_p1_c[e][2] = s1_p1_sh_c[e][16]; s1_snap_dummy[e][2] = s1_snap_sh_c[e][16]; g_mcur_c[e][2] = s1_marg_sh_c[e][16]; g_cval_c[e][2] = $signed(s1b_c2v_row_r[e][80 +: 5]); end
                3'd3: begin g_mval_p1_c[e][2] = s1_p1_sh_c[e][24]; s1_snap_dummy[e][2] = s1_snap_sh_c[e][24]; g_mcur_c[e][2] = s1_marg_sh_c[e][24]; g_cval_c[e][2] = $signed(s1b_c2v_row_r[e][120 +: 5]); end
                3'd1: begin g_mval_p1_c[e][2] = s1_p1_sh_c[e][56]; s1_snap_dummy[e][2] = s1_snap_sh_c[e][56]; g_mcur_c[e][2] = s1_marg_sh_c[e][56]; g_cval_c[e][2] = $signed(s1b_c2v_row_r[e][280 +: 5]); end
                default: begin g_mval_p1_c[e][2] = '0; s1_snap_dummy[e][2] = '0; g_mcur_c[e][2] = '0; g_cval_c[e][2] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd2: begin g_mval_p1_c[e][3] = s1_p1_sh_c[e][9]; s1_snap_dummy[e][3] = s1_snap_sh_c[e][9]; g_mcur_c[e][3] = s1_marg_sh_c[e][9]; g_cval_c[e][3] = $signed(s1b_c2v_row_r[e][45 +: 5]); end
                3'd0: begin g_mval_p1_c[e][3] = s1_p1_sh_c[e][11]; s1_snap_dummy[e][3] = s1_snap_sh_c[e][11]; g_mcur_c[e][3] = s1_marg_sh_c[e][11]; g_cval_c[e][3] = $signed(s1b_c2v_row_r[e][55 +: 5]); end
                3'd4: begin g_mval_p1_c[e][3] = s1_p1_sh_c[e][20]; s1_snap_dummy[e][3] = s1_snap_sh_c[e][20]; g_mcur_c[e][3] = s1_marg_sh_c[e][20]; g_cval_c[e][3] = $signed(s1b_c2v_row_r[e][100 +: 5]); end
                3'd3: begin g_mval_p1_c[e][3] = s1_p1_sh_c[e][27]; s1_snap_dummy[e][3] = s1_snap_sh_c[e][27]; g_mcur_c[e][3] = s1_marg_sh_c[e][27]; g_cval_c[e][3] = $signed(s1b_c2v_row_r[e][135 +: 5]); end
                3'd1: begin g_mval_p1_c[e][3] = s1_p1_sh_c[e][59]; s1_snap_dummy[e][3] = s1_snap_sh_c[e][59]; g_mcur_c[e][3] = s1_marg_sh_c[e][59]; g_cval_c[e][3] = $signed(s1b_c2v_row_r[e][295 +: 5]); end
                default: begin g_mval_p1_c[e][3] = '0; s1_snap_dummy[e][3] = '0; g_mcur_c[e][3] = '0; g_cval_c[e][3] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][4] = s1_p1_sh_c[e][13]; s1_snap_dummy[e][4] = s1_snap_sh_c[e][13]; g_mcur_c[e][4] = s1_marg_sh_c[e][13]; g_cval_c[e][4] = $signed(s1b_c2v_row_r[e][65 +: 5]); end
                3'd2: begin g_mval_p1_c[e][4] = s1_p1_sh_c[e][14]; s1_snap_dummy[e][4] = s1_snap_sh_c[e][14]; g_mcur_c[e][4] = s1_marg_sh_c[e][14]; g_cval_c[e][4] = $signed(s1b_c2v_row_r[e][70 +: 5]); end
                3'd3: begin g_mval_p1_c[e][4] = s1_p1_sh_c[e][42]; s1_snap_dummy[e][4] = s1_snap_sh_c[e][42]; g_mcur_c[e][4] = s1_marg_sh_c[e][42]; g_cval_c[e][4] = $signed(s1b_c2v_row_r[e][210 +: 5]); end
                3'd4: begin g_mval_p1_c[e][4] = s1_p1_sh_c[e][44]; s1_snap_dummy[e][4] = s1_snap_sh_c[e][44]; g_mcur_c[e][4] = s1_marg_sh_c[e][44]; g_cval_c[e][4] = $signed(s1b_c2v_row_r[e][220 +: 5]); end
                3'd1: begin g_mval_p1_c[e][4] = s1_p1_sh_c[e][61]; s1_snap_dummy[e][4] = s1_snap_sh_c[e][61]; g_mcur_c[e][4] = s1_marg_sh_c[e][61]; g_cval_c[e][4] = $signed(s1b_c2v_row_r[e][305 +: 5]); end
                default: begin g_mval_p1_c[e][4] = '0; s1_snap_dummy[e][4] = '0; g_mcur_c[e][4] = '0; g_cval_c[e][4] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][5] = s1_p1_sh_c[e][16]; s1_snap_dummy[e][5] = s1_snap_sh_c[e][16]; g_mcur_c[e][5] = s1_marg_sh_c[e][16]; g_cval_c[e][5] = $signed(s1b_c2v_row_r[e][80 +: 5]); end
                3'd2: begin g_mval_p1_c[e][5] = s1_p1_sh_c[e][17]; s1_snap_dummy[e][5] = s1_snap_sh_c[e][17]; g_mcur_c[e][5] = s1_marg_sh_c[e][17]; g_cval_c[e][5] = $signed(s1b_c2v_row_r[e][85 +: 5]); end
                3'd3: begin g_mval_p1_c[e][5] = s1_p1_sh_c[e][45]; s1_snap_dummy[e][5] = s1_snap_sh_c[e][45]; g_mcur_c[e][5] = s1_marg_sh_c[e][45]; g_cval_c[e][5] = $signed(s1b_c2v_row_r[e][225 +: 5]); end
                3'd4: begin g_mval_p1_c[e][5] = s1_p1_sh_c[e][48]; s1_snap_dummy[e][5] = s1_snap_sh_c[e][48]; g_mcur_c[e][5] = s1_marg_sh_c[e][48]; g_cval_c[e][5] = $signed(s1b_c2v_row_r[e][240 +: 5]); end
                3'd1: begin g_mval_p1_c[e][5] = s1_p1_sh_c[e][64]; s1_snap_dummy[e][5] = s1_snap_sh_c[e][64]; g_mcur_c[e][5] = s1_marg_sh_c[e][64]; g_cval_c[e][5] = $signed(s1b_c2v_row_r[e][320 +: 5]); end
                default: begin g_mval_p1_c[e][5] = '0; s1_snap_dummy[e][5] = '0; g_mcur_c[e][5] = '0; g_cval_c[e][5] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][6] = s1_p1_sh_c[e][18]; s1_snap_dummy[e][6] = s1_snap_sh_c[e][18]; g_mcur_c[e][6] = s1_marg_sh_c[e][18]; g_cval_c[e][6] = $signed(s1b_c2v_row_r[e][90 +: 5]); end
                3'd2: begin g_mval_p1_c[e][6] = s1_p1_sh_c[e][19]; s1_snap_dummy[e][6] = s1_snap_sh_c[e][19]; g_mcur_c[e][6] = s1_marg_sh_c[e][19]; g_cval_c[e][6] = $signed(s1b_c2v_row_r[e][95 +: 5]); end
                3'd4: begin g_mval_p1_c[e][6] = s1_p1_sh_c[e][52]; s1_snap_dummy[e][6] = s1_snap_sh_c[e][52]; g_mcur_c[e][6] = s1_marg_sh_c[e][52]; g_cval_c[e][6] = $signed(s1b_c2v_row_r[e][260 +: 5]); end
                3'd3: begin g_mval_p1_c[e][6] = s1_p1_sh_c[e][60]; s1_snap_dummy[e][6] = s1_snap_sh_c[e][60]; g_mcur_c[e][6] = s1_marg_sh_c[e][60]; g_cval_c[e][6] = $signed(s1b_c2v_row_r[e][300 +: 5]); end
                3'd1: begin g_mval_p1_c[e][6] = s1_p1_sh_c[e][66]; s1_snap_dummy[e][6] = s1_snap_sh_c[e][66]; g_mcur_c[e][6] = s1_marg_sh_c[e][66]; g_cval_c[e][6] = $signed(s1b_c2v_row_r[e][330 +: 5]); end
                default: begin g_mval_p1_c[e][6] = '0; s1_snap_dummy[e][6] = '0; g_mcur_c[e][6] = '0; g_cval_c[e][6] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][7] = s1_p1_sh_c[e][21]; s1_snap_dummy[e][7] = s1_snap_sh_c[e][21]; g_mcur_c[e][7] = s1_marg_sh_c[e][21]; g_cval_c[e][7] = $signed(s1b_c2v_row_r[e][105 +: 5]); end
                3'd2: begin g_mval_p1_c[e][7] = s1_p1_sh_c[e][22]; s1_snap_dummy[e][7] = s1_snap_sh_c[e][22]; g_mcur_c[e][7] = s1_marg_sh_c[e][22]; g_cval_c[e][7] = $signed(s1b_c2v_row_r[e][110 +: 5]); end
                3'd4: begin g_mval_p1_c[e][7] = s1_p1_sh_c[e][56]; s1_snap_dummy[e][7] = s1_snap_sh_c[e][56]; g_mcur_c[e][7] = s1_marg_sh_c[e][56]; g_cval_c[e][7] = $signed(s1b_c2v_row_r[e][280 +: 5]); end
                3'd3: begin g_mval_p1_c[e][7] = s1_p1_sh_c[e][63]; s1_snap_dummy[e][7] = s1_snap_sh_c[e][63]; g_mcur_c[e][7] = s1_marg_sh_c[e][63]; g_cval_c[e][7] = $signed(s1b_c2v_row_r[e][315 +: 5]); end
                3'd1: begin g_mval_p1_c[e][7] = s1_p1_sh_c[e][69]; s1_snap_dummy[e][7] = s1_snap_sh_c[e][69]; g_mcur_c[e][7] = s1_marg_sh_c[e][69]; g_cval_c[e][7] = $signed(s1b_c2v_row_r[e][345 +: 5]); end
                default: begin g_mval_p1_c[e][7] = '0; s1_snap_dummy[e][7] = '0; g_mcur_c[e][7] = '0; g_cval_c[e][7] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][8] = s1_p1_sh_c[e][1]; s1_snap_dummy[e][8] = s1_snap_sh_c[e][1]; g_mcur_c[e][8] = s1_marg_sh_c[e][1]; g_cval_c[e][8] = $signed(s1b_c2v_row_r[e][5 +: 5]); end
                3'd3: begin g_mval_p1_c[e][8] = s1_p1_sh_c[e][14]; s1_snap_dummy[e][8] = s1_snap_sh_c[e][14]; g_mcur_c[e][8] = s1_marg_sh_c[e][14]; g_cval_c[e][8] = $signed(s1b_c2v_row_r[e][70 +: 5]); end
                3'd2: begin g_mval_p1_c[e][8] = s1_p1_sh_c[e][24]; s1_snap_dummy[e][8] = s1_snap_sh_c[e][24]; g_mcur_c[e][8] = s1_marg_sh_c[e][24]; g_cval_c[e][8] = $signed(s1b_c2v_row_r[e][120 +: 5]); end
                3'd0: begin g_mval_p1_c[e][8] = s1_p1_sh_c[e][26]; s1_snap_dummy[e][8] = s1_snap_sh_c[e][26]; g_mcur_c[e][8] = s1_marg_sh_c[e][26]; g_cval_c[e][8] = $signed(s1b_c2v_row_r[e][130 +: 5]); end
                default: begin g_mval_p1_c[e][8] = '0; s1_snap_dummy[e][8] = '0; g_mcur_c[e][8] = '0; g_cval_c[e][8] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][9] = s1_p1_sh_c[e][4]; s1_snap_dummy[e][9] = s1_snap_sh_c[e][4]; g_mcur_c[e][9] = s1_marg_sh_c[e][4]; g_cval_c[e][9] = $signed(s1b_c2v_row_r[e][20 +: 5]); end
                3'd3: begin g_mval_p1_c[e][9] = s1_p1_sh_c[e][17]; s1_snap_dummy[e][9] = s1_snap_sh_c[e][17]; g_mcur_c[e][9] = s1_marg_sh_c[e][17]; g_cval_c[e][9] = $signed(s1b_c2v_row_r[e][85 +: 5]); end
                3'd2: begin g_mval_p1_c[e][9] = s1_p1_sh_c[e][27]; s1_snap_dummy[e][9] = s1_snap_sh_c[e][27]; g_mcur_c[e][9] = s1_marg_sh_c[e][27]; g_cval_c[e][9] = $signed(s1b_c2v_row_r[e][135 +: 5]); end
                3'd0: begin g_mval_p1_c[e][9] = s1_p1_sh_c[e][29]; s1_snap_dummy[e][9] = s1_snap_sh_c[e][29]; g_mcur_c[e][9] = s1_marg_sh_c[e][29]; g_cval_c[e][9] = $signed(s1b_c2v_row_r[e][145 +: 5]); end
                default: begin g_mval_p1_c[e][9] = '0; s1_snap_dummy[e][9] = '0; g_mcur_c[e][9] = '0; g_cval_c[e][9] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][10] = s1_p1_sh_c[e][19]; s1_snap_dummy[e][10] = s1_snap_sh_c[e][19]; g_mcur_c[e][10] = s1_marg_sh_c[e][19]; g_cval_c[e][10] = $signed(s1b_c2v_row_r[e][95 +: 5]); end
                3'd0: begin g_mval_p1_c[e][10] = s1_p1_sh_c[e][31]; s1_snap_dummy[e][10] = s1_snap_sh_c[e][31]; g_mcur_c[e][10] = s1_marg_sh_c[e][31]; g_cval_c[e][10] = $signed(s1b_c2v_row_r[e][155 +: 5]); end
                3'd2, 3'd3: begin g_mval_p1_c[e][10] = s1_p1_sh_c[e][32]; s1_snap_dummy[e][10] = s1_snap_sh_c[e][32]; g_mcur_c[e][10] = s1_marg_sh_c[e][32]; g_cval_c[e][10] = $signed(s1b_c2v_row_r[e][160 +: 5]); end
                default: begin g_mval_p1_c[e][10] = '0; s1_snap_dummy[e][10] = '0; g_mcur_c[e][10] = '0; g_cval_c[e][10] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][11] = s1_p1_sh_c[e][22]; s1_snap_dummy[e][11] = s1_snap_sh_c[e][22]; g_mcur_c[e][11] = s1_marg_sh_c[e][22]; g_cval_c[e][11] = $signed(s1b_c2v_row_r[e][110 +: 5]); end
                3'd0: begin g_mval_p1_c[e][11] = s1_p1_sh_c[e][34]; s1_snap_dummy[e][11] = s1_snap_sh_c[e][34]; g_mcur_c[e][11] = s1_marg_sh_c[e][34]; g_cval_c[e][11] = $signed(s1b_c2v_row_r[e][170 +: 5]); end
                3'd2, 3'd3: begin g_mval_p1_c[e][11] = s1_p1_sh_c[e][35]; s1_snap_dummy[e][11] = s1_snap_sh_c[e][35]; g_mcur_c[e][11] = s1_marg_sh_c[e][35]; g_cval_c[e][11] = $signed(s1b_c2v_row_r[e][175 +: 5]); end
                default: begin g_mval_p1_c[e][11] = '0; s1_snap_dummy[e][11] = '0; g_mcur_c[e][11] = '0; g_cval_c[e][11] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][12] = s1_p1_sh_c[e][36]; s1_snap_dummy[e][12] = s1_snap_sh_c[e][36]; g_mcur_c[e][12] = s1_marg_sh_c[e][36]; g_cval_c[e][12] = $signed(s1b_c2v_row_r[e][180 +: 5]); end
                3'd2, 3'd4: begin g_mval_p1_c[e][12] = s1_p1_sh_c[e][37]; s1_snap_dummy[e][12] = s1_snap_sh_c[e][37]; g_mcur_c[e][12] = s1_marg_sh_c[e][37]; g_cval_c[e][12] = $signed(s1b_c2v_row_r[e][185 +: 5]); end
                3'd3: begin g_mval_p1_c[e][12] = s1_p1_sh_c[e][50]; s1_snap_dummy[e][12] = s1_snap_sh_c[e][50]; g_mcur_c[e][12] = s1_marg_sh_c[e][50]; g_cval_c[e][12] = $signed(s1b_c2v_row_r[e][250 +: 5]); end
                default: begin g_mval_p1_c[e][12] = '0; s1_snap_dummy[e][12] = '0; g_mcur_c[e][12] = '0; g_cval_c[e][12] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][13] = s1_p1_sh_c[e][39]; s1_snap_dummy[e][13] = s1_snap_sh_c[e][39]; g_mcur_c[e][13] = s1_marg_sh_c[e][39]; g_cval_c[e][13] = $signed(s1b_c2v_row_r[e][195 +: 5]); end
                3'd2, 3'd4: begin g_mval_p1_c[e][13] = s1_p1_sh_c[e][40]; s1_snap_dummy[e][13] = s1_snap_sh_c[e][40]; g_mcur_c[e][13] = s1_marg_sh_c[e][40]; g_cval_c[e][13] = $signed(s1b_c2v_row_r[e][200 +: 5]); end
                3'd3: begin g_mval_p1_c[e][13] = s1_p1_sh_c[e][53]; s1_snap_dummy[e][13] = s1_snap_sh_c[e][53]; g_mcur_c[e][13] = s1_marg_sh_c[e][53]; g_cval_c[e][13] = $signed(s1b_c2v_row_r[e][265 +: 5]); end
                default: begin g_mval_p1_c[e][13] = '0; s1_snap_dummy[e][13] = '0; g_mcur_c[e][13] = '0; g_cval_c[e][13] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd2: begin g_mval_p1_c[e][14] = s1_p1_sh_c[e][42]; s1_snap_dummy[e][14] = s1_snap_sh_c[e][42]; g_mcur_c[e][14] = s1_marg_sh_c[e][42]; g_cval_c[e][14] = $signed(s1b_c2v_row_r[e][210 +: 5]); end
                3'd0: begin g_mval_p1_c[e][14] = s1_p1_sh_c[e][44]; s1_snap_dummy[e][14] = s1_snap_sh_c[e][44]; g_mcur_c[e][14] = s1_marg_sh_c[e][44]; g_cval_c[e][14] = $signed(s1b_c2v_row_r[e][220 +: 5]); end
                3'd4: begin g_mval_p1_c[e][14] = s1_p1_sh_c[e][55]; s1_snap_dummy[e][14] = s1_snap_sh_c[e][55]; g_mcur_c[e][14] = s1_marg_sh_c[e][55]; g_cval_c[e][14] = $signed(s1b_c2v_row_r[e][275 +: 5]); end
                3'd3: begin g_mval_p1_c[e][14] = s1_p1_sh_c[e][68]; s1_snap_dummy[e][14] = s1_snap_sh_c[e][68]; g_mcur_c[e][14] = s1_marg_sh_c[e][68]; g_cval_c[e][14] = $signed(s1b_c2v_row_r[e][340 +: 5]); end
                default: begin g_mval_p1_c[e][14] = '0; s1_snap_dummy[e][14] = '0; g_mcur_c[e][14] = '0; g_cval_c[e][14] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd2: begin g_mval_p1_c[e][15] = s1_p1_sh_c[e][45]; s1_snap_dummy[e][15] = s1_snap_sh_c[e][45]; g_mcur_c[e][15] = s1_marg_sh_c[e][45]; g_cval_c[e][15] = $signed(s1b_c2v_row_r[e][225 +: 5]); end
                3'd0: begin g_mval_p1_c[e][15] = s1_p1_sh_c[e][47]; s1_snap_dummy[e][15] = s1_snap_sh_c[e][47]; g_mcur_c[e][15] = s1_marg_sh_c[e][47]; g_cval_c[e][15] = $signed(s1b_c2v_row_r[e][235 +: 5]); end
                3'd4: begin g_mval_p1_c[e][15] = s1_p1_sh_c[e][58]; s1_snap_dummy[e][15] = s1_snap_sh_c[e][58]; g_mcur_c[e][15] = s1_marg_sh_c[e][58]; g_cval_c[e][15] = $signed(s1b_c2v_row_r[e][290 +: 5]); end
                3'd3: begin g_mval_p1_c[e][15] = s1_p1_sh_c[e][71]; s1_snap_dummy[e][15] = s1_snap_sh_c[e][71]; g_mcur_c[e][15] = s1_marg_sh_c[e][71]; g_cval_c[e][15] = $signed(s1b_c2v_row_r[e][355 +: 5]); end
                default: begin g_mval_p1_c[e][15] = '0; s1_snap_dummy[e][15] = '0; g_mcur_c[e][15] = '0; g_cval_c[e][15] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][16] = s1_p1_sh_c[e][2]; s1_snap_dummy[e][16] = s1_snap_sh_c[e][2]; g_mcur_c[e][16] = s1_marg_sh_c[e][2]; g_cval_c[e][16] = $signed(s1b_c2v_row_r[e][10 +: 5]); end
                3'd3: begin g_mval_p1_c[e][16] = s1_p1_sh_c[e][7]; s1_snap_dummy[e][16] = s1_snap_sh_c[e][7]; g_mcur_c[e][16] = s1_marg_sh_c[e][7]; g_cval_c[e][16] = $signed(s1b_c2v_row_r[e][35 +: 5]); end
                3'd0: begin g_mval_p1_c[e][16] = s1_p1_sh_c[e][49]; s1_snap_dummy[e][16] = s1_snap_sh_c[e][49]; g_mcur_c[e][16] = s1_marg_sh_c[e][49]; g_cval_c[e][16] = $signed(s1b_c2v_row_r[e][245 +: 5]); end
                3'd2: begin g_mval_p1_c[e][16] = s1_p1_sh_c[e][50]; s1_snap_dummy[e][16] = s1_snap_sh_c[e][50]; g_mcur_c[e][16] = s1_marg_sh_c[e][50]; g_cval_c[e][16] = $signed(s1b_c2v_row_r[e][250 +: 5]); end
                default: begin g_mval_p1_c[e][16] = '0; s1_snap_dummy[e][16] = '0; g_mcur_c[e][16] = '0; g_cval_c[e][16] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][17] = s1_p1_sh_c[e][10]; s1_snap_dummy[e][17] = s1_snap_sh_c[e][10]; g_mcur_c[e][17] = s1_marg_sh_c[e][10]; g_cval_c[e][17] = $signed(s1b_c2v_row_r[e][50 +: 5]); end
                3'd4: begin g_mval_p1_c[e][17] = s1_p1_sh_c[e][26]; s1_snap_dummy[e][17] = s1_snap_sh_c[e][26]; g_mcur_c[e][17] = s1_marg_sh_c[e][26]; g_cval_c[e][17] = $signed(s1b_c2v_row_r[e][130 +: 5]); end
                3'd0: begin g_mval_p1_c[e][17] = s1_p1_sh_c[e][52]; s1_snap_dummy[e][17] = s1_snap_sh_c[e][52]; g_mcur_c[e][17] = s1_marg_sh_c[e][52]; g_cval_c[e][17] = $signed(s1b_c2v_row_r[e][260 +: 5]); end
                3'd2: begin g_mval_p1_c[e][17] = s1_p1_sh_c[e][53]; s1_snap_dummy[e][17] = s1_snap_sh_c[e][53]; g_mcur_c[e][17] = s1_marg_sh_c[e][53]; g_cval_c[e][17] = $signed(s1b_c2v_row_r[e][265 +: 5]); end
                default: begin g_mval_p1_c[e][17] = '0; s1_snap_dummy[e][17] = '0; g_mcur_c[e][17] = '0; g_cval_c[e][17] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][18] = s1_p1_sh_c[e][25]; s1_snap_dummy[e][18] = s1_snap_sh_c[e][25]; g_mcur_c[e][18] = s1_marg_sh_c[e][25]; g_cval_c[e][18] = $signed(s1b_c2v_row_r[e][125 +: 5]); end
                3'd4: begin g_mval_p1_c[e][18] = s1_p1_sh_c[e][30]; s1_snap_dummy[e][18] = s1_snap_sh_c[e][30]; g_mcur_c[e][18] = s1_marg_sh_c[e][30]; g_cval_c[e][18] = $signed(s1b_c2v_row_r[e][150 +: 5]); end
                3'd0: begin g_mval_p1_c[e][18] = s1_p1_sh_c[e][54]; s1_snap_dummy[e][18] = s1_snap_sh_c[e][54]; g_mcur_c[e][18] = s1_marg_sh_c[e][54]; g_cval_c[e][18] = $signed(s1b_c2v_row_r[e][270 +: 5]); end
                3'd2: begin g_mval_p1_c[e][18] = s1_p1_sh_c[e][55]; s1_snap_dummy[e][18] = s1_snap_sh_c[e][55]; g_mcur_c[e][18] = s1_marg_sh_c[e][55]; g_cval_c[e][18] = $signed(s1b_c2v_row_r[e][275 +: 5]); end
                default: begin g_mval_p1_c[e][18] = '0; s1_snap_dummy[e][18] = '0; g_mcur_c[e][18] = '0; g_cval_c[e][18] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][19] = s1_p1_sh_c[e][28]; s1_snap_dummy[e][19] = s1_snap_sh_c[e][28]; g_mcur_c[e][19] = s1_marg_sh_c[e][28]; g_cval_c[e][19] = $signed(s1b_c2v_row_r[e][140 +: 5]); end
                3'd4: begin g_mval_p1_c[e][19] = s1_p1_sh_c[e][34]; s1_snap_dummy[e][19] = s1_snap_sh_c[e][34]; g_mcur_c[e][19] = s1_marg_sh_c[e][34]; g_cval_c[e][19] = $signed(s1b_c2v_row_r[e][170 +: 5]); end
                3'd0: begin g_mval_p1_c[e][19] = s1_p1_sh_c[e][57]; s1_snap_dummy[e][19] = s1_snap_sh_c[e][57]; g_mcur_c[e][19] = s1_marg_sh_c[e][57]; g_cval_c[e][19] = $signed(s1b_c2v_row_r[e][285 +: 5]); end
                3'd2: begin g_mval_p1_c[e][19] = s1_p1_sh_c[e][58]; s1_snap_dummy[e][19] = s1_snap_sh_c[e][58]; g_mcur_c[e][19] = s1_marg_sh_c[e][58]; g_cval_c[e][19] = $signed(s1b_c2v_row_r[e][290 +: 5]); end
                default: begin g_mval_p1_c[e][19] = '0; s1_snap_dummy[e][19] = '0; g_mcur_c[e][19] = '0; g_cval_c[e][19] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd4: begin g_mval_p1_c[e][20] = s1_p1_sh_c[e][38]; s1_snap_dummy[e][20] = s1_snap_sh_c[e][38]; g_mcur_c[e][20] = s1_marg_sh_c[e][38]; g_cval_c[e][20] = $signed(s1b_c2v_row_r[e][190 +: 5]); end
                3'd3: begin g_mval_p1_c[e][20] = s1_p1_sh_c[e][43]; s1_snap_dummy[e][20] = s1_snap_sh_c[e][43]; g_mcur_c[e][20] = s1_marg_sh_c[e][43]; g_cval_c[e][20] = $signed(s1b_c2v_row_r[e][215 +: 5]); end
                3'd2: begin g_mval_p1_c[e][20] = s1_p1_sh_c[e][60]; s1_snap_dummy[e][20] = s1_snap_sh_c[e][60]; g_mcur_c[e][20] = s1_marg_sh_c[e][60]; g_cval_c[e][20] = $signed(s1b_c2v_row_r[e][300 +: 5]); end
                3'd0: begin g_mval_p1_c[e][20] = s1_p1_sh_c[e][62]; s1_snap_dummy[e][20] = s1_snap_sh_c[e][62]; g_mcur_c[e][20] = s1_marg_sh_c[e][62]; g_cval_c[e][20] = $signed(s1b_c2v_row_r[e][310 +: 5]); end
                default: begin g_mval_p1_c[e][20] = '0; s1_snap_dummy[e][20] = '0; g_mcur_c[e][20] = '0; g_cval_c[e][20] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][21] = s1_p1_sh_c[e][46]; s1_snap_dummy[e][21] = s1_snap_sh_c[e][46]; g_mcur_c[e][21] = s1_marg_sh_c[e][46]; g_cval_c[e][21] = $signed(s1b_c2v_row_r[e][230 +: 5]); end
                3'd4: begin g_mval_p1_c[e][21] = s1_p1_sh_c[e][62]; s1_snap_dummy[e][21] = s1_snap_sh_c[e][62]; g_mcur_c[e][21] = s1_marg_sh_c[e][62]; g_cval_c[e][21] = $signed(s1b_c2v_row_r[e][310 +: 5]); end
                3'd2: begin g_mval_p1_c[e][21] = s1_p1_sh_c[e][63]; s1_snap_dummy[e][21] = s1_snap_sh_c[e][63]; g_mcur_c[e][21] = s1_marg_sh_c[e][63]; g_cval_c[e][21] = $signed(s1b_c2v_row_r[e][315 +: 5]); end
                3'd0: begin g_mval_p1_c[e][21] = s1_p1_sh_c[e][65]; s1_snap_dummy[e][21] = s1_snap_sh_c[e][65]; g_mcur_c[e][21] = s1_marg_sh_c[e][65]; g_cval_c[e][21] = $signed(s1b_c2v_row_r[e][325 +: 5]); end
                default: begin g_mval_p1_c[e][21] = '0; s1_snap_dummy[e][21] = '0; g_mcur_c[e][21] = '0; g_cval_c[e][21] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][22] = s1_p1_sh_c[e][61]; s1_snap_dummy[e][22] = s1_snap_sh_c[e][61]; g_mcur_c[e][22] = s1_marg_sh_c[e][61]; g_cval_c[e][22] = $signed(s1b_c2v_row_r[e][305 +: 5]); end
                3'd4: begin g_mval_p1_c[e][22] = s1_p1_sh_c[e][66]; s1_snap_dummy[e][22] = s1_snap_sh_c[e][66]; g_mcur_c[e][22] = s1_marg_sh_c[e][66]; g_cval_c[e][22] = $signed(s1b_c2v_row_r[e][330 +: 5]); end
                3'd0: begin g_mval_p1_c[e][22] = s1_p1_sh_c[e][67]; s1_snap_dummy[e][22] = s1_snap_sh_c[e][67]; g_mcur_c[e][22] = s1_marg_sh_c[e][67]; g_cval_c[e][22] = $signed(s1b_c2v_row_r[e][335 +: 5]); end
                3'd2: begin g_mval_p1_c[e][22] = s1_p1_sh_c[e][68]; s1_snap_dummy[e][22] = s1_snap_sh_c[e][68]; g_mcur_c[e][22] = s1_marg_sh_c[e][68]; g_cval_c[e][22] = $signed(s1b_c2v_row_r[e][340 +: 5]); end
                default: begin g_mval_p1_c[e][22] = '0; s1_snap_dummy[e][22] = '0; g_mcur_c[e][22] = '0; g_cval_c[e][22] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][23] = s1_p1_sh_c[e][64]; s1_snap_dummy[e][23] = s1_snap_sh_c[e][64]; g_mcur_c[e][23] = s1_marg_sh_c[e][64]; g_cval_c[e][23] = $signed(s1b_c2v_row_r[e][320 +: 5]); end
                3'd0, 3'd4: begin g_mval_p1_c[e][23] = s1_p1_sh_c[e][70]; s1_snap_dummy[e][23] = s1_snap_sh_c[e][70]; g_mcur_c[e][23] = s1_marg_sh_c[e][70]; g_cval_c[e][23] = $signed(s1b_c2v_row_r[e][350 +: 5]); end
                3'd2: begin g_mval_p1_c[e][23] = s1_p1_sh_c[e][71]; s1_snap_dummy[e][23] = s1_snap_sh_c[e][71]; g_mcur_c[e][23] = s1_marg_sh_c[e][71]; g_cval_c[e][23] = $signed(s1b_c2v_row_r[e][355 +: 5]); end
                default: begin g_mval_p1_c[e][23] = '0; s1_snap_dummy[e][23] = '0; g_mcur_c[e][23] = '0; g_cval_c[e][23] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][24] = s1_p1_sh_c[e][0]; s1_snap_dummy[e][24] = s1_snap_sh_c[e][0]; g_mcur_c[e][24] = s1_marg_sh_c[e][0]; g_cval_c[e][24] = $signed(s1b_c2v_row_r[e][0 +: 5]); end
                3'd0: begin g_mval_p1_c[e][24] = s1_p1_sh_c[e][2]; s1_snap_dummy[e][24] = s1_snap_sh_c[e][2]; g_mcur_c[e][24] = s1_marg_sh_c[e][2]; g_cval_c[e][24] = $signed(s1b_c2v_row_r[e][10 +: 5]); end
                3'd4: begin g_mval_p1_c[e][24] = s1_p1_sh_c[e][11]; s1_snap_dummy[e][24] = s1_snap_sh_c[e][11]; g_mcur_c[e][24] = s1_marg_sh_c[e][11]; g_cval_c[e][24] = $signed(s1b_c2v_row_r[e][55 +: 5]); end
                default: begin g_mval_p1_c[e][24] = '0; s1_snap_dummy[e][24] = '0; g_mcur_c[e][24] = '0; g_cval_c[e][24] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][25] = s1_p1_sh_c[e][3]; s1_snap_dummy[e][25] = s1_snap_sh_c[e][3]; g_mcur_c[e][25] = s1_marg_sh_c[e][3]; g_cval_c[e][25] = $signed(s1b_c2v_row_r[e][15 +: 5]); end
                3'd0: begin g_mval_p1_c[e][25] = s1_p1_sh_c[e][5]; s1_snap_dummy[e][25] = s1_snap_sh_c[e][5]; g_mcur_c[e][25] = s1_marg_sh_c[e][5]; g_cval_c[e][25] = $signed(s1b_c2v_row_r[e][25 +: 5]); end
                3'd4: begin g_mval_p1_c[e][25] = s1_p1_sh_c[e][13]; s1_snap_dummy[e][25] = s1_snap_sh_c[e][13]; g_mcur_c[e][25] = s1_marg_sh_c[e][13]; g_cval_c[e][25] = $signed(s1b_c2v_row_r[e][65 +: 5]); end
                default: begin g_mval_p1_c[e][25] = '0; s1_snap_dummy[e][25] = '0; g_mcur_c[e][25] = '0; g_cval_c[e][25] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][26] = s1_p1_sh_c[e][7]; s1_snap_dummy[e][26] = s1_snap_sh_c[e][7]; g_mcur_c[e][26] = s1_marg_sh_c[e][7]; g_cval_c[e][26] = $signed(s1b_c2v_row_r[e][35 +: 5]); end
                3'd4: begin g_mval_p1_c[e][26] = s1_p1_sh_c[e][15]; s1_snap_dummy[e][26] = s1_snap_sh_c[e][15]; g_mcur_c[e][26] = s1_marg_sh_c[e][15]; g_cval_c[e][26] = $signed(s1b_c2v_row_r[e][75 +: 5]); end
                3'd3: begin g_mval_p1_c[e][26] = s1_p1_sh_c[e][18]; s1_snap_dummy[e][26] = s1_snap_sh_c[e][18]; g_mcur_c[e][26] = s1_marg_sh_c[e][18]; g_cval_c[e][26] = $signed(s1b_c2v_row_r[e][90 +: 5]); end
                default: begin g_mval_p1_c[e][26] = '0; s1_snap_dummy[e][26] = '0; g_mcur_c[e][26] = '0; g_cval_c[e][26] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][27] = s1_p1_sh_c[e][10]; s1_snap_dummy[e][27] = s1_snap_sh_c[e][10]; g_mcur_c[e][27] = s1_marg_sh_c[e][10]; g_cval_c[e][27] = $signed(s1b_c2v_row_r[e][50 +: 5]); end
                3'd3: begin g_mval_p1_c[e][27] = s1_p1_sh_c[e][21]; s1_snap_dummy[e][27] = s1_snap_sh_c[e][21]; g_mcur_c[e][27] = s1_marg_sh_c[e][21]; g_cval_c[e][27] = $signed(s1b_c2v_row_r[e][105 +: 5]); end
                3'd4: begin g_mval_p1_c[e][27] = s1_p1_sh_c[e][23]; s1_snap_dummy[e][27] = s1_snap_sh_c[e][23]; g_mcur_c[e][27] = s1_marg_sh_c[e][23]; g_cval_c[e][27] = $signed(s1b_c2v_row_r[e][115 +: 5]); end
                default: begin g_mval_p1_c[e][27] = '0; s1_snap_dummy[e][27] = '0; g_mcur_c[e][27] = '0; g_cval_c[e][27] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][28] = s1_p1_sh_c[e][12]; s1_snap_dummy[e][28] = s1_snap_sh_c[e][12]; g_mcur_c[e][28] = s1_marg_sh_c[e][12]; g_cval_c[e][28] = $signed(s1b_c2v_row_r[e][60 +: 5]); end
                3'd3: begin g_mval_p1_c[e][28] = s1_p1_sh_c[e][36]; s1_snap_dummy[e][28] = s1_snap_sh_c[e][36]; g_mcur_c[e][28] = s1_marg_sh_c[e][36]; g_cval_c[e][28] = $signed(s1b_c2v_row_r[e][180 +: 5]); end
                3'd4: begin g_mval_p1_c[e][28] = s1_p1_sh_c[e][47]; s1_snap_dummy[e][28] = s1_snap_sh_c[e][47]; g_mcur_c[e][28] = s1_marg_sh_c[e][47]; g_cval_c[e][28] = $signed(s1b_c2v_row_r[e][235 +: 5]); end
                default: begin g_mval_p1_c[e][28] = '0; s1_snap_dummy[e][28] = '0; g_mcur_c[e][28] = '0; g_cval_c[e][28] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][29] = s1_p1_sh_c[e][15]; s1_snap_dummy[e][29] = s1_snap_sh_c[e][15]; g_mcur_c[e][29] = s1_marg_sh_c[e][15]; g_cval_c[e][29] = $signed(s1b_c2v_row_r[e][75 +: 5]); end
                3'd3: begin g_mval_p1_c[e][29] = s1_p1_sh_c[e][39]; s1_snap_dummy[e][29] = s1_snap_sh_c[e][39]; g_mcur_c[e][29] = s1_marg_sh_c[e][39]; g_cval_c[e][29] = $signed(s1b_c2v_row_r[e][195 +: 5]); end
                3'd4: begin g_mval_p1_c[e][29] = s1_p1_sh_c[e][49]; s1_snap_dummy[e][29] = s1_snap_sh_c[e][49]; g_mcur_c[e][29] = s1_marg_sh_c[e][49]; g_cval_c[e][29] = $signed(s1b_c2v_row_r[e][245 +: 5]); end
                default: begin g_mval_p1_c[e][29] = '0; s1_snap_dummy[e][29] = '0; g_mcur_c[e][29] = '0; g_cval_c[e][29] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][30] = s1_p1_sh_c[e][20]; s1_snap_dummy[e][30] = s1_snap_sh_c[e][20]; g_mcur_c[e][30] = s1_marg_sh_c[e][20]; g_cval_c[e][30] = $signed(s1b_c2v_row_r[e][100 +: 5]); end
                3'd4: begin g_mval_p1_c[e][30] = s1_p1_sh_c[e][51]; s1_snap_dummy[e][30] = s1_snap_sh_c[e][51]; g_mcur_c[e][30] = s1_marg_sh_c[e][51]; g_cval_c[e][30] = $signed(s1b_c2v_row_r[e][255 +: 5]); end
                3'd3: begin g_mval_p1_c[e][30] = s1_p1_sh_c[e][54]; s1_snap_dummy[e][30] = s1_snap_sh_c[e][54]; g_mcur_c[e][30] = s1_marg_sh_c[e][54]; g_cval_c[e][30] = $signed(s1b_c2v_row_r[e][270 +: 5]); end
                default: begin g_mval_p1_c[e][30] = '0; s1_snap_dummy[e][30] = '0; g_mcur_c[e][30] = '0; g_cval_c[e][30] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][31] = s1_p1_sh_c[e][23]; s1_snap_dummy[e][31] = s1_snap_sh_c[e][23]; g_mcur_c[e][31] = s1_marg_sh_c[e][23]; g_cval_c[e][31] = $signed(s1b_c2v_row_r[e][115 +: 5]); end
                3'd3: begin g_mval_p1_c[e][31] = s1_p1_sh_c[e][57]; s1_snap_dummy[e][31] = s1_snap_sh_c[e][57]; g_mcur_c[e][31] = s1_marg_sh_c[e][57]; g_cval_c[e][31] = $signed(s1b_c2v_row_r[e][285 +: 5]); end
                3'd4: begin g_mval_p1_c[e][31] = s1_p1_sh_c[e][59]; s1_snap_dummy[e][31] = s1_snap_sh_c[e][59]; g_mcur_c[e][31] = s1_marg_sh_c[e][59]; g_cval_c[e][31] = $signed(s1b_c2v_row_r[e][295 +: 5]); end
                default: begin g_mval_p1_c[e][31] = '0; s1_snap_dummy[e][31] = '0; g_mcur_c[e][31] = '0; g_cval_c[e][31] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd3: begin g_mval_p1_c[e][32] = s1_p1_sh_c[e][5]; s1_snap_dummy[e][32] = s1_snap_sh_c[e][5]; g_mcur_c[e][32] = s1_marg_sh_c[e][5]; g_cval_c[e][32] = $signed(s1b_c2v_row_r[e][25 +: 5]); end
                3'd0: begin g_mval_p1_c[e][32] = s1_p1_sh_c[e][25]; s1_snap_dummy[e][32] = s1_snap_sh_c[e][25]; g_mcur_c[e][32] = s1_marg_sh_c[e][25]; g_cval_c[e][32] = $signed(s1b_c2v_row_r[e][125 +: 5]); end
                default: begin g_mval_p1_c[e][32] = '0; s1_snap_dummy[e][32] = '0; g_mcur_c[e][32] = '0; g_cval_c[e][32] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][33] = s1_p1_sh_c[e][28]; s1_snap_dummy[e][33] = s1_snap_sh_c[e][28]; g_mcur_c[e][33] = s1_marg_sh_c[e][28]; g_cval_c[e][33] = $signed(s1b_c2v_row_r[e][140 +: 5]); end
                3'd3: begin g_mval_p1_c[e][33] = s1_p1_sh_c[e][29]; s1_snap_dummy[e][33] = s1_snap_sh_c[e][29]; g_mcur_c[e][33] = s1_marg_sh_c[e][29]; g_cval_c[e][33] = $signed(s1b_c2v_row_r[e][145 +: 5]); end
                default: begin g_mval_p1_c[e][33] = '0; s1_snap_dummy[e][33] = '0; g_mcur_c[e][33] = '0; g_cval_c[e][33] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][34] = s1_p1_sh_c[e][30]; s1_snap_dummy[e][34] = s1_snap_sh_c[e][30]; g_mcur_c[e][34] = s1_marg_sh_c[e][30]; g_cval_c[e][34] = $signed(s1b_c2v_row_r[e][150 +: 5]); end
                3'd3: begin g_mval_p1_c[e][34] = s1_p1_sh_c[e][31]; s1_snap_dummy[e][34] = s1_snap_sh_c[e][31]; g_mcur_c[e][34] = s1_marg_sh_c[e][31]; g_cval_c[e][34] = $signed(s1b_c2v_row_r[e][155 +: 5]); end
                default: begin g_mval_p1_c[e][34] = '0; s1_snap_dummy[e][34] = '0; g_mcur_c[e][34] = '0; g_cval_c[e][34] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0, 3'd3: begin g_mval_p1_c[e][35] = s1_p1_sh_c[e][33]; s1_snap_dummy[e][35] = s1_snap_sh_c[e][33]; g_mcur_c[e][35] = s1_marg_sh_c[e][33]; g_cval_c[e][35] = $signed(s1b_c2v_row_r[e][165 +: 5]); end
                default: begin g_mval_p1_c[e][35] = '0; s1_snap_dummy[e][35] = '0; g_mcur_c[e][35] = '0; g_cval_c[e][35] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][36] = s1_p1_sh_c[e][38]; s1_snap_dummy[e][36] = s1_snap_sh_c[e][38]; g_mcur_c[e][36] = s1_marg_sh_c[e][38]; g_cval_c[e][36] = $signed(s1b_c2v_row_r[e][190 +: 5]); end
                3'd3: begin g_mval_p1_c[e][36] = s1_p1_sh_c[e][41]; s1_snap_dummy[e][36] = s1_snap_sh_c[e][41]; g_mcur_c[e][36] = s1_marg_sh_c[e][41]; g_cval_c[e][36] = $signed(s1b_c2v_row_r[e][205 +: 5]); end
                default: begin g_mval_p1_c[e][36] = '0; s1_snap_dummy[e][36] = '0; g_mcur_c[e][36] = '0; g_cval_c[e][36] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][37] = s1_p1_sh_c[e][41]; s1_snap_dummy[e][37] = s1_snap_sh_c[e][41]; g_mcur_c[e][37] = s1_marg_sh_c[e][41]; g_cval_c[e][37] = $signed(s1b_c2v_row_r[e][205 +: 5]); end
                3'd3: begin g_mval_p1_c[e][37] = s1_p1_sh_c[e][65]; s1_snap_dummy[e][37] = s1_snap_sh_c[e][65]; g_mcur_c[e][37] = s1_marg_sh_c[e][65]; g_cval_c[e][37] = $signed(s1b_c2v_row_r[e][325 +: 5]); end
                default: begin g_mval_p1_c[e][37] = '0; s1_snap_dummy[e][37] = '0; g_mcur_c[e][37] = '0; g_cval_c[e][37] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][38] = s1_p1_sh_c[e][43]; s1_snap_dummy[e][38] = s1_snap_sh_c[e][43]; g_mcur_c[e][38] = s1_marg_sh_c[e][43]; g_cval_c[e][38] = $signed(s1b_c2v_row_r[e][215 +: 5]); end
                3'd3: begin g_mval_p1_c[e][38] = s1_p1_sh_c[e][67]; s1_snap_dummy[e][38] = s1_snap_sh_c[e][67]; g_mcur_c[e][38] = s1_marg_sh_c[e][67]; g_cval_c[e][38] = $signed(s1b_c2v_row_r[e][335 +: 5]); end
                default: begin g_mval_p1_c[e][38] = '0; s1_snap_dummy[e][38] = '0; g_mcur_c[e][38] = '0; g_cval_c[e][38] = '0; end
            endcase
            case (s1b_cfg_r)
                3'd0: begin g_mval_p1_c[e][39] = s1_p1_sh_c[e][46]; s1_snap_dummy[e][39] = s1_snap_sh_c[e][46]; g_mcur_c[e][39] = s1_marg_sh_c[e][46]; g_cval_c[e][39] = $signed(s1b_c2v_row_r[e][230 +: 5]); end
                3'd3: begin g_mval_p1_c[e][39] = s1_p1_sh_c[e][69]; s1_snap_dummy[e][39] = s1_snap_sh_c[e][69]; g_mcur_c[e][39] = s1_marg_sh_c[e][69]; g_cval_c[e][39] = $signed(s1b_c2v_row_r[e][345 +: 5]); end
                default: begin g_mval_p1_c[e][39] = '0; s1_snap_dummy[e][39] = '0; g_mcur_c[e][39] = '0; g_cval_c[e][39] = '0; end
            endcase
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
        begin
            logic c_sel_a, g_sel_a;
            c_sel_a  = (state_r == ST_SP_PIPE) ? SP_COL[sp_sl_r] : col_r;
            g_sel_a  = (state_r == ST_SP_PIPE) ? SP_GRP[sp_sl_r] : grp_r;
            base_r0  = (int'(c_sel_a) * COL_R0_N_GRP  + int'(g_sel_a)) * P_C;
            base_mid = (int'(c_sel_a) * COL_MID_N_GRP + int'(g_sel_a)) * P_C;
        end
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
    logic [Q_MSG-2:0] min1_r [0:1][0:P_C-1];
    logic [Q_MSG-2:0] min2_r [0:1][0:P_C-1];
    logic [DEG_W-1:0] idx1_r [0:1][0:P_C-1];
    logic [P_C-1:0]   ps_r   [0:1];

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
    // Next-cycle E3 ROM prefetch control (0 extra cycles: loads cycle 0 on drain transitions)
    always_comb begin
        pf_we     = 1'b0;
        pf_cidx_c = rd_cidx_r;
        case (state_r)
            ST_INIT_PIPE: begin
                if (k_done_r && !init_s1_vld_r && !init_s2_vld_r && (tid_r == 1'b1)) begin
                    pf_we     = 1'b1;
                    pf_cidx_c = E3_R_START[SP_RND[0]];
                end
            end
            ST_SP_PIPE: begin
                if (!sp_prod_done_r && !((sp_wr_t_r == 4'd0) && sp_buf_busy_c) && (tid_r == 1'b1)) begin
                    if (sp_wr_t_r + 4'd1 != E3_R_LEN[SP_RND[sp_sl_r]]) begin
                        pf_we     = 1'b1;
                        pf_cidx_c = rd_cidx_r + CYC_W'(1);
                    end else if (sp_sl_r + 5'd1 < SP_NUM_SL[4:0]) begin
                        // Only advance if consumer ping-pong buffer is free (or finishes!)
                        if (!sp_dr_vld_r[1] && !sp_dr_vld_r[0]) begin
                            pf_we     = 1'b1;
                            pf_cidx_c = E3_R_START[SP_RND[sp_sl_r + 5'd1]];
                        end else begin
                            pf_we     = 1'b1;
                            pf_cidx_c = E3_R_START[SP_RND[sp_sl_r + 5'd1]];
                        end
                    end
                end
            end
            ST_P1_PIPE: begin
                if (tid_r == 1'b1) begin
                    if (t_r + 4'd1 != E3_R_LEN[sched_rnd]) begin
                        pf_we     = 1'b1;
                        pf_cidx_c = rd_cidx_r + CYC_W'(1);
                    end else begin
                        // Zero-bubble handoff: prefetch P2 cycle 0 right on final P1 issue!
                        pf_we     = 1'b1;
                        pf_cidx_c = E3_R_START[sched_rnd];
                    end
                end
            end
            ST_P2_PIPE: begin
                if (!k_done_r) begin
                    pf_cidx_c = rd_cidx_r + CYC_W'(1);
                    if ((tid_r == 1'b1) && !p2_hazard && (t_r + 4'd1 != E3_R_LEN[sched_rnd])) begin
                        pf_we = 1'b1;
                    end
                end else if ((tid_r == 1'b1) && !s1_vld_r && !s1b_vld_r && !s2_vld_r && !s3_vld_r && !s4_vld_r) begin
                    pf_we = 1'b1;
                    if ((grp_r != last_grp) || (col_r != cur_last_col)) begin
                        pf_cidx_c = E3_R_START[sched_rnd];
                    end else if (int'(rnd_r) == ACT_ROUNDS - 1) begin
                        pf_cidx_c = E3_R_START[0];
                    end else begin
                        pf_cidx_c = E3_R_START[calc_sched_rnd(rnd_r + RND_W'(1))];
                    end
                end
            end
            ST_SYN_PIPE: begin
                if (!k_done_r && (tid_r == 1'b1)) begin
                    pf_we = 1'b1;
                    if (t_r + 4'd1 != E3_R_LEN[sched_rnd]) begin
                        pf_cidx_c = rd_cidx_r + CYC_W'(1);
                    end else if (int'(rnd_r) != ACT_ROUNDS - 1) begin
                        pf_cidx_c = E3_R_START[calc_sched_rnd(rnd_r + RND_W'(1))];
                    end else begin
                        pf_cidx_c = E3_R_START[0];
                    end
                end else if ((s1b_tid_r == 1'b1) && s1b_vld_r && s1b_syn_last_r) begin
                    pf_we     = 1'b1;
                    pf_cidx_c = E3_R_START[0];
                end
            end
            ST_SYN_CHK: begin
                pf_we     = 1'b1;
                pf_cidx_c = E3_R_START[SP_RND[0]];
            end
            default: begin
                pf_we     = 1'b0;
                pf_cidx_c = '0;
            end
        endcase
    end

    // SRAM read controls
    // ------------------------------------------------------------------------
    always_comb begin
        lam0_re_i     = 1'b0;
        lam_re_i      = 1'b0;
        gamma_re_i    = 1'b0;
        marg_rtid_i   = tid_r;
        lam0_raddr_i  = init_idx_r[PAT_W-1:0];
        lam_raddr_i   = init_idx_r[PAT_W-1:0];
        gamma_raddr_i = init_idx_r[PAT_W-1:0];
        marg_re_b     = '0;
        snap_re_b     = '0;
        c2v_re_e      = '0;
        for (int b = 0; b < B; b++) begin
            marg_raddr_b[b] = '0;
            snap_raddr_b[b] = '0;
        end
        for (int e = 0; e < E; e++) c2v_raddr_e[e] = rd_cidx_r;

        case (state_r)
            ST_IDLE: begin
                if (hard_re) begin
                    marg_rtid_i                              = slot_sel;
                    marg_re_b[pat_to_bank(hard_pat_addr)]    = 1'b1;
                    marg_raddr_b[pat_to_bank(hard_pat_addr)] = pat_to_row(hard_pat_addr);
                end
            end
            ST_INIT_PIPE: begin
                if (!k_done_r && (int'(init_idx_r) < NUM_PAT)) begin
                    lam0_re_i = 1'b1;
                    lam_re_i  = 1'b1;
                end
            end
            ST_SP_PIPE: begin
                if (!sp_prod_done_r && !((sp_wr_t_r == 4'd0) && sp_buf_busy_c)) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_r[e]) begin
                            marg_re_b[rd_bank_r[e]]    = 1'b1;
                            marg_raddr_b[rd_bank_r[e]] = rd_row_r[e];
                            c2v_re_e[e]                = 1'b1;
                        end
                    end
                end
            end
            ST_P1_PIPE: begin
                if (!k_done_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_r[e]) begin
                            for (int b = 0; b < B; b++) begin
                                if (rd_bank_onehot_r[e][b]) begin
                                    if (grp_r == '0) begin
                                        marg_re_b[b]    = 1'b1;
                                        marg_raddr_b[b] = rd_row_r[e];
                                    end else begin
                                        snap_re_b[b]    = 1'b1;
                                        snap_raddr_b[b] = rd_row_r[e];
                                    end
                                end
                            end
                            c2v_re_e[e] = 1'b1;
                        end
                    end
                end
            end
            ST_P2_PIPE: begin
                if (!k_done_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_r[e]) begin
                            for (int b = 0; b < B; b++) begin
                                if (rd_bank_onehot_r[e][b]) begin
                                    marg_re_b[b]    = 1'b1;
                                    marg_raddr_b[b] = rd_row_r[e];
                                    snap_re_b[b]    = 1'b1;
                                    snap_raddr_b[b] = rd_row_r[e];
                                end
                            end
                            c2v_re_e[e] = 1'b1;
                        end
                    end
                end
            end
            ST_SYN_PIPE: begin
                if (!k_done_r) begin
                    for (int e = 0; e < E; e++) begin
                        if (rd_vld_r[e]) begin
                            marg_re_b[rd_bank_r[e]]    = 1'b1;
                            marg_raddr_b[rd_bank_r[e]] = rd_row_r[e];
                        end
                    end
                end
            end
            ST_LU_RD: begin
                lam0_re_i  = 1'b1;
                gamma_re_i = 1'b1;
                marg_re_b[lu_bank_r]    = 1'b1;
                marg_raddr_b[lu_bank_r] = lu_row_r;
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
        lam_wtid_i  = init_s1_tid_r;
        marg_wtid_i = s4_tid_r;
        snap_wtid_i = s1_tid_r;
        c2v_wtid_i  = s4_tid_r;
        lam_waddr_i = init_s1_idx_r[PAT_W-1:0];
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
                if (init_s1_vld_r && !slot_done_r[init_s1_tid_r]) begin
                    marg_wtid_i = init_s1_tid_r;
                    snap_wtid_i = init_s1_tid_r;
                    c2v_wtid_i  = init_s1_tid_r;
                    lam_wtid_i  = init_s1_tid_r;
                    ib = pat_to_bank(init_s1_idx_r[PAT_W-1:0]);
                    ir = pat_to_row(init_s1_idx_r[PAT_W-1:0]);
                    if (int'(init_s1_idx_r) < NUM_PAT) begin
                        if (slot_leg_r[init_s1_tid_r] == 0) begin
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
            // Zero-cycle snap fill piggybacked on P1 reads when grp_r == 0!
            ST_P1_PIPE: begin
                if (s1_vld_r && (grp_r == '0) && !slot_done_r[s1_tid_r]) begin
                    for (int e = 0; e < E; e++) begin
                        if (s1_evld_r[e]) begin
                            snap_we_b[s1_bank_r[e]]    = 1'b1;
                            snap_waddr_b[s1_bank_r[e]] = s1_row_r[e];
                            snap_wdata_b[s1_bank_r[e]] = s1_marg_row_c[e];
                        end
                    end
                end
            end
            ST_SP_PIPE,
            ST_P2_PIPE: begin
                if (s4_vld_r && !slot_done_r[s4_tid_r]) begin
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
                lam_wtid_i  = tid_r;
                lam_we_i    = !slot_done_r[tid_r];
                lam_waddr_i = init_idx_r[PAT_W-1:0];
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

        next_ps      = ps_r[s2_tid_r];
        next_syn_par = syn_par_r[s1b_tid_r];
        m_ext = '0; mc_ext = '0; c_ext = '0; diff_mc = '0; nc_ext = '0; upd_ext = '0;
        v_n = '0; nc_n = '0; mg_n = '0; m1s_n = '0; m2s_n = '0; mag_n = '0;
        upd_clamped = '0; sg = 1'b0;
        lane = 0; da = 0; db = 0; vlane = 0;

        for (p = 0; p < P_C; p++) begin
            next_min1[p] = min1_r[s2_tid_r][p];
            next_min2[p] = min2_r[s2_tid_r][p];
            next_idx1[p] = idx1_r[s2_tid_r][p];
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
                    m1s_n = (min1_r[s2_tid_r][p] >> 1) + (min1_r[s2_tid_r][p] >> 2);
                    m2s_n = (min2_r[s2_tid_r][p] >> 1) + (min2_r[s2_tid_r][p] >> 2);
                    mag_n = (s2_k_r[e] == idx1_r[s2_tid_r][p]) ? m2s_n : m1s_n;
                    nc_n  = (ps_r[s2_tid_r][p] ^ sg) ? -$signed({1'b0, mag_n}) : $signed({1'b0, mag_n});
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

        // Exact E=6 GF(2) residual syndrome check (reuses s1_marg_sh_c — 0 extra muxes!)
        for (e = 0; e < E; e++) begin
            if (s1b_evld_r[e]) begin
                for (lane = 0; lane < LANES; lane++) begin
                    next_syn_par[lane] = next_syn_par[lane] ^ s1_marg_sh_c[e][lane][Q_ACC - 1];
                end
            end
        end
    end

    // Stage 3: Static 2:1 lane-mux scatter + inverse 2D QC barrel shifter
    logic [71:0]            scat_hit_l [0:E-1];
    logic [Q_MSG-1:0]       scat_c2v_l [0:E-1][0:71];
    logic [Q_ACC-1:0]       scat_upd_l [0:E-1][0:71];
    logic [71:0][Q_ACC:0]   scat_inv_v [0:E-1];

    // Static 5-config SCAT mux (avg 1.92:1, max 2:1 — replaces 6x72x40 comparator OR-trees!)
    always_comb begin
        for (int e = 0; e < E; e++) begin
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][0] = 1'b1; scat_c2v_l[e][0] = ex_nc_r[e][0]; scat_upd_l[e][0] = ex_upd_r[e][0]; end
                3'd3: begin scat_hit_l[e][0] = 1'b1; scat_c2v_l[e][0] = ex_nc_r[e][24]; scat_upd_l[e][0] = ex_upd_r[e][24]; end
                default: begin scat_hit_l[e][0] = 1'b0; scat_c2v_l[e][0] = '0; scat_upd_l[e][0] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][1] = 1'b1; scat_c2v_l[e][1] = ex_nc_r[e][0]; scat_upd_l[e][1] = ex_upd_r[e][0]; end
                3'd4: begin scat_hit_l[e][1] = 1'b1; scat_c2v_l[e][1] = ex_nc_r[e][8]; scat_upd_l[e][1] = ex_upd_r[e][8]; end
                default: begin scat_hit_l[e][1] = 1'b0; scat_c2v_l[e][1] = '0; scat_upd_l[e][1] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][2] = 1'b1; scat_c2v_l[e][2] = ex_nc_r[e][16]; scat_upd_l[e][2] = ex_upd_r[e][16]; end
                3'd0: begin scat_hit_l[e][2] = 1'b1; scat_c2v_l[e][2] = ex_nc_r[e][24]; scat_upd_l[e][2] = ex_upd_r[e][24]; end
                default: begin scat_hit_l[e][2] = 1'b0; scat_c2v_l[e][2] = '0; scat_upd_l[e][2] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][3] = 1'b1; scat_c2v_l[e][3] = ex_nc_r[e][1]; scat_upd_l[e][3] = ex_upd_r[e][1]; end
                3'd3: begin scat_hit_l[e][3] = 1'b1; scat_c2v_l[e][3] = ex_nc_r[e][25]; scat_upd_l[e][3] = ex_upd_r[e][25]; end
                default: begin scat_hit_l[e][3] = 1'b0; scat_c2v_l[e][3] = '0; scat_upd_l[e][3] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][4] = 1'b1; scat_c2v_l[e][4] = ex_nc_r[e][1]; scat_upd_l[e][4] = ex_upd_r[e][1]; end
                3'd4: begin scat_hit_l[e][4] = 1'b1; scat_c2v_l[e][4] = ex_nc_r[e][9]; scat_upd_l[e][4] = ex_upd_r[e][9]; end
                default: begin scat_hit_l[e][4] = 1'b0; scat_c2v_l[e][4] = '0; scat_upd_l[e][4] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][5] = 1'b1; scat_c2v_l[e][5] = ex_nc_r[e][25]; scat_upd_l[e][5] = ex_upd_r[e][25]; end
                3'd3: begin scat_hit_l[e][5] = 1'b1; scat_c2v_l[e][5] = ex_nc_r[e][32]; scat_upd_l[e][5] = ex_upd_r[e][32]; end
                default: begin scat_hit_l[e][5] = 1'b0; scat_c2v_l[e][5] = '0; scat_upd_l[e][5] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][6] = 1'b1; scat_c2v_l[e][6] = ex_nc_r[e][0]; scat_upd_l[e][6] = ex_upd_r[e][0]; end
                3'd2: begin scat_hit_l[e][6] = 1'b1; scat_c2v_l[e][6] = ex_nc_r[e][2]; scat_upd_l[e][6] = ex_upd_r[e][2]; end
                default: begin scat_hit_l[e][6] = 1'b0; scat_c2v_l[e][6] = '0; scat_upd_l[e][6] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][7] = 1'b1; scat_c2v_l[e][7] = ex_nc_r[e][16]; scat_upd_l[e][7] = ex_upd_r[e][16]; end
                3'd0: begin scat_hit_l[e][7] = 1'b1; scat_c2v_l[e][7] = ex_nc_r[e][26]; scat_upd_l[e][7] = ex_upd_r[e][26]; end
                default: begin scat_hit_l[e][7] = 1'b0; scat_c2v_l[e][7] = '0; scat_upd_l[e][7] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][8] = 1'b1; scat_c2v_l[e][8] = ex_nc_r[e][0]; scat_upd_l[e][8] = ex_upd_r[e][0]; end
                3'd0: begin scat_hit_l[e][8] = 1'b1; scat_c2v_l[e][8] = ex_nc_r[e][2]; scat_upd_l[e][8] = ex_upd_r[e][2]; end
                default: begin scat_hit_l[e][8] = 1'b0; scat_c2v_l[e][8] = '0; scat_upd_l[e][8] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][9] = 1'b1; scat_c2v_l[e][9] = ex_nc_r[e][1]; scat_upd_l[e][9] = ex_upd_r[e][1]; end
                3'd2: begin scat_hit_l[e][9] = 1'b1; scat_c2v_l[e][9] = ex_nc_r[e][3]; scat_upd_l[e][9] = ex_upd_r[e][3]; end
                default: begin scat_hit_l[e][9] = 1'b0; scat_c2v_l[e][9] = '0; scat_upd_l[e][9] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][10] = 1'b1; scat_c2v_l[e][10] = ex_nc_r[e][17]; scat_upd_l[e][10] = ex_upd_r[e][17]; end
                3'd0: begin scat_hit_l[e][10] = 1'b1; scat_c2v_l[e][10] = ex_nc_r[e][27]; scat_upd_l[e][10] = ex_upd_r[e][27]; end
                default: begin scat_hit_l[e][10] = 1'b0; scat_c2v_l[e][10] = '0; scat_upd_l[e][10] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][11] = 1'b1; scat_c2v_l[e][11] = ex_nc_r[e][3]; scat_upd_l[e][11] = ex_upd_r[e][3]; end
                3'd4: begin scat_hit_l[e][11] = 1'b1; scat_c2v_l[e][11] = ex_nc_r[e][24]; scat_upd_l[e][11] = ex_upd_r[e][24]; end
                default: begin scat_hit_l[e][11] = 1'b0; scat_c2v_l[e][11] = '0; scat_upd_l[e][11] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][12] = 1'b1; scat_c2v_l[e][12] = ex_nc_r[e][1]; scat_upd_l[e][12] = ex_upd_r[e][1]; end
                3'd0: begin scat_hit_l[e][12] = 1'b1; scat_c2v_l[e][12] = ex_nc_r[e][28]; scat_upd_l[e][12] = ex_upd_r[e][28]; end
                default: begin scat_hit_l[e][12] = 1'b0; scat_c2v_l[e][12] = '0; scat_upd_l[e][12] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][13] = 1'b1; scat_c2v_l[e][13] = ex_nc_r[e][4]; scat_upd_l[e][13] = ex_upd_r[e][4]; end
                3'd4: begin scat_hit_l[e][13] = 1'b1; scat_c2v_l[e][13] = ex_nc_r[e][25]; scat_upd_l[e][13] = ex_upd_r[e][25]; end
                default: begin scat_hit_l[e][13] = 1'b0; scat_c2v_l[e][13] = '0; scat_upd_l[e][13] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][14] = 1'b1; scat_c2v_l[e][14] = ex_nc_r[e][4]; scat_upd_l[e][14] = ex_upd_r[e][4]; end
                3'd3: begin scat_hit_l[e][14] = 1'b1; scat_c2v_l[e][14] = ex_nc_r[e][8]; scat_upd_l[e][14] = ex_upd_r[e][8]; end
                default: begin scat_hit_l[e][14] = 1'b0; scat_c2v_l[e][14] = '0; scat_upd_l[e][14] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][15] = 1'b1; scat_c2v_l[e][15] = ex_nc_r[e][26]; scat_upd_l[e][15] = ex_upd_r[e][26]; end
                3'd0: begin scat_hit_l[e][15] = 1'b1; scat_c2v_l[e][15] = ex_nc_r[e][29]; scat_upd_l[e][15] = ex_upd_r[e][29]; end
                default: begin scat_hit_l[e][15] = 1'b0; scat_c2v_l[e][15] = '0; scat_upd_l[e][15] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][16] = 1'b1; scat_c2v_l[e][16] = ex_nc_r[e][2]; scat_upd_l[e][16] = ex_upd_r[e][2]; end
                3'd0: begin scat_hit_l[e][16] = 1'b1; scat_c2v_l[e][16] = ex_nc_r[e][5]; scat_upd_l[e][16] = ex_upd_r[e][5]; end
                default: begin scat_hit_l[e][16] = 1'b0; scat_c2v_l[e][16] = '0; scat_upd_l[e][16] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][17] = 1'b1; scat_c2v_l[e][17] = ex_nc_r[e][5]; scat_upd_l[e][17] = ex_upd_r[e][5]; end
                3'd3: begin scat_hit_l[e][17] = 1'b1; scat_c2v_l[e][17] = ex_nc_r[e][9]; scat_upd_l[e][17] = ex_upd_r[e][9]; end
                default: begin scat_hit_l[e][17] = 1'b0; scat_c2v_l[e][17] = '0; scat_upd_l[e][17] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][18] = 1'b1; scat_c2v_l[e][18] = ex_nc_r[e][6]; scat_upd_l[e][18] = ex_upd_r[e][6]; end
                3'd3: begin scat_hit_l[e][18] = 1'b1; scat_c2v_l[e][18] = ex_nc_r[e][26]; scat_upd_l[e][18] = ex_upd_r[e][26]; end
                default: begin scat_hit_l[e][18] = 1'b0; scat_c2v_l[e][18] = '0; scat_upd_l[e][18] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][19] = 1'b1; scat_c2v_l[e][19] = ex_nc_r[e][6]; scat_upd_l[e][19] = ex_upd_r[e][6]; end
                3'd4: begin scat_hit_l[e][19] = 1'b1; scat_c2v_l[e][19] = ex_nc_r[e][10]; scat_upd_l[e][19] = ex_upd_r[e][10]; end
                default: begin scat_hit_l[e][19] = 1'b0; scat_c2v_l[e][19] = '0; scat_upd_l[e][19] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][20] = 1'b1; scat_c2v_l[e][20] = ex_nc_r[e][3]; scat_upd_l[e][20] = ex_upd_r[e][3]; end
                3'd0: begin scat_hit_l[e][20] = 1'b1; scat_c2v_l[e][20] = ex_nc_r[e][30]; scat_upd_l[e][20] = ex_upd_r[e][30]; end
                default: begin scat_hit_l[e][20] = 1'b0; scat_c2v_l[e][20] = '0; scat_upd_l[e][20] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][21] = 1'b1; scat_c2v_l[e][21] = ex_nc_r[e][7]; scat_upd_l[e][21] = ex_upd_r[e][7]; end
                3'd3: begin scat_hit_l[e][21] = 1'b1; scat_c2v_l[e][21] = ex_nc_r[e][27]; scat_upd_l[e][21] = ex_upd_r[e][27]; end
                default: begin scat_hit_l[e][21] = 1'b0; scat_c2v_l[e][21] = '0; scat_upd_l[e][21] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2: begin scat_hit_l[e][22] = 1'b1; scat_c2v_l[e][22] = ex_nc_r[e][7]; scat_upd_l[e][22] = ex_upd_r[e][7]; end
                3'd4: begin scat_hit_l[e][22] = 1'b1; scat_c2v_l[e][22] = ex_nc_r[e][11]; scat_upd_l[e][22] = ex_upd_r[e][11]; end
                default: begin scat_hit_l[e][22] = 1'b0; scat_c2v_l[e][22] = '0; scat_upd_l[e][22] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][23] = 1'b1; scat_c2v_l[e][23] = ex_nc_r[e][27]; scat_upd_l[e][23] = ex_upd_r[e][27]; end
                3'd0: begin scat_hit_l[e][23] = 1'b1; scat_c2v_l[e][23] = ex_nc_r[e][31]; scat_upd_l[e][23] = ex_upd_r[e][31]; end
                default: begin scat_hit_l[e][23] = 1'b0; scat_c2v_l[e][23] = '0; scat_upd_l[e][23] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][24] = 1'b1; scat_c2v_l[e][24] = ex_nc_r[e][2]; scat_upd_l[e][24] = ex_upd_r[e][2]; end
                3'd2: begin scat_hit_l[e][24] = 1'b1; scat_c2v_l[e][24] = ex_nc_r[e][8]; scat_upd_l[e][24] = ex_upd_r[e][8]; end
                default: begin scat_hit_l[e][24] = 1'b0; scat_c2v_l[e][24] = '0; scat_upd_l[e][24] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][25] = 1'b1; scat_c2v_l[e][25] = ex_nc_r[e][18]; scat_upd_l[e][25] = ex_upd_r[e][18]; end
                3'd0: begin scat_hit_l[e][25] = 1'b1; scat_c2v_l[e][25] = ex_nc_r[e][32]; scat_upd_l[e][25] = ex_upd_r[e][32]; end
                default: begin scat_hit_l[e][25] = 1'b0; scat_c2v_l[e][25] = '0; scat_upd_l[e][25] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][26] = 1'b1; scat_c2v_l[e][26] = ex_nc_r[e][8]; scat_upd_l[e][26] = ex_upd_r[e][8]; end
                3'd4: begin scat_hit_l[e][26] = 1'b1; scat_c2v_l[e][26] = ex_nc_r[e][17]; scat_upd_l[e][26] = ex_upd_r[e][17]; end
                default: begin scat_hit_l[e][26] = 1'b0; scat_c2v_l[e][26] = '0; scat_upd_l[e][26] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][27] = 1'b1; scat_c2v_l[e][27] = ex_nc_r[e][3]; scat_upd_l[e][27] = ex_upd_r[e][3]; end
                3'd2: begin scat_hit_l[e][27] = 1'b1; scat_c2v_l[e][27] = ex_nc_r[e][9]; scat_upd_l[e][27] = ex_upd_r[e][9]; end
                default: begin scat_hit_l[e][27] = 1'b0; scat_c2v_l[e][27] = '0; scat_upd_l[e][27] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][28] = 1'b1; scat_c2v_l[e][28] = ex_nc_r[e][19]; scat_upd_l[e][28] = ex_upd_r[e][19]; end
                3'd0: begin scat_hit_l[e][28] = 1'b1; scat_c2v_l[e][28] = ex_nc_r[e][33]; scat_upd_l[e][28] = ex_upd_r[e][33]; end
                default: begin scat_hit_l[e][28] = 1'b0; scat_c2v_l[e][28] = '0; scat_upd_l[e][28] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][29] = 1'b1; scat_c2v_l[e][29] = ex_nc_r[e][9]; scat_upd_l[e][29] = ex_upd_r[e][9]; end
                3'd3: begin scat_hit_l[e][29] = 1'b1; scat_c2v_l[e][29] = ex_nc_r[e][33]; scat_upd_l[e][29] = ex_upd_r[e][33]; end
                default: begin scat_hit_l[e][29] = 1'b0; scat_c2v_l[e][29] = '0; scat_upd_l[e][29] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][30] = 1'b1; scat_c2v_l[e][30] = ex_nc_r[e][18]; scat_upd_l[e][30] = ex_upd_r[e][18]; end
                3'd0: begin scat_hit_l[e][30] = 1'b1; scat_c2v_l[e][30] = ex_nc_r[e][34]; scat_upd_l[e][30] = ex_upd_r[e][34]; end
                default: begin scat_hit_l[e][30] = 1'b0; scat_c2v_l[e][30] = '0; scat_upd_l[e][30] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][31] = 1'b1; scat_c2v_l[e][31] = ex_nc_r[e][10]; scat_upd_l[e][31] = ex_upd_r[e][10]; end
                3'd3: begin scat_hit_l[e][31] = 1'b1; scat_c2v_l[e][31] = ex_nc_r[e][34]; scat_upd_l[e][31] = ex_upd_r[e][34]; end
                default: begin scat_hit_l[e][31] = 1'b0; scat_c2v_l[e][31] = '0; scat_upd_l[e][31] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2, 3'd3: begin scat_hit_l[e][32] = 1'b1; scat_c2v_l[e][32] = ex_nc_r[e][10]; scat_upd_l[e][32] = ex_upd_r[e][10]; end
                default: begin scat_hit_l[e][32] = 1'b0; scat_c2v_l[e][32] = '0; scat_upd_l[e][32] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0, 3'd3: begin scat_hit_l[e][33] = 1'b1; scat_c2v_l[e][33] = ex_nc_r[e][35]; scat_upd_l[e][33] = ex_upd_r[e][35]; end
                default: begin scat_hit_l[e][33] = 1'b0; scat_c2v_l[e][33] = '0; scat_upd_l[e][33] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][34] = 1'b1; scat_c2v_l[e][34] = ex_nc_r[e][11]; scat_upd_l[e][34] = ex_upd_r[e][11]; end
                3'd4: begin scat_hit_l[e][34] = 1'b1; scat_c2v_l[e][34] = ex_nc_r[e][19]; scat_upd_l[e][34] = ex_upd_r[e][19]; end
                default: begin scat_hit_l[e][34] = 1'b0; scat_c2v_l[e][34] = '0; scat_upd_l[e][34] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2, 3'd3: begin scat_hit_l[e][35] = 1'b1; scat_c2v_l[e][35] = ex_nc_r[e][11]; scat_upd_l[e][35] = ex_upd_r[e][11]; end
                default: begin scat_hit_l[e][35] = 1'b0; scat_c2v_l[e][35] = '0; scat_upd_l[e][35] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][36] = 1'b1; scat_c2v_l[e][36] = ex_nc_r[e][12]; scat_upd_l[e][36] = ex_upd_r[e][12]; end
                3'd3: begin scat_hit_l[e][36] = 1'b1; scat_c2v_l[e][36] = ex_nc_r[e][28]; scat_upd_l[e][36] = ex_upd_r[e][28]; end
                default: begin scat_hit_l[e][36] = 1'b0; scat_c2v_l[e][36] = '0; scat_upd_l[e][36] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2, 3'd4: begin scat_hit_l[e][37] = 1'b1; scat_c2v_l[e][37] = ex_nc_r[e][12]; scat_upd_l[e][37] = ex_upd_r[e][12]; end
                default: begin scat_hit_l[e][37] = 1'b0; scat_c2v_l[e][37] = '0; scat_upd_l[e][37] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][38] = 1'b1; scat_c2v_l[e][38] = ex_nc_r[e][20]; scat_upd_l[e][38] = ex_upd_r[e][20]; end
                3'd0: begin scat_hit_l[e][38] = 1'b1; scat_c2v_l[e][38] = ex_nc_r[e][36]; scat_upd_l[e][38] = ex_upd_r[e][36]; end
                default: begin scat_hit_l[e][38] = 1'b0; scat_c2v_l[e][38] = '0; scat_upd_l[e][38] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][39] = 1'b1; scat_c2v_l[e][39] = ex_nc_r[e][13]; scat_upd_l[e][39] = ex_upd_r[e][13]; end
                3'd3: begin scat_hit_l[e][39] = 1'b1; scat_c2v_l[e][39] = ex_nc_r[e][29]; scat_upd_l[e][39] = ex_upd_r[e][29]; end
                default: begin scat_hit_l[e][39] = 1'b0; scat_c2v_l[e][39] = '0; scat_upd_l[e][39] = '0; end
            endcase
            case (ex_cfg_r)
                3'd2, 3'd4: begin scat_hit_l[e][40] = 1'b1; scat_c2v_l[e][40] = ex_nc_r[e][13]; scat_upd_l[e][40] = ex_upd_r[e][13]; end
                default: begin scat_hit_l[e][40] = 1'b0; scat_c2v_l[e][40] = '0; scat_upd_l[e][40] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][41] = 1'b1; scat_c2v_l[e][41] = ex_nc_r[e][36]; scat_upd_l[e][41] = ex_upd_r[e][36]; end
                3'd0: begin scat_hit_l[e][41] = 1'b1; scat_c2v_l[e][41] = ex_nc_r[e][37]; scat_upd_l[e][41] = ex_upd_r[e][37]; end
                default: begin scat_hit_l[e][41] = 1'b0; scat_c2v_l[e][41] = '0; scat_upd_l[e][41] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][42] = 1'b1; scat_c2v_l[e][42] = ex_nc_r[e][4]; scat_upd_l[e][42] = ex_upd_r[e][4]; end
                3'd2: begin scat_hit_l[e][42] = 1'b1; scat_c2v_l[e][42] = ex_nc_r[e][14]; scat_upd_l[e][42] = ex_upd_r[e][14]; end
                default: begin scat_hit_l[e][42] = 1'b0; scat_c2v_l[e][42] = '0; scat_upd_l[e][42] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][43] = 1'b1; scat_c2v_l[e][43] = ex_nc_r[e][20]; scat_upd_l[e][43] = ex_upd_r[e][20]; end
                3'd0: begin scat_hit_l[e][43] = 1'b1; scat_c2v_l[e][43] = ex_nc_r[e][38]; scat_upd_l[e][43] = ex_upd_r[e][38]; end
                default: begin scat_hit_l[e][43] = 1'b0; scat_c2v_l[e][43] = '0; scat_upd_l[e][43] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][44] = 1'b1; scat_c2v_l[e][44] = ex_nc_r[e][4]; scat_upd_l[e][44] = ex_upd_r[e][4]; end
                3'd0: begin scat_hit_l[e][44] = 1'b1; scat_c2v_l[e][44] = ex_nc_r[e][14]; scat_upd_l[e][44] = ex_upd_r[e][14]; end
                default: begin scat_hit_l[e][44] = 1'b0; scat_c2v_l[e][44] = '0; scat_upd_l[e][44] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][45] = 1'b1; scat_c2v_l[e][45] = ex_nc_r[e][5]; scat_upd_l[e][45] = ex_upd_r[e][5]; end
                3'd2: begin scat_hit_l[e][45] = 1'b1; scat_c2v_l[e][45] = ex_nc_r[e][15]; scat_upd_l[e][45] = ex_upd_r[e][15]; end
                default: begin scat_hit_l[e][45] = 1'b0; scat_c2v_l[e][45] = '0; scat_upd_l[e][45] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][46] = 1'b1; scat_c2v_l[e][46] = ex_nc_r[e][21]; scat_upd_l[e][46] = ex_upd_r[e][21]; end
                3'd0: begin scat_hit_l[e][46] = 1'b1; scat_c2v_l[e][46] = ex_nc_r[e][39]; scat_upd_l[e][46] = ex_upd_r[e][39]; end
                default: begin scat_hit_l[e][46] = 1'b0; scat_c2v_l[e][46] = '0; scat_upd_l[e][46] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][47] = 1'b1; scat_c2v_l[e][47] = ex_nc_r[e][15]; scat_upd_l[e][47] = ex_upd_r[e][15]; end
                3'd4: begin scat_hit_l[e][47] = 1'b1; scat_c2v_l[e][47] = ex_nc_r[e][28]; scat_upd_l[e][47] = ex_upd_r[e][28]; end
                default: begin scat_hit_l[e][47] = 1'b0; scat_c2v_l[e][47] = '0; scat_upd_l[e][47] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][48] = 1'b1; scat_c2v_l[e][48] = ex_nc_r[e][0]; scat_upd_l[e][48] = ex_upd_r[e][0]; end
                3'd4: begin scat_hit_l[e][48] = 1'b1; scat_c2v_l[e][48] = ex_nc_r[e][5]; scat_upd_l[e][48] = ex_upd_r[e][5]; end
                default: begin scat_hit_l[e][48] = 1'b0; scat_c2v_l[e][48] = '0; scat_upd_l[e][48] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][49] = 1'b1; scat_c2v_l[e][49] = ex_nc_r[e][16]; scat_upd_l[e][49] = ex_upd_r[e][16]; end
                3'd4: begin scat_hit_l[e][49] = 1'b1; scat_c2v_l[e][49] = ex_nc_r[e][29]; scat_upd_l[e][49] = ex_upd_r[e][29]; end
                default: begin scat_hit_l[e][49] = 1'b0; scat_c2v_l[e][49] = '0; scat_upd_l[e][49] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][50] = 1'b1; scat_c2v_l[e][50] = ex_nc_r[e][12]; scat_upd_l[e][50] = ex_upd_r[e][12]; end
                3'd2: begin scat_hit_l[e][50] = 1'b1; scat_c2v_l[e][50] = ex_nc_r[e][16]; scat_upd_l[e][50] = ex_upd_r[e][16]; end
                default: begin scat_hit_l[e][50] = 1'b0; scat_c2v_l[e][50] = '0; scat_upd_l[e][50] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][51] = 1'b1; scat_c2v_l[e][51] = ex_nc_r[e][1]; scat_upd_l[e][51] = ex_upd_r[e][1]; end
                3'd4: begin scat_hit_l[e][51] = 1'b1; scat_c2v_l[e][51] = ex_nc_r[e][30]; scat_upd_l[e][51] = ex_upd_r[e][30]; end
                default: begin scat_hit_l[e][51] = 1'b0; scat_c2v_l[e][51] = '0; scat_upd_l[e][51] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][52] = 1'b1; scat_c2v_l[e][52] = ex_nc_r[e][6]; scat_upd_l[e][52] = ex_upd_r[e][6]; end
                3'd0: begin scat_hit_l[e][52] = 1'b1; scat_c2v_l[e][52] = ex_nc_r[e][17]; scat_upd_l[e][52] = ex_upd_r[e][17]; end
                default: begin scat_hit_l[e][52] = 1'b0; scat_c2v_l[e][52] = '0; scat_upd_l[e][52] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][53] = 1'b1; scat_c2v_l[e][53] = ex_nc_r[e][13]; scat_upd_l[e][53] = ex_upd_r[e][13]; end
                3'd2: begin scat_hit_l[e][53] = 1'b1; scat_c2v_l[e][53] = ex_nc_r[e][17]; scat_upd_l[e][53] = ex_upd_r[e][17]; end
                default: begin scat_hit_l[e][53] = 1'b0; scat_c2v_l[e][53] = '0; scat_upd_l[e][53] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][54] = 1'b1; scat_c2v_l[e][54] = ex_nc_r[e][18]; scat_upd_l[e][54] = ex_upd_r[e][18]; end
                3'd3: begin scat_hit_l[e][54] = 1'b1; scat_c2v_l[e][54] = ex_nc_r[e][30]; scat_upd_l[e][54] = ex_upd_r[e][30]; end
                default: begin scat_hit_l[e][54] = 1'b0; scat_c2v_l[e][54] = '0; scat_upd_l[e][54] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][55] = 1'b1; scat_c2v_l[e][55] = ex_nc_r[e][14]; scat_upd_l[e][55] = ex_upd_r[e][14]; end
                3'd2: begin scat_hit_l[e][55] = 1'b1; scat_c2v_l[e][55] = ex_nc_r[e][18]; scat_upd_l[e][55] = ex_upd_r[e][18]; end
                default: begin scat_hit_l[e][55] = 1'b0; scat_c2v_l[e][55] = '0; scat_upd_l[e][55] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][56] = 1'b1; scat_c2v_l[e][56] = ex_nc_r[e][2]; scat_upd_l[e][56] = ex_upd_r[e][2]; end
                3'd4: begin scat_hit_l[e][56] = 1'b1; scat_c2v_l[e][56] = ex_nc_r[e][7]; scat_upd_l[e][56] = ex_upd_r[e][7]; end
                default: begin scat_hit_l[e][56] = 1'b0; scat_c2v_l[e][56] = '0; scat_upd_l[e][56] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][57] = 1'b1; scat_c2v_l[e][57] = ex_nc_r[e][19]; scat_upd_l[e][57] = ex_upd_r[e][19]; end
                3'd3: begin scat_hit_l[e][57] = 1'b1; scat_c2v_l[e][57] = ex_nc_r[e][31]; scat_upd_l[e][57] = ex_upd_r[e][31]; end
                default: begin scat_hit_l[e][57] = 1'b0; scat_c2v_l[e][57] = '0; scat_upd_l[e][57] = '0; end
            endcase
            case (ex_cfg_r)
                3'd4: begin scat_hit_l[e][58] = 1'b1; scat_c2v_l[e][58] = ex_nc_r[e][15]; scat_upd_l[e][58] = ex_upd_r[e][15]; end
                3'd2: begin scat_hit_l[e][58] = 1'b1; scat_c2v_l[e][58] = ex_nc_r[e][19]; scat_upd_l[e][58] = ex_upd_r[e][19]; end
                default: begin scat_hit_l[e][58] = 1'b0; scat_c2v_l[e][58] = '0; scat_upd_l[e][58] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][59] = 1'b1; scat_c2v_l[e][59] = ex_nc_r[e][3]; scat_upd_l[e][59] = ex_upd_r[e][3]; end
                3'd4: begin scat_hit_l[e][59] = 1'b1; scat_c2v_l[e][59] = ex_nc_r[e][31]; scat_upd_l[e][59] = ex_upd_r[e][31]; end
                default: begin scat_hit_l[e][59] = 1'b0; scat_c2v_l[e][59] = '0; scat_upd_l[e][59] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][60] = 1'b1; scat_c2v_l[e][60] = ex_nc_r[e][6]; scat_upd_l[e][60] = ex_upd_r[e][6]; end
                3'd2: begin scat_hit_l[e][60] = 1'b1; scat_c2v_l[e][60] = ex_nc_r[e][20]; scat_upd_l[e][60] = ex_upd_r[e][20]; end
                default: begin scat_hit_l[e][60] = 1'b0; scat_c2v_l[e][60] = '0; scat_upd_l[e][60] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][61] = 1'b1; scat_c2v_l[e][61] = ex_nc_r[e][4]; scat_upd_l[e][61] = ex_upd_r[e][4]; end
                3'd3: begin scat_hit_l[e][61] = 1'b1; scat_c2v_l[e][61] = ex_nc_r[e][22]; scat_upd_l[e][61] = ex_upd_r[e][22]; end
                default: begin scat_hit_l[e][61] = 1'b0; scat_c2v_l[e][61] = '0; scat_upd_l[e][61] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][62] = 1'b1; scat_c2v_l[e][62] = ex_nc_r[e][20]; scat_upd_l[e][62] = ex_upd_r[e][20]; end
                3'd4: begin scat_hit_l[e][62] = 1'b1; scat_c2v_l[e][62] = ex_nc_r[e][21]; scat_upd_l[e][62] = ex_upd_r[e][21]; end
                default: begin scat_hit_l[e][62] = 1'b0; scat_c2v_l[e][62] = '0; scat_upd_l[e][62] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][63] = 1'b1; scat_c2v_l[e][63] = ex_nc_r[e][7]; scat_upd_l[e][63] = ex_upd_r[e][7]; end
                3'd2: begin scat_hit_l[e][63] = 1'b1; scat_c2v_l[e][63] = ex_nc_r[e][21]; scat_upd_l[e][63] = ex_upd_r[e][21]; end
                default: begin scat_hit_l[e][63] = 1'b0; scat_c2v_l[e][63] = '0; scat_upd_l[e][63] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][64] = 1'b1; scat_c2v_l[e][64] = ex_nc_r[e][5]; scat_upd_l[e][64] = ex_upd_r[e][5]; end
                3'd3: begin scat_hit_l[e][64] = 1'b1; scat_c2v_l[e][64] = ex_nc_r[e][23]; scat_upd_l[e][64] = ex_upd_r[e][23]; end
                default: begin scat_hit_l[e][64] = 1'b0; scat_c2v_l[e][64] = '0; scat_upd_l[e][64] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][65] = 1'b1; scat_c2v_l[e][65] = ex_nc_r[e][21]; scat_upd_l[e][65] = ex_upd_r[e][21]; end
                3'd3: begin scat_hit_l[e][65] = 1'b1; scat_c2v_l[e][65] = ex_nc_r[e][37]; scat_upd_l[e][65] = ex_upd_r[e][37]; end
                default: begin scat_hit_l[e][65] = 1'b0; scat_c2v_l[e][65] = '0; scat_upd_l[e][65] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][66] = 1'b1; scat_c2v_l[e][66] = ex_nc_r[e][6]; scat_upd_l[e][66] = ex_upd_r[e][6]; end
                3'd4: begin scat_hit_l[e][66] = 1'b1; scat_c2v_l[e][66] = ex_nc_r[e][22]; scat_upd_l[e][66] = ex_upd_r[e][22]; end
                default: begin scat_hit_l[e][66] = 1'b0; scat_c2v_l[e][66] = '0; scat_upd_l[e][66] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0: begin scat_hit_l[e][67] = 1'b1; scat_c2v_l[e][67] = ex_nc_r[e][22]; scat_upd_l[e][67] = ex_upd_r[e][22]; end
                3'd3: begin scat_hit_l[e][67] = 1'b1; scat_c2v_l[e][67] = ex_nc_r[e][38]; scat_upd_l[e][67] = ex_upd_r[e][38]; end
                default: begin scat_hit_l[e][67] = 1'b0; scat_c2v_l[e][67] = '0; scat_upd_l[e][67] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][68] = 1'b1; scat_c2v_l[e][68] = ex_nc_r[e][14]; scat_upd_l[e][68] = ex_upd_r[e][14]; end
                3'd2: begin scat_hit_l[e][68] = 1'b1; scat_c2v_l[e][68] = ex_nc_r[e][22]; scat_upd_l[e][68] = ex_upd_r[e][22]; end
                default: begin scat_hit_l[e][68] = 1'b0; scat_c2v_l[e][68] = '0; scat_upd_l[e][68] = '0; end
            endcase
            case (ex_cfg_r)
                3'd1: begin scat_hit_l[e][69] = 1'b1; scat_c2v_l[e][69] = ex_nc_r[e][7]; scat_upd_l[e][69] = ex_upd_r[e][7]; end
                3'd3: begin scat_hit_l[e][69] = 1'b1; scat_c2v_l[e][69] = ex_nc_r[e][39]; scat_upd_l[e][69] = ex_upd_r[e][39]; end
                default: begin scat_hit_l[e][69] = 1'b0; scat_c2v_l[e][69] = '0; scat_upd_l[e][69] = '0; end
            endcase
            case (ex_cfg_r)
                3'd0, 3'd4: begin scat_hit_l[e][70] = 1'b1; scat_c2v_l[e][70] = ex_nc_r[e][23]; scat_upd_l[e][70] = ex_upd_r[e][23]; end
                default: begin scat_hit_l[e][70] = 1'b0; scat_c2v_l[e][70] = '0; scat_upd_l[e][70] = '0; end
            endcase
            case (ex_cfg_r)
                3'd3: begin scat_hit_l[e][71] = 1'b1; scat_c2v_l[e][71] = ex_nc_r[e][15]; scat_upd_l[e][71] = ex_upd_r[e][15]; end
                3'd2: begin scat_hit_l[e][71] = 1'b1; scat_c2v_l[e][71] = ex_nc_r[e][23]; scat_upd_l[e][71] = ex_upd_r[e][23]; end
                default: begin scat_hit_l[e][71] = 1'b0; scat_c2v_l[e][71] = '0; scat_upd_l[e][71] = '0; end
            endcase
        end
    end

    always_comb begin
        for (int e = 0; e < E; e++) begin
            scat_inv_v[e] = qc_shift_inv_hu(scat_hit_l[e], scat_upd_l[e], s3_sa_r[e], s3_sb_r[e]);
            for (int j = 0; j < LANES; j++) begin
                c2v_next_row[e][j*Q_MSG +: Q_MSG]  = scat_hit_l[e][j] ? scat_c2v_l[e][j] : ex_c2v_hold_r[e][j*Q_MSG +: Q_MSG];
                begin
                    logic signed [Q_ACC-1:0] cur_m, dc_m;
                    logic signed [Q_ACC:0]   sum_m;
                    cur_m = $signed(s3_marg_live_c[e][j*Q_ACC +: Q_ACC]);
                    dc_m  = $signed(scat_inv_v[e][j][Q_ACC-1:0]);
                    sum_m = {cur_m[Q_ACC-1], cur_m} + {dc_m[Q_ACC-1], dc_m};
                    if (scat_inv_v[e][j][Q_ACC]) begin
                        if (sum_m > (Q_ACC+1)'(ACC_MAX))
                            marg_next_row[e][j*Q_ACC +: Q_ACC] = Q_ACC'(ACC_MAX);
                        else if (sum_m < -(Q_ACC+1)'(1 << (Q_ACC - 1)))
                            marg_next_row[e][j*Q_ACC +: Q_ACC] = Q_ACC'(-(1 << (Q_ACC - 1)));
                        else
                            marg_next_row[e][j*Q_ACC +: Q_ACC] = sum_m[Q_ACC-1:0];
                    end else begin
                        marg_next_row[e][j*Q_ACC +: Q_ACC] = s3_marg_live_c[e][j*Q_ACC +: Q_ACC];
                    end
                end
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
            init_ps_slice[p] = act_lane_vld_c[p] ? syn_buf[tid_r][phys_syn_rnd][act_lane_id_c[p]] : 1'b0;
    end

    // ------------------------------------------------------------------------
    // Check-node engine register updates
    // ------------------------------------------------------------------------
    genvar gp;
    generate
        for (gp = 0; gp < P_C; gp++) begin : gen_chk_regs
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    for (int sl = 0; sl < 2; sl++) begin
                        min1_r[sl][gp] <= (Q_MSG-1)'(MSG_MAX);
                        min2_r[sl][gp] <= (Q_MSG-1)'(MSG_MAX);
                        idx1_r[sl][gp] <= '0;
                    end
                end else if (load_ps_r && (state_r == ST_P1_PIPE)) begin
                    min1_r[tid_r][gp] <= (Q_MSG-1)'(MSG_MAX);
                    min2_r[tid_r][gp] <= (Q_MSG-1)'(MSG_MAX);
                    idx1_r[tid_r][gp] <= '0;
                end else if (((state_r == ST_P1_PIPE) || (state_r == ST_P2_PIPE)) && s2_vld_r && !s2_is_p2_r) begin
                    min1_r[s2_tid_r][gp] <= next_min1[gp];
                    min2_r[s2_tid_r][gp] <= next_min2[gp];
                    idx1_r[s2_tid_r][gp] <= next_idx1[gp];
                end
            end
        end
        for (ge = 0; ge < E; ge++) begin : gen_pipe_e
            for (gp = 0; gp < P_C; gp++) begin : gen_pipe_p
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        g_mval_r[ge][gp]   <= '0;
                        g_mcur_r[ge][gp]   <= '0;
                        g_cval_r[ge][gp]   <= '0;
                        ex_nc_r[ge][gp]    <= '0;
                        ex_upd_r[ge][gp]   <= '0;
                    end else begin
                        if (((state_r == ST_P1_PIPE) || (state_r == ST_P2_PIPE)) && s1b_vld_r && !s1b_is_p2_r) begin
                            g_mval_r[ge][gp]  <= g_mval_p1_c[ge][gp];
                            g_cval_r[ge][gp]  <= g_cval_c[ge][gp];
                        end else if ((state_r == ST_P2_PIPE) && s1b_vld_r && s1b_is_p2_r) begin
                            g_mval_r[ge][gp]  <= g_mval_p1_c[ge][gp];
                            g_mcur_r[ge][gp]  <= g_mcur_c[ge][gp];
                            g_cval_r[ge][gp]  <= g_cval_c[ge][gp];
                        end else if ((state_r == ST_SP_PIPE) && s1b_vld_r) begin
                            g_mval_r[ge][gp]  <= g_mval_p1_c[ge][gp];
                            g_cval_r[ge][gp]  <= g_cval_c[ge][gp];
                        end
                        if ((state_r == ST_P2_PIPE) && s2_vld_r && s2_is_p2_r) begin
                            ex_nc_r[ge][gp]    <= ex_nc_c[ge][gp];
                            ex_upd_r[ge][gp]   <= ex_upd_c[ge][gp];
                        end else if ((state_r == ST_SP_PIPE) && sp_dr_s1_vld_r) begin
                            ex_nc_r[ge][gp]    <= sp_ex_nc_c[ge][gp];
                            ex_upd_r[ge][gp]   <= sp_ex_upd_c[ge][gp];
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
            tid_r         <= 1'b0;
            p2_stall_pair_r <= 1'b0;
            slot_done_r   <= 2'b00;
            slot_conv_r   <= 2'b00;
            for (int sl = 0; sl < 2; sl++) begin
                slot_leg_r[sl]    <= 3'd0;
                slot_it_r[sl]     <= 8'd0;
                slot_tot_it_r[sl] <= 8'd0;
                syn_round_nz_r[sl] <= '0;
                for (int r = 0; r < ROUNDS; r++) syn_res_r[sl][r] <= '0;
            end
            s1_tid_r      <= 1'b0; s1b_tid_r <= 1'b0; s2_tid_r <= 1'b0;
            s3_tid_r      <= 1'b0; s4_tid_r  <= 1'b0; s5_tid_r <= 1'b0;
            init_s1_tid_r <= 1'b0;
            leg_r         <= 3'd0;
            it_r          <= 8'd0;
            tot_it_r      <= 8'd0;
            it_last_r     <= 1'b0;
            is_max_leg_r  <= 1'b0;
            rnd_r         <= '0;
            col_r         <= '0;
            grp_r         <= '0;
            t_r           <= '0;
            k_done_r      <= 1'b0;
            rd_cidx_r     <= '0;
            rd_vld_r      <= '0;
            for (int e = 0; e < E; e++) begin
                rd_pat_r[e]  <= '0;
                rd_bank_r[e]        <= '0;
                rd_bank_onehot_r[e] <= '0;
                s4_flip_r[e]        <= '0;
                rd_row_r[e]  <= '0;
                rd_k_r[e]    <= '0;
                rd_sa_r[e]   <= '0;
                rd_sb_r[e]   <= '0;
            end
            init_idx_r    <= '0;
            init_s1_idx_r   <= '0;
            init_s1_vld_r   <= 1'b0;
            init_s2_vld_r   <= 1'b0;
            init_s2_idx_r   <= '0;
            init_s2_tid_r   <= 1'b0;
            init_sign_vec_r <= '0;
            sp_sl_r         <= '0;
            sp_wr_t_r       <= '0;
            sp_wr_buf_r     <= 1'b0;
            sp_dr_vld_r     <= 2'b00;
            sp_pend_vld_r   <= 2'b00;
            for (int sl = 0; sl < 2; sl++) begin
                sp_pend_buf_r[sl] <= 1'b0;
                sp_pend_len_r[sl] <= '0;
            end
            sp_prod_done_r  <= 1'b0;
            sp_dr_s1_vld_r  <= 1'b0;
            sp_dr_s1_tid_r  <= 1'b0;
            sp_dr_s1_buf_r  <= 1'b0;
            sp_dr_s1_cfg_r  <= '0;
            sp_dr_s1_evld_r <= '0;
            sp_dr_s1_cidx_r <= '0;
            sp_dr_s1_gvld_r <= '0;
            s1_ps_init_r <= '0; s1b_ps_init_r <= '0; s2_ps_init_r <= '0;
            s1_t_r <= '0; s1b_t_r <= '0; s2_t_r <= '0;
            s1_buf_r <= 1'b0; s1b_buf_r <= 1'b0; s2_buf_r <= 1'b0;
            s1_last_t_r <= 1'b0; s1b_last_t_r <= 1'b0; s2_last_t_r <= 1'b0;
            s1_rlen_r <= '0; s1b_rlen_r <= '0; s2_rlen_r <= '0;
            for (int sl = 0; sl < 2; sl++) begin
                sp_dr_buf_r[sl] <= 1'b0;
                sp_dr_t_r[sl]   <= '0;
                sp_dr_len_r[sl] <= '0;
            end
            s1_cfg_r      <= '0; s1b_cfg_r <= '0; s2_cfg_r <= '0; ex_cfg_r <= '0;
            s1_vld_r      <= 1'b0; s1b_vld_r <= 1'b0;
            s1b_cidx_r    <= '0; s1b_evld_r <= '0; s1b_lane_vld_r <= '0;
            s2_vld_r      <= 1'b0;
            s3_vld_r      <= 1'b0;
            s3b_vld_r     <= 1'b0;
            s3b_tid_r     <= 1'b0;
            s3b_evld_r    <= '0;
            s3b_cidx_r    <= '0;
            s4_vld_r      <= 1'b0;
            s5_vld_r      <= 1'b0;
            s5_evld_r     <= '0;
            s6_vld_r      <= 1'b0;
            s6_tid_r      <= 1'b0;
            s6_evld_r     <= '0;
            for (int e = 0; e < E; e++) begin
                s3b_fwd_s4_oh_r[e] <= '0;
                s3b_fwd_s5_oh_r[e] <= '0;
                s3b_fwd_s6_oh_r[e] <= '0;
            end
            s1_cidx_r     <= '0;
            s2_cidx_r     <= '0;
            s3_cidx_r     <= '0;
            s4_cidx_r     <= '0;
            s1_evld_r     <= '0;
            s2_evld_r     <= '0;
            s3_evld_r     <= '0;
            s4_evld_r     <= '0;
            ps_r[0]       <= '0; ps_r[1] <= '0;
            load_ps_r     <= 1'b0;
            syn_par_r[0]  <= '0; syn_par_r[1] <= '0;
            syn_ok_r       <= 2'b11;
            syn_final_ok_r <= 2'b11;
            lu_bank_r      <= '0;
            lu_row_r       <= '0;
            s1_is_p2_r    <= 1'b0; s1b_is_p2_r <= 1'b0; s2_is_p2_r <= 1'b0;
            s1_syn_last_r <= 1'b0; s1b_syn_last_r <= 1'b0;
            s1_syn_rnd_r  <= '0;   s1b_syn_rnd_r  <= '0;
            cyc_r         <= 32'd0;
            g_vld_r       <= '0;
            ex_vld_r      <= '0;
            lam0_hold_r   <= '0;
            lam_upd_r     <= '0;
            gamma_hold_r  <= '0;
            done          <= 1'b0;
            converged_slot <= 2'b00;
            total_iters_s0 <= '0; total_iters_s1 <= '0;
            final_leg_s0   <= '0; final_leg_s1   <= '0;
            cycle_count    <= '0;
            for (int e = 0; e < E; e++) begin
                s1_pat_r[e]       <= '0; s2_pat_r[e]  <= '0; s3_pat_r[e]  <= '0; s4_pat_r[e]  <= '0;
                s1_bank_r[e]      <= '0; s2_bank_r[e] <= '0; s3_bank_r[e] <= '0; s4_bank_r[e] <= '0;
                s1_row_r[e]       <= '0; s2_row_r[e]  <= '0; s3_row_r[e]  <= '0; s4_row_r[e]  <= '0;
                s1_k_r[e]         <= '0; s2_k_r[e]    <= '0;
                s1_sa_r[e] <= '0; s1_sb_r[e] <= '0; s1b_sa_r[e] <= '0; s1b_sb_r[e] <= '0; s2_sa_r[e] <= '0; s2_sb_r[e] <= '0; s3_sa_r[e] <= '0; s3_sb_r[e] <= '0;
                s1b_pat_r[e] <= '0; s1b_bank_r[e] <= '0; s1b_row_r[e] <= '0; s1b_k_r[e] <= '0;
                s1b_marg_row_r[e] <= '0; s1b_snap_row_r[e] <= '0; s1b_c2v_row_r[e] <= '0;
                marg_hold_r[e]    <= '0; c2v_hold_r[e]    <= '0;
                ex_marg_hold_r[e] <= '0; ex_c2v_hold_r[e] <= '0;
                marg_wb_r[e]      <= '0; c2v_wb_r[e]      <= '0;
                s5_pat_r[e]       <= '0; s5_marg_r[e]     <= '0;
                fwd_sel_s4_r[e]   <= '0; fwd_sel_s5_r[e]  <= '0;

            end
            for (int p = 0; p < P_C; p++) begin
                act_lane_id_r[p]  <= '0; s1b_lane_id_r[p] <= '0; act_ca_r[p] <= '0; act_cb_r[p] <= '0;
                act_lane_vld_r[p] <= 1'b0;
                g_lane_r[p]       <= '0; ex_lane_r[p] <= '0;
            end
        end else begin
            done <= 1'b0;
            if (load_ps_r && (state_r == ST_P1_PIPE)) begin
                ps_r[tid_r] <= init_ps_slice;
                if (tid_r == 1'b1) load_ps_r <= 1'b0;
            end

            if (pf_we) begin
                rd_cidx_r <= pf_cidx_c;
                rd_vld_r  <= pf_vld_c;
                for (int e = 0; e < E; e++) begin
                    rd_pat_r[e]  <= pf_pat_c[e];
                    rd_bank_r[e] <= pf_bank_c[e];
                    for (int b = 0; b < B; b++)
                        rd_bank_onehot_r[e][b] <= (pf_bank_c[e] == BANK_W'(b));
                    rd_row_r[e]  <= pf_row_c[e];
                    rd_k_r[e]    <= pf_k_c[e];
                    rd_sa_r[e]   <= pf_sa_c[e];
                    rd_sb_r[e]   <= pf_sb_c[e];
                end
            end

            case (state_r)
                ST_IDLE: begin
                    tid_r <= 1'b0;
                    if (start) begin
                        state_r       <= ST_INIT_PIPE;
                        slot_done_r   <= 2'b00;
                        slot_conv_r   <= 2'b00;
                        for (int sl = 0; sl < 2; sl++) begin
                            slot_leg_r[sl]    <= 3'd0;
                            slot_it_r[sl]     <= 8'd0;
                            slot_tot_it_r[sl] <= 8'd0;
                            for (int r = 0; r < ROUNDS; r++) begin
                                syn_res_r[sl][r]      <= syn_buf[sl][r];
                                syn_round_nz_r[sl][r] <= (syn_buf[sl][r] != '0);
                            end
                        end
                        leg_r         <= 3'd0;
                        tot_it_r      <= 8'd0;
                        init_idx_r    <= '0;
                        init_s1_vld_r <= 1'b0;
                        init_s2_vld_r <= 1'b0;
                        k_done_r      <= 1'b0;
                        cyc_r         <= 32'd0;
                    end
                end

                // II=1 init: 122 cycles (lam0/lam -> marg[9] & snap[9] + clear c2v[6] in parallel!)
                ST_INIT_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    tid_r <= ~tid_r;
                    // Stage 2: update syn_res_r from registered init_sign_vec_r (no BRAM path!)
                    if (init_s2_vld_r) begin
                        for (int r = 0; r < ROUNDS; r++)
                            syn_res_r[init_s2_tid_r][r] <= syn_res_next_c[r];
                    end
                    for (int sl = 0; sl < 2; sl++)
                        for (int r = 0; r < ROUNDS; r++)
                            syn_round_nz_r[sl][r] <= (syn_res_r[sl][r] != '0);
                    // Stage 1 -> Stage 2: register BRAM sign bits
                    init_s2_vld_r <= init_s1_vld_r;
                    init_s2_tid_r <= init_s1_tid_r;
                    init_s2_idx_r <= init_s1_idx_r;
                    if (init_s1_vld_r) begin
                        logic [LANES-1:0] tmp_sv;
                        for (int ln = 0; ln < LANES; ln++)
                            tmp_sv[ln] = (slot_leg_r[init_s1_tid_r] == 0) ? lam0_q[ln*Q_ACC + (Q_ACC - 1)] : lam_q[ln*Q_ACC + (Q_ACC - 1)];
                        init_sign_vec_r <= tmp_sv;
                    end
                    init_s1_tid_r <= tid_r;
                    if (!k_done_r) begin
                        init_s1_vld_r <= 1'b1;
                        init_s1_idx_r <= init_idx_r;
                        if (tid_r == 1'b1) begin
                            if (int'(init_idx_r) + 1 >= C2V_DEP) k_done_r <= 1'b1;
                            else init_idx_r <= init_idx_r + CYC_W'(1);
                        end
                    end else begin
                        init_s1_vld_r <= 1'b0;
                        if (!init_s1_vld_r && !init_s2_vld_r && (tid_r == 1'b1)) begin
                            tid_r      <= 1'b0;
                            init_idx_r <= '0;
                            k_done_r   <= 1'b0;
                            it_r       <= 8'd0;
                            rnd_r      <= '0;
                            col_r      <= '0;
                            grp_r      <= '0;
                            t_r        <= '0;
                            s1_vld_r    <= 1'b0;
                            s1b_vld_r   <= 1'b0;
                            s2_vld_r    <= 1'b0;
                            s1_is_p2_r  <= 1'b0;
                            s1b_is_p2_r <= 1'b0;
                            s2_is_p2_r  <= 1'b0;
                            load_ps_r      <= 1'b1;
                            sp_sl_r        <= 5'd0;
                            sp_wr_t_r      <= 4'd0;
                            sp_wr_buf_r    <= 1'b0;
                            sp_dr_vld_r    <= 2'b00;
                        sp_pend_vld_r  <= 2'b00;
                            sp_pend_vld_r  <= 2'b00;
                            sp_prod_done_r <= 1'b0;
                            sp_dr_s1_vld_r <= 1'b0;
                            s3_vld_r       <= 1'b0;
                            s3b_vld_r      <= 1'b0;
                            s3b_evld_r     <= '0;
                            s4_vld_r       <= 1'b0;
                            s5_vld_r       <= 1'b0;
                            s6_vld_r       <= 1'b0;
                            s6_evld_r      <= '0;
                            ex_vld_r       <= '0;
                            state_r        <= ST_SP_PIPE;
                        end
                    end
                end

                // II=1 Pass 1: E=6 entries/cycle -> P_C=40 engines (0 hazards + free snap fill!)
                // --- v5.9_sp: True Single-Pass Ping-Pong Layered Update (5G NR Idea #4!) ---
                ST_SP_PIPE: begin
                    cyc_r        <= cyc_r + 32'd1;
                    it_last_r    <= (it_r + 8'd1 == ((leg_r == 3'd0) ? 8'(PRE_ITER) : 8'(LEG_ITER)));
                    is_max_leg_r <= (leg_r >= 3'(MAX_LEGS));
                    tid_r        <= ~tid_r;

                    // Inline GF(2) syndrome update (same v5.8c shared 18 BS + flat balanced XOR tree!)
                    if (s4_vld_r) begin
                        for (int r = 0; r < ROUNDS; r++)
                            syn_res_r[s4_tid_r][r] <= syn_res_next_c[r];
                    end
                    for (int sl = 0; sl < 2; sl++)
                        for (int r = 0; r < ROUNDS; r++)
                            syn_round_nz_r[sl][r] <= (syn_res_r[sl][r] != '0);

                    // ==== CONSUMER PIPELINE (EX -> SCAT/inv-BS [S3] -> fwd/add/clamp/xor [S3b] -> WB [S4] -> S5 -> S6) ====
                    // Stage 6: forwarding snapshot (covers u_marg_b2 registered-read latency across S3b)
                    s6_vld_r  <= s5_vld_r;
                    s6_tid_r  <= s5_tid_r;
                    s6_evld_r <= s5_evld_r;
                    for (int e = 0; e < E; e++) begin
                        s6_pat_r[e] <= s5_pat_r[e];
                        if (s5_vld_r && s5_evld_r[e]) s6_marg_r[e] <= s5_marg_r[e];
                    end

                    // Stage 5: forwarding snapshot
                    s5_vld_r  <= s4_vld_r;
                    s5_tid_r  <= s4_tid_r;
                    s5_evld_r <= s4_evld_r;
                    for (int e = 0; e < E; e++) begin
                        s5_pat_r[e] <= s4_pat_r[e];
                        if (s4_vld_r && s4_evld_r[e]) s5_marg_r[e] <= marg_wb_r[e];
                    end

                    // Stage 4: pre-decoded fwd mux + 7-bit delta add + clamp + flip XOR -> WB
                    s4_vld_r  <= s3b_vld_r;
                    s4_tid_r  <= s3b_tid_r;
                    s4_evld_r <= s3b_evld_r;
                    s4_cidx_r <= s3b_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s4_pat_r[e]  <= s3b_pat_r[e];
                        s4_bank_r[e] <= s3b_bank_r[e];
                        s4_row_r[e]  <= s3b_row_r[e];
                        if (s3b_vld_r && s3b_evld_r[e]) begin
                            marg_wb_r[e] <= s3b_marg_next_c[e];
                            c2v_wb_r[e]  <= s3b_c2v_r[e];
                            begin
                                logic [LANES-1:0] tmp_flip;
                                for (int ln = 0; ln < LANES; ln++)
                                    tmp_flip[ln] = s3b_marg_live_c[e][ln*Q_ACC + (Q_ACC - 1)] ^ s3b_marg_next_c[e][ln*Q_ACC + (Q_ACC - 1)];
                                s4_flip_r[e] <= tmp_flip;
                            end
                        end
                    end

                    // Stage 3b: register SCAT/inv-BS output + u_marg_b2 read + pre-decoded fwd match bits
                    s3b_vld_r  <= s3_vld_r;
                    s3b_tid_r  <= s3_tid_r;
                    s3b_evld_r <= s3_evld_r;
                    s3b_cidx_r <= s3_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s3b_pat_r[e]  <= s3_pat_r[e];
                        s3b_bank_r[e] <= s3_bank_r[e];
                        s3b_row_r[e]  <= s3_row_r[e];
                        if (s3_vld_r && s3_evld_r[e]) begin
                            s3b_marg_snap_r[e] <= snap_q_b[s3_bank_r[e]];
                            s3b_c2v_r[e]       <= c2v_next_row[e];
                            begin
                                logic [LANES*(Q_ACC+1)-1:0] tmp_upd;
                                for (int j = 0; j < LANES; j++)
                                    tmp_upd[j*(Q_ACC+1) +: (Q_ACC+1)] = scat_inv_v[e][j];
                                s3b_upd_r[e] <= tmp_upd;
                            end
                            for (int fe = 0; fe < E; fe++) begin
                                s3b_fwd_s4_oh_r[e][fe] <= s3b_vld_r && (s3b_tid_r == s3_tid_r) && s3b_evld_r[fe] && (s3b_pat_r[fe] == s3_pat_r[e]);
                                s3b_fwd_s5_oh_r[e][fe] <= s4_vld_r  && (s4_tid_r  == s3_tid_r) && s4_evld_r[fe]  && (s4_pat_r[fe]  == s3_pat_r[e]);
                                s3b_fwd_s6_oh_r[e][fe] <= s5_vld_r  && (s5_tid_r  == s3_tid_r) && s5_evld_r[fe]  && (s5_pat_r[fe]  == s3_pat_r[e]);
                            end
                        end else begin
                            s3b_fwd_s4_oh_r[e] <= '0;
                            s3b_fwd_s5_oh_r[e] <= '0;
                            s3b_fwd_s6_oh_r[e] <= '0;
                        end
                    end

                    // Stage 3: Consumer EX output register -> SCAT (reads orbit_sram_sdp registered outputs directly!)
                    s3_vld_r  <= sp_dr_s1_vld_r;
                    s3_tid_r  <= sp_dr_s1_tid_r;
                    if (sp_dr_s1_vld_r) begin
                        localparam int PER_E = 1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W;
                        ex_cfg_r  <= sp_meta_q_c[2:0];
                        s3_cidx_r <= sp_meta_q_c[3 +: CYC_W];
                        ex_vld_r  <= sp_gvld_q_c;
                        for (int e = 0; e < E; e++) begin
                            logic [PER_E-1:0] me;
                            logic [DEG_W-1:0] dummy_k;
                            me = sp_meta_q_c[3 + CYC_W + e*PER_E +: PER_E];
                            {s3_evld_r[e], s3_pat_r[e], s3_bank_r[e],
                             s3_row_r[e], s3_sa_r[e], s3_sb_r[e], dummy_k} <= me;
                            ex_marg_hold_r[e] <= sp_marg_q_c[e];
                            ex_c2v_hold_r[e]  <= sp_c2v_q_c[e];
                        end
                        // ex_nc_r / ex_upd_r driven exclusively in gen_pipe_e/gen_pipe_p (avoids MDRV-1)
                    end else begin
                        ex_vld_r  <= '0;
                        s3_evld_r <= '0;
                    end

                    // Stage 2 (Consumer issue from ping-pong LUTRAM):
                    if (sp_dr_vld_r[tid_r]) begin
                        localparam int PER_E = 1 + PAT_W + BANK_W + ROW_W + FULL_SA_W + FULL_SB_W + DEG_W;
                        sp_dr_s1_vld_r  <= 1'b1;
                        sp_dr_s1_tid_r  <= tid_r;
                        sp_dr_s1_buf_r  <= sp_dr_buf_r[tid_r];
                        if (sp_dr_t_r[tid_r] + 4'd1 == sp_dr_len_r[tid_r]) begin
                            if (sp_pend_vld_r[tid_r]) begin
                                sp_dr_vld_r[tid_r]   <= 1'b1;
                                sp_dr_buf_r[tid_r]   <= sp_pend_buf_r[tid_r];
                                sp_dr_t_r[tid_r]     <= 4'd0;
                                sp_dr_len_r[tid_r]   <= sp_pend_len_r[tid_r];
                                sp_pend_vld_r[tid_r] <= 1'b0;
                            end else begin
                                sp_dr_vld_r[tid_r] <= 1'b0;
                                sp_dr_t_r[tid_r]   <= 4'd0;
                            end
                        end else begin
                            sp_dr_t_r[tid_r] <= sp_dr_t_r[tid_r] + 4'd1;
                        end
                    end else begin
                        sp_dr_s1_vld_r <= 1'b0;
                    end

                    // ==== PRODUCER PIPELINE (RD -> s1 -> s1b BS -> s2 GATH -> ACC + LUTRAM write) ====
                    // Stage 2: write producer entry to ping-pong LUTRAM + update min1/min2/idx1/ps
                    if (s2_vld_r) begin
                        for (int p = 0; p < P_C; p++) begin
                            sp_min1_r[s2_tid_r][s2_buf_r][p] <= sp_next_min1_c[p];
                            sp_min2_r[s2_tid_r][s2_buf_r][p] <= sp_next_min2_c[p];
                            sp_idx1_r[s2_tid_r][s2_buf_r][p] <= sp_next_idx1_c[p];
                        end
                        sp_ps_r[s2_tid_r][s2_buf_r] <= sp_next_ps_c;
                        // Hand off completed sub-layer buffer to consumer (safe if len=12 -> len=6)!
                        if (s2_last_t_r) begin
                            logic dr_fin_this_cyc;
                            dr_fin_this_cyc = (tid_r == s2_tid_r) && sp_dr_vld_r[s2_tid_r] &&
                                              (sp_dr_t_r[s2_tid_r] + 4'd1 == sp_dr_len_r[s2_tid_r]);
                            if (!sp_dr_vld_r[s2_tid_r] || (dr_fin_this_cyc && !sp_pend_vld_r[s2_tid_r])) begin
                                sp_dr_vld_r[s2_tid_r] <= 1'b1;
                                sp_dr_buf_r[s2_tid_r] <= s2_buf_r;
                                sp_dr_t_r[s2_tid_r]   <= 4'd0;
                                sp_dr_len_r[s2_tid_r] <= s2_rlen_r;
                            end else begin
                                sp_pend_vld_r[s2_tid_r] <= 1'b1;
                                sp_pend_buf_r[s2_tid_r] <= s2_buf_r;
                                sp_pend_len_r[s2_tid_r] <= s2_rlen_r;
                            end
                        end
                    end

                    // Stage 1b -> Stage 2: 2D QC BS + static GATH
                    s2_vld_r    <= s1b_vld_r;
                    s2_tid_r    <= s1b_tid_r;
                    s2_t_r      <= s1b_t_r;
                    s2_buf_r    <= s1b_buf_r;
                    s2_last_t_r <= s1b_last_t_r;
                    s2_rlen_r   <= s1b_rlen_r;
                    s2_ps_init_r <= s1b_ps_init_r;
                    s2_evld_r   <= s1b_evld_r;
                    s2_cidx_r   <= s1b_cidx_r;
                    s2_cfg_r    <= s1b_cfg_r;
                    for (int e = 0; e < E; e++) begin
                        s2_k_r[e]       <= s1b_k_r[e];
                        s2_pat_r[e]     <= s1b_pat_r[e];
                        s2_bank_r[e]    <= s1b_bank_r[e];
                        s2_row_r[e]     <= s1b_row_r[e];
                        s2_sa_r[e]      <= s1b_sa_r[e];
                        s2_sb_r[e]      <= s1b_sb_r[e];
                        marg_hold_r[e]  <= s1b_marg_row_r[e];
                        c2v_hold_r[e]   <= s1b_c2v_row_r[e];
                    end
                    if (s1b_vld_r) begin
                        g_vld_r <= s1b_lane_vld_r;
                        // g_mval_r / g_cval_r driven exclusively in gen_pipe_e/gen_pipe_p (avoids MDRV-1)
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 1 -> Stage 1b: Register 9:1 bank mux
                    s1b_vld_r      <= s1_vld_r;
                    s1b_tid_r      <= s1_tid_r;
                    s1b_t_r        <= s1_t_r;
                    s1b_buf_r      <= s1_buf_r;
                    s1b_last_t_r   <= s1_last_t_r;
                    s1b_rlen_r     <= s1_rlen_r;
                    s1b_ps_init_r  <= s1_ps_init_r;
                    s1b_evld_r     <= s1_evld_r;
                    s1b_cidx_r     <= s1_cidx_r;
                    s1b_cfg_r      <= s1_cfg_r;
                    s1b_lane_vld_r <= act_lane_vld_r;
                    for (int e = 0; e < E; e++) begin
                        s1b_k_r[e]        <= s1_k_r[e];
                        s1b_pat_r[e]      <= s1_pat_r[e];
                        s1b_bank_r[e]     <= s1_bank_r[e];
                        s1b_row_r[e]      <= s1_row_r[e];
                        s1b_sa_r[e]       <= s1_sa_r[e];
                        s1b_sb_r[e]       <= s1_sb_r[e];
                        s1b_marg_row_r[e] <= s1_marg_row_c[e];
                        s1b_c2v_row_r[e]  <= c2v_q_e[e];
                    end

                    // Stage 0: Producer RD issue (streams all 27 sub-layers back-to-back; stalls if target buf still draining!)
                    if (!sp_prod_done_r && !((sp_wr_t_r == 4'd0) && sp_buf_busy_c)) begin
                        s1_vld_r    <= 1'b1;
                        s1_tid_r    <= tid_r;
                        s1_t_r      <= sp_wr_t_r;
                        s1_buf_r    <= sp_wr_buf_r;
                        s1_last_t_r <= (sp_wr_t_r + 4'd1 == E3_R_LEN[SP_RND[sp_sl_r]]);
                        s1_rlen_r   <= E3_R_LEN[SP_RND[sp_sl_r]];
                        s1_cfg_r    <= rd_cfg_c;
                        s1_cidx_r   <= rd_cidx_r;
                        s1_evld_r   <= rd_vld_r;
                        for (int e = 0; e < E; e++) begin
                            s1_pat_r[e]  <= rd_pat_r[e];
                            s1_bank_r[e] <= rd_bank_r[e];
                            s1_row_r[e]  <= rd_row_r[e];
                            s1_k_r[e]    <= rd_k_r[e];
                            s1_sa_r[e]   <= rd_sa_r[e];
                            s1_sb_r[e]   <= rd_sb_r[e];
                        end
                        for (int p = 0; p < P_C; p++) begin
                            act_lane_vld_r[p] <= act_lane_vld_c[p];
                            s1_ps_init_r[p]   <= syn_buf[tid_r][SP_RND[sp_sl_r]][act_lane_id_c[p]];
                        end
                        if (tid_r == 1'b1) begin
                            if (sp_wr_t_r + 4'd1 == E3_R_LEN[SP_RND[sp_sl_r]]) begin
                                sp_wr_t_r   <= 4'd0;
                                sp_wr_buf_r <= ~sp_wr_buf_r;
                                if (sp_sl_r + 5'd1 == SP_NUM_SL[4:0]) begin
                                    sp_prod_done_r <= 1'b1;
                                end else begin
                                    sp_sl_r <= sp_sl_r + 5'd1;
                                end
                            end else begin
                                sp_wr_t_r <= sp_wr_t_r + 4'd1;
                            end
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        // Exit to ST_SYN_CHK once producer AND consumer AND s4 drain completely!
                        if ((tid_r == 1'b1) && !s1_vld_r && !s1b_vld_r && !s2_vld_r &&
                            (sp_dr_vld_r == 2'b00) && (sp_pend_vld_r == 2'b00) && !sp_dr_s1_vld_r && !s3_vld_r && !s3b_vld_r && !s4_vld_r) begin
                            tid_r   <= 1'b0;
                            state_r <= ST_SYN_CHK;
                        end
                    end
                end

                ST_P1_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    tid_r <= ~tid_r;
                    s1_tid_r  <= tid_r;
                    s1b_tid_r <= s1_tid_r;
                    s2_tid_r  <= s1b_tid_r;

                    // Stage 2: EX
                    if (s2_vld_r) ps_r[s2_tid_r] <= next_ps;

                    // Stage 1b: 2D QC BS + static GATH -> s2
                    s2_vld_r   <= s1b_vld_r;
                    s2_is_p2_r <= s1b_is_p2_r;
                    s2_evld_r  <= s1b_evld_r;
                    s2_cidx_r  <= s1b_cidx_r;
                    s2_cfg_r   <= s1b_cfg_r;
                    for (int e = 0; e < E; e++) begin
                        s2_k_r[e]    <= s1b_k_r[e];
                        s2_pat_r[e]  <= s1b_pat_r[e];
                        s2_bank_r[e] <= s1b_bank_r[e];
                        s2_row_r[e]  <= s1b_row_r[e];
                    end
                    if (s1b_vld_r) begin
                        g_vld_r <= s1b_lane_vld_r;
                        for (int p = 0; p < P_C; p++) g_lane_r[p] <= s1b_lane_id_r[p];
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 1: Register 9:1 bank mux output into s1b_*_row_r
                    s1b_vld_r      <= s1_vld_r;
                    s1b_is_p2_r    <= s1_is_p2_r;
                    s1b_evld_r     <= s1_evld_r;
                    s1b_cidx_r     <= s1_cidx_r;
                    s1b_cfg_r      <= s1_cfg_r;
                    s1b_lane_vld_r <= act_lane_vld_r;
                    for (int p = 0; p < P_C; p++) s1b_lane_id_r[p] <= act_lane_id_r[p];
                    for (int e = 0; e < E; e++) begin
                        s1b_k_r[e]        <= s1_k_r[e];
                        s1b_pat_r[e]      <= s1_pat_r[e];
                        s1b_bank_r[e]     <= s1_bank_r[e];
                        s1b_row_r[e]      <= s1_row_r[e];
                        s1b_sa_r[e]       <= s1_sa_r[e];
                        s1b_sb_r[e]       <= s1_sb_r[e];
                        s1b_marg_row_r[e] <= s1_marg_row_c[e];
                        s1b_snap_row_r[e] <= s1_snap_row_c[e];
                        s1b_c2v_row_r[e]  <= c2v_q_e[e];
                    end

                    // Stage 0: RD issue (zero-bubble handoff directly into ST_P2_PIPE!)
                    if (!k_done_r) begin
                        s1_vld_r   <= 1'b1;
                        s1_is_p2_r <= 1'b0;
                        s1_cfg_r   <= rd_cfg_c;
                        s1_cidx_r <= rd_cidx_r;
                        s1_evld_r <= rd_vld_r;
                        for (int e = 0; e < E; e++) begin
                            s1_pat_r[e]  <= rd_pat_r[e];
                            s1_bank_r[e] <= rd_bank_r[e];
                            s1_row_r[e]  <= rd_row_r[e];
                            s1_k_r[e]    <= rd_k_r[e];
                            s1_sa_r[e]   <= rd_sa_r[e];
                            s1_sb_r[e]   <= rd_sb_r[e];
                        end
                        for (int p = 0; p < P_C; p++) begin
                            act_lane_id_r[p]  <= act_lane_id_c[p];
                            act_ca_r[p]       <= act_ca_c[p];
                            act_cb_r[p]       <= act_cb_c[p];
                            act_lane_vld_r[p] <= act_lane_vld_c[p];
                        end
                        if (tid_r == 1'b1) begin
                            if (t_r + 4'd1 == E3_R_LEN[sched_rnd]) begin
                                tid_r    <= 1'b0;
                                t_r      <= '0;
                                k_done_r <= 1'b0;
                                s3_vld_r <= 1'b0;
                                s4_vld_r <= 1'b0;
                                s5_vld_r <= 1'b0;
                                ex_vld_r <= '0;
                                p2_stall_pair_r <= 1'b0;
                                state_r  <= ST_P2_PIPE;
                            end else begin
                                t_r <= t_r + 4'd1;
                            end
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                    end
                end

                // II=1 Pass 2: 5-stage pipeline RD -> GATH -> EX -> SCAT -> WB (E=3, B=5)
                ST_P2_PIPE: begin
                    cyc_r        <= cyc_r + 32'd1;
                    it_last_r    <= (it_r + 8'd1 == ((leg_r == 3'd0) ? 8'(PRE_ITER) : 8'(LEG_ITER)));
                    is_max_leg_r <= (leg_r >= 3'(MAX_LEGS));
                    tid_r        <= ~tid_r;
                    if (s4_vld_r) begin
                        for (int r = 0; r < ROUNDS; r++)
                            syn_res_r[s4_tid_r][r] <= syn_res_next_c[r];
                    end
                    for (int sl = 0; sl < 2; sl++)
                        for (int r = 0; r < ROUNDS; r++)
                            syn_round_nz_r[sl][r] <= (syn_res_r[sl][r] != '0);
                    s1_tid_r  <= tid_r;
                    s1b_tid_r <= s1_tid_r;
                    s2_tid_r  <= s1b_tid_r;
                    s3_tid_r  <= s2_tid_r;
                    s4_tid_r  <= s3_tid_r;
                    s5_tid_r  <= s4_tid_r;

                    // Stage 3: SCAT -> WB regs
                    // Stage 4 -> Stage 5 (last-WB forwarding register for W=3 bypass)
                    s5_vld_r  <= s4_vld_r;
                    s5_evld_r <= s4_evld_r;
                    for (int e = 0; e < E; e++) begin
                        s5_pat_r[e]  <= s4_pat_r[e];
                        if (s4_vld_r && s4_evld_r[e]) s5_marg_r[e] <= marg_wb_r[e];
                    end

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
                            begin
                                logic [LANES-1:0] tmp_flip;
                                for (int ln = 0; ln < LANES; ln++)
                                    tmp_flip[ln] = ex_marg_hold_r[e][ln*Q_ACC + (Q_ACC - 1)] ^ marg_next_row[e][ln*Q_ACC + (Q_ACC - 1)];
                                s4_flip_r[e] <= tmp_flip;
                            end
                        end
                    end

                    // Stage 2: P1 tail updates ps_r while P2 feeds EX/s3
                    if (s2_vld_r && !s2_is_p2_r) ps_r[s2_tid_r] <= next_ps;
                    s3_vld_r  <= s2_vld_r && s2_is_p2_r;
                    s3_evld_r <= s2_evld_r;
                    s3_cidx_r <= s2_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s3_pat_r[e]  <= s2_pat_r[e];
                        s3_bank_r[e] <= s2_bank_r[e];
                        s3_row_r[e]  <= s2_row_r[e];
                        s3_sa_r[e]   <= s2_sa_r[e];
                        s3_sb_r[e]   <= s2_sb_r[e];
                    end
                    if (s2_vld_r && s2_is_p2_r) begin
                        ex_vld_r <= g_vld_r;
                        ex_cfg_r <= s2_cfg_r;
                        for (int p = 0; p < P_C; p++) ex_lane_r[p] <= g_lane_r[p];
                        for (int e = 0; e < E; e++) begin
                            ex_marg_hold_r[e] <= marg_hold_r[e];
                            ex_c2v_hold_r[e]  <= c2v_hold_r[e];

                        end
                    end else begin
                        ex_vld_r <= '0;
                    end

                    // Stage 1b: 2D QC BS + static GATH -> s2
                    s2_vld_r   <= s1b_vld_r;
                    s2_is_p2_r <= s1b_is_p2_r;
                    s2_evld_r  <= s1b_evld_r;
                    s2_cidx_r  <= s1b_cidx_r;
                    for (int e = 0; e < E; e++) begin
                        s2_k_r[e]    <= s1b_k_r[e];
                        s2_pat_r[e]  <= s1b_pat_r[e];
                        s2_bank_r[e] <= s1b_bank_r[e];
                        s2_row_r[e]  <= s1b_row_r[e];
                        s2_sa_r[e]   <= s1b_sa_r[e];
                        s2_sb_r[e]   <= s1b_sb_r[e];
                    end
                    if (s1b_vld_r) begin
                        g_vld_r  <= s1b_lane_vld_r;
                        s2_cfg_r <= s1b_cfg_r;
                        for (int e = 0; e < E; e++) begin
                            marg_hold_r[e] <= s1b_marg_row_r[e];
                            c2v_hold_r[e]  <= s1b_c2v_row_r[e];
                        end
                        for (int p = 0; p < P_C; p++) g_lane_r[p] <= s1b_lane_id_r[p];
                    end else begin
                        g_vld_r <= '0;
                    end

                    // Stage 1: Register 9:1 bank mux output into s1b_*_row_r
                    s1b_vld_r      <= s1_vld_r;
                    s1b_is_p2_r    <= s1_is_p2_r;
                    s1b_evld_r     <= s1_evld_r;
                    s1b_cidx_r     <= s1_cidx_r;
                    s1b_cfg_r      <= s1_cfg_r;
                    s1b_lane_vld_r <= act_lane_vld_r;
                    for (int p = 0; p < P_C; p++) s1b_lane_id_r[p] <= act_lane_id_r[p];
                    for (int e = 0; e < E; e++) begin
                        logic [LANES*Q_ACC-1:0] fwd_marg_v;
                        fwd_marg_v = s1_marg_row_c[e];
                        if (s1_is_p2_r) begin
                            for (int e2 = 0; e2 < E; e2++) begin
                                if (fwd_sel_s5_r[e][e2]) fwd_marg_v = s5_marg_r[e2];
                            end
                            for (int e2 = 0; e2 < E; e2++) begin
                                if (fwd_sel_s4_r[e][e2]) fwd_marg_v = marg_wb_r[e2];
                            end
                        end
                        s1b_k_r[e]        <= s1_k_r[e];
                        s1b_pat_r[e]      <= s1_pat_r[e];
                        s1b_bank_r[e]     <= s1_bank_r[e];
                        s1b_row_r[e]      <= s1_row_r[e];
                        s1b_sa_r[e]       <= s1_sa_r[e];
                        s1b_sb_r[e]       <= s1_sb_r[e];
                        s1b_marg_row_r[e] <= fwd_marg_v;
                        s1b_snap_row_r[e] <= s1_snap_row_c[e];
                        s1b_c2v_row_r[e]  <= c2v_q_e[e];
                    end

                    // Stage 0: RD issue (stall on exact pat_id RAW hazard)
                    if (!k_done_r) begin
                        if (!p2_hazard) begin
                            s1_vld_r   <= 1'b1;
                            s1_is_p2_r <= 1'b1;
                            s1_cfg_r   <= rd_cfg_c;
                            s1_cidx_r <= rd_cidx_r;
                            s1_evld_r <= rd_vld_r;
                            for (int e = 0; e < E; e++) begin
                                s1_pat_r[e]  <= rd_pat_r[e];
                                for (int e2 = 0; e2 < E; e2++) begin
                                    fwd_sel_s4_r[e][e2] <= s3_vld_r && (s3_tid_r == tid_r) && s3_evld_r[e2] && (s3_pat_r[e2] == rd_pat_r[e]);
                                    fwd_sel_s5_r[e][e2] <= s4_vld_r && (s4_tid_r == tid_r) && s4_evld_r[e2] && (s4_pat_r[e2] == rd_pat_r[e]);
                                end
                                s1_bank_r[e] <= rd_bank_r[e];
                                s1_row_r[e]  <= rd_row_r[e];
                                s1_k_r[e]    <= rd_k_r[e];
                                s1_sa_r[e]   <= rd_sa_r[e];
                                s1_sb_r[e]   <= rd_sb_r[e];
                            end
                            for (int p = 0; p < P_C; p++) begin
                                act_lane_id_r[p]  <= act_lane_id_c[p];
                                act_ca_r[p]       <= act_ca_c[p];
                                act_cb_r[p]       <= act_cb_c[p];
                                act_lane_vld_r[p] <= act_lane_vld_c[p];
                            end
                            if (tid_r == 1'b1) begin
                                if (t_r + 4'd1 == E3_R_LEN[sched_rnd]) k_done_r <= 1'b1;
                                else t_r <= t_r + 4'd1;
                            end
                            if (tid_r == 1'b0) p2_stall_pair_r <= 1'b0;
                        end else begin
                            s1_vld_r <= 1'b0;
                            if (tid_r == 1'b0) p2_stall_pair_r <= 1'b1;
                            for (int e = 0; e < E; e++) begin
                                fwd_sel_s4_r[e] <= '0;
                                fwd_sel_s5_r[e] <= '0;
                            end
                        end
                    end else begin
                        s1_vld_r <= 1'b0;
                        for (int e = 0; e < E; e++) begin
                            fwd_sel_s4_r[e] <= '0;
                            fwd_sel_s5_r[e] <= '0;
                        end
                        if ((tid_r == 1'b1) && !s1_vld_r && !s1b_vld_r && !s2_vld_r && !s3_vld_r && !s4_vld_r) begin
                            tid_r <= 1'b0;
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
                                        rnd_r          <= '0;
                                        syn_par_r[0]   <= '0; syn_par_r[1] <= '0;
                                        s1_syn_last_r  <= 1'b0;
                                        s1b_syn_last_r <= 1'b0;
                                        // Inline syndrome already updated on s4->s5: skip ST_SYN_PIPE!
                                        state_r        <= ST_SYN_CHK;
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

                // Zero-bubble streaming E=3 Syndrome check across all ACT_ROUNDS + inline SYN_CHK!
                ST_SYN_PIPE: begin
                    cyc_r <= cyc_r + 32'd1;
                    tid_r <= ~tid_r;
                    s1_tid_r  <= tid_r;
                    s1b_tid_r <= s1_tid_r;
                    if (s1b_vld_r) begin
                        if (s1b_syn_last_r) begin
                            logic round_ok_inline;
                            round_ok_inline = (next_syn_par == syn_buf[s1b_tid_r][phys_syn_rnd_s1b]);
                            syn_par_r[s1b_tid_r] <= '0;
                            syn_ok_r[s1b_tid_r]  <= syn_ok_r[s1b_tid_r] & round_ok_inline;
                            if (int'(s1b_syn_rnd_r) == ACT_ROUNDS - 1) begin
                                syn_final_ok_r[s1b_tid_r] <= syn_ok_r[s1b_tid_r] & round_ok_inline;
                                if (s1b_tid_r == 1'b1) begin
                                    tid_r          <= 1'b0;
                                    t_r            <= '0;
                                    k_done_r       <= 1'b0;
                                    s1_vld_r       <= 1'b0;
                                    s1b_vld_r      <= 1'b0;
                                    s1_syn_last_r  <= 1'b0;
                                    s1b_syn_last_r <= 1'b0;
                                    state_r        <= ST_SYN_CHK;
                                end
                            end
                        end else begin
                            syn_par_r[s1b_tid_r] <= next_syn_par;
                        end
                    end
                    // Keep s1b/s1 shifting unless we just finished slot 1's final round above
                    if (!(s1b_vld_r && s1b_syn_last_r && (s1b_tid_r == 1'b1) && (int'(s1b_syn_rnd_r) == ACT_ROUNDS - 1))) begin
                        s1b_vld_r      <= s1_vld_r;
                        s1b_evld_r     <= s1_evld_r;
                        s1b_syn_last_r <= s1_syn_last_r;
                        s1b_syn_rnd_r  <= s1_syn_rnd_r;
                        for (int e = 0; e < E; e++) begin
                            s1b_sa_r[e]       <= s1_sa_r[e];
                            s1b_sb_r[e]       <= s1_sb_r[e];
                            s1b_marg_row_r[e] <= s1_marg_row_c[e];
                        end
                        if (!k_done_r) begin
                            s1_vld_r     <= 1'b1;
                            s1_evld_r    <= rd_vld_r;
                            s1_syn_rnd_r <= rnd_r;
                            for (int e = 0; e < E; e++) begin
                                s1_bank_r[e] <= rd_bank_r[e];
                                s1_sa_r[e]   <= rd_sa_r[e];
                                s1_sb_r[e]   <= rd_sb_r[e];
                            end
                            if (t_r + 4'd1 == E3_R_LEN[sched_rnd]) begin
                                s1_syn_last_r <= 1'b1;
                                if (tid_r == 1'b1) begin
                                    t_r <= '0;
                                    if (int'(rnd_r) == ACT_ROUNDS - 1) k_done_r <= 1'b1;
                                    else rnd_r <= rnd_r + RND_W'(1);
                                end
                            end else begin
                                s1_syn_last_r <= 1'b0;
                                if (tid_r == 1'b1) t_r <= t_r + 4'd1;
                            end
                        end else begin
                            s1_vld_r      <= 1'b0;
                            s1_syn_last_r <= 1'b0;
                        end
                    end
                end

                ST_SYN_CHK: begin
                    logic [1:0] nxt_done, nxt_conv;
                    cyc_r <= cyc_r + 32'd1;
                    nxt_done = slot_done_r;
                    nxt_conv = slot_conv_r;
                    for (int sl = 0; sl < 2; sl++) begin
                        if (!slot_done_r[sl]) begin
                            slot_tot_it_r[sl] <= slot_tot_it_r[sl] + 8'd1;
                            if (syn_round_nz_r[sl][ACT_ROUNDS-1:0] == '0) begin
                                nxt_done[sl] = 1'b1;
                                nxt_conv[sl] = 1'b1;
                            end else if (it_last_r && is_max_leg_r) begin
                                nxt_done[sl] = 1'b1;
                                nxt_conv[sl] = 1'b0;
                            end
                        end
                    end
                    slot_done_r <= nxt_done;
                    slot_conv_r <= nxt_conv;
                    tid_r <= 1'b0;
                    if (nxt_done == 2'b11) begin
                        state_r <= ST_DONE;
                    end else if (it_last_r) begin
                        init_idx_r <= '0;
                        lu_bank_r  <= '0;
                        lu_row_r   <= '0;
                        state_r    <= ST_LU_RD;
                    end else begin
                        it_r        <= it_r + 8'd1;
                        rnd_r       <= '0;
                        col_r       <= '0;
                        grp_r       <= '0;
                        s1_is_p2_r  <= 1'b0;
                        s1b_is_p2_r <= 1'b0;
                        s2_is_p2_r  <= 1'b0;
                        load_ps_r      <= 1'b1;
                        sp_sl_r        <= 5'd0;
                        sp_wr_t_r      <= 4'd0;
                        sp_wr_buf_r    <= 1'b0;
                        sp_dr_vld_r    <= 2'b00;
                        sp_prod_done_r <= 1'b0;
                        sp_dr_s1_vld_r <= 1'b0;
                        s1_vld_r       <= 1'b0;
                        s1b_vld_r      <= 1'b0;
                        s2_vld_r       <= 1'b0;
                        s3_vld_r       <= 1'b0;
                        s4_vld_r       <= 1'b0;
                        s5_vld_r       <= 1'b0;
                        ex_vld_r       <= '0;
                        state_r        <= ST_SP_PIPE;
                    end
                end

                // Relay leg update (registered 4-stage sequence; rare restarts)
                ST_LU_RD: begin
                    cyc_r   <= cyc_r + 32'd1;
                    state_r <= ST_LU_GATH;
                end
                ST_LU_GATH: begin
                    cyc_r        <= cyc_r + 32'd1;
                    marg_hold_r[0] <= marg_q_b[lu_bank_r];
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
                    if (tid_r == 1'b0) begin
                        tid_r   <= 1'b1;
                        state_r <= ST_LU_RD;
                    end else begin
                        tid_r <= 1'b0;
                        if (int'(init_idx_r) + 1 >= NUM_PAT) begin
                            leg_r <= leg_r + 1;
                            for (int sl = 0; sl < 2; sl++)
                                if (!slot_done_r[sl]) slot_leg_r[sl] <= slot_leg_r[sl] + 1;
                            init_idx_r    <= '0;
                            init_s1_vld_r <= 1'b0;
                            init_s2_vld_r <= 1'b0;
                            k_done_r      <= 1'b0;
                            for (int sl = 0; sl < 2; sl++) begin
                            for (int r = 0; r < ROUNDS; r++) begin
                                syn_res_r[sl][r]      <= syn_buf[sl][r];
                                syn_round_nz_r[sl][r] <= (syn_buf[sl][r] != '0);
                            end
                        end
                        state_r       <= ST_INIT_PIPE;
                        end else begin
                            logic [PAT_W-1:0] nxt_lu_pat;
                            nxt_lu_pat  = init_idx_r[PAT_W-1:0] + PAT_W'(1);
                            init_idx_r <= init_idx_r + CYC_W'(1);
                            lu_bank_r  <= pat_to_bank(nxt_lu_pat);
                            lu_row_r   <= pat_to_row(nxt_lu_pat);
                            state_r    <= ST_LU_RD;
                        end
                    end
                end

                ST_DONE: begin
                    converged_slot <= slot_conv_r;
                    total_iters_s0 <= 8'(slot_tot_it_r[0]);
                    total_iters_s1 <= 8'(slot_tot_it_r[1]);
                    final_leg_s0   <= 3'(slot_leg_r[0]);
                    final_leg_s1   <= 3'(slot_leg_r[1]);
                    cycle_count    <= cyc_r;
                    done           <= 1'b1;
                    state_r        <= ST_IDLE;
                end

                default: state_r <= ST_IDLE;
            endcase
        end
    end

endmodule