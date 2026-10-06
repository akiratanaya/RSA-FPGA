// rsa_top_tb.sv - Top-level self-checking testbench for RSA accelerator
// Avalon-MM host driver emulation and golden vector comparison
`timescale 1ns / 1ps

module rsa_top_tb;

    localparam int NUM_WORDS = 4; // 128-bit sub-primes -> 256-bit RSA for simulation
    localparam int SIG_WORDS = NUM_WORDS * 2;
    localparam int CLK_PERIOD = 20; // 50 MHz clock

    // Avalon-MM interface signals
    logic        clk;
    logic        rst_n;
    logic [9:0]  avs_address;
    logic        avs_read;
    logic [31:0] avs_readdata;
    logic        avs_write;
    logic [31:0] avs_writedata;

    // DUT instance
    rsa_top #(
        .NUM_WORDS(NUM_WORDS)
    ) uut (
        .clk           (clk),
        .rst_n         (rst_n),
        .avs_address   (avs_address),
        .avs_read      (avs_read),
        .avs_readdata  (avs_readdata),
        .avs_write     (avs_write),
        .avs_writedata (avs_writedata)
    );

    // Clock generator: 50 MHz
    initial begin
        clk = 0;
        forever #(CLK_PERIOD / 2) clk = ~clk;
    end

    // Avalon-MM host bus access tasks
    task avs_bus_write(input [9:0] addr, input [31:0] data);
    begin
        @(posedge clk);
        avs_address   <= addr;
        avs_writedata <= data;
        avs_write     <= 1'b1;
        avs_read      <= 1'b0;
        @(posedge clk);
        avs_write     <= 1'b0;
        avs_address   <= 10'd0;
        avs_writedata <= 32'd0;
    end
    endtask

    task avs_bus_read(input [9:0] addr, output [31:0] data);
    begin
        @(posedge clk);
        avs_address <= addr;
        avs_read    <= 1'b1;
        avs_write   <= 1'b0;
        @(posedge clk);
        #1;
        data        = avs_readdata;
        avs_read    <= 1'b0;
        avs_address <= 10'd0;
    end
    endtask

    // Test vectors
    logic [31:0] p_test    [0:NUM_WORDS-1];
    logic [31:0] q_test    [0:NUM_WORDS-1];
    logic [31:0] dp_test   [0:NUM_WORDS-1];
    logic [31:0] dq_test   [0:NUM_WORDS-1];
    logic [31:0] qinv_test [0:NUM_WORDS-1];
    logic [31:0] r2p_test  [0:NUM_WORDS-1];
    logic [31:0] r2q_test  [0:NUM_WORDS-1];
    logic [31:0] m_test    [0:NUM_WORDS-1];
    logic [31:0] golden_sig[0:SIG_WORDS-1];
    logic [31:0] read_sig  [0:SIG_WORDS-1];
    logic [31:0] csr_val;
    int          error_count;

    initial begin
        $dumpfile("sim/waves/rsa_top.vcd");
        $dumpvars(1, rsa_top_tb);
        $dumpvars(1, rsa_top_tb.uut);

        // Vector initialization (matches verify.py)
        // Modulus P = 0xe38c254c_076e2bba_7c5308bf_6f92f25f
        p_test[0] = 32'h6f92f25f;
        p_test[1] = 32'h7c5308bf;
        p_test[2] = 32'h076e2bba;
        p_test[3] = 32'he38c254c;

        // Modulus Q = 0x8f844fef_1931e9ee_a56c0941_fbf24051
        q_test[0] = 32'hfbf24051;
        q_test[1] = 32'ha56c0941;
        q_test[2] = 32'h1931e9ee;
        q_test[3] = 32'h8f844fef;

        // Dp = 0x2ffe7c53_67f1cdd9_5ca5aadf_ade9e1a3
        dp_test[0] = 32'hade9e1a3;
        dp_test[1] = 32'h5ca5aadf;
        dp_test[2] = 32'h67f1cdd9;
        dp_test[3] = 32'h2ffe7c53;

        // Dq = 0x8e969db8_6766e10e_3b0a78b4_3736bbd1
        dq_test[0] = 32'h3736bbd1;
        dq_test[1] = 32'h3b0a78b4;
        dq_test[2] = 32'h6766e10e;
        dq_test[3] = 32'h8e969db8;

        // Qinv = 0x9a8ac6de_d62c4100_98fd97ee_6d1d7e89
        qinv_test[0] = 32'h6d1d7e89;
        qinv_test[1] = 32'h98fd97ee;
        qinv_test[2] = 32'hd62c4100;
        qinv_test[3] = 32'h9a8ac6de;

        // R^2 mod P = 0x043dc7da_ef3c12cb_16b826a3_c00f1fe7
        r2p_test[0] = 32'hc00f1fe7;
        r2p_test[1] = 32'h16b826a3;
        r2p_test[2] = 32'hef3c12cb;
        r2p_test[3] = 32'h043dc7da;

        // R^2 mod Q = 0x28e93606_f8b3eecd_a81318dd_5f30dded
        r2q_test[0] = 32'h5f30dded;
        r2q_test[1] = 32'ha81318dd;
        r2q_test[2] = 32'hf8b3eecd;
        r2q_test[3] = 32'h28e93606;

        // Message M = 0x12345678_9abcdef0_12345678_9abcdef0
        m_test[0] = 32'h9abcdef0;
        m_test[1] = 32'h12345678;
        m_test[2] = 32'h9abcdef0;
        m_test[3] = 32'h12345678;

        // Expected golden signature S
        golden_sig[0] = 32'h9ab5d604;
        golden_sig[1] = 32'h2e434b2c;
        golden_sig[2] = 32'h0d89d99b;
        golden_sig[3] = 32'h2ed71351;
        golden_sig[4] = 32'h82ef84b1;
        golden_sig[5] = 32'hffcad612;
        golden_sig[6] = 32'ha0c291a0;
        golden_sig[7] = 32'h150a9818;

        // Bus initialization
        avs_address   = 10'd0;
        avs_write     = 1'b0;
        avs_writedata = 32'd0;
        avs_read      = 1'b0;
        rst_n         = 1'b0;

        #(CLK_PERIOD * 3);
        rst_n = 1'b1;
        #(CLK_PERIOD * 2);

        $display("[%0t ps] Writing key parameters to register file...", $time);
        // Modulus P (0x00..0x03)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(0*32 + k), p_test[k]);
        // Modulus Q (0x20..0x23)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(1*32 + k), q_test[k]);
        // Dp exponent (0x40..0x43)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(2*32 + k), dp_test[k]);
        // Dq exponent (0x60..0x63)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(3*32 + k), dq_test[k]);
        // Qinv (0x80..0x83)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(4*32 + k), qinv_test[k]);
        // R2P (0xA0..0xA3)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(5*32 + k), r2p_test[k]);
        // R2Q (0xC0..0xC3)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(6*32 + k), r2q_test[k]);
        // Message M (0xE0..0xE3)
        for (int k = 0; k < NUM_WORDS; k++) avs_bus_write(10'(7*32 + k), m_test[k]);

        // Start RSA acceleration via CSR (address 0x3FF, bit 0)
        $display("[%0t ps] Triggering start in CSR...", $time);
        avs_bus_write(10'h3FF, 32'h00000001);

        // Poll CSR status until done bit (bit 2) is asserted
        csr_val = 32'd0;
        while (!csr_val[2]) begin
            #(CLK_PERIOD * 10);
            avs_bus_read(10'h3FF, csr_val);
        end
        $display("[%0t ps] Execution finished (DONE asserted).", $time);

        // Read signature words (0x100..0x107)
        error_count = 0;
        for (int k = 0; k < SIG_WORDS; k++) begin
            avs_bus_read(10'(8*32 + k), read_sig[k]);
            if (read_sig[k] === golden_sig[k]) begin
                $display("  Word [%0d] = 0x%08h | Golden = 0x%08h [MATCH]", k, read_sig[k], golden_sig[k]);
            end else begin
                $display("  Word [%0d] = 0x%08h | Golden = 0x%08h [MISMATCH]", k, read_sig[k], golden_sig[k]);
                error_count++;
            end
        end

        if (error_count == 0) begin
            $display("[PASS] RSA top-level verification successful.");
        end else begin
            $display("[FAIL] Found %0d mismatched word(s)!", error_count);
            $fatal(1);
        end

        #(CLK_PERIOD * 5);
        $finish;
    end

endmodule
