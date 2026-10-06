// rsa_top.sv - RSA-CRT accelerator top level (Cyclone V DE10-Nano)
// Avalon-MM slave interface + key vault + NR inverter + ModExp + Garner CRT recombiner
`timescale 1ns / 1ps

module rsa_top #(
    parameter int NUM_WORDS = 32 // 32 words x 32 bits = 1024 bits per sub-prime
) (
    input  logic        clk,
    input  logic        rst_n,

    // Avalon-MM slave interface
    input  logic [9:0]  avs_address,
    input  logic        avs_read,
    output logic [31:0] avs_readdata,
    input  logic        avs_write,
    input  logic [31:0] avs_writedata
);

    localparam int SIG_WORDS = NUM_WORDS * 2;

    // --- CSR (0x3FF) ---
    logic rsa_start_pulse;
    logic rsa_done_pulse;
    logic rsa_done_reg;
    logic rsa_busy_reg;

    logic is_csr_access;
    assign is_csr_access = (avs_address == 10'h3FF);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rsa_start_pulse <= 1'b0;
            rsa_done_reg    <= 1'b0;
            rsa_busy_reg    <= 1'b0;
        end else begin
            if (avs_write && is_csr_access && avs_writedata[0]) begin
                rsa_start_pulse <= 1'b1;
                rsa_done_reg    <= 1'b0;
                rsa_busy_reg    <= 1'b1;
            end else begin
                rsa_start_pulse <= 1'b0;
            end

            if (rsa_done_pulse) begin
                rsa_done_reg <= 1'b1;
                rsa_busy_reg <= 1'b0;
            end
        end
    end

    // --- Key Vault register file ---
    logic [5:0]  core_j_addr;
    logic [4:0]  core_i_addr;
    logic [5:0]  core_sig_addr;
    logic [31:0] p_word;
    logic [31:0] q_word;
    logic [31:0] dp_word;
    logic [31:0] dq_word;
    logic [31:0] qinv_word;
    logic [31:0] r2p_word;
    logic [31:0] r2q_word;
    logic [31:0] m_word;
    logic [(NUM_WORDS*32)-1:0] dp_full;
    logic [(NUM_WORDS*32)-1:0] dq_full;
    logic        sig_we;
    logic [5:0]  sig_waddr;
    logic [31:0] sig_wdata;
    logic [31:0] regfile_rdata;

    rsa_reg_file #(
        .NUM_WORDS(NUM_WORDS)
    ) u_reg_file (
        .clk           (clk),
        .rst_n         (rst_n),
        .bus_addr      (avs_address),
        .bus_we        (avs_write && !is_csr_access),
        .bus_wdata     (avs_writedata),
        .bus_rdata     (regfile_rdata),
        .core_j_addr   (core_j_addr),
        .core_i_addr   (core_i_addr),
        .core_sig_addr (core_sig_addr),
        .p_word        (p_word),
        .q_word        (q_word),
        .dp_word       (dp_word),
        .dq_word       (dq_word),
        .qinv_word     (qinv_word),
        .r2p_word      (r2p_word),
        .r2q_word      (r2q_word),
        .m_word        (m_word),
        .dp_full       (dp_full),
        .dq_full       (dq_full),
        .sig_we        (sig_we),
        .sig_waddr     (sig_waddr),
        .sig_wdata     (sig_wdata)
    );

    always_comb begin
        if (is_csr_access) begin
            avs_readdata = {29'd0, rsa_done_reg, rsa_busy_reg, 1'b0};
        end else begin
            avs_readdata = regfile_rdata;
        end
    end

    // --- Master sequencer FSM states ---
    typedef enum logic [3:0] {
        M_IDLE          = 4'd0,
        M_NR_P          = 4'd1,
        M_WAIT_NR_P     = 4'd2,
        M_EXP_SP        = 4'd3,
        M_WAIT_EXP_SP   = 4'd4,
        M_NR_Q          = 4'd5,
        M_WAIT_NR_Q     = 4'd6,
        M_EXP_SQ        = 4'd7,
        M_WAIT_EXP_SQ   = 4'd8,
        M_CRT_DIFF      = 4'd9,
        M_WAIT_CRT_DIFF = 4'd10,
        M_MONT_H1       = 4'd11,
        M_WAIT_MONT_H1  = 4'd12,
        M_MONT_H2       = 4'd13,
        M_WAIT_MONT_H2  = 4'd14,
        M_CRT_MAC       = 4'd15
    } master_state_t;

    typedef enum logic [1:0] {
        M_SUB_MAC_WAIT  = 2'd0,
        M_SUB_WRITE_SIG = 2'd1,
        M_SUB_DONE      = 2'd2
    } sub_state_t;

    master_state_t m_state_reg, m_state_next;
    sub_state_t    s_state_reg, s_state_next;
    logic [5:0]    w_cnt, w_next;

    // Intermediate pipeline buffers
    logic [31:0] sp_buffer   [0:NUM_WORDS-1];
    logic [31:0] sq_buffer   [0:NUM_WORDS-1];
    logic [31:0] diff_buffer [0:NUM_WORDS-1];
    logic [31:0] x_buffer    [0:NUM_WORDS-1];
    logic [31:0] h_buffer    [0:NUM_WORDS-1];

    // --- Newton-Raphson modular inverter ---
    logic        nr_start;
    logic        nr_done;
    logic [31:0] nr_n0_in;
    logic [31:0] nr_n_prime_out;
    logic [31:0] n_prime_p_reg;
    logic [31:0] n_prime_q_reg;

    newton_raphson_top u_newton_raphson (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (nr_start),
        .busy       (),
        .done       (nr_done),
        .n0_word    (nr_n0_in),
        .n_prime_0  (nr_n_prime_out)
    );

    // --- Modular exponentiation engine ---
    logic        exp_start;
    logic        exp_mode_mult;
    logic [31:0] exp_mult_a;
    logic [31:0] exp_mult_b;
    logic        exp_done;
    logic [4:0]  exp_i_addr;
    logic [5:0]  exp_j_addr;
    logic [31:0] exp_m_in;
    logic [31:0] exp_r2_in;
    logic [31:0] exp_n_in;
    logic [31:0] exp_n_prime_in;
    logic [(NUM_WORDS*32)-1:0] exp_d_in;
    logic [31:0] exp_result_word;
    logic [(NUM_WORDS*32)-1:0] exp_result_full;
    logic        sel_phase_q; // 0: modulus P, 1: modulus Q

    assign exp_m_in       = m_word;
    assign exp_r2_in      = (sel_phase_q) ? r2q_word : r2p_word;
    assign exp_n_in       = (sel_phase_q) ? q_word   : p_word;
    assign exp_n_prime_in = (sel_phase_q) ? n_prime_q_reg : n_prime_p_reg;
    assign exp_d_in       = (sel_phase_q) ? dq_full  : dp_full;

    mod_exp_top #(
        .NUM_WORDS(NUM_WORDS)
    ) u_mod_exp (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (exp_start),
        .mode_mult      (exp_mode_mult),
        .mult_op_a_word (exp_mult_a),
        .mult_op_b_word (exp_mult_b),
        .busy           (),
        .done           (exp_done),
        .i_addr         (exp_i_addr),
        .j_addr         (exp_j_addr),
        .m_word         (exp_m_in),
        .r2_word        (exp_r2_in),
        .n_word         (exp_n_in),
        .n_prime_0      (exp_n_prime_in),
        .exp_d          (exp_d_in),
        .result_word    (exp_result_word),
        .result_full    (exp_result_full)
    );

    // --- Garner's CRT recombiner ---
    logic        crt_start_diff;
    logic        crt_diff_done;
    logic        crt_start_mac;
    logic        crt_mac_done;
    logic [5:0]  crt_j_addr;
    logic [4:0]  crt_i_addr;
    logic [31:0] crt_diff_word;
    logic [(NUM_WORDS*32)-1:0] crt_diff_full;
    logic [31:0] crt_sig_word;

    crt_recombiner_top #(
        .NUM_WORDS(NUM_WORDS)
    ) u_crt_recombiner (
        .clk           (clk),
        .rst_n         (rst_n),
        .start_diff    (crt_start_diff),
        .diff_done     (crt_diff_done),
        .start_mac     (crt_start_mac),
        .mac_done      (crt_mac_done),
        .busy          (),
        .j_addr        (crt_j_addr),
        .i_addr        (crt_i_addr),
        .sig_read_addr (w_cnt),
        .sp_word       (sp_buffer[crt_j_addr]),
        .sq_word       (sq_buffer[crt_j_addr]),
        .p_word        (p_word),
        .q_word        (q_word),
        .h_word        (h_buffer[crt_j_addr]),
        .diff_word     (crt_diff_word),
        .diff_full     (crt_diff_full),
        .sig_out_word  (crt_sig_word),
        .sig_full      ()
    );

    // Key vault addressing mux
    always_comb begin
        if (m_state_reg == M_CRT_DIFF || (m_state_reg == M_CRT_MAC && s_state_reg == M_SUB_MAC_WAIT)) begin
            core_j_addr = crt_j_addr;
            core_i_addr = crt_i_addr;
        end else begin
            core_j_addr = exp_j_addr;
            core_i_addr = exp_i_addr;
        end
    end

    // Master FSM sequential logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_state_reg   <= M_IDLE;
            s_state_reg   <= M_SUB_MAC_WAIT;
            w_cnt         <= 6'd0;
            n_prime_p_reg <= 32'd0;
            n_prime_q_reg <= 32'd0;
            for (int k = 0; k < NUM_WORDS; k++) begin
                sp_buffer[k]   <= 32'd0;
                sq_buffer[k]   <= 32'd0;
                diff_buffer[k] <= 32'd0;
                x_buffer[k]    <= 32'd0;
                h_buffer[k]    <= 32'd0;
            end
        end else begin
            m_state_reg <= m_state_next;
            s_state_reg <= s_state_next;
            w_cnt       <= w_next;

            // Save n'_P and n'_Q
            if (m_state_reg == M_WAIT_NR_P && nr_done) begin
                n_prime_p_reg <= nr_n_prime_out;
            end
            if (m_state_reg == M_WAIT_NR_Q && nr_done) begin
                n_prime_q_reg <= nr_n_prime_out;
            end

            // Save Sp and Sq (parallel load)
            if (m_state_reg == M_WAIT_EXP_SP && exp_done) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    sp_buffer[k] <= exp_result_full[k*32 +: 32];
                end
            end
            if (m_state_reg == M_WAIT_EXP_SQ && exp_done) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    sq_buffer[k] <= exp_result_full[k*32 +: 32];
                end
            end

            // Save diff = (Sp - Sq) mod P
            if (m_state_reg == M_WAIT_CRT_DIFF && crt_diff_done) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    diff_buffer[k] <= crt_diff_full[k*32 +: 32];
                end
            end

            // Save X = MontMult(diff, Qinv, P)
            if (m_state_reg == M_WAIT_MONT_H1 && exp_done) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    x_buffer[k] <= exp_result_full[k*32 +: 32];
                end
            end

            // Save h = MontMult(X, R2P, P)
            if (m_state_reg == M_WAIT_MONT_H2 && exp_done) begin
                for (int k = 0; k < NUM_WORDS; k++) begin
                    h_buffer[k] <= exp_result_full[k*32 +: 32];
                end
            end
        end
    end

    // Master FSM combinational control
    always_comb begin
        m_state_next   = m_state_reg;
        s_state_next   = s_state_reg;
        w_next         = w_cnt;

        rsa_done_pulse = 1'b0;

        nr_start       = 1'b0;
        nr_n0_in       = 32'd0;

        exp_start      = 1'b0;
        exp_mode_mult  = 1'b0;
        exp_mult_a     = 32'd0;
        exp_mult_b     = 32'd0;
        sel_phase_q    = 1'b0;

        crt_start_diff = 1'b0;
        crt_start_mac  = 1'b0;

        sig_we         = 1'b0;
        sig_waddr      = w_cnt;
        sig_wdata      = crt_sig_word;

        case (m_state_reg)
            M_IDLE: begin
                if (rsa_start_pulse) begin
                    m_state_next = M_NR_P;
                end
            end

            // 1. Invert P[0]: n'_P = -P[0]^-1 mod 2^32
            M_NR_P: begin
                nr_n0_in     = p_word;
                nr_start     = 1'b1;
                m_state_next = M_WAIT_NR_P;
            end

            M_WAIT_NR_P: begin
                nr_n0_in = p_word;
                if (nr_done) m_state_next = M_EXP_SP;
            end

            // 2. Compute Sp = M^dp mod P
            M_EXP_SP: begin
                sel_phase_q   = 1'b0;
                exp_mode_mult = 1'b0;
                exp_start     = 1'b1;
                m_state_next  = M_WAIT_EXP_SP;
            end

            M_WAIT_EXP_SP: begin
                sel_phase_q   = 1'b0;
                exp_mode_mult = 1'b0;
                if (exp_done) m_state_next = M_NR_Q;
            end

            // 3. Invert Q[0]: n'_Q = -Q[0]^-1 mod 2^32
            M_NR_Q: begin
                nr_n0_in     = q_word;
                nr_start     = 1'b1;
                m_state_next = M_WAIT_NR_Q;
            end

            M_WAIT_NR_Q: begin
                nr_n0_in = q_word;
                if (nr_done) m_state_next = M_EXP_SQ;
            end

            // 4. Compute Sq = M^dq mod Q
            M_EXP_SQ: begin
                sel_phase_q   = 1'b1;
                exp_mode_mult = 1'b0;
                exp_start     = 1'b1;
                m_state_next  = M_WAIT_EXP_SQ;
            end

            M_WAIT_EXP_SQ: begin
                sel_phase_q   = 1'b1;
                exp_mode_mult = 1'b0;
                if (exp_done) m_state_next = M_CRT_DIFF;
            end

            // 5. diff = (Sp - Sq) mod P
            M_CRT_DIFF: begin
                crt_start_diff = 1'b1;
                m_state_next   = M_WAIT_CRT_DIFF;
            end

            M_WAIT_CRT_DIFF: begin
                if (crt_diff_done) m_state_next = M_MONT_H1;
            end

            // 6. X = MontMult(diff, Qinv, P)
            M_MONT_H1: begin
                sel_phase_q    = 1'b0;
                exp_mode_mult  = 1'b1;
                exp_mult_a     = diff_buffer[exp_j_addr];
                exp_mult_b     = qinv_word;
                exp_start      = 1'b1;
                m_state_next   = M_WAIT_MONT_H1;
            end

            M_WAIT_MONT_H1: begin
                sel_phase_q   = 1'b0;
                exp_mode_mult = 1'b1;
                exp_mult_a    = diff_buffer[exp_j_addr];
                exp_mult_b    = qinv_word;
                if (exp_done) m_state_next = M_MONT_H2;
            end

            // 7. h = MontMult(X, R2P, P) = (diff * Qinv) mod P
            M_MONT_H2: begin
                sel_phase_q    = 1'b0;
                exp_mode_mult  = 1'b1;
                exp_mult_a     = x_buffer[exp_j_addr];
                exp_mult_b     = r2p_word;
                exp_start      = 1'b1;
                m_state_next   = M_WAIT_MONT_H2;
            end

            M_WAIT_MONT_H2: begin
                sel_phase_q   = 1'b0;
                exp_mode_mult = 1'b1;
                exp_mult_a    = x_buffer[exp_j_addr];
                exp_mult_b    = r2p_word;
                if (exp_done) begin
                    m_state_next = M_CRT_MAC;
                    s_state_next = M_SUB_MAC_WAIT;
                end
            end

            // 8. Recombine S = Sq + h * Q and write signature words to key vault
            M_CRT_MAC: begin
                case (s_state_reg)
                    M_SUB_MAC_WAIT: begin
                        crt_start_mac = 1'b1;
                        if (crt_mac_done) begin
                            w_next       = 6'd0;
                            s_state_next = M_SUB_WRITE_SIG;
                        end
                    end

                    M_SUB_WRITE_SIG: begin
                        sig_we = 1'b1;
                        if (w_cnt == 6'(SIG_WORDS - 1)) begin
                            s_state_next = M_SUB_DONE;
                        end else begin
                            w_next = w_cnt + 6'd1;
                        end
                    end

                    M_SUB_DONE: begin
                        rsa_done_pulse = 1'b1;
                        m_state_next   = M_IDLE;
                        s_state_next   = M_SUB_MAC_WAIT;
                    end
                endcase
            end

            default: m_state_next = M_IDLE;
        endcase
    end

endmodule
