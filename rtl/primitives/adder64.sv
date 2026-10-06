// 64-bit 3-input adder: product + T[j] + carry
`timescale 1ns / 1ps

module adder64 (
    input  logic [63:0] in_mult,
    input  logic [31:0] in_t,
    input  logic [31:0] in_carry,
    output logic [63:0] out_sum
);

    assign out_sum = in_mult + 64'(in_t) + 64'(in_carry);

endmodule
