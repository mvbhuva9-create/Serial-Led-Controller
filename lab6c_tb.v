// Created in: Lab 6c
// Self-checking testbench for serial_loopback (C7).
// Run:  iverilog -g2012 -o sim tb.v && vvp sim             (CPT = 4)
//       iverilog -g2012 -Ptb.CPT=7 -o sim7 tb.v && vvp sim7
//
// Structure
//   * send_frame(cmd, mask): reusable frame/command checking task. Expected
//     values come from secded_ref(), written from the Lab 5a parity equations
//     (independent of secded_encoder).
//   * A behavioural reference model of the receiver timeline runs on the real
//     serial line and is compared with rx_busy, word_valid, frame_error,
//     received_word and command_valid at EVERY falling edge, so any spurious
//     or missing event, or a busy edge in the wrong cycle, is reported.
//   * Always-on monitors check that every event lasts one cycle and that no
//     event appears in the cycle after a reset edge (C2).
//   * Framing errors are tested on a second protected_receiver driven
//     directly by the testbench (no framing-error control in the design).
`timescale 1ns/1ps
`include "serial_loopback.v"

`define assert_eq(ACT, EXP) \
    if ((ACT) !== (EXP)) begin \
        fail = fail + 1; \
        $error("t=%0t: expected %s = %0h, got %0h", $time, `"ACT`", (EXP), (ACT)); \
    end else pass = pass + 1;

