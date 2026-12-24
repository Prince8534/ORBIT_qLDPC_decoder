// ============================================================================
// cyclic_shifter_2d.sv
// Parameterized L x M two-stage 2D cyclic barrel shifter for ORBIT qLDPC decoder.
//
// Mapping: lane index = a * M + b   (0 <= a < L, 0 <= b < M)
//   Stage 1 (vertical / row rotation):   rotate L rows by shift_a mod L
//   Stage 2 (horizontal / col rotation): rotate M lanes within each row by shift_b mod M
//
// Supports forward (inv=0: +shift_a, +shift_b) and inverse (inv=1: -shift_a, -shift_b)
// with zero multipliers and O(log L + log M) MUX depth per lane.
// ============================================================================
module cyclic_shifter_2d #(
    parameter int L        = 12,
    parameter int M        = 6,
    parameter int Q        = 5,
    parameter bit PIPELINE = 1'b1   // 1: register between Stage 1 and Stage 2 for Fmax
) (
    input  logic                           clk,
    input  logic                           rst_n,
    input  logic                           inv,
    input  logic [$clog2(L)-1:0]           shift_a,
    input  logic [$clog2(M)-1:0]           shift_b,
    input  logic signed [Q-1:0]            in_data  [0:L*M-1],
    output logic signed [Q-1:0]            out_data [0:L*M-1]
);
    localparam int N    = L * M;
    localparam int SA_W = $clog2(L);
    localparam int SB_W = $clog2(M);

    // Effective shift amounts (mod L, mod M) for forward or inverse rotation
    logic [SA_W-1:0] eff_a;
    logic [SB_W-1:0] eff_b;

    always_comb begin
        if (inv) begin
            eff_a = (shift_a == '0) ? '0 : SA_W'(L - int'(shift_a));
            eff_b = (shift_b == '0) ? '0 : SB_W'(M - int'(shift_b));
        end else begin
            eff_a = shift_a;
            eff_b = shift_b;
        end
    end

    // Stage 1: exact vertical cyclic shift across L rows (mod L)
    logic signed [Q-1:0] s1_comb [0:N-1];
    always_comb begin
        for (int a = 0; a < L; a++) begin
            for (int b = 0; b < M; b++) begin
                int src_a;
                src_a = (a + int'(eff_a)) % L;
                s1_comb[a*M + b] = in_data[src_a*M + b];
            end
        end
    end

    // Optional inter-stage pipeline register
    logic signed [Q-1:0] s1_out [0:N-1];
    logic [SB_W-1:0]     eff_b_d;

    genvar gi;
    generate
        if (PIPELINE) begin : gen_mid_reg
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) eff_b_d <= '0;
                else        eff_b_d <= eff_b;
            end
            for (gi = 0; gi < N; gi++) begin : gen_s1_ff
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) s1_out[gi] <= '0;
                    else        s1_out[gi] <= s1_comb[gi];
                end
            end
        end else begin : gen_no_mid_reg
            assign eff_b_d = eff_b;
            for (gi = 0; gi < N; gi++) begin : gen_s1_pass
                assign s1_out[gi] = s1_comb[gi];
            end
        end
    endgenerate

    // Stage 2: exact horizontal cyclic shift across M columns per row (mod M)
    logic signed [Q-1:0] s2_comb [0:N-1];
    always_comb begin
        for (int a = 0; a < L; a++) begin
            for (int b = 0; b < M; b++) begin
                int src_b;
                src_b = (b + int'(eff_b_d)) % M;
                s2_comb[a*M + b] = s1_out[a*M + src_b];
            end
        end
    end

    // Output register
    generate
        if (PIPELINE) begin : gen_out_reg
            for (gi = 0; gi < N; gi++) begin : gen_s2_ff
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) out_data[gi] <= '0;
                    else        out_data[gi] <= s2_comb[gi];
                end
            end
        end else begin : gen_comb_out
            for (gi = 0; gi < N; gi++) begin : gen_s2_pass
                assign out_data[gi] = s2_comb[gi];
            end
        end
    endgenerate
endmodule
