// newton_raphson_fsm.sv - 5-iteration Hensel lifting controller (10 cycles total)
`timescale 1ns / 1ps

module newton_raphson_fsm (
    input  logic       clk,
    input  logic       rst_n,

    // Handshake
    input  logic       start,
    output logic       busy,
    output logic       done,

    // Datapath controls
    output logic       init_x,
    output logic       load_term,
    output logic       update_x,
    output logic       sel_mult_op
);

    typedef enum logic [1:0] {
        S_IDLE           = 2'd0,
        S_MULT_N0_X      = 2'd1,
        S_MULT_UPDATE_X  = 2'd2,
        S_DONE           = 2'd3
    } state_t;

    state_t state_reg, state_next;
    logic [2:0] iter_cnt, iter_next;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_reg <= S_IDLE;
            iter_cnt  <= 3'd0;
        end else begin
            state_reg <= state_next;
            iter_cnt  <= iter_next;
        end
    end

    always_comb begin
        state_next  = state_reg;
        iter_next   = iter_cnt;

        busy        = 1'b1;
        done        = 1'b0;
        init_x      = 1'b0;
        load_term   = 1'b0;
        update_x    = 1'b0;
        sel_mult_op = 1'b0;

        case (state_reg)
            S_IDLE: begin
                busy = 1'b0;
                if (start) begin
                    init_x     = 1'b1;
                    iter_next  = 3'd0;
                    state_next = S_MULT_N0_X;
                end
            end

            // Cycle 1: term = n0 * x_k
            S_MULT_N0_X: begin
                sel_mult_op = 1'b0; // n0 * x
                load_term   = 1'b1;
                state_next  = S_MULT_UPDATE_X;
            end

            // Cycle 2: x_{k+1} = x_k * (2 - term)
            S_MULT_UPDATE_X: begin
                sel_mult_op = 1'b1; // x * (2 - term)
                update_x    = 1'b1;

                if (iter_cnt == 3'd4) begin // 5 iterations (2^1 -> 2^2 -> 2^4 -> 2^8 -> 2^16 -> 2^32)
                    state_next = S_DONE;
                end else begin
                    iter_next  = iter_cnt + 3'd1;
                    state_next = S_MULT_N0_X;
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
