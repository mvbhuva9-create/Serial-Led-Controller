// Created in: Lab 6d
// Integrated self-checking testbench for lab6d_top (C7).
// Small parameters: STABLE_CYCLES = 4, BIT_CYCLES = 4, ANIM_CYCLES = 50.
// Run:  iverilog -g2012 -o sim tb.v && vvp sim
//
// btnU / btnC are driven like a person would: changes are asynchronous to
// the clock (not on an edge) and every press/release bounces.
// A cycle-accurate reference model of the LED controller and status register
// is compared with all 16 LEDs at every falling edge. It is driven by the
// frame completion time and by what the testbench EXPECTS that frame to
// contain (computed from the switches with an independent SECDED function),
// not by the design's decoded command.
`timescale 1ns/1ps
`include "lab6d_top.v"

`define assert_eq(ACT, EXP) \
    if ((ACT) !== (EXP)) begin \
        fail = fail + 1; \
        $error("t=%0t: expected %s = %0h, got %0h", $time, `"ACT`", (EXP), (ACT)); \
    end else pass = pass + 1;

module tb;
    localparam integer STABLE = 4, BIT = 4, ANIM = 50;

    reg clk = 1'b0, btnC = 1'b0, btnU = 1'b0;
    reg [15:0] sw = 16'h0000;
    wire [15:0] led;

    lab6d_top #(.STABLE_CYCLES(STABLE), .BIT_CYCLES(BIT), .ANIM_CYCLES(ANIM)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .led(led)
    );

    always #0.5 clk = ~clk;

    integer pass = 0, fail = 0;

    // ---------------- independent reference functions ----------------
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

    function [7:0] start_pattern(input [1:0] m);
        start_pattern = (m == 2'd0) ? 8'h00 : (m == 2'd1) ? 8'hFF :
                        (m == 2'd2) ? 8'hAA : 8'h01;
    endfunction

    // ---------------- expectation for the frame in flight ----------------
    reg [3:0] exp_cmd   = 4'h0;
    reg       exp_valid = 1'b0;     // a command_valid is expected
    reg [2:0] exp_class = 3'b000;   // {rejected, corrected, ok}

    task set_switches(input [3:0] cmd, input [7:0] mask);
        integer wt;
        begin
            sw = {4'b0000, mask, cmd};
            wt = popcount(mask);
            exp_cmd   = cmd;
            exp_valid = (wt < 2);
            exp_class = (wt == 0) ? 3'b001 : (wt == 1) ? 3'b010 : 3'b100;
        end
    endtask

    // ---------------- reference model of led_controller + status ----------------
    reg [1:0] m_mode = 2'd0;
    reg [7:0] m_pat  = 8'h00;
    reg [2:0] m_stat = 3'b000;
    reg       model_en = 1'b0;

    always @(posedge clk) begin            // pre-edge values
        if (dut.rst === 1'b1) begin
            m_mode = 2'd0; m_pat = 8'h00; m_stat = 3'b000;
            model_en = 1'b1;
        end else if (model_en) begin
            if (dut.word_valid === 1'b1) begin
                // the design must produce exactly the expected event
                if (dut.command_valid !== exp_valid ||
                    (exp_valid && dut.command_out !== exp_cmd)) begin
                    fail = fail + 1;
                    $error("t=%0t: frame result cv=%b cmd=%h, expected cv=%b cmd=%h",
                           $time, dut.command_valid, dut.command_out, exp_valid, exp_cmd);
                end
                m_stat = exp_class;
            end else if (dut.command_valid === 1'b1) begin
                fail = fail + 1; $error("t=%0t: command_valid without a frame", $time);
            end
            if (dut.frame_error === 1'b1) m_stat = 3'b100;

            if (dut.word_valid === 1'b1 && exp_valid && exp_cmd[3:2] == 2'b00) begin
                m_mode = exp_cmd[1:0];
                m_pat  = start_pattern(exp_cmd[1:0]);
            end else if (dut.animation_tick === 1'b1) begin
                if (m_mode == 2'd2)      m_pat = (m_pat == 8'hAA) ? 8'h55 : 8'hAA;
                else if (m_mode == 2'd3) m_pat = {m_pat[6:0], m_pat[7]};
            end
        end
    end

    always @(negedge clk) begin
        if (model_en) begin
            if (led !== {m_stat, dut.rx_busy, dut.tx_busy, dut.serial_line, 2'b00, m_pat}) begin
                fail = fail + 1;
                $error("t=%0t: led = %b, expected status %b pattern %h", $time, led, m_stat, m_pat);
            end else pass = pass + 1;
            if (dut.leds.mode !== m_mode) begin
                fail = fail + 1; $error("t=%0t: mode %0d, expected %0d", $time, dut.leds.mode, m_mode);
            end
        end
    end

    // ---------------- event counters / monitors ----------------
    integer frames = 0, presses = 0, completions = 0;
    reg txb_q = 1'b0, cv_q = 1'b0;
    reg [7:0] pat_after_cv = 8'h00;
    always @(posedge clk) begin
        if (dut.rst !== 1'b1) begin
            if (led[11] === 1'b1 && txb_q === 1'b0) frames = frames + 1;
            if (dut.press_pulse === 1'b1)          presses = presses + 1;
            if (dut.word_valid === 1'b1)           completions = completions + 1;
        end
        txb_q = led[11];
    end
    // LED pattern just after the edge that consumed a command_valid
    always @(negedge clk) begin
        if (cv_q) pat_after_cv = led[7:0];
        cv_q = (dut.command_valid === 1'b1);
    end

    // ---------------- timeout ----------------
    initial begin
        #200000;
        $display("TIMEOUT");
        $display("RESULT: FAIL");
        $finish;
    end

    // ---------------- person-like button driving ----------------
    integer phase = 0;
    // wait n clock cycles, then a little more, so changes are not on an edge
    task wait_async(input integer n);
        begin
            repeat (n) @(negedge clk);
            phase = (phase + 1) % 4;
            #(0.1 + 0.1 * phase);             // 0.1 .. 0.4 ns after a falling edge
        end
    endtask

    // bouncing transition of one button to `value` (runs shorter than STABLE)
    task bounce_c(input value);
        integer k;
        integer runs [0:7];
        begin
            runs[0]=1; runs[1]=2; runs[2]=1; runs[3]=3; runs[4]=2; runs[5]=1; runs[6]=3; runs[7]=1;
            for (k = 0; k < 8; k = k + 1) begin
                btnC = (k % 2 == 0) ? value : ~value;
                wait_async(runs[k]);
            end
            btnC = value;
        end
    endtask

    task bounce_u(input value);
        integer k;
        begin
            for (k = 0; k < 6; k = k + 1) begin
                btnU = (k % 2 == 0) ? value : ~value;
                wait_async(1 + k % 3);
            end
            btnU = value;
        end
    endtask

    // press BTNC (bouncing), hold, release (bouncing)
    task press_c(input integer hold_cycles);
        begin
            bounce_c(1'b1);
            wait_async(hold_cycles);
            bounce_c(1'b0);
            wait_async(3 * STABLE);
        end
    endtask

    task press_reset;
        begin
            bounce_u(1'b1);
            wait_async(10);
            bounce_u(1'b0);
            wait_async(5);
        end
    endtask

    // wait until `target` frames have completed (with timeout), then 3 cycles
    task wait_completions(input integer target);
        integer n;
        begin
            n = 0;
            while (completions < target && n < 40 * BIT * 11) begin
                @(negedge clk);
                n = n + 1;
            end
            if (completions < target) begin
                fail = fail + 1; $error("t=%0t: frame never completed", $time);
            end
            repeat (3) @(negedge clk);
        end
    endtask

    // one complete send: set switches, press, wait for the frame
    task send(input [3:0] cmd, input [7:0] mask, input integer hold_cycles);
        integer f0, c0;
        begin
            f0 = frames; c0 = completions;
            set_switches(cmd, mask);
            press_c(hold_cycles);
            wait_completions(c0 + 1);
            `assert_eq(frames, f0 + 1)          // exactly one frame per press
        end
    endtask

    task wait_anim_ticks(input integer n);
        repeat (n) begin
            @(posedge dut.animation_tick);
            @(negedge dut.animation_tick);
            @(negedge clk);
        end
    endtask

    reg [7:0] pat0;

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb);

        // ---------------- power-up: press BTNU once ----------------
        wait_async(3);
        press_reset;
        `assert_eq(led, 16'h0400)               // only LED10 (idle-high line)
        `assert_eq(frames, 0)

        // ---------------- 1. input conditioning ----------------
        // long, bouncing press (about 6 frame times): exactly one frame
        set_switches(4'h1, 8'h00);              // ON
        press_c(6 * 11 * BIT);
        wait_completions(1);
        `assert_eq(frames, 1)
        `assert_eq(presses, 1)
        `assert_eq(led[7:0], 8'hFF)
        `assert_eq(led[15:13], 3'b001)
        // release and press again: another frame
        send(4'h1, 8'h00, 20);
        `assert_eq(frames, 2)

        // ---------------- 2. no error: ALTERNATE starts at 8'hAA ----------------
        send(4'h2, 8'h00, 20);
        `assert_eq(pat_after_cv, 8'hAA)
        `assert_eq(led[15:13], 3'b001)          // LED13
        wait_anim_ticks(1);
        `assert_eq(led[7:0], 8'h55)
        wait_anim_ticks(1);
        `assert_eq(led[7:0], 8'hAA)
        // same command again restarts the animation
        wait_anim_ticks(1);
        `assert_eq(led[7:0], 8'h55)
        send(4'h2, 8'h00, 20);
        `assert_eq(pat_after_cv, 8'hAA)

        // ---------------- 3. single error: corrected CHASE ----------------
        send(4'h3, 8'b0000_0100, 20);           // one mask bit
        `assert_eq(pat_after_cv, 8'h01)
        `assert_eq(led[15:13], 3'b010)          // LED14
        `assert_eq(dut.leds.mode, 2'd3)
        wait_anim_ticks(1);
        `assert_eq(led[7:0], 8'h02)

        // ---------------- 4. double error while CHASE runs ----------------
        wait_anim_ticks(2);
        pat0 = led[7:0];
        send(4'h0, 8'b0100_0010, 20);           // OFF with two mask bits
        `assert_eq(led[15:13], 3'b100)          // LED15
        `assert_eq(dut.leds.mode, 2'd3)         // CHASE continues
        `assert_eq(popcount(led[7:0]), 1)       // still one rotating bit
        `assert_eq(led[7:0] != 8'h00, 1'b1)     // not turned off

        // ---------------- 5. unsupported command 4'hA ----------------
        send(4'hA, 8'h00, 20);
        `assert_eq(led[15:13], 3'b001)          // LED13
        `assert_eq(dut.leds.mode, 2'd3)         // mode and animation unchanged

        // ---------------- 6. recovery: clear mask, send OFF ----------------
        send(4'h0, 8'h00, 20);
        `assert_eq(led[15:13], 3'b001)
        `assert_eq(led[7:0], 8'h00)
        `assert_eq(dut.leds.mode, 2'd0)

        // ---------------- reset (bouncing BTNU) in the middle of a frame ----------------
        send(4'h1, 8'h00, 20);                  // ON, LED13
        `assert_eq(led[7:0], 8'hFF)
        set_switches(4'h2, 8'h00);
        bounce_c(1'b1);
        wait_async(STABLE + 2 + 5 * BIT);       // frame started, data bits in flight
        `assert_eq(led[11], 1)
        bounce_u(1'b1);                         // BTNU pressed while BTNC is held
        wait_async(4);
        `assert_eq(led[15:0], 16'h0400)         // everything cleared at once
        bounce_c(1'b0);                         // BTNC released during reset
        wait_async(4);
        bounce_u(1'b0);
        wait_async(15 * BIT * 11);              // more than a frame time
        `assert_eq(led[15:0], 16'h0400)         // no frame finished, nothing sent
        `assert_eq(frames, 10)
        `assert_eq(completions, 9)

        // after reset the system works again
        send(4'h3, 8'h00, 20);
        `assert_eq(pat_after_cv, 8'h01)
        `assert_eq(led[15:13], 3'b001)

        $display("frames sent: %0d, completions: %0d", frames, completions);
        $display("Test Summary");
        $display("%0d tests passed", pass);
        $display("%0d tests failed", fail);
        if (fail == 0) $display("RESULT: PASS");
        else           $display("RESULT: FAIL");
        $finish;
    end
endmodule
