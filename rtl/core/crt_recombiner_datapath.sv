// crt_recombiner_datapath.sv - Arithmetic datapath for Garner CRT recombination
`timescale 1ns / 1ps

module crt_recombiner_datapath #(
    parameter int NUM_WORDS = 32
) (
    input  logic        clk,
    input  logic        rst_n,

    // Controls from FSM
    input  logic        diff_sub_we,
    input  logic        diff_add_we,
    input  logic        mac_init_we,
    input  logic        mac_step_we,
    input  logic        mac_carry_we,
    input  logic        h_latch_we,
    input  logic        borrow_clr,
    input  logic        borrow_en,
    input  logic        carry_clr,
    input  logic        carry_en,

    // Loop indices
    input  logic [5:0]  j_idx,
    input  logic [4:0]  i_idx,
    input  logic [5:0]  sig_read_addr,

    // Inputs
    input  logic [31:0] sp_word,
    input  logic [31:0] sq_word,
    input  logic [31:0] p_word,
    input  logic [31:0] q_word,
    input  logic [31:0] h_word,

    // Status
    output logic        final_borrow_out,

    // Outputs
    output logic [31:0] diff_word,
    output logic [(NUM_WORDS*32)-1:0] diff_full,
    output logic [31:0] sig_out_word,
    output logic [((NUM_WORDS*2)*32)-1:0] sig_full
);

    localparam int SIG_WORDS = NUM_WORDS * 2;

    // Internal registers
    logic [31:0] diff_reg [0:NUM_WORDS-1];
    logic [31:0] h_reg    [0:NUM_WORDS-1];
    logic [31:0] sig_reg  [0:SIG_WORDS-1];

    // --- Subtractor (Sp - Sq) and conditional adder (+P) ---
    logic [32:0] sub_res;
    logic        borrow_reg;

    assign sub_res = {1'b0, sp_word} - {1'b0, sq_word} - 33'(borrow_reg);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            borrow_reg <= 1'b0;
        end else if (borrow_clr) begin
            borrow_reg <= 1'b0;
        end else if (borrow_en) begin
            borrow_reg <= sub_res[32];
        end
    end

    assign final_borrow_out = sub_res[32];

    logic [32:0] add_p_res;
    logic        add_carry_reg;

    assign add_p_res = {1'b0, diff_reg[j_idx]} + {1'b0, p_word} + 33'(add_carry_reg);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            add_carry_reg <= 1'b0;
        end else if (carry_clr) begin
            add_carry_reg <= 1'b0;
        end else if (carry_en) begin
            add_carry_reg <= add_p_res[32];
        end
    end

    // --- Multi-precision MAC: S = Sq + (h * Q) ---
    logic [63:0] mac_term;
    logic [31:0] mac_carry_reg;
    logic [5:0]  curr_sig_idx;

    assign curr_sig_idx = 6'(i_idx) + j_idx;

    // Multiplies h[j] * Q[i] and accumulates with sig[i+j] + carry
    assign mac_term = (64'(h_reg[j_idx]) * 64'(q_word)) + 64'(sig_reg[curr_sig_idx]) + 64'(mac_carry_reg);

    // Carry propagation across upper words
    logic [63:0] carry_prop_term;
    logic [5:0]  carry_k_idx;
    assign carry_k_idx     = 6'(i_idx) + 6'(NUM_WORDS);
    assign carry_prop_term = 64'(sig_reg[carry_k_idx]) + 64'(mac_carry_reg);

    // Register write updates
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < NUM_WORDS; k++) begin
                diff_reg[k] <= 32'd0;
                h_reg[k]    <= 32'd0;
            end
            for (int k = 0; k < SIG_WORDS; k++) begin
                sig_reg[k] <= 32'd0;
            end
            mac_carry_reg <= 32'd0;
        end else begin
            // Latch diff = Sp - Sq
            if (diff_sub_we && j_idx < NUM_WORDS) begin
                diff_reg[j_idx] <= sub_res[31:0];
            end
            // Add P back if Sp < Sq
            else if (diff_add_we && j_idx < NUM_WORDS) begin
                diff_reg[j_idx] <= add_p_res[31:0];
            end

            // Latch h factor
            if (h_latch_we && j_idx < NUM_WORDS) begin
                h_reg[j_idx] <= h_word;
            end

            // Clear carry between iterations
            if (mac_init_we) begin
                mac_carry_reg <= 32'd0;
            end

            // MAC step: write low 32 bits, save upper 32-bit carry
            if (mac_step_we && curr_sig_idx < SIG_WORDS) begin
                sig_reg[curr_sig_idx] <= mac_term[31:0];
                mac_carry_reg         <= mac_term[63:32];
            end

            // Ripple carry into word (i + NUM_WORDS)
            if (mac_carry_we && carry_k_idx < SIG_WORDS) begin
                sig_reg[carry_k_idx] <= carry_prop_term[31:0];
                if ((carry_k_idx + 1) < SIG_WORDS) begin
                    sig_reg[carry_k_idx + 1] <= sig_reg[carry_k_idx + 1] + carry_prop_term[63:32];
                end
                mac_carry_reg <= 32'd0;
            end
        end
    end

    // Load Sq into lower words of S during init
    always_ff @(posedge clk) begin
        if (mac_init_we && j_idx < NUM_WORDS) begin
            sig_reg[j_idx]             <= sq_word;
            sig_reg[j_idx + NUM_WORDS] <= 32'd0;
        end
    end

    // Output assignments
    assign diff_word     = (j_idx < NUM_WORDS) ? diff_reg[j_idx] : 32'd0;
    assign sig_out_word  = (sig_read_addr < SIG_WORDS) ? sig_reg[sig_read_addr] : 32'd0;

    always_comb begin
        for (int k = 0; k < NUM_WORDS; k++) begin
            diff_full[k*32 +: 32] = diff_reg[k];
        end
        for (int k = 0; k < SIG_WORDS; k++) begin
            sig_full[k*32 +: 32] = sig_reg[k];
        end
    end

endmodule
