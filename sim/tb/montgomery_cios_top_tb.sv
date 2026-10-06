// montgomery_cios_top_tb.sv - Testbench for word-level CIOS multiplier
`timescale 1ns / 1ps

module montgomery_cios_top_tb;

    localparam int NUM_WORDS = 4; // 128-bit test vectors
    localparam int CLK_PERIOD = 20;

    logic        clk;
    logic        rst_n;
    logic        start;
    logic        busy;
    logic        done;

    logic [4:0]  i_addr;
    logic [5:0]  j_addr;

    logic [31:0] a_word;
    logic [31:0] b_word;
    logic [31:0] n_word;
    logic [31:0] n_prime_0;
    logic [31:0] result_word;
    logic [(NUM_WORDS*32)-1:0] result_full;

    // Test operand memory
    logic [31:0] mem_a [0:NUM_WORDS-1];
    logic [31:0] mem_b [0:NUM_WORDS-1];
    logic [31:0] mem_n [0:NUM_WORDS-1];

    assign a_word = (j_addr < NUM_WORDS) ? mem_a[j_addr] : 32'd0;
    assign b_word = (i_addr < NUM_WORDS) ? mem_b[i_addr] : 32'd0;
    assign n_word = (j_addr < NUM_WORDS) ? mem_n[j_addr] : 32'd0;

    montgomery_cios_top #(
        .NUM_WORDS(NUM_WORDS)
    ) uut (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (start),
        .busy        (busy),
        .done        (done),
        .i_addr      (i_addr),
        .j_addr      (j_addr),
        .a_word      (a_word),
        .b_word      (b_word),
        .n_word      (n_word),
        .n_prime_0   (n_prime_0),
        .result_word (result_word),
        .result_full (result_full)
    );

    // 50 MHz clock
    initial begin
        clk = 0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    initial begin
        $dumpfile("sim/waves/montgomery_cios_top.vcd");
        $dumpvars(0, montgomery_cios_top_tb);

        // 128-bit test vector:
        // A = 0xA1B2C3D4_E5F60718_293A4B5C_6D7E8F90
        mem_a[0] = 32'h6D7E8F90;
        mem_a[1] = 32'h293A4B5C;
        mem_a[2] = 32'hE5F60718;
        mem_a[3] = 32'hA1B2C3D4;

        // B = 0x11223344_55667788_99AABBCC_DDEEFF00
        mem_b[0] = 32'hDDEEFF00;
        mem_b[1] = 32'h99AABBCC;
        mem_b[2] = 32'h55667788;
        mem_b[3] = 32'h11223344;

        // N = 0xEDB88320_49B60472_481A0562_D539CD7B
        mem_n[0] = 32'hD539CD7B;
        mem_n[1] = 32'h481A0562;
        mem_n[2] = 32'h49B60472;
        mem_n[3] = 32'hEDB88320;

        // n'_0 = -N[0]^-1 mod 2^32
        n_prime_0 = 32'hE3ABF64D;

        rst_n = 0;
        start = 0;
        #(CLK_PERIOD * 2);
        rst_n = 1;
        #(CLK_PERIOD);

        // Pulse start
        $display("[%0t ps] Asserting START...", $time);
        start = 1;
        #(CLK_PERIOD);
        start = 0;

        wait(done == 1);
        $display("[%0t ps] Multiplication finished.", $time);

        $display("HW results:");
        $display("  res[0] = 32'h%08h (exp: 32'h7be67c5e)", result_full[31:0]);
        $display("  res[1] = 32'h%08h (exp: 32'h81b2bea1)", result_full[63:32]);
        $display("  res[2] = 32'h%08h (exp: 32'h422e4766)", result_full[95:64]);
        $display("  res[3] = 32'h%08h (exp: 32'h319ee7bd)", result_full[127:96]);

        if (result_full[31:0]   === 32'h7be67c5e &&
            result_full[63:32]  === 32'h81b2bea1 &&
            result_full[95:64]  === 32'h422e4766 &&
            result_full[127:96] === 32'h319ee7bd) begin
            $display("[PASS] Hardware output matches golden model.");
        end else begin
            $display("[FAIL] Hardware output mismatch!");
            $fatal(1);
        end

        #(CLK_PERIOD * 2);
        $finish;
    end

endmodule
