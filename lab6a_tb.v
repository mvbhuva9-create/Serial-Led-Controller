// Created in: Lab 6a
// Self-checking testbench for button_conditioner + press_counter (C7).
// Run:  iverilog -g2012 -o sim tb.v && vvp sim
`timescale 1ns/1ps
`include "button_conditioner.v"
`include "press_counter.v"

`define assert_eq(ACT, EXP) \
    if ((ACT) !== (EXP)) begin \
        fail = fail + 1; \
        $error("t=%0t: expected %s = %0h, got %0h", $time, `"ACT`", (EXP), (ACT)); \
    end else pass = pass + 1;

module tb;
    parameter integer N = 4;               // STABLE_CYCLES (override with -P tb.N=..; N >= 4)

    reg clk = 1'b0, reset = 1'b1, button_in = 1'b0;
    wire debounced, press_pulse, release_pulse;
    wire [7:0] count;

    button_conditioner #(.STABLE_CYCLES(N)) b (
        .clk(clk), .reset(reset), .button_in(button_in),
        .debounced_level(debounced),
        .press_pulse(press_pulse), .release_pulse(release_pulse)
    );

    press_counter p (.clk(clk), .reset(reset), .inc(press_pulse), .count(count));

    // separate counter instance, only used to check the 255 -> 0 wrap
    reg  inc_w = 1'b0;
    wire [7:0] count_w;
    press_counter pw (.clk(clk), .reset(reset), .inc(inc_w), .count(count_w));

    always #0.5 clk = ~clk;

    integer pass = 0, fail = 0;

    // ------------------------------------------------------------------
    // Always-on monitors, evaluated at every rising edge using the values
    // the signals had during the cycle that ends at that edge.
    // ------------------------------------------------------------------
    integer presses = 0, releases = 0;          // since the last reset
    reg reset_q = 1'b1, press_q = 1'b0, release_q = 1'b0;
    always @(posedge clk) begin
        // C2: no event in the cycle that follows an edge with reset = 1
        if (reset_q && (press_pulse === 1'b1 || release_pulse === 1'b1)) begin
            fail = fail + 1; $error("t=%0t: event in the cycle after a reset edge", $time);
        end
        // C4: every event lasts exactly one cycle
        if (press_pulse === 1'b1 && press_q === 1'b1) begin
            fail = fail + 1; $error("t=%0t: press_pulse longer than one cycle", $time);
        end
        if (release_pulse === 1'b1 && release_q === 1'b1) begin
            fail = fail + 1; $error("t=%0t: release_pulse longer than one cycle", $time);
        end
        if (press_pulse === 1'b1 && release_pulse === 1'b1) begin
            fail = fail + 1; $error("t=%0t: press and release together", $time);
        end
        if (reset) begin
            presses = 0; releases = 0;
        end else begin
            if (press_pulse === 1'b1)   presses  = presses + 1;
            if (release_pulse === 1'b1) releases = releases + 1;
        end
        reset_q   = reset;
        press_q   = press_pulse;
        release_q = release_pulse;
    end

    // timeout: ends with FAIL if the test never completes
    initial begin
        #5000;
        $display("TIMEOUT");
        $display("RESULT: FAIL");
        $finish;
    end

    task cycles(input integer n);
        repeat (n) @(negedge clk);
    endtask

    // bouncing transition: every run of the new value is shorter than N
    task bounce;
        integer k;
        integer runs [0:9];
        begin
            runs[0]=1; runs[1]=3; runs[2]=2; runs[3]=1; runs[4]=3;
            runs[5]=2; runs[6]=1; runs[7]=1; runs[8]=2; runs[9]=3;
            for (k = 0; k < 10; k = k + 1) begin
                button_in = ~button_in;
                cycles(runs[k]);
            end
        end
    endtask

    integer k;

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb);

        // ---------------- 1. reset values ----------------
        @(negedge clk);
        `assert_eq(debounced, 0)
        `assert_eq(press_pulse, 0)
        `assert_eq(release_pulse, 0)
        `assert_eq(count, 0)

        // ---------------- 1+2. exact latency, clean press ----------------
        reset = 1'b0;
        button_in = 1'b1;                     // change between edges e-1 and e
        cycles(N + 1);                        // edges e .. e+N
        `assert_eq(debounced, 0)
        `assert_eq(press_pulse, 0)
        cycles(1);                            // edge e+N+1 = (N+2)th edge
        `assert_eq(debounced, 1)
        `assert_eq(press_pulse, 1)
        cycles(1);
        `assert_eq(press_pulse, 0)            // one cycle only
        `assert_eq(debounced, 1)
        `assert_eq(presses, 1)

        // ---------------- 2. clean release ----------------
        button_in = 1'b0;
        cycles(N + 1);
        `assert_eq(debounced, 1)
        `assert_eq(release_pulse, 0)
        cycles(1);
        `assert_eq(debounced, 0)
        `assert_eq(release_pulse, 1)
        cycles(1);
        `assert_eq(release_pulse, 0)
        `assert_eq(releases, 1)
        cycles(2 * N);

        // ---------------- 3. glitch of N-1 periods rejected ----------------
        button_in = 1'b1;
        cycles(N - 1);
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(debounced, 0)
        `assert_eq(presses, 1)
        `assert_eq(releases, 1)

        // ---------------- 3. pulse of exactly N periods accepted ----------------
        button_in = 1'b1;
        cycles(N);
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(debounced, 0)
        `assert_eq(presses, 2)
        `assert_eq(releases, 2)

        // ---------------- 4. bouncing press, then stable HIGH ----------------
        bounce;                               // ends with button_in = 0
        button_in = 1'b1;
        cycles(3 * N);
        `assert_eq(debounced, 1)
        `assert_eq(presses, 3)
        `assert_eq(releases, 2)

        // ---------------- 6. bouncing release, then stable LOW ----------------
        bounce;                               // ends with button_in = 1
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(debounced, 0)
        `assert_eq(presses, 3)
        `assert_eq(releases, 3)

        // ---------------- 5. held HIGH for 10N cycles ----------------
        button_in = 1'b1;
        cycles(10 * N + N + 2);
        `assert_eq(debounced, 1)
        `assert_eq(presses, 4)
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(releases, 4)

        // ---------------- 7. count == number of press pulses ----------------
        `assert_eq(count, presses)
        `assert_eq(count, 8'd4)

        // ---------------- 8a. reset during partial qualification ----------------
        // reset lands at the edge that would take the N-th disagreeing sample
        button_in = 1'b1;
        cycles(N + 1);
        `assert_eq(b.d.counter, N - 1)        // qualification almost complete
        reset = 1'b1;
        cycles(1);
        `assert_eq(debounced, 0)              // reset wins over acceptance
        `assert_eq(count, 0)
        reset = 1'b0;
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(debounced, 0)
        `assert_eq(presses, 0)
        `assert_eq(releases, 0)

        // ---------------- 8b. reset while button_in is HIGH ----------------
        button_in = 1'b1;
        cycles(3);                            // partial qualification
        reset = 1'b1;
        cycles(2);
        reset = 1'b0;                         // input stays HIGH
        cycles(N + 1);
        `assert_eq(debounced, 0)              // qualification restarted from 0
        `assert_eq(press_pulse, 0)
        cycles(1);                            // (N+2)th edge after release
        `assert_eq(debounced, 1)
        `assert_eq(press_pulse, 1)
        cycles(10 * N);
        `assert_eq(presses, 1)
        `assert_eq(releases, 0)
        `assert_eq(count, 1)

        // ---------------- 8c. reset while the accepted level is HIGH ----------------
        reset = 1'b1;
        cycles(1);
        `assert_eq(debounced, 0)              // and no release pulse (monitor)
        reset = 1'b0;
        cycles(N + 1);
        `assert_eq(debounced, 0)
        cycles(1);
        `assert_eq(debounced, 1)
        `assert_eq(press_pulse, 1)
        button_in = 1'b0;
        cycles(3 * N);
        `assert_eq(presses, 1)
        `assert_eq(releases, 1)

        // ---------------- press_counter wraps 255 -> 0 ----------------
        inc_w = 1'b1;
        cycles(255);
        `assert_eq(count_w, 8'd255)
        cycles(1);
        `assert_eq(count_w, 8'd0)
        inc_w = 1'b0;

        $display("Test Summary");
        $display("%0d tests passed", pass);
        $display("%0d tests failed", fail);
        if (fail == 0) $display("RESULT: PASS");
        else           $display("RESULT: FAIL");
        $finish;
    end
endmodule
