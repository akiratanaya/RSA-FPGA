// montgomery_cios_datapath.sv - CIOS Montgomery multiplier datapath
// Includes 32x32 multiplier, 64-bit adder, T buffer array, and conditional T-N subtractor.
`timescale 1ns / 1ps

module montgomery_cios_datapath #(
    parameter int NUM_WORDS = 32 // 32 words = 1024-bit per sub-core
) (
    input  logic        clk,
    input  logic        rst_n,

    // Controls from FSM
    input  logic        sel_x,        // 0: a_word, 1: m_reg
    input  logic        sel_y,        // 0: b_word, 1: n_word
    input  logic        zero_mult,    // force product to 0 during carry propagation
    input  logic        carry_en,
    input  logic        carry_clr,
    input  logic        m_en,
    input  logic        t_clr,
    input  logic        t_we,
    input  logic        t_shift_we,   // write to T[j-1] for reduction shift
    input  logic        t_sub_we,
    input  logic        t_sub_commit,
    input  logic        borrow_en,
    input  logic        borrow_clr,
    input  logic [5:0]  j_idx,

    // Operands
    input  logic [31:0] a_word,
    input  logic [31:0] b_word,
    input  logic [31:0] n_word,
    input  logic [31:0] n_prime_0,

    // Status & outputs
    output logic        t_borrow_out,
    output logic [31:0] result_word,
    output logic [(NUM_WORDS*32)-1:0] result_full,
    output logic [31:0] t0_word
);

    // T array: NUM_WORDS + 2 words for carry extension
    localparam int TOTAL_T_WORDS = NUM_WORDS + 2;
    logic [31:0] t_reg [0:TOTAL_T_WORDS-1];
    logic [31:0] sub_t_reg [0:NUM_WORDS-1]; // holds trial T-N results

    logic [31:0] current_t_word;
    assign current_t_word = (j_idx < TOTAL_T_WORDS) ? t_reg[j_idx] : 32'd0;
    assign t0_word        = t_reg[0];
    assign result_word    = (j_idx < NUM_WORDS)     ? t_reg[j_idx] : 32'd0;

    always_comb begin
        for (int k = 0; k < NUM_WORDS; k++) begin
            result_full[k*32 +: 32] = t_reg[k];
        end
    end

    // m factor: m = (T[0] * n'_0) mod 2^32
    logic [31:0] m_calculated;
    assign m_calculated = 32'(t_reg[0] * n_prime_0);

    logic [31:0] m_reg;
    dff_en_clr #(.WIDTH(32)) u_m_reg (
        .clk   (clk),
        .rst_n (rst_n),
        .en    (m_en),
        .clr   (t_clr),
        .d     (m_calculated),
        .q     (m_reg)
    );

    // Multiplier operand muxes
    logic [31:0] x_operand;
    logic [31:0] y_operand;

    mux2 #(.WIDTH(32)) u_mux_x (
        .in0 (a_word),
        .in1 (m_reg),
        .sel (sel_x),
        .out (x_operand)
    );

    mux2 #(.WIDTH(32)) u_mux_y (
        .in0 (b_word),
        .in1 (n_word),
        .sel (sel_y),
        .out (y_operand)
    );

    // 32x32 -> 64-bit multiplier (DSP block)
    logic [63:0] mult_product;
    assign mult_product = (zero_mult) ? 64'd0 : (64'(x_operand) * 64'(y_operand));

    // 64-bit accumulator and carry register
    logic [31:0] carry_reg;
    logic [63:0] accumulator_result;

    adder64 u_adder (
        .in_mult  (mult_product),
        .in_t     (current_t_word),
        .in_carry (carry_reg),
        .out_sum  (accumulator_result)
    );

    dff_en_clr #(.WIDTH(32)) u_carry_reg (
        .clk   (clk),
        .rst_n (rst_n),
        .en    (carry_en),
        .clr   (carry_clr),
        .d     (accumulator_result[63:32]),
        .q     (carry_reg)
    );

    logic [31:0] sum_out;
    assign sum_out = accumulator_result[31:0];

    // Conditional subtraction: T - N
    logic        borrow_reg;
    logic [31:0] sub_diff;
    logic        borrow_next;

    sub32 u_subtractor (
        .a          (current_t_word),
        .b          (n_word),
        .borrow_in  (borrow_reg),
        .diff       (sub_diff),
        .borrow_out (borrow_next)
    );

    dff_en_clr #(.WIDTH(1)) u_borrow_reg (
        .clk   (clk),
        .rst_n (rst_n),
        .en    (borrow_en),
        .clr   (borrow_clr),
        .d     (borrow_next),
        .q     (borrow_reg)
    );

    assign t_borrow_out = borrow_reg;

    // T array update logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < TOTAL_T_WORDS; k++) t_reg[k] <= 32'd0;
            for (int k = 0; k < NUM_WORDS; k++) sub_t_reg[k] <= 32'd0;
        end else if (t_clr) begin
            for (int k = 0; k < TOTAL_T_WORDS; k++) t_reg[k] <= 32'd0;
            for (int k = 0; k < NUM_WORDS; k++) sub_t_reg[k] <= 32'd0;
        end else begin
            // Normal write: T[j] = sum_out
            if (t_we && j_idx < TOTAL_T_WORDS) begin
                t_reg[j_idx] <= sum_out;
            end
            // Reduction shift: T[j-1] = sum_out
            else if (t_shift_we && j_idx > 0 && (j_idx - 1) < TOTAL_T_WORDS) begin
                t_reg[j_idx - 1] <= sum_out;
                if (j_idx == NUM_WORDS + 1) begin
                    t_reg[NUM_WORDS + 1] <= accumulator_result[63:32];
                end
            end

            // Buffer trial subtraction words
            if (t_sub_we && j_idx < NUM_WORDS) begin
                sub_t_reg[j_idx] <= sub_diff;
            end

            // Commit T - N only if T >= N
            if (t_sub_commit) begin
                if ((t_reg[NUM_WORDS] != 32'd0) || (!borrow_next)) begin
                    for (int k = 0; k < NUM_WORDS; k++) begin
                        t_reg[k] <= (k == NUM_WORDS - 1) ? sub_diff : sub_t_reg[k];
                    end
                end
            end
        end
    end

endmodule
