`include "tick_generator.v"
`include "protected_transmitter.v"
`include "protected_receiver.v"

module serial_loopback #(
    parameter integer CYCLES_PER_TICK = 10
) (
    input wire clk, reset, start,
    input wire [3:0] command_in,
    input wire [7:0] error_mask,
    output wire serial_line, tx_busy, tx_done, rx_busy,
    output wire [7:0] encoded_word, channel_word, received_word, corrected_word,
    output wire [3:0] error_weight, command_out,
    output wire command_valid, word_valid,
    output wire no_error, single_error_corrected,
    output wire double_error_detected, frame_error
);
    wire bit_tick;
    
    tick_generator #(CYCLES_PER_TICK) 
    tick (
        clk, reset,
        bit_tick
    );
    
    protected_transmitter transmit (
        clk, reset, bit_tick, start,
        command_in,
        error_mask,
        serial_line, tx_busy, tx_done,
        encoded_word, channel_word, 
        error_weight
    );
    
    protected_receiver receive ( 
        clk, reset, bit_tick, serial_line,
        received_word, corrected_word,
        command_out,
        command_valid, word_valid, rx_busy,
        no_error, single_error_corrected,
        double_error_detected, frame_error
    );
endmodule
