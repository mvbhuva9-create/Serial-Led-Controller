// Created in: Lab 6d
// Reliable serial LED controller - Basys3 top level.
//
//   BTNU -> synchronizer (reset tied 0) -> rst  (reset of every other module)
//   BTNC -> button_conditioner -> press_pulse = start
//   serial_loopback: command_in = sw[3:0], error_mask = sw[11:4]
//   tick_generator (ANIM_CYCLES) -> animation_tick
//   led_controller, status_capture
//
// Board parameter values at 100 MHz:
//   STABLE_CYCLES = 1_000_000   -> 10 ms debounce interval
//   BIT_CYCLES    = 10_000_000  -> 0.1 s per bit, 1.0 s per 10-bit frame
//   ANIM_CYCLES   = 25_000_000  -> 0.25 s per animation step
//
// LED map: LED7-0 pattern, LED9-8 = 0, LED10 serial line, LED11 TX busy,
//          LED12 RX busy, LED13 ok, LED14 corrected, LED15 rejected.
`ifndef LAB6D_TOP_V
`define LAB6D_TOP_V

`include "button_conditioner.v"
`include "serial_loopback.v"
`include "led_controller.v"
`include "status_capture.v"

module lab6d_top #(
    parameter integer STABLE_CYCLES = 1_000_000,   // debounce interval
    parameter integer BIT_CYCLES    = 10_000_000,  // clock cycles per serial bit
    parameter integer ANIM_CYCLES   = 25_000_000   // clock cycles per animation step
) (
    input  wire        clk, btnC, btnU,
    input  wire [15:0] sw,
    output wire [15:0] led
);
    // ---------------- reset: synchronized BTNU ----------------
    wire rst;
    synchronizer reset_sync (
        .clk(clk), .reset(1'b0), .async_in(btnU),
        .sync_out(rst)
    );

    // ---------------- send button ----------------
    wire btn_level, press_pulse, release_pulse;
    button_conditioner #(.STABLE_CYCLES(STABLE_CYCLES)) send_button (
        .clk(clk), .reset(rst), .button_in(btnC),
        .debounced_level(btn_level),
        .press_pulse(press_pulse), .release_pulse(release_pulse)
    );

    // ---------------- protected serial link ----------------
    wire       serial_line, tx_busy, tx_done, rx_busy;
    wire [7:0] encoded_word, channel_word, received_word, corrected_word;
    wire [3:0] error_weight, command_out;
    wire       command_valid, word_valid;
    wire       no_error, single_error_corrected, double_error_detected, frame_error;

    serial_loopback #(.CYCLES_PER_TICK(BIT_CYCLES)) link (
        .clk(clk), .reset(rst), .start(press_pulse),
        .command_in(sw[3:0]), .error_mask(sw[11:4]),
        .serial_line(serial_line), .tx_busy(tx_busy), .tx_done(tx_done), .rx_busy(rx_busy),
        .encoded_word(encoded_word), .channel_word(channel_word),
        .received_word(received_word), .corrected_word(corrected_word),
        .error_weight(error_weight), .command_out(command_out),
        .command_valid(command_valid), .word_valid(word_valid),
        .no_error(no_error), .single_error_corrected(single_error_corrected),
        .double_error_detected(double_error_detected), .frame_error(frame_error)
    );

    // ---------------- animation tick ----------------
    wire animation_tick;
    tick_generator #(.CYCLES_PER_TICK(ANIM_CYCLES)) anim_tick (
        .clk(clk), .reset(rst), .tick(animation_tick)
    );

    // ---------------- LED application ----------------
    wire [1:0] mode;
    wire [7:0] led_pattern;
    led_controller leds (
        .clk(clk), .reset(rst), .animation_tick(animation_tick),
        .command(command_out), .command_valid(command_valid),
        .mode(mode), .led_pattern(led_pattern)
    );

    // ---------------- status of the last completed frame ----------------
    wire last_ok, last_corrected, last_rejected;
    status_capture status (
        .clk(clk), .reset(rst),
        .word_valid(word_valid), .frame_error(frame_error),
        .no_error(no_error), .single_error_corrected(single_error_corrected),
        .double_error_detected(double_error_detected),
        .last_ok(last_ok), .last_corrected(last_corrected), .last_rejected(last_rejected)
    );

    // ---------------- LED outputs ----------------
    assign led[7:0] = led_pattern;
    assign led[9:8] = 2'b00;
    assign led[10]  = serial_line;
    assign led[11]  = tx_busy;
    assign led[12]  = rx_busy;
    assign led[13]  = last_ok;
    assign led[14]  = last_corrected;
    assign led[15]  = last_rejected;
endmodule

`endif
