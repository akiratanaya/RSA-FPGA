// montgomery_cios_datapath_tb.sv - Testbench for CIOS datapath arithmetic pipeline
`timescale 1ns / 1ps

module montgomery_cios_datapath_tb;

    localparam int NUM_WORDS = 32;
    localparam int CLK_PERIOD = 20;

    logic        clk;
    logic        rst_n;

    // FSM control signals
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
    logic [5:0]  j_idx;

    // Data signals
    logic [31:0] a_word;
    logic [31:0] b_word;
    logic [31:0] n_word;
    logic [31:0] n_prime_0;
    logic        t_borrow_out;
    logic [31:0] result_word;
    logic [31:0] t0_word;

    montgomery_cios_datapath #(
        .NUM_WORDS(NUM_WORDS)
    ) uut (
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
        .j_idx        (j_idx),
        .a_word       (a_word),
        .b_word       (b_word),
        .n_word       (n_word),
        .n_prime_0    (n_prime_0),
        .t_borrow_out (t_borrow_out),
        .result_word  (result_word),
        .t0_word      (t0_word)
    );

    // 50 MHz clock
    initial begin
        clk = 0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    initial begin
        $dumpfile("sim/waves/montgomery_cios_datapath.vcd");
        $dumpvars(0, montgomery_cios_datapath_tb);

        // Reset and initialization
        rst_n        = 0;
        sel_x        = 0;
        sel_y        = 0;
        zero_mult    = 0;
        carry_en     = 0;
        carry_clr    = 0;
        m_en         = 0;
        t_clr        = 0;
        t_we         = 0;
        t_shift_we   = 0;
        t_sub_we     = 0;
        t_sub_commit = 0;
        borrow_en    = 0;
        borrow_clr   = 0;
        j_idx        = 0;
        a_word       = 32'd0;
        b_word       = 32'd0;
        n_word       = 32'd0;
        n_prime_0    = 32'd0;

        #(CLK_PERIOD * 2);
        rst_n = 1;
        #(CLK_PERIOD);

        // Test 1: Clear T and carry registers
        t_clr = 1;
        carry_clr = 1;
        #(CLK_PERIOD);
        t_clr = 0;
        carry_clr = 0;
        #(CLK_PERIOD);
        assert(t0_word == 32'd0) else $fatal(1, "t0_word mismatch after clear");

        // Test 2: Multiply-accumulate step (A[0] * B[0]) -> T[0]
        // 7 * 8 = 56 (0x38)
        sel_x    = 0;
        sel_y    = 0;
        a_word   = 32'h00000007;
        b_word   = 32'h00000008;
        j_idx    = 0;
        t_we     = 1;
        carry_en = 1;
        #(CLK_PERIOD);
        t_we     = 0;
        carry_en = 0;
        #(CLK_PERIOD);

        assert(t0_word == 32'h00000038) else $fatal(1, "t0_word MAC mismatch");

        // Test 3: Latch Montgomery factor m = (T[0] * n'_0) mod 2^32
        // n'_0 = 11 -> m = 56 * 11 = 616 (0x268)
        n_prime_0 = 32'h0000000B;
        m_en = 1;
        #(CLK_PERIOD);
        m_en = 0;
        #(CLK_PERIOD);

        // Test 4: Reduction step T[0] + m * N[0]
        sel_x  = 1; // select m
        sel_y  = 1; // select n_word
        n_word = 32'h0000000D;
        j_idx  = 0;
        carry_en = 1;
        #(CLK_PERIOD);
        carry_en = 0;

        $display("[PASS] montgomery_cios_datapath unit tests completed.");
        $finish;
    end

endmodule
