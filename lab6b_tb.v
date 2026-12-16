// Created in: Lab 6b
// Self-checking testbench for tick_generator + protected_transmitter (C7).
// Run:  iverilog -g2012 -o sim tb.v && vvp sim          (CPT = 4)
//       iverilog -g2012 -Ptb.CPT=7 -o sim7 tb.v && vvp sim7
`timescale 1ns / 1ps
`include "tick_generator.v"
`include "protected_transmitter.v"

`define assert_eq(ACT, EXP) \
    if ((ACT) !== (EXP)) begin \
        fail = fail + 1; \
        $error("t=%0t: expected %s = %0h, got %0h", $time, `"ACT`", (EXP), (ACT)); \
    end \
    else pass = pass + 1;

module tb();
    parameter CPT = 4;

    reg clk, reset, start;
    reg [3:0] command;
    reg [7:0] error_mask;

    wire tick, serial_out, busy, done;
    wire [3:0] error_weight;
    wire [7:0] encoded_word, channel_word;

    tick_generator #(CPT) tg (clk, reset, tick);

    protected_transmitter pt (
        clk, reset, tick, start,
        command, error_mask,
        serial_out, busy, done,
        encoded_word, channel_word,
        error_weight
    );

    event after_tick, before_tick;

    always @(negedge tick) begin
        @(negedge clk);
        -> after_tick;
    end

    always @(posedge tick) begin
        @(negedge clk);
        -> before_tick;
    end

    always #0.5 clk = ~clk;
    integer pass = 0, fail = 0;
    integer c, n;  // loop variables

    // serial_out changes only at edges with tick = 1 (or reset = 1).
    // tick/reset are sampled at the edge (pre-edge values); serial_out is
    // compared at each falling edge, so there is no same-time-step race.
    reg edge_tick = 1'b0, edge_reset = 1'b1, last_out = 1'b1;
    always @(posedge clk) begin
        edge_tick  = tick;
        edge_reset = reset;
    end
    always @(negedge clk) begin
        if (serial_out !== last_out && !(edge_tick || edge_reset)) begin
            fail = fail + 1;
            $error("t=%0t: serial_out changed at an edge without bit_tick", $time);
        end
        last_out = serial_out;
    end

    // tick is 1 at edges CPT, 2*CPT, ... after reset and 0 at all other edges
    integer edge_no = 0;
    always @(posedge clk) begin
        if (reset) edge_no = 0;
        else begin
            edge_no = edge_no + 1;
            `assert_eq(tick, (edge_no % CPT) == 0)
        end
    end

    // expected codeword from the Lab 5a parity equations (not from secded_encoder)
    //       bit order w[7:0] = {p8, d4, d3, d2, p4, d1, p2, p1}, d1..d4 = command[3:0]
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

    // checks one frame; call just after the edge that accepted start
    //       (that edge must not be a tick edge)
    task check_frame(input [7:0] w);
        begin
            @after_tick;
            `assert_eq(serial_out, 0)           // start bit at the first tick
            `assert_eq(busy, 1)
            for (n = 0; n < 8; n = n + 1) begin
                @after_tick;
                `assert_eq(serial_out, w[n])    // data bits, LSB first
            end
            @after_tick;
            `assert_eq(serial_out, 1)           // stop bit
            @after_tick;
            `assert_eq(busy, 0)
            `assert_eq(done, 1)
            @(negedge clk);
            `assert_eq(done, 0)                 // done lasts one cycle
        end
    endtask

    // timeout: ends with FAIL if an expected event never occurs
    initial begin
        #(4000 * CPT);
        $display("TIMEOUT");
        $display("RESULT: FAIL");
        $finish;
    end

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars;

        clk = 0;
        reset = 1;
        start = 0;
        command = 0;
        error_mask = 0;

        // reset logic checks and tick timing
        @(negedge clk);
        `assert_eq(serial_out, 1)
        `assert_eq(busy, 0)
        `assert_eq(done, 0)
        reset = 0;
        // edge 1 to CPT-1
        repeat (CPT - 1) begin
            @(posedge clk);
            `assert_eq(tick, 0)
        end
        // edge CPT
        @(posedge clk);
        `assert_eq(tick, 1)
        // edge CPT+1
        @(posedge clk);
        `assert_eq(tick, 0)

        // all 16 commands with zero error mask 
        for (c = 0; c < 16; c = c + 1) begin
            @after_tick;
            command = c;
            start = 1;
            @(negedge clk);
            start = 0;
            `assert_eq(encoded_word, secded_ref(c))
            check_frame(secded_ref(c));
        end

        // protected_transmitter
        @after_tick;
        command = 4'b0101;
        start = 1;
        @after_tick;
        `assert_eq(serial_out, 0)
        `assert_eq(busy, 1)
        start = 0;
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 1)

        // done is high for one cycle only
        @after_tick;
        `assert_eq(busy, 0)
        `assert_eq(done, 1)
        @(negedge clk);
        `assert_eq(done, 0)

        // what happens if start coincides with tick
        @before_tick;
        start = 1;
        @after_tick;
        `assert_eq(busy, 1)
        `assert_eq(serial_out, 1)
        start = 0;
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 1)

        // what happens if start coincides with done
        @after_tick;
        `assert_eq(busy, 0)
        `assert_eq(done, 1)
        start = 1;
        @after_tick;
        `assert_eq(serial_out, 0)
        start = 0;
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        // changing some variables during transmission
        start = 1;
        command = 0;
        error_mask = 8'b01010101;
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 0)
        @after_tick;
        `assert_eq(serial_out, 1)
        @after_tick;
        `assert_eq(serial_out, 1)
        start = 0;
        @after_tick;
        `assert_eq(serial_out, 1)

        // the start held high during that frame was ignored: one done, then idle
        @after_tick;
        `assert_eq(busy, 0)
        `assert_eq(done, 1)
        repeat (11) begin
            @after_tick;
            `assert_eq(serial_out, 1)
            `assert_eq(busy, 0)
        end

        // propagation delay
        error_mask = 8'b00000000;
        #1 `assert_eq(error_weight, 0);
        error_mask = 8'b01000000;
        #1 `assert_eq(error_weight, 1);
        error_mask = 8'b00010010;
        #1 `assert_eq(error_weight, 2);

        // serialized word for zero-, one- and two-bit masks
        for (c = 0; c < 3; c = c + 1) begin
            @after_tick;
            command = 4'b1011;
            error_mask = (c == 0) ? 8'b00000000 :
                         (c == 1) ? 8'b01000000 : 8'b00010010;
            start = 1;
            @(negedge clk);
            start = 0;
            `assert_eq(error_weight, c)
            `assert_eq(channel_word, secded_ref(4'b1011) ^ error_mask)
            check_frame(secded_ref(4'b1011) ^ error_mask);
        end
        error_mask = 0;

        // reset during the start bit (c=0), data bit w[3] (c=1) and stop bit (c=2)
        for (c = 0; c < 3; c = c + 1) begin
            @after_tick;
            command = 4'b0101;
            start = 1;
            @(negedge clk);
            start = 0;
            @after_tick;                        // start bit on the line
            if (c == 1) repeat (4) @after_tick; // w[3]
            if (c == 2) repeat (9) @after_tick; // stop bit
            reset = 1;
            @(negedge clk);
            reset = 0;
            `assert_eq(serial_out, 1)
            `assert_eq(busy, 0)
            `assert_eq(done, 0)
            repeat (12 * CPT) begin             // no done pulse, line stays idle
                @(negedge clk);
                `assert_eq(done, 0)
                `assert_eq(serial_out, 1)
            end
        end

        // unused state encodings go to IDLE at the next edge with busy = 0
        // and serial_out = 1 (checked at a non-tick edge and at a tick edge)
        for (c = 5; c < 8; c = c + 1) begin
            @after_tick;                        // next edge is not a tick edge
            force pt.tx.control.state = c; force pt.tx.busy = 1'b1;
            #0.1 release pt.tx.control.state; release pt.tx.busy;
            `assert_eq(serial_out, 1)
            @(negedge clk);
            `assert_eq(pt.tx.control.state, 3'b000)
            `assert_eq(busy, 0)
            `assert_eq(serial_out, 1)
            @before_tick;                       // next edge is a tick edge
            force pt.tx.control.state = c; force pt.tx.busy = 1'b1;
            #0.1 release pt.tx.control.state; release pt.tx.busy;
            @(negedge clk);
            `assert_eq(pt.tx.control.state, 3'b000)
            `assert_eq(busy, 0)
            `assert_eq(serial_out, 1)
            // a normal frame still works afterwards (no deadlock)
            @after_tick;
            command = c; start = 1;
            @(negedge clk);
            start = 0;
            check_frame(secded_ref(c));
        end

        $display("Test Summary");
        $display("%0d tests passed", pass);
        $display("%0d tests failed", fail);
        if (fail == 0) $display("RESULT: PASS");
        else           $display("RESULT: FAIL");
        $finish;
    end
endmodule
