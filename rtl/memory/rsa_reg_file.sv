// rsa_reg_file.sv - Dual-port key storage & signature buffer
// Host writes key params via Avalon-MM; crypto core reads operands via word indices.
`timescale 1ns / 1ps

module rsa_reg_file #(
    parameter int NUM_WORDS = 32 // 32 words = 1024-bit per sub-prime
) (
    input  logic        clk,
    input  logic        rst_n,

    // Host bus interface (Avalon-MM)
    input  logic [9:0]  bus_addr,     // word address
    input  logic        bus_we,
    input  logic [31:0] bus_wdata,
    output logic [31:0] bus_rdata,

    // Core read ports (j: A & N, i: B)
    input  logic [5:0]  core_j_addr,
    input  logic [4:0]  core_i_addr,
    input  logic [5:0]  core_sig_addr,
    output logic [31:0] p_word,
    output logic [31:0] q_word,
    output logic [31:0] dp_word,
    output logic [31:0] dq_word,
    output logic [31:0] qinv_word,
    output logic [31:0] r2p_word,
    output logic [31:0] r2q_word,
    output logic [31:0] m_word,

    // Core write port for final signature (2048-bit)
    input  logic        sig_we,
    input  logic [5:0]  sig_waddr,
    input  logic [31:0] sig_wdata,

    // Parallel exponent outputs to mod_exp
    output logic [(NUM_WORDS*32)-1:0] dp_full,
    output logic [(NUM_WORDS*32)-1:0] dq_full
);

    localparam int SIG_WORDS = NUM_WORDS * 2; // 64 words

    // Storage arrays
    logic [31:0] mem_p    [0:NUM_WORDS-1];
    logic [31:0] mem_q    [0:NUM_WORDS-1];
    logic [31:0] mem_dp   [0:NUM_WORDS-1];
    logic [31:0] mem_dq   [0:NUM_WORDS-1];
    logic [31:0] mem_qinv [0:NUM_WORDS-1];
    logic [31:0] mem_r2p  [0:NUM_WORDS-1];
    logic [31:0] mem_r2q  [0:NUM_WORDS-1];
    logic [31:0] mem_m    [0:NUM_WORDS-1];
    logic [31:0] mem_sig  [0:SIG_WORDS-1];

    // Host write decode (bank selected by bus_addr[9:5])
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // no reset loop needed, ram cells cleared on init/write
        end else if (bus_we) begin
            case (bus_addr[9:5])
                5'd0: mem_p[bus_addr[4:0]]    <= bus_wdata; // 0x00..0x1F: P
                5'd1: mem_q[bus_addr[4:0]]    <= bus_wdata; // 0x20..0x3F: Q
                5'd2: mem_dp[bus_addr[4:0]]   <= bus_wdata; // 0x40..0x5F: Dp
                5'd3: mem_dq[bus_addr[4:0]]   <= bus_wdata; // 0x60..0x7F: Dq
                5'd4: mem_qinv[bus_addr[4:0]] <= bus_wdata; // 0x80..0x9F: Qinv
                5'd5: mem_r2p[bus_addr[4:0]]  <= bus_wdata; // 0xA0..0xBF: R2P
                5'd6: mem_r2q[bus_addr[4:0]]  <= bus_wdata; // 0xC0..0xDF: R2Q
                5'd7: mem_m[bus_addr[4:0]]    <= bus_wdata; // 0xE0..0xFF: M
                default: ;
            endcase
        end

        // Hardware core writes final signature
        if (sig_we && sig_waddr < SIG_WORDS) begin
            mem_sig[sig_waddr] <= sig_wdata;
        end
    end

    // Host read mux
    always @(*) begin
        case (bus_addr[9:5])
            5'd0: bus_rdata = mem_p[bus_addr[4:0]];
            5'd1: bus_rdata = mem_q[bus_addr[4:0]];
            5'd2: bus_rdata = mem_dp[bus_addr[4:0]];
            5'd3: bus_rdata = mem_dq[bus_addr[4:0]];
            5'd4: bus_rdata = mem_qinv[bus_addr[4:0]];
            5'd5: bus_rdata = mem_r2p[bus_addr[4:0]];
            5'd6: bus_rdata = mem_r2q[bus_addr[4:0]];
            5'd7: bus_rdata = mem_m[bus_addr[4:0]];
            5'd8, 5'd9: bus_rdata = mem_sig[bus_addr[5:0]]; // 64 words Signature S
            default: bus_rdata = 32'd0;
        endcase
    end

    // Core continuous read ports
    assign p_word    = (core_j_addr < NUM_WORDS) ? mem_p[core_j_addr]    : 32'd0;
    assign q_word    = (core_j_addr < NUM_WORDS) ? mem_q[core_j_addr]    : 32'd0;
    assign dp_word   = (core_j_addr < NUM_WORDS) ? mem_dp[core_j_addr]   : 32'd0;
    assign dq_word   = (core_j_addr < NUM_WORDS) ? mem_dq[core_j_addr]   : 32'd0;
    assign m_word    = (core_j_addr < NUM_WORDS) ? mem_m[core_j_addr]    : 32'd0;

    assign qinv_word = (core_i_addr < NUM_WORDS) ? mem_qinv[core_i_addr] : 32'd0;
    assign r2p_word  = (core_i_addr < NUM_WORDS) ? mem_r2p[core_i_addr]  : 32'd0;
    assign r2q_word  = (core_i_addr < NUM_WORDS) ? mem_r2q[core_i_addr]  : 32'd0;

    // Flatten dp and dq arrays for parallel loading into mod_exp shift registers
    always_comb begin
        for (int k = 0; k < NUM_WORDS; k++) begin
            dp_full[k*32 +: 32] = mem_dp[k];
            dq_full[k*32 +: 32] = mem_dq[k];
        end
    end

endmodule
