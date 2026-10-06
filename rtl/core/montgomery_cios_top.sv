// montgomery_cios_top.sv - CIOS Montgomery multiplier wrapper
`timescale 1ns / 1ps

module montgomery_cios_top #(
    parameter int NUM_WORDS = 32 // 32 words = 1024-bit per core
) (
    input  logic        clk,
    input  logic        rst_n,

    // Handshake
    input  logic        start,
    output logic        busy,
    output logic        done,

    // Memory read addresses for operands
    output logic [4:0]  i_addr,       // B word index (0..NUM_WORDS-1)
    output logic [5:0]  j_addr,       // A & N word index (0..NUM_WORDS-1)

    // Operand inputs
    input  logic [31:0] a_word,       // A[j]
    input  logic [31:0] b_word,       // B[i]
    input  logic [31:0] n_word,       // N[j]
    input  logic [31:0] n_prime_0,    // -N[0]^-1 mod 2^32

    // Product outputs
    output logic [31:0] result_word,  // T[j]
    output logic [(NUM_WORDS*32)-1:0] result_full
);

    // Control signals (FSM -> datapath)
    logic        sel_x;
    logic        sel_y;
    logic        zero_mult;
    logic        carry_en;
    logic        carry_clr;
    logic        m_en;
    logic        t_clr;
    logic        t_we;
    logic        t_shift_we;
    logic        t_sub_we;
    logic        t_sub_commit;
    logic        borrow_en;
    logic        borrow_clr;
    logic [5:0]  internal_j_idx;
    logic [4:0]  internal_i_idx;

    // Status (datapath -> FSM)
    logic        t_borrow_out;

    assign i_addr = internal_i_idx;
    assign j_addr = internal_j_idx;

    // Controller FSM
    montgomery_cios_fsm #(
        .NUM_WORDS(NUM_WORDS)
    ) u_fsm (
        .clk          (clk),
        .rst_n        (rst_n),
        .start        (start),
        .busy         (busy),
        .done         (done),
        .sel_x        (sel_x),
        .sel_y        (sel_y),
        .zero_mult    (zero_mult),
        .carry_en     (carry_en),
        .carry_clr    (carry_clr),
        .m_en         (m_en),
        .t_clr        (t_clr),
        .t_we         (t_we),
        .t_shift_we   (t_shift_we),
        .t_sub_we     (t_sub_we),
        .t_sub_commit (t_sub_commit),
        .borrow_en    (borrow_en),
        .borrow_clr   (borrow_clr),
        .j_idx        (internal_j_idx),
        .i_idx        (internal_i_idx),
        .t_borrow_out (t_borrow_out)
    );

    // Datapath
    montgomery_cios_datapath #(
        .NUM_WORDS(NUM_WORDS)
    ) u_datapath (
        .clk          (clk),
        .rst_n        (rst_n),
        .sel_x        (sel_x),
        .sel_y        (sel_y),
        .zero_mult    (zero_mult),
        .carry_en     (carry_en),
        .carry_clr    (carry_clr),
        .m_en         (m_en),
        .t_clr        (t_clr),
        .t_we         (t_we),
        .t_shift_we   (t_shift_we),
        .t_sub_we     (t_sub_we),
        .t_sub_commit (t_sub_commit),
        .borrow_en    (borrow_en),
        .borrow_clr   (borrow_clr),
        .j_idx        (internal_j_idx),
        .a_word       (a_word),
        .b_word       (b_word),
        .n_word       (n_word),
        .n_prime_0    (n_prime_0),
        .t_borrow_out (t_borrow_out),
        .result_word  (result_word),
        .result_full  (result_full),
        .t0_word      ()
    );

endmodule
