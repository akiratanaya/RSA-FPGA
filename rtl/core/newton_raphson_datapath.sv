// newton_raphson_datapath.sv - Modular inverse datapath
// Formula: x_{k+1} = x_k * (2 - n0 * x_k) mod 2^32, final result n'_0 = -x_5
`timescale 1ns / 1ps

module newton_raphson_datapath (
    input  logic        clk,
    input  logic        rst_n,

    // Controls from FSM
    input  logic        init_x,       // reset x_reg to 1
    input  logic        load_term,    // latch product n0 * x
    input  logic        update_x,     // update x_reg
    input  logic        sel_mult_op,  // 0: n0 * x, 1: x * (2 - term)

    // Data I/O
    input  logic [31:0] n0_word,
    output logic [31:0] n_prime_0
);

    logic [31:0] x_reg;
    logic [31:0] term_reg;

    // Multiplier operand muxes
    logic [31:0] mult_op_a;
    logic [31:0] mult_op_b;

    assign mult_op_a = (sel_mult_op) ? x_reg : n0_word;
    assign mult_op_b = (sel_mult_op) ? (32'd2 - term_reg) : x_reg;

    // 32x32 multiplier (lower 32-bit product mod 2^32)
    logic [31:0] mult_result;
    assign mult_result = 32'(mult_op_a * mult_op_b);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x_reg    <= 32'd1;
            term_reg <= 32'd0;
        end else if (init_x) begin
            x_reg    <= 32'd1;        // initial seed x_0 = 1
            term_reg <= 32'd0;
        end else begin
            if (load_term) begin
                term_reg <= mult_result; // n0 * x
            end
            if (update_x) begin
                x_reg    <= mult_result; // x * (2 - term)
            end
        end
    end

    // Final negation: n'_0 = -x mod 2^32
    assign n_prime_0 = 32'd0 - x_reg;

endmodule
