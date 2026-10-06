// 32-bit subtractor with borrow in/out
`timescale 1ns / 1ps

module sub32 (
    input  logic [31:0] a,
    input  logic [31:0] b,
    input  logic        borrow_in,
    output logic [31:0] diff,
    output logic        borrow_out
);

    logic [32:0] sub_res;
    assign sub_res    = {1'b0, a} - {1'b0, b} - 33'(borrow_in);
    assign diff       = sub_res[31:0];
    assign borrow_out = sub_res[32]; // 1 = borrow occurred

endmodule
