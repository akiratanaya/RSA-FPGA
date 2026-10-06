// mod_exp_fsm.sv - Square-and-multiply sequencer
`timescale 1ns / 1ps

module mod_exp_fsm #(
    parameter int NUM_WORDS = 32 // 32 words = 1024 bits
) (
    input  logic        clk,
    input  logic        rst_n,

    // Handshake
    input  logic        start,
    input  logic        mode_mult,
    output logic        busy,
    output logic        done,

    // Datapath controls
    output logic [1:0]  sel_op_a,
    output logic [1:0]  sel_op_b,
    output logic        load_exp,
    output logic        shift_exp,
    output logic        acc_we,
    output logic        base_bar_we,
    input  logic        current_bit,

    // Multiplier handshake
    output logic        cios_start,
    input  logic        cios_busy,
    input  logic        cios_done
);

    typedef enum logic [4:0] {
        S_IDLE              = 5'd0,
        S_LOAD              = 5'd1,
        S_START_BASE_CONV   = 5'd2,
        S_WAIT_BASE_CONV    = 5'd3,
        S_START_ACC_CONV    = 5'd4,
        S_WAIT_ACC_CONV     = 5'd5,
        S_BIT_TEST          = 5'd6,
        S_START_SQUARE      = 5'd7,
        S_WAIT_SQUARE       = 5'd8,
        S_START_MULT        = 5'd9,
        S_WAIT_MULT         = 5'd10,
        S_NEXT_BIT          = 5'd11,
        S_START_OUT_CONV    = 5'd12,
        S_WAIT_OUT_CONV     = 5'd13,
        S_START_SINGLE      = 5'd14,
        S_WAIT_SINGLE       = 5'd15,
        S_DONE              = 5'd16
    } state_t;

    state_t state_reg, state_next;
    logic [10:0] bit_cnt, bit_next;
    logic        bit_latch, bit_latch_next;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg <= S_IDLE;
            bit_cnt   <= 11'd0;
            bit_latch <= 1'b0;
        end else begin
            state_reg <= state_next;
            bit_cnt   <= bit_next;
            bit_latch <= bit_latch_next;
        end
    end

    always_comb begin
        state_next     = state_reg;
        bit_next       = bit_cnt;
        bit_latch_next = bit_latch;

        busy           = 1'b1;
        done           = 1'b0;

        sel_op_a       = 2'd0;
        sel_op_b       = 2'd0;
        load_exp       = 1'b0;
        shift_exp      = 1'b0;
        acc_we         = 1'b0;
        base_bar_we    = 1'b0;
        cios_start     = 1'b0;

        case (state_reg)
            S_IDLE: begin
                busy = 1'b0;
                if (start) begin
                    if (mode_mult) begin
                        state_next = S_START_SINGLE;
                    end else begin
                        load_exp   = 1'b1;
                        bit_next   = 11'(NUM_WORDS * 32);
                        state_next = S_START_BASE_CONV;
                    end
                end
            end

            // M -> M * R^2 mod N = M*R (Montgomery domain)
            S_START_BASE_CONV: begin
                sel_op_a   = 2'd0; // M
                sel_op_b   = 2'd0; // R^2
                cios_start = 1'b1;
                state_next = S_WAIT_BASE_CONV;
            end

            S_WAIT_BASE_CONV: begin
                sel_op_a = 2'd0;
                sel_op_b = 2'd0;
                if (cios_done) begin
                    base_bar_we = 1'b1;
                    state_next  = S_START_ACC_CONV;
                end
            end

            // 1 -> 1 * R^2 mod N = R (Montgomery domain for acc = 1)
            S_START_ACC_CONV: begin
                sel_op_a   = 2'd2; // 1
                sel_op_b   = 2'd0; // R^2
                cios_start = 1'b1;
                state_next = S_WAIT_ACC_CONV;
            end

            S_WAIT_ACC_CONV: begin
                sel_op_a = 2'd2;
                sel_op_b = 2'd0;
                if (cios_done) begin
                    acc_we     = 1'b1;
                    state_next = S_BIT_TEST;
                end
            end

            // Sample exponent MSB
            S_BIT_TEST: begin
                bit_latch_next = current_bit;
                state_next     = S_START_SQUARE;
            end

            // Square: acc = acc * acc mod N
            S_START_SQUARE: begin
                sel_op_a   = 2'd1; // acc
                sel_op_b   = 2'd1; // acc
                cios_start = 1'b1;
                state_next = S_WAIT_SQUARE;
            end

            S_WAIT_SQUARE: begin
                sel_op_a = 2'd1;
                sel_op_b = 2'd1;
                if (cios_done) begin
                    acc_we = 1'b1;
                    if (bit_latch) begin
                        state_next = S_START_MULT; // bit is 1: multiply
                    end else begin
                        state_next = S_NEXT_BIT;   // bit is 0: skip to next bit
                    end
                end
            end

            // Multiply: acc = acc * base_bar mod N
            S_START_MULT: begin
                sel_op_a   = 2'd1; // acc
                sel_op_b   = 2'd2; // base_bar
                cios_start = 1'b1;
                state_next = S_WAIT_MULT;
            end

            S_WAIT_MULT: begin
                sel_op_a = 2'd1;
                sel_op_b = 2'd2;
                if (cios_done) begin
                    acc_we     = 1'b1;
                    state_next = S_NEXT_BIT;
                end
            end

            // Shift exponent register
            S_NEXT_BIT: begin
                shift_exp = 1'b1;
                if (bit_cnt == 11'd1) begin
                    state_next = S_START_OUT_CONV;
                end else begin
                    bit_next   = bit_cnt - 11'd1;
                    state_next = S_BIT_TEST;
                end
            end

            // Convert out of Montgomery domain: acc = acc * 1 mod N
            S_START_OUT_CONV: begin
                sel_op_a   = 2'd1; // acc
                sel_op_b   = 2'd3; // 1
                cios_start = 1'b1;
                state_next = S_WAIT_OUT_CONV;
            end

            S_WAIT_OUT_CONV: begin
                sel_op_a = 2'd1;
                sel_op_b = 2'd3;
                if (cios_done) begin
                    acc_we     = 1'b1;
                    state_next = S_DONE;
                end
            end

            // Single multiplication mode (used during CRT recombination)
            S_START_SINGLE: begin
                cios_start = 1'b1;
                state_next = S_WAIT_SINGLE;
            end

            S_WAIT_SINGLE: begin
                if (cios_done) begin
                    acc_we     = 1'b1;
                    state_next = S_DONE;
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
