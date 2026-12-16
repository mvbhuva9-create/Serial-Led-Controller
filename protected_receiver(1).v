`include "serial_rx8.v"
`include "secded_decoder.v"

module protected_receiver(
    input wire clk, reset, bit_tick, serial_in,
    output wire [7:0] received_word, corrected_word,
    output wire [3:0] command,
    output wire command_valid, word_valid, busy,
    output wire no_error, single_error_corrected,
    output wire double_error_detected, frame_error
);
    wire [2:0] syn;
    wire data_valid;
    
    serial_rx8 rx (
        clk, reset, bit_tick, serial_in,
        received_word,  
        word_valid, frame_error, busy
    );
    
    secded_decoder decoder(
        received_word,
        command,
        corrected_word,
        syn,
        no_error,
        single_error_corrected,
        double_error_detected,
        data_valid
    );
    
    assign command_valid = word_valid & data_valid;
    
endmodule
