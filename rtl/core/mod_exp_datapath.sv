// mod_exp_datapath.sv - Storage registers and operand routing for mod_exp
`timescale 1ns / 1ps

module mod_exp_datapath #(
    parameter int NUM_WORDS = 32 // 32 words = 1024 bits
) (
    input  logic        clk,
    input  logic        rst_n,

    // Controls from FSM
    input  logic [1:0]  sel_op_a,
    input  logic [1:0]  sel_op_b,
    input  logic        load_exp,
    input  logic        shift_exp,
    input  logic        acc_we,
    input  logic        base_bar_we,
    input  logic [5:0]  j_addr,
    input  logic [4:0]  i_addr,

    // External inputs
    input  logic        mode_mult,
    input  logic [31:0] mult_op_a_word,
    input  logic [31:0] mult_op_b_word,
    input  logic [31:0] m_word,
    input  logic [31:0] r2_word,
    input  logic [(NUM_WORDS*32)-1:0] exp_d,
    input  logic [31:0] mont_res_word,
    input  logic [(NUM_WORDS*32)-1:0] mont_res_full,

    // Outputs to multiplier core
    output logic [31:0] cios_a_word,
    output logic [31:0] cios_b_word,

    // Outputs to FSM & top
    output logic        current_bit,
    output logic [31:0] final_res_word,
    output logic [(NUM_WORDS*32)-1:0] final_res_full
);

    // Intermediate arrays: running accumulator and Montgomery message (M*R)
    logic [31:0] acc_reg      [0:NUM_WORDS-1];
    logic [31:0] base_bar_reg [0:NUM_WORDS-1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < NUM_WORDS; k++) begin
                acc_reg[k]      <= 32'd0;
                base_bar_reg[k] <= 32'd0;
            end
        end else begin
            if (acc_we) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    acc_reg[k] <= mont_res_full[k*32 +: 32];
                end
            end
            if (base_bar_we) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    base_bar_reg[k] <= mont_res_full[k*32 +: 32];
                end
            end
        end
    end

    always_comb begin
        for (int k = 0; k < NUM_WORDS; k++) begin
            final_res_full[k*32 +: 32] = acc_reg[k];
        end
    end

    // Exponent shift register (MSB scanned first)
    logic [(NUM_WORDS*32)-1:0] exp_shift_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exp_shift_reg <= '0;
        end else if (load_exp) begin
            exp_shift_reg <= exp_d;
        end else if (shift_exp) begin
            exp_shift_reg <= {exp_shift_reg[(NUM_WORDS*32)-2:0], 1'b0};
        end
    end

    assign current_bit = exp_shift_reg[(NUM_WORDS*32)-1];

    // Word read multiplexing from acc and base_bar
    logic [31:0] acc_word_j;
    logic [31:0] acc_word_i;
    logic [31:0] base_bar_word_i;

    assign acc_word_j      = (j_addr < NUM_WORDS) ? acc_reg[j_addr]      : 32'd0;
    assign acc_word_i      = (i_addr < NUM_WORDS) ? acc_reg[i_addr]      : 32'd0;
    assign base_bar_word_i = (i_addr < NUM_WORDS) ? base_bar_reg[i_addr] : 32'd0;

    // Multiplier operand A selection
    always_comb begin
        if (mode_mult) begin
            cios_a_word = mult_op_a_word;
        end else begin
            case (sel_op_a)
                2'd0: cios_a_word = m_word;
                2'd1: cios_a_word = acc_word_j;
                2'd2: cios_a_word = (j_addr == 0) ? 32'd1 : 32'd0; // constant 1
                default: cios_a_word = 32'd0;
            endcase
        end
    end

    // Multiplier operand B selection
    always_comb begin
        if (mode_mult) begin
            cios_b_word = mult_op_b_word;
        end else begin
            case (sel_op_b)
                2'd0: cios_b_word = r2_word;
                2'd1: cios_b_word = acc_word_i;      // square
                2'd2: cios_b_word = base_bar_word_i; // multiply
                2'd3: cios_b_word = (i_addr == 0) ? 32'd1 : 32'd0; // constant 1
                default: cios_b_word = 32'd0;
            endcase
        end
    end

    assign final_res_word = acc_word_j;

endmodule
