// montgomery_cios_fsm.sv - CIOS Montgomery multiplier sequencer
// Controls inner/outer loops, reduction shift, and conditional T-N subtraction.
`timescale 1ns / 1ps

module montgomery_cios_fsm #(
    parameter int NUM_WORDS = 32 // 32 words = 1024 bits
) (
    input  logic        clk,
    input  logic        rst_n,

    // Handshake
    input  logic        start,
    output logic        busy,
    output logic        done,

    // Datapath control
    output logic        sel_x,
    output logic        sel_y,
    output logic        zero_mult,
    output logic        carry_en,
    output logic        carry_clr,
    output logic        m_en,
    output logic        t_clr,
    output logic        t_we,
    output logic        t_shift_we,
    output logic        t_sub_we,
    output logic        t_sub_commit,
    output logic        borrow_en,
    output logic        borrow_clr,
    output logic [5:0]  j_idx,
    output logic [4:0]  i_idx,

    // Status from datapath
    input  logic        t_borrow_out
);

    typedef enum logic [3:0] {
        S_IDLE            = 4'd0,
        S_MULT_SETUP      = 4'd1,
        S_MULT_LOOP       = 4'd2,
        S_MULT_CARRY_S    = 4'd3,
        S_MULT_CARRY_S1   = 4'd4,
        S_CALC_M          = 4'd5,
        S_REDUCE_ZERO     = 4'd6,
        S_REDUCE_LOOP     = 4'd7,
        S_REDUCE_CARRY_S  = 4'd8,
        S_REDUCE_CARRY_S1 = 4'd9,
        S_SUB_INIT        = 4'd10,
        S_SUB_LOOP        = 4'd11,
        S_DONE            = 4'd12
    } state_t;

    state_t state_reg, state_next;

    // Loop counters (i: outer loop, j: inner loop)
    logic [4:0] i_cnt, i_next;
    logic [5:0] j_cnt, j_next;

    assign i_idx = i_cnt;
    assign j_idx = j_cnt;

    // Sequential state registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg <= S_IDLE;
            i_cnt     <= 5'd0;
            j_cnt     <= 6'd0;
        end else begin
            state_reg <= state_next;
            i_cnt     <= i_next;
            j_cnt     <= j_next;
        end
    end

    // Next-state logic & datapath control
    always_comb begin
        state_next  = state_reg;
        i_next      = i_cnt;
        j_next      = j_cnt;

        busy        = 1'b1;
        done        = 1'b0;

        sel_x       = 1'b0;
        sel_y       = 1'b0;
        zero_mult   = 1'b0;
        carry_en    = 1'b0;
        carry_clr   = 1'b0;
        m_en        = 1'b0;
        t_clr       = 1'b0;
        t_we        = 1'b0;
        t_shift_we  = 1'b0;
        t_sub_we     = 1'b0;
        t_sub_commit = 1'b0;
        borrow_en    = 1'b0;
        borrow_clr   = 1'b0;

        case (state_reg)
            S_IDLE: begin
                busy = 1'b0;
                if (start) begin
                    t_clr      = 1'b1;
                    i_next     = 5'd0;
                    j_next     = 6'd0;
                    state_next = S_MULT_SETUP;
                end
            end

            // --- Partial multiplication: A * B[i] ---
            S_MULT_SETUP: begin
                carry_clr  = 1'b1; // clear carry before starting row
                j_next     = 6'd0;
                state_next = S_MULT_LOOP;
            end

            S_MULT_LOOP: begin
                sel_x    = 1'b0; // A_word
                sel_y    = 1'b0; // B_word
                carry_en = 1'b1;
                t_we     = 1'b1; // write sum to T[j]

                if (j_cnt == NUM_WORDS - 1) begin
                    j_next     = NUM_WORDS; // word s
                    state_next = S_MULT_CARRY_S;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_MULT_CARRY_S: begin
                zero_mult  = 1'b1; // force mul product to 0
                carry_en   = 1'b1;
                t_we       = 1'b1; // write carry to T[s]
                j_next     = NUM_WORDS + 1;
                state_next = S_MULT_CARRY_S1;
            end

            S_MULT_CARRY_S1: begin
                zero_mult  = 1'b1;
                t_we       = 1'b1; // write remaining carry to T[s+1]
                state_next = S_CALC_M;
            end

            // --- Montgomery reduction: m = (T[0] * n'_0) mod 2^32 ---
            S_CALC_M: begin
                m_en       = 1'b1;
                carry_clr  = 1'b1; // clear carry for reduction loop
                j_next     = 6'd0;
                state_next = S_REDUCE_ZERO;
            end

            S_REDUCE_ZERO: begin
                // j=0: T[0] + m*N[0] drops lowest word to 0, save carry
                sel_x      = 1'b1; // m_reg
                sel_y      = 1'b1; // n_word
                carry_en   = 1'b1;
                j_next     = 6'd1;
                state_next = S_REDUCE_LOOP;
            end

            S_REDUCE_LOOP: begin
                sel_x      = 1'b1;
                sel_y      = 1'b1;
                carry_en   = 1'b1;
                t_shift_we = 1'b1; // shift right by writing to T[j-1]

                if (j_cnt == NUM_WORDS - 1) begin
                    j_next     = NUM_WORDS;
                    state_next = S_REDUCE_CARRY_S;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_REDUCE_CARRY_S: begin
                zero_mult  = 1'b1;
                carry_en   = 1'b1;
                t_shift_we = 1'b1; // shift carry to T[s-1]
                j_next     = NUM_WORDS + 1;
                state_next = S_REDUCE_CARRY_S1;
            end

            S_REDUCE_CARRY_S1: begin
                zero_mult  = 1'b1;
                carry_en   = 1'b1;
                t_shift_we = 1'b1; // write T[s] and upper carry

                if (i_cnt == NUM_WORDS - 1) begin
                    state_next = S_SUB_INIT;
                end else begin
                    i_next     = i_cnt + 5'd1;
                    state_next = S_MULT_SETUP;
                end
            end

            // --- Final conditional subtraction: T - N ---
            S_SUB_INIT: begin
                borrow_clr = 1'b1;
                j_next     = 6'd0;
                state_next = S_SUB_LOOP;
            end

            S_SUB_LOOP: begin
                borrow_en = 1'b1;
                t_sub_we  = 1'b1;

                if (j_cnt == NUM_WORDS - 1) begin
                    t_sub_commit = 1'b1;
                    state_next   = S_DONE;
                end else begin
                    j_next = j_cnt + 6'd1;
                end
            end

            S_DONE: begin
                busy       = 1'b0;
                done       = 1'b1;
                state_next = S_IDLE;
            end

            default: state_next = S_IDLE;
        endcase
    end

endmodule