module tb;
    parameter integer CPT = 4;

    reg clk = 1'b0, reset = 1'b1, start = 1'b0;
    reg [3:0] command = 4'h0;
    reg [7:0] error_mask = 8'h00;

    wire serial_line, tx_busy, tx_done, rx_busy;
    wire [7:0] encoded_word, channel_word, received_word, corrected_word;
    wire [3:0] error_weight, command_out;
    wire command_valid, word_valid;
    wire no_error, single_error_corrected;
    wire double_error_detected, frame_error;

    serial_loopback #(.CYCLES_PER_TICK(CPT)) loopback (
        .clk(clk), .reset(reset), .start(start),
        .command_in(command), .error_mask(error_mask),
        .serial_line(serial_line), .tx_busy(tx_busy), .tx_done(tx_done), .rx_busy(rx_busy),
        .encoded_word(encoded_word), .channel_word(channel_word),
        .received_word(received_word), .corrected_word(corrected_word),
        .error_weight(error_weight), .command_out(command_out),
        .command_valid(command_valid), .word_valid(word_valid),
        .no_error(no_error), .single_error_corrected(single_error_corrected),
        .double_error_detected(double_error_detected), .frame_error(frame_error)
    );

    // ---------------- receiver driven directly by the testbench ----------------
    reg  d_serial = 1'b1;
    wire d_tick;
    wire [7:0] d_received, d_corrected;
    wire [3:0] d_command;
    wire d_cv, d_wv, d_busy, d_ne, d_sec, d_ded, d_fe;

    tick_generator #(.CYCLES_PER_TICK(CPT)) d_tg (.clk(clk), .reset(reset), .tick(d_tick));

    protected_receiver rxd (
        .clk(clk), .reset(reset), .bit_tick(d_tick), .serial_in(d_serial),
        .received_word(d_received), .corrected_word(d_corrected),
        .command(d_command), .command_valid(d_cv), .word_valid(d_wv), .busy(d_busy),
        .no_error(d_ne), .single_error_corrected(d_sec),
        .double_error_detected(d_ded), .frame_error(d_fe)
    );

    always #1 clk = ~clk;

    integer pass = 0, fail = 0;

    // ---------------- independent reference functions ----------------
    // w[7:0] = {p8, d4, d3, d2, p4, d1, p2, p1}, d1 = command[3] ... d4 = command[0]
    function [7:0] secded_ref(input [3:0] d);
        reg p1, p2, p4, p8;
        begin
            p1 = d[3] ^ d[2] ^ d[0];
            p2 = d[3] ^ d[1] ^ d[0];
            p4 = d[2] ^ d[1] ^ d[0];
            p8 = p1 ^ p2 ^ p4 ^ d[3] ^ d[2] ^ d[1] ^ d[0];
            secded_ref = {p8, d[0], d[1], d[2], p4, d[3], p2, p1};
        end
    endfunction

    function integer popcount(input [7:0] v);
        integer b;
        begin
            popcount = 0;
            for (b = 0; b < 8; b = b + 1) popcount = popcount + v[b];
        end
    endfunction

    // ---------------- behavioural reference model of the receiver ----------------
    reg [1:0] m_state = 2'd0;
    reg [2:0] m_cnt   = 3'd0;
    reg [7:0] m_shift = 8'h00, m_word = 8'h00;
    reg       m_busy  = 1'b0, m_wv = 1'b0, m_fe = 1'b0;

    always @(posedge clk) begin           // pre-edge values of serial_line / bit_tick
        m_wv = 1'b0;
        m_fe = 1'b0;
        if (reset) begin
            m_state = 2'd0; m_busy = 1'b0; m_word = 8'h00; m_cnt = 3'd0;
        end else if (loopback.bit_tick) begin
            case (m_state)
                2'd0: if (serial_line == 1'b0) begin
                          m_state = 2'd1; m_busy = 1'b1; m_cnt = 3'd0;
                      end
                2'd1: begin
                          m_shift[m_cnt] = serial_line;      // bit i -> word bit i
                          if (m_cnt == 3'd7) m_state = 2'd2;
                          m_cnt = m_cnt + 3'd1;
                      end
                default: begin
                          m_state = 2'd0; m_busy = 1'b0;
                          if (serial_line) begin m_word = m_shift; m_wv = 1'b1; end
                          else m_fe = 1'b1;
                      end
            endcase
        end
    end

    // compare with the design at every falling edge
    reg model_err_reported = 1'b0;
    always @(negedge clk) begin
        if (rx_busy !== m_busy || word_valid !== m_wv || frame_error !== m_fe ||
            received_word !== m_word ||
            command_valid !== (m_wv & (no_error | single_error_corrected))) begin
            fail = fail + 1;
            $error("t=%0t: receiver differs from reference model: busy %b/%b wv %b/%b fe %b/%b word %h/%h cv %b",
                   $time, rx_busy, m_busy, word_valid, m_wv, frame_error, m_fe,
                   received_word, m_word, command_valid);
        end else pass = pass + 1;
        // decoder status: exactly one of the three flags
        if ((no_error + single_error_corrected + double_error_detected) !== 1) begin
            fail = fail + 1; $error("t=%0t: decoder status not one-hot", $time);
        end
    end

    // ---------------- event monitors (C2, C4) ----------------
    integer cv_count = 0, wv_count = 0, fe_count = 0;
    reg reset_q = 1'b1, cv_q = 1'b0, wv_q = 1'b0, fe_q = 1'b0, done_q = 1'b0;
    reg dcv_q = 1'b0, dwv_q = 1'b0, dfe_q = 1'b0;
    always @(posedge clk) begin
        if (reset_q && (command_valid === 1'b1 || word_valid === 1'b1 || frame_error === 1'b1 ||
                        tx_done === 1'b1 || d_cv === 1'b1 || d_wv === 1'b1 || d_fe === 1'b1)) begin
            fail = fail + 1; $error("t=%0t: event in the cycle after a reset edge", $time);
        end
        if ((command_valid === 1'b1 && cv_q) || (word_valid === 1'b1 && wv_q) ||
            (frame_error === 1'b1 && fe_q)   || (tx_done === 1'b1 && done_q) ||
            (d_cv === 1'b1 && dcv_q) || (d_wv === 1'b1 && dwv_q) || (d_fe === 1'b1 && dfe_q)) begin
            fail = fail + 1; $error("t=%0t: event longer than one cycle", $time);
        end
        if (command_valid === 1'b1) cv_count = cv_count + 1;
        if (word_valid === 1'b1)    wv_count = wv_count + 1;
        if (frame_error === 1'b1)   fe_count = fe_count + 1;
        reset_q = reset;
        cv_q = (command_valid === 1'b1); wv_q = (word_valid === 1'b1);
        fe_q = (frame_error === 1'b1);   done_q = (tx_done === 1'b1);
        dcv_q = (d_cv === 1'b1); dwv_q = (d_wv === 1'b1); dfe_q = (d_fe === 1'b1);
    end

    // ---------------- timeout ----------------
    initial begin
        #(30000 * CPT);
        $display("TIMEOUT");
        $display("RESULT: FAIL");
        $finish;
    end

    // ---------------- reusable frame/command checking task ----------------
    // Call at a falling edge when the transmitter is idle or in its done cycle.
    // Returns at the falling edge of the cycle in which word_valid is 1 (this is
    // also the tx_done cycle), so the next call starts a frame in that cycle.
    integer exp_cv = 0, exp_wv = 0;
    task send_frame(input [3:0] cmd, input [7:0] mask);
        reg [7:0] w;
        integer n, wt;
        begin
            w  = secded_ref(cmd) ^ mask;
            wt = popcount(mask);
            command = cmd; error_mask = mask; start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            `assert_eq(tx_busy, 1)                  // accepted
            `assert_eq(channel_word, w)
            `assert_eq(error_weight, wt)
            n = 0;
            while (word_valid !== 1'b1 && frame_error !== 1'b1 && n < 20 * CPT) begin
                @(negedge clk);
                n = n + 1;
            end
            if (n >= 20 * CPT) begin
                fail = fail + 1; $error("t=%0t: frame for command %h never completed", $time, cmd);
            end
            `assert_eq(word_valid, 1)
            `assert_eq(frame_error, 0)
            `assert_eq(rx_busy, 0)
            `assert_eq(tx_done, 1)
            `assert_eq(tx_busy, 0)
            `assert_eq(received_word, w)           // transmitted word, LSB-first order kept
            case (wt)
                0: begin
                    `assert_eq(no_error, 1)
                    `assert_eq(command_valid, 1)
                    `assert_eq(command_out, cmd)
                    `assert_eq(corrected_word, secded_ref(cmd))
                end
                1: begin
                    `assert_eq(single_error_corrected, 1)
                    `assert_eq(command_valid, 1)
                    `assert_eq(command_out, cmd)
                    `assert_eq(corrected_word, secded_ref(cmd))
                end
                default: begin
                    `assert_eq(double_error_detected, 1)
                    `assert_eq(command_valid, 0)
                end
            endcase
            exp_wv = exp_wv + 1;
            if (wt < 2) exp_cv = exp_cv + 1;
        end
    endtask

    // falling edge just after / just before a loopback tick edge
    task after_tick;  begin @(negedge loopback.bit_tick); @(negedge clk); end endtask
    task before_tick; begin @(posedge loopback.bit_tick); @(negedge clk); end endtask
    task d_after_tick;  begin @(negedge d_tick); @(negedge clk); end endtask
    task d_before_tick; begin @(posedge d_tick); @(negedge clk); end endtask

    // drive one frame into the direct receiver; returns at the falling edge
    // after the stop-bit sampling edge (s+9)
    task drive_frame(input [7:0] w, input stop_bit);
        integer b;
        begin
            d_after_tick; d_serial = 1'b0;                 // start bit
            for (b = 0; b < 8; b = b + 1) begin
                d_after_tick; d_serial = w[b];              // LSB first
            end
            d_after_tick; d_serial = stop_bit;
            d_after_tick;                                   // stop bit sampled
            d_serial = 1'b1;
        end
    endtask

    // start a frame from idle, apply reset at a chosen phase, check recovery
    //   phase 0: during the start bit   1: during data bit w[3]
    //   phase 2: during the stop bit    3: reset edge == stop-bit sampling edge
    task reset_during(input integer phase);
        integer cv0;
        begin
            command = 4'h6; error_mask = 8'h00; start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            after_tick;                                     // edge k: start bit
            `assert_eq(serial_line, 0)
            if (phase == 1) begin
                repeat (4) after_tick;                      // w[3] on the line
                `assert_eq(rx_busy, 1)
            end
            if (phase >= 2) begin
                repeat (9) after_tick;                      // stop bit on the line
                `assert_eq(serial_line, 1)
                `assert_eq(loopback.receive.rx.control.state, 2'b10)   // CHECK_STOP
            end
            if (phase == 3) before_tick;                   // next edge samples stop
            cv0 = cv_count;
            reset = 1'b1;
            @(negedge clk);
            reset = 1'b0;
            `assert_eq(tx_busy, 0)
            `assert_eq(rx_busy, 0)
            `assert_eq(serial_line, 1)
            `assert_eq(word_valid, 0)
            `assert_eq(frame_error, 0)
            `assert_eq(command_valid, 0)
            `assert_eq(received_word, 8'h00)
            repeat (15 * CPT) @(negedge clk);              // nothing happens afterwards
            `assert_eq(cv_count, cv0)
            // the next frame is received correctly (partial frame discarded)
            send_frame(4'h9, 8'h00);
            repeat (2 * CPT) @(negedge clk);
        end
    endtask

    integer c, i, j, wv0, fe0;

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb);

        // ---------------- reset values ----------------
        @(negedge clk);
        `assert_eq(serial_line, 1)
        `assert_eq(tx_busy, 0)
        `assert_eq(rx_busy, 0)
        `assert_eq(received_word, 8'h00)
        `assert_eq(d_received, 8'h00)
        reset = 1'b0;
        repeat (3) @(negedge clk);

        // ---------------- 1 + 8. all 16 commands, no errors, back to back ----------------
        // (every frame after the first starts in the tx_done cycle)
        for (c = 0; c < 16; c = c + 1) send_frame(c, 8'h00);

        // ---------------- 2. all single-bit errors, all commands ----------------
        for (c = 0; c < 16; c = c + 1)
            for (i = 0; i < 8; i = i + 1)
                send_frame(c, 8'h01 << i);

        // ---------------- 3. all 28 double-bit masks, commands 0, 5, A, F ----------------
        for (c = 0; c < 16; c = c + 5)
            for (i = 0; i < 8; i = i + 1)
                for (j = i + 1; j < 8; j = j + 1)
                    send_frame(c, (8'h01 << i) | (8'h01 << j));

        // ---------------- 6. valid frame after a corrected and after a rejected frame ----------------
        send_frame(4'h3, 8'h10);          // corrected
        send_frame(4'hC, 8'h00);          // valid
        send_frame(4'h7, 8'h81);          // rejected (double error)
        send_frame(4'h2, 8'h00);          // valid
        send_frame(4'h2, 8'h00);          // same command again: a new event
        repeat (3 * CPT) @(negedge clk);

        // ---------------- 7. reset during start, data and stop bit ----------------
        reset_during(0);
        reset_during(1);
        reset_during(2);
        reset_during(3);

        // ---------------- 4. LOW stop bit (direct receiver) ----------------
        drive_frame(secded_ref(4'h5), 1'b1);
        `assert_eq(d_wv, 1)
        `assert_eq(d_cv, 1)
        `assert_eq(d_command, 4'h5)
        `assert_eq(d_busy, 0)
        drive_frame(secded_ref(4'h9), 1'b0);      // framing error
        `assert_eq(d_fe, 1)
        `assert_eq(d_wv, 0)
        `assert_eq(d_cv, 0)
        `assert_eq(d_busy, 0)
        `assert_eq(d_received, secded_ref(4'h5))  // data_out unchanged
        `assert_eq(d_command, 4'h5)
        @(negedge clk);
        `assert_eq(d_fe, 0)                       // one cycle
        drive_frame(secded_ref(4'hB), 1'b1);      // 6. valid after a framing error
        `assert_eq(d_wv, 1)
        `assert_eq(d_cv, 1)
        `assert_eq(d_command, 4'hB)

        // reset exactly at the stop-bit sampling edge of the direct receiver
        begin : direct_reset_at_stop
            integer b;
            d_after_tick; d_serial = 1'b0;
            for (b = 0; b < 8; b = b + 1) begin d_after_tick; d_serial = secded_ref(4'h1) >> b; end
            d_after_tick; d_serial = 1'b1;
            d_before_tick;
            reset = 1'b1;
            @(negedge clk);
            reset = 1'b0;
            `assert_eq(d_wv, 0)
            `assert_eq(d_fe, 0)
            `assert_eq(d_busy, 0)
            `assert_eq(d_received, 8'h00)
        end
        repeat (3 * CPT) @(negedge clk);

        // unused receiver state 2'b11 -> WAIT_START at the next edge, busy = 0
        force rxd.rx.control.state = 2'b11; force rxd.rx.busy = 1'b1;
        #0.1 release rxd.rx.control.state; release rxd.rx.busy;
        @(negedge clk);
        `assert_eq(rxd.rx.control.state, 2'b00)
        `assert_eq(d_busy, 0)
        drive_frame(secded_ref(4'hE), 1'b1);       // still works
        `assert_eq(d_wv, 1)
        `assert_eq(d_command, 4'hE)

        // ---------------- event totals: exactly one event per frame ----------------
        `assert_eq(wv_count, exp_wv)
        `assert_eq(cv_count, exp_cv)
        `assert_eq(fe_count, 0)

        $display("Test Summary");
        $display("%0d tests passed", pass);
        $display("%0d tests failed", fail);
        if (fail == 0) $display("RESULT: PASS");
        else           $display("RESULT: FAIL");
        $finish;
    end
endmodule
