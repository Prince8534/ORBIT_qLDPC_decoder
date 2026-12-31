// Auto-generated zero-conflict & zero-divider coloring ROM for BB72 (P_C=4)
localparam int COLOR_NUM_R0  = 3;
localparam int COLOR_NUM_MID = 9;
localparam int COLOR_W       = 4;

localparam int COL_R0_N_GRP = 3;
localparam logic [1:0] COL_R0_LAST_GRP [0:2] = '{ 2'd2, 2'd2, 2'd2 };
localparam logic [5:0] COL_R0_LANE [0:35] = '{
    6'd0, 6'd3, 6'd8, 6'd11, 6'd13, 6'd16, 6'd18, 6'd21, 6'd26, 6'd29, 6'd31, 6'd34, 6'd1, 6'd4, 6'd6, 6'd9,
    6'd14, 6'd17, 6'd19, 6'd22, 6'd24, 6'd27, 6'd32, 6'd35, 6'd2, 6'd5, 6'd7, 6'd10, 6'd12, 6'd15, 6'd20, 6'd23,
    6'd25, 6'd28, 6'd30, 6'd33
};
localparam logic [2:0] COL_R0_CA [0:35] = '{
    3'd0, 3'd0, 3'd1, 3'd1, 3'd2, 3'd2, 3'd3, 3'd3, 3'd4, 3'd4, 3'd5, 3'd5, 3'd0, 3'd0, 3'd1, 3'd1,
    3'd2, 3'd2, 3'd3, 3'd3, 3'd4, 3'd4, 3'd5, 3'd5, 3'd0, 3'd0, 3'd1, 3'd1, 3'd2, 3'd2, 3'd3, 3'd3,
    3'd4, 3'd4, 3'd5, 3'd5
};
localparam logic [2:0] COL_R0_CB [0:35] = '{
    3'd0, 3'd3, 3'd2, 3'd5, 3'd1, 3'd4, 3'd0, 3'd3, 3'd2, 3'd5, 3'd1, 3'd4, 3'd1, 3'd4, 3'd0, 3'd3,
    3'd2, 3'd5, 3'd1, 3'd4, 3'd0, 3'd3, 3'd2, 3'd5, 3'd2, 3'd5, 3'd1, 3'd4, 3'd0, 3'd3, 3'd2, 3'd5,
    3'd1, 3'd4, 3'd0, 3'd3
};
localparam logic COL_R0_VLD [0:35] = '{
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1
};

localparam int COL_MID_N_GRP = 1;
localparam logic [0:0] COL_MID_LAST_GRP [0:8] = '{ 1'd0, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0, 1'd0 };
localparam logic [5:0] COL_MID_LANE [0:35] = '{
    6'd6, 6'd9, 6'd24, 6'd27, 6'd8, 6'd12, 6'd16, 6'd20, 6'd14, 6'd17, 6'd32, 6'd35, 6'd1, 6'd4, 6'd19, 6'd22,
    6'd7, 6'd10, 6'd25, 6'd28, 6'd2, 6'd26, 6'd30, 6'd34, 6'd0, 6'd3, 6'd18, 6'd21, 6'd11, 6'd13, 6'd15, 6'd23,
    6'd5, 6'd29, 6'd31, 6'd33
};
localparam logic [2:0] COL_MID_CA [0:35] = '{
    3'd1, 3'd1, 3'd4, 3'd4, 3'd1, 3'd2, 3'd2, 3'd3, 3'd2, 3'd2, 3'd5, 3'd5, 3'd0, 3'd0, 3'd3, 3'd3,
    3'd1, 3'd1, 3'd4, 3'd4, 3'd0, 3'd4, 3'd5, 3'd5, 3'd0, 3'd0, 3'd3, 3'd3, 3'd1, 3'd2, 3'd2, 3'd3,
    3'd0, 3'd4, 3'd5, 3'd5
};
localparam logic [2:0] COL_MID_CB [0:35] = '{
    3'd0, 3'd3, 3'd0, 3'd3, 3'd2, 3'd0, 3'd4, 3'd2, 3'd2, 3'd5, 3'd2, 3'd5, 3'd1, 3'd4, 3'd1, 3'd4,
    3'd1, 3'd4, 3'd1, 3'd4, 3'd2, 3'd2, 3'd0, 3'd4, 3'd0, 3'd3, 3'd0, 3'd3, 3'd5, 3'd1, 3'd3, 3'd5,
    3'd5, 3'd5, 3'd1, 3'd3
};
localparam logic COL_MID_VLD [0:35] = '{
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1, 1'b1,
    1'b1, 1'b1, 1'b1, 1'b1
};
