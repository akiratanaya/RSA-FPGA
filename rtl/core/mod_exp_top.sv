// mod_exp_top.sv - Modular exponentiation engine (Square & Multiply)
// Wraps FSM, datapath registers, and CIOS Montgomery multiplier core.
`timescale 1ns / 1ps

module mod_exp_top #(
    parameter int NUM_WORDS = 32 // 32 words = 1024-bit
) (
    input  logic          clk,
    input  logic          rst_n,

    // Handshake
    input  logic          start,
    input  logic          mode_mult,      // 0: full exponentiation, 1: single multiplication
    input  logic [31:0]   mult_op_a_word, // used when mode_mult=1
    input  logic [31:0]   mult_op_b_word, // used when mode_mult=1
    output logic          busy,
    output logic          done,

    // External memory addresses
    output logic [4:0]    i_addr,
    output logic [5:0]    j_addr,

    // Operand words
    input  logic [31:0]   m_word,
    input  logic [31:0]   r2_word,
    input  logic [31:0]   n_word,
    input  logic [31:0]   n_prime_0,
    input  logic [(NUM_WORDS*32)-1:0] exp_d,

    // Result
    output logic [31:0]   result_word,
    output logic [(NUM_WORDS*32)-1:0] result_full
);

    // Control wires (FSM -> datapath)
    logic [1:0]  sel_op_a;
    logic [1:0]  sel_op_b;
    logic        load_exp;
    logic        shift_exp;
    logic        acc_we;
    logic        base_bar_we;
    logic        current_bit;

    // Multiplier core interface
    logic        cios_start;
    logic        cios_busy;
    logic        cios_done;
    logic [31:0] cios_a_word;
    logic [31:0] cios_b_word;
    logic [31:0] cios_res_word;
    logic [(NUM_WORDS*32)-1:0] cios_res_full;

    // FSM sequencer
    mod_exp_fsm #(
        .NUM_WORDS(NUM_WORDS)
    ) u_fsm (
        .clk          (clk),
        .rst_n        (rst_n),
        .start        (start),
        .mode_mult    (mode_mult),
        .busy         (busy),
        .done         (done),
        .sel_op_a     (sel_op_a),
        .sel_op_b     (sel_op_b),
        .load_exp     (load_exp),
        .shift_exp    (shift_exp),
        .acc_we       (acc_we),
        .base_bar_we  (base_bar_we),
        .current_bit  (current_bit),
        .cios_start   (cios_start),
        .cios_busy    (cios_busy),
        .cios_done    (cios_done)
    );

    // Datapath storage
    mod_exp_datapath #(
        .NUM_WORDS(NUM_WORDS)
    ) u_datapath (
        .clk            (clk),
        .rst_n          (rst_n),
        .mode_mult      (mode_mult),
        .mult_op_a_word (mult_op_a_word),
        .mult_op_b_word (mult_op_b_word),
        .sel_op_a       (sel_op_a),
        .sel_op_b       (sel_op_b),
        .load_exp       (load_exp),
        .shift_exp      (shift_exp),
        .acc_we         (acc_we),
        .base_bar_we    (base_bar_we),
        .j_addr         (j_addr),
        .i_addr         (i_addr),
        .m_word         (m_word),
        .r2_word        (r2_word),
        .exp_d          (exp_d),
        .mont_res_word  (cios_res_word),
        .mont_res_full  (cios_res_full),
        .cios_a_word    (cios_a_word),
        .cios_b_word    (cios_b_word),
        .current_bit    (current_bit),
        .final_res_word (result_word),
        .final_res_full (result_full)
    );

    // Multiplier instance
    montgomery_cios_top #(
        .NUM_WORDS(NUM_WORDS)
    ) u_mont_core (
        .clk          (clk),
        .rst_n        (rst_n),
        .start        (cios_start),
        .busy         (cios_busy),
        .done         (cios_done),
        .i_addr       (i_addr),
        .j_addr       (j_addr),
        .a_word       (cios_a_word),
        .b_word       (cios_b_word),
        .n_word       (n_word),
        .n_prime_0    (n_prime_0),
        .result_word  (cios_res_word),
        .result_full  (cios_res_full)
    );

endmodule
