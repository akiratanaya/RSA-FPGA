// newton_raphson_top.sv - 32-bit modular inverter (-n[0]^-1 mod 2^32)
`timescale 1ns / 1ps

module newton_raphson_top (
    input  logic        clk,
    input  logic        rst_n,

    // Handshake
    input  logic        start,
    output logic        busy,
    output logic        done,

    // I/O
    input  logic [31:0] n0_word,      // Modulus LSB n[0]
    output logic [31:0] n_prime_0     // -n[0]^-1 mod 2^32
);

    logic init_x;
    logic load_term;
    logic update_x;
    logic sel_mult_op;

    newton_raphson_fsm u_fsm (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .busy        (busy),
        .done        (done),
        .init_x      (init_x),
        .load_term   (load_term),
        .update_x    (update_x),
        .sel_mult_op (sel_mult_op)
    );

    newton_raphson_datapath u_datapath (
        .clk         (clk),
        .rst_n       (rst_n),
        .init_x      (init_x),
        .load_term   (load_term),
        .update_x    (update_x),
        .sel_mult_op (sel_mult_op),
        .n0_word     (n0_word),
        .n_prime_0   (n_prime_0)
    );

endmodule
