// crt_recombiner_fsm.sv - Garner recombination FSM
// Job A: diff = (Sp - Sq) mod P (subtraction with conditional +P on borrow)
// Job B: S = Sq + h * Q (nested loop MAC)
`timescale 1ns / 1ps

module crt_recombiner_fsm #(
    parameter int NUM_WORDS = 32
) (
    input  logic       clk,
    input  logic       rst_n,

    // Handshakes
    input  logic       start_diff,
    output logic       diff_done,

    input  logic       start_mac,
    output logic       mac_done,

    output logic       busy,

    // Datapath controls
    output logic       diff_sub_we,
    output logic       diff_add_we,
    output logic       mac_init_we,
    output logic       mac_step_we,
    output logic       mac_carry_we,
    output logic       h_latch_we,
    output logic       borrow_clr,
    output logic       borrow_en,
    output logic       carry_clr,
    output logic       carry_en,

    // Loop indices
    output logic [5:0] j_idx,
    output logic [4:0] i_idx,

    // Status
    input  logic       final_borrow_out
);

    typedef enum logic [3:0] {
        S_IDLE         = 4'd0,
        S_DIFF_SUB     = 4'd1,
        S_DIFF_ADD_P   = 4'd2,
        S_DIFF_DONE    = 4'd3,
        S_MAC_INIT     = 4'd4,
        S_MAC_MULT     = 4'd5,
        S_MAC_CARRY    = 4'd6,
        S_MAC_DONE     = 4'd7
    } state_t;

    state_t state_reg, state_next;
    logic [5:0] j_cnt, j_next;
    logic [4:0] i_cnt, i_next;

    assign j_idx = j_cnt;
    assign i_idx = i_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg <= S_IDLE;
            j_cnt     <= 6'd0;
            i_cnt     <= 5'd0;
        end else begin
            state_reg <= state_next;
            j_cnt     <= j_next;
            i_cnt     <= i_next;
        end
    end

    always_comb begin
        state_next    = state_reg;
        j_next        = j_cnt;
        i_next        = i_cnt;

        busy          = 1'b1;
        diff_done     = 1'b0;
        mac_done      = 1'b0;

        diff_sub_we   = 1'b0;
        diff_add_we   = 1'b0;
        mac_init_we   = 1'b0;
        mac_step_we   = 1'b0;
        mac_carry_we  = 1'b0;
        h_latch_we    = 1'b0;
        borrow_clr    = 1'b0;
        borrow_en     = 1'b0;
        carry_clr     = 1'b0;
        carry_en      = 1'b0;

        case (state_reg)
            S_IDLE: begin
                busy = 1'b0;
                if (start_diff) begin
                    borrow_clr = 1'b1;
                    j_next     = 6'd0;
                    state_next = S_DIFF_SUB;
                end else if (start_mac) begin
                    j_next     = 6'd0;
                    i_next     = 5'd0;
                    state_next = S_MAC_INIT;
                end
            end

            // --- Job A: diff = Sp - Sq ---
            S_DIFF_SUB: begin
                diff_sub_we = 1'b1;
                borrow_en   = 1'b1;

                if (j_cnt == NUM_WORDS - 1) begin
                    j_next = 6'd0;
                    if (final_borrow_out) begin
                        carry_clr  = 1'b1;
                        state_next = S_DIFF_ADD_P; // Sp < Sq: add P back
                    end else begin
                        state_next = S_DIFF_DONE;
                    end
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            // If borrow out, correct by adding P
            S_DIFF_ADD_P: begin
                diff_add_we = 1'b1;
                carry_en    = 1'b1;

                if (j_cnt == NUM_WORDS - 1) begin
                    state_next = S_DIFF_DONE;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_DIFF_DONE: begin
                diff_done  = 1'b1;
                state_next = S_IDLE;
            end

            // --- Job B: S = Sq + h * Q ---
            S_MAC_INIT: begin
                mac_init_we = 1'b1; // copy Sq into lower 32 words of S
                h_latch_we  = 1'b1;

                if (j_cnt == NUM_WORDS - 1) begin
                    j_next     = 6'd0;
                    i_next     = 5'd0;
                    state_next = S_MAC_MULT;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_MAC_MULT: begin
                mac_step_we = 1'b1;

                if (j_cnt == NUM_WORDS - 1) begin
                    state_next = S_MAC_CARRY;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_MAC_CARRY: begin
                mac_carry_we = 1'b1; // propagate carry beyond inner loop
                j_next       = 6'd0;

                if (i_cnt == NUM_WORDS - 1) begin
                    state_next = S_MAC_DONE;
                end else begin
                    i_next     = i_cnt + 5'd1;
                    state_next = S_MAC_MULT;
                end
            end

            S_MAC_DONE: begin
                mac_done   = 1'b1;
                state_next = S_IDLE;
            end

            default: state_next = S_IDLE;
        endcase
    end

endmodule
