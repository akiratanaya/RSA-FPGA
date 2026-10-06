// crt_recombiner_top.sv - Garner's CRT recombiner wrapper
// Computes diff = (Sp - Sq) mod P and signature S = Sq + h * Q.
`timescale 1ns / 1ps

module crt_recombiner_top #(
    parameter int NUM_WORDS = 32
) (
    input  logic        clk,
    input  logic        rst_n,

    // Handshakes
    input  logic        start_diff,
    output logic        diff_done,

    input  logic        start_mac,
    output logic        mac_done,

    output logic        busy,

    // Addressing
    output logic [5:0]  j_addr,
    output logic [4:0]  i_addr,
    input  logic [5:0]  sig_read_addr,

    // Inputs
    input  logic [31:0] sp_word,
    input  logic [31:0] sq_word,
    input  logic [31:0] p_word,
    input  logic [31:0] q_word,
    input  logic [31:0] h_word,

    // Outputs
    output logic [31:0] diff_word,
    output logic [(NUM_WORDS*32)-1:0] diff_full,
    output logic [31:0] sig_out_word,
    output logic [((NUM_WORDS*2)*32)-1:0] sig_full
);

    // Control signals
    logic diff_sub_we;
    logic diff_add_we;
    logic mac_init_we;
    logic mac_step_we;
    logic mac_carry_we;
    logic h_latch_we;
    logic borrow_clr;
    logic borrow_en;
    logic carry_clr;
    logic carry_en;
    logic final_borrow_out;

    logic [5:0] internal_j_idx;
    logic [4:0] internal_i_idx;

    assign j_addr = internal_j_idx;
    assign i_addr = internal_i_idx;

    crt_recombiner_fsm #(
        .NUM_WORDS(NUM_WORDS)
    ) u_fsm (
        .clk              (clk),
        .rst_n            (rst_n),
        .start_diff       (start_diff),
        .diff_done        (diff_done),
        .start_mac        (start_mac),
        .mac_done         (mac_done),
        .busy             (busy),
        .diff_sub_we      (diff_sub_we),
        .diff_add_we      (diff_add_we),
        .mac_init_we      (mac_init_we),
        .mac_step_we      (mac_step_we),
        .mac_carry_we     (mac_carry_we),
        .h_latch_we       (h_latch_we),
        .borrow_clr       (borrow_clr),
        .borrow_en        (borrow_en),
        .carry_clr        (carry_clr),
        .carry_en         (carry_en),
        .j_idx            (internal_j_idx),
        .i_idx            (internal_i_idx),
        .final_borrow_out (final_borrow_out)
    );

    crt_recombiner_datapath #(
        .NUM_WORDS(NUM_WORDS)
    ) u_datapath (
        .clk              (clk),
        .rst_n            (rst_n),
        .diff_sub_we      (diff_sub_we),
        .diff_add_we      (diff_add_we),
        .mac_init_we      (mac_init_we),
        .mac_step_we      (mac_step_we),
        .mac_carry_we     (mac_carry_we),
        .h_latch_we       (h_latch_we),
        .borrow_clr       (borrow_clr),
        .borrow_en        (borrow_en),
        .carry_clr        (carry_clr),
        .carry_en         (carry_en),
        .j_idx            (internal_j_idx),
        .i_idx            (internal_i_idx),
        .sig_read_addr    (sig_read_addr),
        .sp_word          (sp_word),
        .sq_word          (sq_word),
        .p_word           (p_word),
        .q_word           (q_word),
        .h_word           (h_word),
        .final_borrow_out (final_borrow_out),
        .diff_word        (diff_word),
        .diff_full        (diff_full),
        .sig_out_word     (sig_out_word),
        .sig_full         (sig_full)
    );

endmodule
