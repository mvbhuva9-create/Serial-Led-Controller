`include "secded_encoder.v"
`include "serial_tx8.v"
`include "hamming_distance8.v"

module protected_transmitter(
    input wire clk, reset, bit_tick, start,
    input wire [3:0] command,
    input wire [7:0] error_mask,
    output wire serial_out, busy, done,
    output wire [7:0] encoded_word, channel_word,
    output wire [3:0] error_weight
);
    secded_encoder e (
        command,
        encoded_word
    );

    assign channel_word = encoded_word ^ error_mask;
    
    serial_tx8 tx (
        clk, reset, bit_tick, start,
        channel_word,
        serial_out,
        busy, done
    );
    
    hamming_distance8 hd (
        .A(encoded_word),
        .B(channel_word),
        .threshold(4'b0001),
        
        .distance (error_weight)
    );
endmodule
